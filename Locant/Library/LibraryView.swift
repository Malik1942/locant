import AppKit
import SwiftUI

/// specs/library.md R188: the window's two pages.
struct LibraryRoot: View {
    @Bindable var model: LibraryModel
    let point: () -> Void

    var body: some View {
        // Over the list, not beside it in a ZStack: that asked the list for its size at every version picked, 13 ms each.
        LibraryList(model: model, point: point).modifier(UnderElement(model: model))
            .overlay { ElementPage(model: model) }
        .frame(minWidth: LibraryTokens.windowMinimum.width, minHeight: LibraryTokens.windowMinimum.height)
        // Both pages place themselves from the window's top edge: the element page's bar sits in the title bar row.
        .ignoresSafeArea(.container, edges: .top)
        .background(LibraryTokens.ground)
        // R193: ⌘Z puts back what Move to Trash took.
        .background { Button("Undo") { model.undo() }.keyboardShortcut("z").hidden() }
        // R189: a new day began. macOS can say so on any thread.
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: DispatchQueue.main)) { _ in model.readDay() }
        .foregroundStyle(LibraryTokens.ink)
    }
}

/// R189: the list stays under an open element, so it is where it was when you come back. It is not seen there, and takes no
/// click, key, or VoiceOver. Apart from the root, so that picking a version does not go through the list again.
private struct UnderElement: ViewModifier {
    let model: LibraryModel

    func body(content: Content) -> some View {
        let covered = model.page != .list
        content
            .opacity(covered ? 0 : 1)
            .disabled(covered)
            .allowsHitTesting(!covered)
            .accessibilityHidden(covered)
    }
}

// MARK: - The list (R189–R191, R194)

struct LibraryList: View {
    @Bindable var model: LibraryModel
    let point: () -> Void
    @Namespace private var corners
    @State private var pointer = ListPointer()
    @State private var built = BuiltDays()
    @FocusState private var searching: Bool

    var body: some View {
        VStack(spacing: 0) {
            top
            let days = model.days
            if !model.loaded {
                Spacer()
            } else if model.index.elements.isEmpty {
                LibraryEmpty(point: point)
            } else if days.isEmpty {
                NoMatches(model: model)
            } else {
                ScrollViewReader { list in
                    ScrollView(.vertical) {
                        LazyVStack(alignment: .leading, spacing: 36) {
                            ForEach(days) { day in
                                DayView(day: day, model: model, pointer: pointer, corners: corners)
                                    .onAppear { built.days.insert(day.id) }
                                    .onDisappear { built.days.remove(day.id) }
                            }
                        }
                        .padding(.top, 16)
                        .padding(.bottom, 40)
                        .background(alignment: .topLeading) { RailLine() }
                    }
                    .background { FollowElement(model: model, list: list, built: built) }
                }
            }
        }
    }

    private var top: some View {
        let leading: CGFloat = 76, gap: CGFloat = 16
        return HStack(spacing: gap) {
            Text("Library")
                .font(LibraryTokens.display(LibraryTokens.title))
                .tracking(LibraryTokens.tracking(LibraryTokens.title))
                .fixedSize()
                // The filter starts where the pictures under it do.
                .frame(width: LibraryTokens.listLeading - leading - gap, alignment: .leading)
            ProjectFilter(model: model)
            Spacer(minLength: 16)
            // With no captures there is nothing to search, as there is nothing to filter.
            if !(model.loaded && model.index.elements.isEmpty) { search }
            SettingsButton()
        }
        .padding(.leading, leading)
        .padding(.trailing, 24)
        .padding(.top, LibraryTokens.titleBar)
        .padding(.bottom, 12)
    }

    private var search: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").foregroundStyle(LibraryTokens.secondary)
            TextField("Search", text: $model.query)
                .textFieldStyle(.plain)
                .focused($searching)
                .onExitCommand { model.query = ""; searching = false }
            // R191: Esc clears it only while it has the focus, and a search stays while an element is open.
            if !model.query.isEmpty {
                Button { model.query = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(LibraryTokens.secondary)
                        .frame(width: 20, height: LibraryTokens.control)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.trailing, -4)
                .help("Clear")
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 14)
        .frame(minWidth: 150, maxWidth: 260, minHeight: LibraryTokens.control, maxHeight: LibraryTokens.control)
        // R196.4: the field itself is only as high as its words. It takes the click that brings the window forward, so this does too.
        .contentShape(Capsule())
        .onTapGesture { searching = true }
        .allowsWindowActivationEvents(true)
        .libraryGlass()
        // R191: ⌘F.
        .background { Button("Search") { searching = true }.keyboardShortcut("f").hidden() }
        .onAppear { model.find = { searching = true } }
    }
}

