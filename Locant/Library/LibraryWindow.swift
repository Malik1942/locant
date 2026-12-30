import AppKit
import ImageIO
import SwiftUI

/// specs/library.md R188, R191, R192: what the Library shows, read from the sidecars each time it opens and whenever Locant
/// writes one while it is open.
@MainActor @Observable
final class LibraryModel {
    enum Page: Equatable {
        case list
        case element(id: String, pick: LibraryIndex.Pick)
    }

    /// R192: today's three ways to compare; Side by side first, as approved.
    enum Mode: String, CaseIterable, Identifiable {
        case sideBySide = "Side by side", slide = "Slide", flip = "Flip"
        var id: String { rawValue }
    }

    private(set) var index = LibraryIndex(elements: [])
    private(set) var loaded = false
    /// R189: the day it is, for Today, Yesterday, and the year of a date. Kept here so that the words change when it does.
    private(set) var today: Date
    var project: String?
    var query = ""
    var page: Page = .list
    /// R192: kept in `defaults`, so an element opens in the way of comparing you used last, also after Locant quits.
    var mode: Mode { didSet { defaults?.set(mode.rawValue, forKey: Self.modeKey) } }
    /// The open element's; another one opens at its own size (R192).
    var zoom: Double = 1
    static let zooms = 0.5...4.0
    /// R199: the window is the key one. The menu bar's items for it are off when it is not.
    var isKey = false
    @ObservationIgnored let folder: () -> URL
    /// R193, set by the window: Move to Trash, and Export of the given versions.
    @ObservationIgnored var trash: (LibraryIndex.Element, LibraryIndex.Version) -> Void = { _, _ in }
    @ObservationIgnored var export: (LibraryIndex.Element, [LibraryIndex.Version]) -> Void = { _, _ in }
    @ObservationIgnored var undo: () -> Void = {}
    /// R191, set by the list: the cursor goes to the search field.
    @ObservationIgnored var find: () -> Void = {}
    @ObservationIgnored private let paths: Paths
    @ObservationIgnored private let defaults: UserDefaults?
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private var loading: Task<Void, Never>?

    static let modeKey = "libraryMode"

    /// Without `defaults`, as in tests and drawings, the mode is not kept.
    init(folder: @escaping () -> URL, paths: Paths = .disk, defaults: UserDefaults? = nil, now: @escaping () -> Date = { .now }) {
        self.folder = folder
        self.paths = paths
        self.defaults = defaults
        self.now = now
        today = Calendar.current.startOfDay(for: now())
        mode = defaults?.string(forKey: Self.modeKey).flatMap(Mode.init) ?? .sideBySide
    }

    var days: [LibraryIndex.Day] { index.days(project: project, query: query) }