/// The days the list has built: it knows where an element is only in these.
@MainActor
private final class BuiltDays {
    var days: Set<Date> = []
}

/// R189: under the element page the list follows the elements paged there, by as little as shows the open one whole. Apart
/// from the list, so that picking a version does not go through it again.
private struct FollowElement: View {
    let model: LibraryModel
    let list: ScrollViewProxy
    let built: BuiltDays

    var body: some View {
        Color.clear.onChange(of: model.element?.id) { before, now in
            // The one opened from the list was pointed at there.
            guard before != nil, let now else { return }
            guard let day = model.days.first(where: { ($0.rows + $0.singles).contains { $0.id == now } })?.id else { return }
            if built.days.contains(day) {
                list.scrollTo(Shown(element: now))
            } else {
                list.scrollTo(day)
                Task { list.scrollTo(Shown(element: now)) }
            }
        }
    }
}

/// What the list shows of an element it scrolls to: its picture or row and some ground around it, so it does not stand on the
/// window's edge.
private struct Shown: Hashable {
    let element: String

    static func area(_ element: String) -> some View { Color.clear.id(Shown(element: element)).padding(-24) }
}

/// R189: the rail's hairline, behind the dots.
private struct RailLine: View {
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        Rectangle()
            .fill(contrast == .increased ? LibraryTokens.ink : LibraryTokens.hairline)
            .frame(width: 1)
            .padding(.leading, LibraryTokens.railWidth + (LibraryTokens.railGap - 1) / 2)
            .frame(maxHeight: .infinity)
    }
}

private struct DayView: View {
    let day: LibraryIndex.Day
    @Bindable var model: LibraryModel
    let pointer: ListPointer
    let corners: Namespace.ID

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .trailing, spacing: 2) {
                Text(LibraryText.day(day.date, now: model.today)).font(LibraryTokens.lead)
                Text(LibraryText.elements(day.count)).font(LibraryTokens.small).foregroundStyle(LibraryTokens.secondary)
            }
            .monospacedDigit()
            .frame(width: LibraryTokens.railWidth, alignment: .trailing)
            Circle()
                .fill(LibraryTokens.ink)
                .frame(width: LibraryTokens.railDot, height: LibraryTokens.railDot)
                .padding(.top, 4.5)
                .padding(.horizontal, (LibraryTokens.railGap - LibraryTokens.railDot) / 2)
            VStack(alignment: .leading, spacing: 28) {
                ForEach(day.rows) { element in
                    ElementRow(element: element, rowDay: day.date, model: model, pointer: pointer, corners: corners)
                        .background { Shown.area(element.id) }
                }
                if !day.singles.isEmpty { SinglesLine(singles: day.singles, alone: day.rows.isEmpty, model: model, pointer: pointer, corners: corners) }
            }
            .padding(.trailing, 24)
        }
    }
}

/// R189: a day's elements with one version, and how many they are; R262: or the note of the one under the pointer.
private struct SinglesLine: View {
    let singles: [LibraryIndex.Element]
    /// The day has no rows: its count stands in the rail, and is not said again.
    let alone: Bool
    @Bindable var model: LibraryModel
    let pointer: ListPointer
    let corners: Namespace.ID
    @State private var last = LastPointed()

    var body: some View {
        Flow(spacing: 10, tailSpacing: 20, tailMinimum: LibraryTokens.singlesText) {
            ForEach(singles) { element in
                VersionTile(element: element, version: element.versions[0], today: model.today, height: LibraryTokens.singlePicture,
                            corners: corners, pointer: pointer, trash: { model.trash(element, element.versions[0]) }) { model.open(element) }
                    // A lower one stands in the middle of its line.
                    .frame(height: LibraryTokens.singlePicture)
                    .background { Shown.area(element.id) }
            }
            SinglesNote(singles: singles, count: alone ? nil : singles.count, found: model.isSearching, pointer: pointer, last: last)
        }
        .contentShape(Rectangle())
        .onHover { if !$0 { last.element = nil } }
    }
}

/// The one of a line the pointer was on last: its note stays while the pointer crosses the gaps, until it leaves the line.
@MainActor @Observable
final class LastPointed {
    var element: String?
}

/// The words at the end of a line of singles. R263: they lie over a space of a fixed size, and what is in them watches the
/// pointer, so a new note redraws no picture and lays out neither the line nor the list.
struct SinglesNote: View {
    let singles: [LibraryIndex.Element]
    let count: Int?
    /// R262: a search found them. One alone says at once what it is; several still take the pointer to tell apart.
    var found = false
    let pointer: ListPointer
    let last: LastPointed

    var body: some View {
        Color.clear
            .frame(height: LibraryTokens.singlesLine)
            .overlay(alignment: .leading) { Words(singles: singles, count: count, found: found, pointer: pointer, last: last) }
    }

    private struct Words: View {
        let singles: [LibraryIndex.Element]
        let count: Int?
        let found: Bool
        let pointer: ListPointer
        let last: LastPointed

        var body: some View {
            SinglesText(count: count, pointed: found && singles.count == 1 ? singles[0] : singles.first { $0.id == last.element })
                .onChange(of: singles.first { pointer.isOn($0.versions[0].id) }?.id) { _, element in
                    if let element { last.element = element }
                }
        }
    }
}

/// R262: the count, or what the element pointed at has to say.
struct SinglesText: View {
    let count: Int?
    let pointed: LibraryIndex.Element?

    var body: some View {
        Text(LibraryText.singles(count, pointed: pointed))
            .font(pointed == nil ? LibraryTokens.small : LibraryTokens.body)
            .foregroundStyle(pointed == nil ? LibraryTokens.secondary : LibraryTokens.ink)
            .lineLimit(1)
            .frame(height: LibraryTokens.singlesLine)
            // The corners move; the words change at once.
            .transaction { $0.animation = nil }
    }
}

/// R189: an element with versions, its versions from first to latest.
private struct ElementRow: View {
    let element: LibraryIndex.Element
    let rowDay: Date
    @Bindable var model: LibraryModel
    let pointer: ListPointer
    let corners: Namespace.ID

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button { model.open(element) } label: {
                VStack(alignment: .leading, spacing: 4) {
                    // R262: what you said about it leads.
                    let heading = LibraryText.heading(of: element)
                    if heading.name != nil { Text(heading.lead).font(LibraryTokens.lead) }
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        if let name = heading.name {
                            Text(name).font(LibraryTokens.small).foregroundStyle(LibraryTokens.secondary)
                        } else {
                            Text(heading.lead).font(LibraryTokens.lead)
                        }
                        Text(element.page).font(LibraryTokens.small).foregroundStyle(LibraryTokens.secondary)
                        if let line = element.sourceLine {
                            Text(line).font(LibraryTokens.mono).foregroundStyle(LibraryTokens.secondary)
                        }
                    }
                }
                .lineLimit(1)
            }
            .buttonStyle(.plain)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .bottom, spacing: 0) {
                    ForEach(element.versions) { version in
                        RowVersion(element: element, version: version, rowDay: rowDay, model: model, pointer: pointer, corners: corners)
                            .padding(.trailing, 18)
                    }
                }
                .padding(LibraryTokens.cornerOutset + 2)
            }
            // R189: a row longer than the window opens at its latest version; a short one starts at the left.
            .defaultScrollAnchor(.leading, for: .alignment)
            .defaultScrollAnchor(.trailing, for: .initialOffset)
            .padding(-(LibraryTokens.cornerOutset + 2))
        }
    }
}

/// A version in its row: its picture, and its number, which is blue while the pointer is on the picture.
private struct RowVersion: View {
    let element: LibraryIndex.Element
    let version: LibraryIndex.Version
    let rowDay: Date
    @Bindable var model: LibraryModel
    let pointer: ListPointer
    let corners: Namespace.ID

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VersionTile(element: element, version: version, today: model.today, height: LibraryTokens.rowPicture, corners: corners, pointer: pointer,
                        trash: { model.trash(element, version) }) { model.open(element, version: version.number) }
            NumberLine(number: version.number, last: version.number == element.versions.count,
                       time: LibraryText.time(version.date, rowDay: rowDay, now: model.today),
                       color: pointer.isOn(version.id) ? LibraryTokens.blue : LibraryTokens.ink,
                       minimum: LibraryIndex.tileSize(version, height: LibraryTokens.rowPicture).width + 18)
        }
    }
}