    /// R191: there are words to look for.
    var isSearching: Bool { !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var element: LibraryIndex.Element? {
        guard case .element(let id, _) = page else { return nil }
        return index.elements.first { $0.id == id }
    }

    var pick: LibraryIndex.Pick? {
        guard case .element(_, let pick) = page else { return nil }
        return pick
    }

    /// R189: what day it is, read each time the Library opens or reads the captures, and when a new day begins.
    func readDay() {
        let day = Calendar.current.startOfDay(for: now())
        if day != today { today = day }
    }

    func reload() {
        readDay()
        loading?.cancel()
        let (folder, paths) = (folder(), paths)
        loading = Task { [weak self] in
            let index = await Task.detached { LibraryIndex.load(folder, paths: paths) }.value
            guard !Task.isCancelled, let self else { return }
            let before = element
            self.index = index
            loaded = true
            // A project or element that left takes its filter or page with it; a pick keeps its versions. An element whose
            // first capture went to the Trash (R193) is found again by the captures it still has.
            if let project, !index.projects.contains(project) { self.project = nil }
            if case .element(_, let pick) = page {
                if let before, let element = index.elements.first(where: { $0.id == before.id || !Set($0.sidecars).isDisjoint(with: before.sidecars) }) {
                    page = .element(id: element.id, pick: pick.kept(from: before.versions, to: element.versions))
                } else {
                    page = .list
                }
            }
        }
    }

    /// R189: a click on a version opens its element with it picked; a click on the name picks the latest.
    func open(_ element: LibraryIndex.Element, version: Int? = nil) {
        zoom = 1
        page = .element(id: element.id, pick: LibraryIndex.Pick(picked: version ?? element.versions.count, count: element.versions.count))
    }

    func back() { page = .list }

    /// R192: where the open element stands in the list as it is filtered.
    var place: LibraryIndex.Place? {
        element.flatMap { index.place(of: $0.id, project: project, query: query) }
    }

    /// R192: opens another element of the list from the element page.
    func open(id: String?) {
        if let element = index.elements.first(where: { $0.id == id }) { open(element) }
    }

    /// R192: one step along the list, 1 or -1: the next version of the open element, and past its last or first, the element
    /// beside it, at the version met first from here, so a step back undoes a step. The compared version moves inside the element.
    func step(by step: Int) {
        guard let pick, let place else { return }
        if pick.movesCompared || (1...pick.count).contains(pick.picked + step) {
            updatePick { $0.move(by: step) }
        } else if let id = step > 0 ? place.next : place.previous, let element = index.elements.first(where: { $0.id == id }) {
            open(element, version: step > 0 ? 1 : nil)
        }
    }

    /// R192: one step closer or farther, 1 or -1.
    func zoom(by step: Int) {
        zoom = min(max(step > 0 ? zoom * 1.25 : zoom / 1.25, Self.zooms.lowerBound), Self.zooms.upperBound)
    }

    func updatePick(_ change: (inout LibraryIndex.Pick) -> Void) {
        guard case .element(let id, var pick) = page else { return }
        change(&pick)
        page = .element(id: id, pick: pick)
    }
}

/// Decoded pictures, made smaller for the list and the strip. Shared, since a version shows in both.
actor LibraryPictures {
    static let shared = LibraryPictures()
    /// specs/library.md R257: how many pictures decode at once.
    static let together = 4

    struct Picture: @unchecked Sendable {
        let image: CGImage
    }

    /// A picture and the full size of the file it came from, in pixels.
    typealias Decoded = (picture: Picture, pixels: CGSize)

    private let make: @Sendable (String) -> Decoded?
    private var small: [String: Decoded] = [:]
    private var making: [String: Task<Decoded?, Never>] = [:]
    private var reading: [String: Task<Decoded?, Never>] = [:]
    private var decoding = 0
    private var waiting: [CheckedContinuation<Void, Never>] = []

    init(make: @escaping @Sendable (String) -> Decoded? = LibraryPictures.decode) {
        self.make = make
    }

    /// The picture at `path`, at most 720 pixels on its longer side, and its full size in pixels. R257: pictures decode off
    /// this actor, `together` at a time, so the first screen's arrive together; one asked for again while it decodes waits
    /// for that decode, and one kept is not decoded again.
    func thumbnail(_ path: String) async -> Decoded? {
        if let kept = small[path] { return kept }
        if let pending = making[path] { return await pending.value }
        let pending = Task { await decoded(path) }
        making[path] = pending
        let made = await pending.value
        making[path] = nil
        if let made { small[path] = made }
        return made
    }

    private func decoded(_ path: String) async -> Decoded? {
        while decoding >= Self.together { await withCheckedContinuation { waiting.append($0) } }
        decoding += 1
        let make = make
        let made = await Self.aside { make(path) }
        decoding -= 1
        if !waiting.isEmpty { waiting.removeFirst().resume() }
        return made
    }

    /// ImageIO's decode is long, blocking work: it runs on a GCD thread, not on the cooperative pool.
    private static func aside<Made: Sendable>(_ work: @escaping @Sendable () -> Made) async -> Made {
        await withCheckedContinuation { done in
            DispatchQueue.global(qos: .userInitiated).async { done.resume(returning: work()) }
        }
    }

    nonisolated static func decode(_ path: String) -> Decoded? {
        guard let source = CGImageSourceCreateWithURL(URL(filePath: path) as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int, let height = properties[kCGImagePropertyPixelHeight] as? Int
        else { return nil }
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 720,
                                        kCGImageSourceCreateThumbnailWithTransform: true]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return (Picture(image: image), CGSize(width: width, height: height))
    }

    /// The picture at `path` whole, for the stage and Export, decoded here and not when it is first drawn, which is on the
    /// main thread. One asked for again while it decodes waits for that decode; none is kept.
    func full(_ path: String) async -> Decoded? {
        let pending = reading[path] ?? Task {
            await Self.aside {
                guard let source = CGImageSourceCreateWithURL(URL(filePath: path) as CFURL, nil),
                      let image = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
                else { return nil }
                return (Picture(image: image), CGSize(width: image.width, height: image.height))
            }
        }
        reading[path] = pending
        let made = await pending.value
        reading[path] = nil
        return made
    }
}

/// specs/library.md R188, R199: one standard window, two pages. While it is open Locant has a Dock icon and a place in
/// ⌘Tab; when it closes, both go. Owned by `AppState`.
@MainActor
final class LibraryWindow: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    let model: LibraryModel
    /// R194: the empty page's Point button.
    private let point: () -> Void

    /// R193: ⌘Z puts back what Move to Trash took.
    private let undoManager = UndoManager()