/// R196.2: a version's number, a hairline to the next, and its time below.
struct NumberLine: View {
    let number: Int
    let last: Bool
    let time: String
    var color = LibraryTokens.ink
    /// Its picture's width and the gap after it; a time wider than that makes room for itself.
    let minimum: CGFloat
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            digits.foregroundStyle(color)
            Text(time).font(LibraryTokens.small).foregroundStyle(LibraryTokens.secondary).fixedSize()
        }
        .frame(minWidth: minimum, alignment: .leading)
        .overlay(alignment: .topLeading) {
            if !last {
                HStack(spacing: 8) {
                    digits.hidden()
                    Rectangle().fill(contrast == .increased ? LibraryTokens.ink : LibraryTokens.hairline).frame(height: 1)
                }
            }
        }
        .monospacedDigit()
    }

    private var digits: some View {
        Text("\(number)").font(LibraryTokens.lead)
    }
}

/// A version's picture: the button that opens it, the corners when it is marked, and VoiceOver's words (R197).
struct VersionTile: View {
    enum Mark { case pointed, picked, compared }

    let element: LibraryIndex.Element
    let version: LibraryIndex.Version
    let today: Date
    /// Its line's height.
    let height: CGFloat
    /// How the element page marks it. Without that it has the mark of the one the `pointer` is on.
    var marked: Mark?
    let corners: Namespace.ID
    let pointer: ListPointer
    /// The element page's selected side (R192). A click brings the version to it, and when it becomes this one's, its corners
    /// swell and come back.
    var selecting: LibraryIndex.Pick.Side?
    let trash: () -> Void
    let action: () -> Void
    @State private var swells = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            let size = LibraryIndex.tileSize(version, height: height), radius = LibraryTokens.radius(size.height)
            VersionPicture(version: version, size: size)
                .clipShape(RoundedRectangle(cornerRadius: radius))
                .modifier(PictureEdge(radius: radius))
        }
        .buttonStyle(.plain)
        .modifier(VersionActions(version: version, trash: trash))
        .overlay {
            // Two views: clicked, the ones under the pointer stay there and go out while the picked ones come over.
            if let marked { mark(marked) } else if pointer.isOn(version.id) { mark(.pointed) }
        }
        .onHover { inside in
            withAnimation(reduceMotion ? nil : LibraryTokens.hover) {
                if inside { pointer.enter(version.id) } else { pointer.leave(version.id) }
            }
        }
        .onChange(of: selecting) {
            if !reduceMotion, selecting == .picked && marked == .picked || selecting == .compared && marked == .compared { swells += 1 }
        }
        .accessibilityLabel(LibraryText.spoken(name: element.name, number: version.number, of: element.versions.count, date: version.date, now: today))
        // What the corners say in blue and in gray.
        .accessibilityAddTraits(marked == .picked ? .isSelected : [])
        .accessibilityValue(marked == .compared ? "Compared" : "")
    }

    /// On the element page the ones under the pointer say what a click gives: pale, and in the color of the selected side.
    private func mark(_ mark: Mark) -> some View {
        let promised = mark == .pointed && selecting != nil
        return SelectionCorners()
            .stroke(mark == .compared || promised && selecting == .compared ? LibraryTokens.secondary : LibraryTokens.blue,
                    style: StrokeStyle(lineWidth: LibraryTokens.cornerStroke, lineCap: .square))
            .opacity(promised ? LibraryTokens.cornerPointed : 1)
            .keyframeAnimator(initialValue: CGFloat.zero, trigger: swells) { $0.padding(-$1) } keyframes: { _ in
                CubicKeyframe(LibraryTokens.cornerSwell, duration: 0.12)
                SpringKeyframe(0, duration: 0.3, spring: SwiftUI.Spring(response: 0.24, dampingRatio: 0.7))
            }
            .matchedGeometryEffect(id: mark, in: corners)
            .allowsHitTesting(false)
    }
}

/// R263: which picture of the list, or of the strip, the pointer is on. Each picture watches its own place, so the pointer
/// coming onto one redraws it and the one left behind, and no other: a scroll moves pictures under the pointer many times a
/// second.
@MainActor
final class ListPointer {
    @MainActor @Observable
    final class Place {
        fileprivate(set) var pointed = false
    }

    private var places: [String: Place] = [:]
    private var version: String?

    func isOn(_ version: String) -> Bool { place(version).pointed }

    func enter(_ version: String) {
        guard version != self.version else { return }
        if let left = self.version { place(left).pointed = false }
        self.version = version
        place(version).pointed = true
    }

    /// The pointer can be on the next picture before it is told to leave this one.
    func leave(_ version: String) {
        guard version == self.version else { return }
        self.version = nil
        place(version).pointed = false
    }

    private func place(_ version: String) -> Place {
        if let place = places[version] { return place }
        let place = Place()
        places[version] = place
        return place
    }
}

/// R193: what a version's picture gives: dragged out of the window it is its PNG file, and its menu copies it, shows it in
/// Finder, or moves it to the Trash.
struct VersionActions: ViewModifier {
    let version: LibraryIndex.Version
    let trash: () -> Void

    func body(content: Content) -> some View {
        content
            .onDrag { NSItemProvider(contentsOf: URL(filePath: version.imagePath)) ?? NSItemProvider() }
            .contextMenu {
                Button("Copy Image") {
                    if let data = try? Data(contentsOf: URL(filePath: version.imagePath)) { PasteboardWriter.write(png: data) }
                }
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([URL(filePath: version.imagePath)]) }
                Divider()
                Button("Move to Trash") { trash() }
            }
    }
}

/// R261: a version's picture, filling `size`; decoded off the main thread and kept small. The surface stands there until then.
struct VersionPicture: View {
    let version: LibraryIndex.Version
    let size: CGSize
    @State private var loaded: (image: NSImage, pixels: CGSize)?

    var body: some View {
        LibraryTokens.surface
            .frame(width: size.width, height: size.height)
            .overlay(alignment: .topLeading) {
                if let loaded {
                    let place = LibraryIndex.tile(version, pixels: loaded.pixels, in: size)
                    Image(nsImage: loaded.image).resizable().interpolation(.high)
                        .frame(width: place.width, height: place.height)
                        .offset(x: place.minX, y: place.minY)
                        // What sticks out of the tile is cut off by its shape but would still answer the pointer.
                        .allowsHitTesting(false)
                }
            }
            .task(id: version.imagePath) {
                guard let small = await LibraryPictures.shared.thumbnail(version.imagePath) else { return }
                loaded = (NSImage(cgImage: small.picture.image, size: .zero), small.pixels)
            }
    }
}

/// R191: "All" and the projects by latest version, those past the fourth and bare ports in a menu. A narrow window moves more into the
/// menu rather than squeezing the names.
private struct ProjectFilter: View {
    @Bindable var model: LibraryModel

    var body: some View {
        if !model.index.elements.isEmpty {
            ViewThatFits(in: .horizontal) {
                ForEach([4, 3, 2, 1, 0], id: \.self) { count in
                    let projects = model.index.projectFilters(count)
                    filter(shown: projects.shown, more: projects.more).fixedSize()
                }
            }
        }
    }

    private func filter(shown: [String], more: [String]) -> some View {
        HStack(spacing: 2) {
            item("All", selected: model.project == nil) { model.project = nil }
            ForEach(shown, id: \.self) { project in
                item(project, selected: model.project == project) { model.project = project }
            }
            if !more.isEmpty {
                let chosen = model.project.flatMap { more.contains($0) ? $0 : nil }
                Menu {
                    // Toggles, for the menu's check beside the chosen one, which keeps it when it is chosen again.
                    ForEach(more, id: \.self) { project in
                        Toggle(project, isOn: Binding { model.project == project } set: { _ in model.project = project })
                    }
                } label: {
                    label(chosen ?? "More", selected: chosen != nil, menu: true)
                }
                .libraryMenu()
                // One button: VoiceOver read the arrow as a second one, "Go Down".
                .accessibilityElement(children: .combine)
                .accessibilityLabel(chosen ?? "More")
                .accessibilityAddTraits(chosen == nil ? [] : .isSelected)
            }
        }
        .choiceTrack()
    }