    init(folder: @escaping () -> URL, point: @escaping () -> Void) {
        model = LibraryModel(folder: folder, defaults: .standard)
        self.point = point
        super.init()
        model.trash = { [weak self] element, version in self?.trash(version, of: element) }
        model.export = { [weak self] element, versions in self?.export(versions, of: element) }
        model.undo = { [weak self] in self?.undoManager.undo() }
    }

    var isOpen: Bool { window?.isVisible ?? false }

    /// R199, R254: how the window comes forward. The Dock step is for an accessory Locant that is already active, as after a
    /// reopen: activating it again does not move the menu bar. A click in the menu leaves Locant not active, and the Dock step
    /// would hand the Dock the activation the click gave, so Locant is activated at once.
    enum Activation: Equatable { case now, dockFirst }

    nonisolated static func activation(regular: Bool, active: Bool) -> Activation {
        !regular && active ? .dockFirst : .now
    }

    func show() {
        model.reload()
        let opening = window == nil
        if opening {
            let created = Self.makeWindow(LibraryRoot(model: model, point: point))
            created.delegate = self
            created.center()
            // R188: it remembers its frame.
            created.setFrameAutosaveName("LocantLibrary")
            window = created
        }
        // R199: a Dock icon and a place in ⌘Tab while it is open. R254: read whether Locant is active before the change.
        let regular = NSApp.activationPolicy() == .regular
        let way = Self.activation(regular: regular, active: NSApp.isActive)
        if !regular { NSApp.setActivationPolicy(.regular) }
        switch way {
        case .now:
            NSApp.activate()
            window?.makeKeyAndOrderFront(nil)
        case .dockFirst:
            window?.makeKeyAndOrderFront(nil)
            // After the change macOS keeps the menu bar of the app that was in front, though Locant is active, until Locant
            // is activated again: activating the Dock first, then Locant, gives Locant's menus (R199, tried Dec 20).
            NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first?.activate()
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(100))
                NSApp.activate()
                self?.window?.makeKeyAndOrderFront(nil)
            }
        }
        // The window opens with nothing focused, as approved; ⌘F goes to the search field (R191).
        if opening { Task { @MainActor [weak self] in self?.window?.makeFirstResponder(nil) } }
    }

    /// The window, without its delegate or place. The title bar is the unified one, 52 pt, so the traffic lights sit in
    /// line with the element page's top bar (R192, as approved); SwiftUI draws the bar and leaves the toolbar empty.
    static func makeWindow(_ root: LibraryRoot) -> NSWindow {
        let created = NSWindow(contentRect: NSRect(origin: .zero, size: LibraryTokens.windowSize),
                               styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                               backing: .buffered, defer: false)
        created.title = "Library"
        created.titleVisibility = .hidden
        created.titlebarAppearsTransparent = true
        created.titlebarSeparatorStyle = .none
        created.toolbar = NSToolbar(identifier: "LocantLibrary")
        created.toolbarStyle = .unified
        created.isReleasedWhenClosed = false
        let hosting = NSHostingView(rootView: root)
        hosting.sceneBridgingOptions = []
        // R255: left to measure the list for the window's size, the hosting view did so on every layout, so on every frame of
        // the hover spring. It measures nothing; the minimum is two fixed constraints below the title bar row, where SwiftUI
        // put it. (With no sizing options the hosting view sets the window's contentMinSize to zero once shown.)
        hosting.sizingOptions = []
        created.contentView = hosting
        NSLayoutConstraint.activate([
            hosting.safeAreaLayoutGuide.widthAnchor.constraint(greaterThanOrEqualToConstant: LibraryTokens.windowMinimum.width),
            hosting.safeAreaLayoutGuide.heightAnchor.constraint(greaterThanOrEqualToConstant: LibraryTokens.windowMinimum.height),
        ])
        return created
    }

    /// Locant wrote a sidecar: an open Library shows it.
    func reload() {
        if isOpen { model.reload() }
    }

    func close() { window?.close() }

    func windowWillReturnUndoManager(_ window: NSWindow) -> UndoManager? { undoManager }

    // MARK: Taking it out (R193)

    /// Move to Trash. A capture with afters asks first, saying how many go with it.
    private func trash(_ version: LibraryIndex.Version, of element: LibraryIndex.Element) {
        guard let capture = try? IterationStore.load(version.sidecar) else { return }
        func listing(_ sidecar: URL) -> [URL] {
            (try? FileManager.default.contentsOfDirectory(at: sidecar.deletingLastPathComponent(), includingPropertiesForKeys: nil)) ?? []
        }
        let joined = version.joined.compactMap { sidecar in
            (try? IterationStore.load(sidecar)).map { LibraryIndex.Joined(capture: $0, sidecar: sidecar, folderListing: listing(sidecar)) }
        }
        let plan = LibraryIndex.trash(version, capture: capture, folderListing: listing(version.sidecar), joined: joined)
        guard plan.afters > 0, let window else { return perform(plan, sidecar: version.sidecar) }
        let alert = NSAlert()
        alert.messageText = plan.afters == 1
            ? "Move version \(version.number) and the version saved from it to the Trash?"
            : "Move version \(version.number) and the \(plan.afters) versions saved from it to the Trash?"
        alert.informativeText = "They were saved from this capture and go with it. You can undo this."
        alert.addButton(withTitle: "Move to Trash")
        alert.addButton(withTitle: "Cancel")
        alert.beginSheetModal(for: window) { [weak self] response in
            if response == .alertFirstButtonReturn { self?.perform(plan, sidecar: version.sidecar) }
        }
    }

    private func perform(_ plan: LibraryIndex.TrashPlan, sidecar: URL) {
        let fileManager = FileManager.default
        var removed: (index: Int, iteration: Iteration)?
        if let path = plan.removesIteration {
            // An after whose entry already left (a second ⌫ before the Library read the sidecar again) takes nothing.
            guard let found = try? IterationStore.remove(imagePath: path, from: sidecar) else { return model.reload() }
            removed = found
        }
        var moved: [(from: URL, to: URL)] = []
        for file in plan.files where fileManager.fileExists(atPath: file.path(percentEncoded: false)) {
            var trashed: NSURL?
            if (try? fileManager.trashItem(at: file, resultingItemURL: &trashed)) != nil, let trashed = trashed as URL? {
                moved.append((file, trashed))
            }
        }
        guard removed != nil || !moved.isEmpty else { return model.reload() }
        undoManager.registerUndo(withTarget: self) { target in
            // An after: its picture and its entry come back together, under a free name if a newer after took its own.
            let picture = removed.flatMap { removed in moved.first { $0.from.path(percentEncoded: false) == removed.iteration.imagePath } }
            if let removed {
                if let picture {
                    try? IterationStore.restore(removed.iteration, at: removed.index, from: picture.to, into: sidecar)
                } else {
                    try? IterationStore.insert(removed.iteration, at: removed.index, into: sidecar)
                }
            }
            for item in moved where item.from != picture?.from { try? FileManager.default.moveItem(at: item.to, to: item.from) }
            target.model.reload()
        }
        undoManager.setActionName("Move to Trash")
        model.reload()
    }

    /// Export: the PNG of `versions`, saved where the person says.
    private func export(_ versions: [LibraryIndex.Version], of element: LibraryIndex.Element) {
        let dark = window?.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua, picked = model.pick?.picked
        Task { [weak self] in
            var pictures: [(version: LibraryIndex.Version, image: CGImage)] = []
            for version in versions {
                guard let loaded = await LibraryPictures.shared.full(version.imagePath) else {
                    return LibraryExport.show(LibraryExport.unreadable(version.imagePath), in: self?.window)
                }
                pictures.append((version, loaded.picture.image))
            }
            LibraryExport.save(pictures, picked: picked, name: LibraryExport.fileName(element.name, numbers: versions.map(\.number)), dark: dark, in: self?.window)
        }
    }

    func windowDidBecomeKey(_ notification: Notification) { model.isKey = true }

    func windowDidResignKey(_ notification: Notification) { model.isKey = false }

    func windowWillClose(_ notification: Notification) {
        // R199: the Dock icon and the ⌘Tab place go with the window.
        NSApp.setActivationPolicy(.accessory)
        model.back()
    }
}

// MARK: - The menu bar (R199)

/// Where ⌘F is found. The window takes the key itself, before the menu bar does.
struct LibraryFindItem: View {
    let model: LibraryModel

    var body: some View {
        Button("Find") { model.find() }
            .keyboardShortcut("f")
            .disabled(!model.isKey || model.page != .list || model.index.elements.isEmpty)
    }
}

/// Where the open element's zoom is found: ⌘+, ⌘−, and ⌘0.
struct LibraryZoomItems: View {
    let model: LibraryModel

    var body: some View {
        let off = !model.isKey || model.page == .list
        Button("Zoom In") { model.zoom(by: 1) }
            .keyboardShortcut("+")
            .disabled(off || model.zoom >= LibraryModel.zooms.upperBound)
        Button("Zoom Out") { model.zoom(by: -1) }
            .keyboardShortcut("-")
            .disabled(off || model.zoom <= LibraryModel.zooms.lowerBound)
        Button("Actual Size") { model.zoom = 1 }
            .keyboardShortcut("0")
            .disabled(off || model.zoom == 1)
    }
}