    private func item(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) { label(title, selected: selected) }
            .buttonStyle(.plain)
            .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func label(_ title: String, selected: Bool, menu: Bool = false) -> some View {
        HStack(spacing: 5) {
            Text(title).lineLimit(1)
            if menu { Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold)) }
        }
        .padding(.horizontal, 14)
        .frame(height: LibraryTokens.choice)
        .background { if selected { ChosenCapsule() } }
        .contentShape(Capsule())
    }
}

/// R188: the top bar of both pages ends with Settings.
struct SettingsButton: View {
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Button { openSettings() } label: {
            Image(systemName: "gearshape")
                .font(.system(size: 15))
                .frame(width: LibraryTokens.control, height: LibraryTokens.control)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .libraryGlass()
        .help("Settings")
        .accessibilityLabel("Settings")
    }
}

/// R194: the two corners around an empty space.
private struct LibraryEmpty: View {
    let point: () -> Void

    var body: some View {
        VStack(spacing: 18) {
            Spacer()
            Color.clear
                .frame(width: 132, height: 88)
                .overlay {
                    SelectionCorners().stroke(LibraryTokens.blue, style: StrokeStyle(lineWidth: LibraryTokens.cornerStroke, lineCap: .square))
                }
                .padding(.bottom, 8)
            Text("Point, don\u{2019}t describe.")
                .font(LibraryTokens.display(LibraryTokens.title))
                .tracking(LibraryTokens.tracking(LibraryTokens.title))
            Text("Elements you point at in apps you build appear here, with every version Locant saves.")
                .foregroundStyle(LibraryTokens.secondary)
            Button(action: point) {
                Text("Point")
                    .padding(.horizontal, 18)
                    .frame(height: LibraryTokens.control)
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .libraryGlass()
            .padding(.top, 4)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }
}

/// R194: a search that finds nothing. When a project is chosen and the others have some, it says where it looked and leads to them.
private struct NoMatches: View {
    let model: LibraryModel

    var body: some View {
        let elsewhere = model.project == nil ? 0 : model.index.ordered(project: nil, query: model.query).count
        VStack(spacing: 18) {
            Text(LibraryText.noMatches(in: elsewhere > 0 ? model.project : nil)).foregroundStyle(LibraryTokens.secondary)
            if elsewhere > 0 {
                Button { model.project = nil } label: {
                    Text(LibraryText.inAll(elsewhere))
                        .padding(.horizontal, 18)
                        .frame(height: LibraryTokens.control)
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .libraryGlass()
            }
        }
        .lineLimit(1)
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// R189: the line of single versions wraps. R262: its last item, the count or note, takes what is left of the last line, or a
/// line of its own when that is less than `tailMinimum`, so its place never depends on what it says.
struct Flow: Layout {
    var spacing: CGFloat
    var tailSpacing: CGFloat
    var tailMinimum: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let places = places(subviews.map { $0.sizeThatFits(.unspecified) }, width: proposal.width ?? .infinity)
        return CGSize(width: places.map(\.maxX).max() ?? 0, height: places.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, place) in zip(subviews, places(subviews.map { $0.sizeThatFits(.unspecified) }, width: bounds.width)) {
            subview.place(at: CGPoint(x: bounds.minX + place.minX, y: bounds.minY + place.minY), proposal: ProposedViewSize(place.size))
        }
    }

    /// Where items of these sizes go, the last one being the tail.
    func places(_ sizes: [CGSize], width: CGFloat) -> [CGRect] {
        guard let tail = sizes.last else { return [] }
        var places: [CGRect] = []
        var x: CGFloat = 0, y: CGFloat = 0, height: CGFloat = 0
        for size in sizes.dropLast() {
            if x > 0, x + spacing + size.width > width { x = 0; y += height + spacing; height = 0 }
            let left = x > 0 ? x + spacing : 0
            places.append(CGRect(origin: CGPoint(x: left, y: y), size: size))
            x = left + size.width
            height = max(height, size.height)
        }
        var left = x > 0 ? x + tailSpacing : 0
        if x > 0, width - left < tailMinimum { left = 0; y += height + spacing; height = 0 }
        places.append(CGRect(x: left, y: y + max(height - tail.height, 0) / 2,
                             width: width.isFinite ? max(width - left, 0) : tail.width, height: tail.height))
        return places
    }
}
