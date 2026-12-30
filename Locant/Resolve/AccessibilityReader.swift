import AppKit
import ApplicationServices
import CoreGraphics
import Foundation

/// Owns every `AXUIElement`. Nothing accessibility-typed leaves this actor; callers receive
/// Sendable snapshots and the pure `ElementResolver` does the rest. Keeps AppKit off the main thread's
/// back: the overlay stays responsive while a lazy tree is being read.
actor AccessibilityReader {
    static let frameAttribute = "AXFrame"

    /// How long a message to an app that does not answer waits, in place of the system's six seconds:
    /// a beachballing target used to hold the hover, the click, and even the overlay's appearance for
    /// seconds per attribute. Set once per process on the system-wide element; the helpers that set a
    /// shorter timeout on an app element keep theirs.
    static let messagingTimeout: TimeInterval = 1.0
    /// An app whose message just timed out is left alone for this long, so a hung app costs one
    /// timeout per hover rather than one per attribute read.
    static let hungFor: Duration = .seconds(3)
    private static let globalTimeout: Void = {
        _ = AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), Float(messagingTimeout))
    }()
    /// Apps not to ask until the instant passes.
    private var hungUntil: [pid_t: ContinuousClock.Instant] = [:]

    init() {
        _ = Self.globalTimeout
    }

    /// Whether a failed message took the timeout: the app is hung, not merely without the attribute.
    /// A little under counts, since the clock started before the call.
    nonisolated static func timedOut(_ error: AXError, after elapsed: Duration) -> Bool {
        error == .cannotComplete && elapsed >= .milliseconds(Int(messagingTimeout * 900))
    }

    private func noteHang(_ error: AXError, since started: ContinuousClock.Instant, on element: AXUIElement) {
        guard Self.timedOut(error, after: ContinuousClock.now - started) else { return }
        var pid: pid_t = 0
        guard AXUIElementGetPid(element, &pid) == .success, pid > 0 else { return }
        hungUntil[pid] = ContinuousClock.now + Self.hungFor
    }

    /// True while `pid` is being left alone after a timeout.
    private func isHung(_ pid: pid_t) -> Bool {
        guard let until = hungUntil[pid] else { return false }
        if ContinuousClock.now < until { return true }
        hungUntil[pid] = nil
        return false
    }

    /// Accessibility trust for this process. `prompt` shows the system dialog once.
    nonisolated static func isTrusted(prompt: Bool) -> Bool {
        let options = ["AXTrustedCheckOptionPrompt": prompt] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    /// Apps whose accessibility tree has been switched on this session (Electron and Chromium build
    /// it only when an assistive client asks).
    private var accessibilityEnabledPIDs: Set<pid_t> = []

    /// Chromium-based browsers respond to `AXEnhancedUserInterface`, the signal VoiceOver sends.
    /// Electron apps expose `AXManualAccessibility` for the same purpose and are detected by it.
    private static let chromiumBundleIDs: Set<String> = [
        "com.google.Chrome", "com.google.Chrome.canary", "com.google.Chrome.beta", "org.chromium.Chromium",
        "com.microsoft.edgemac", "com.brave.Browser", "company.thebrowser.Browser", "company.thebrowser.dia",
        "com.vivaldi.Vivaldi",
    ]

    /// R3: Electron and Chromium apps expose only window-sized groups until accessibility is enabled
    /// from outside. Done once per app per session. The tree then takes from half a second to a few
    /// seconds to fill in (2.1 s for a React page in Electron 45, measured Nov 13, 2026).
    private func enableAccessibilityIfNeeded(app: AXUIElement, pid: pid_t) {
        guard !accessibilityEnabledPIDs.contains(pid) else { return }
        accessibilityEnabledPIDs.insert(pid)
        var names: CFArray?
        AXUIElementCopyAttributeNames(app, &names)
        let attributeNames = (names as? [String]) ?? []
        if attributeNames.contains("AXManualAccessibility") {
            AXUIElementSetAttributeValue(app, "AXManualAccessibility" as CFString, kCFBooleanTrue)
            treeRequested[pid] = ContinuousClock.now
        }
        if let bundleID = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier,
           Self.chromiumBundleIDs.contains(bundleID) {
            AXUIElementSetAttributeValue(app, "AXEnhancedUserInterface" as CFString, kCFBooleanTrue)
            treeRequested[pid] = ContinuousClock.now
        }
    }

    /// specs/source-hints.md R169: when each lazy tree was asked for. Until `treeWarmUp` has passed, an
    /// empty answer from that app means "not built yet", not "nothing there".
    private var treeRequested: [pid_t: ContinuousClock.Instant] = [:]
    static let treeWarmUp: Duration = .seconds(4)

    /// R169: asks the app for its tree now, at the hotkey, so it builds while the cursor travels.
    func warm(pid: pid_t) {
        guard pid > 0, !isHung(pid) else { return }
        enableAccessibilityIfNeeded(app: AXUIElementCreateApplication(pid), pid: pid)
    }

    /// R169: true while a tree this session asked for may still be filling in.
    func isWarming(pid: pid_t) -> Bool {
        treeRequested[pid].map { ContinuousClock.now - $0 < Self.treeWarmUp } ?? false
    }

    /// R3: the element under `point`, asked of the app that owns what the user sees there.
    /// `candidates` are the on-screen windows containing the point, front to back (see
    /// `Geometry.windowCandidates`). An owner that reports nothing at the point, or something that
    /// does not show there, yields to the window behind it: the Dock and the menu bar own screen-wide
    /// windows that are mostly empty, a transparent panel's owner answers from elsewhere, and the
    /// Finder desktop lies under everything. A normal window whose app reports nothing ends the
    /// search, since nothing behind it is visible; the system-wide element is the last resort there.
    /// With no candidate at all, `fallbackPID` (the app frontmost at hotkey time) is asked.
    /// The returned snapshot carries the window that answered.
    func snapshot(at point: CGPoint, candidates: [Geometry.WindowRecord], fallbackPID: pid_t) -> ElementSnapshot? {
        for window in candidates {
            if var snapshot = snapshot(at: point, pid: window.ownerPID, candidates: candidates) {
                snapshot.window = window
                return snapshot
            }
            if window.layer == 0 {
                guard var snapshot = systemWideSnapshot(at: point) else { return nil }
                snapshot.window = window
                return snapshot
            }
        }
        if fallbackPID > 0, let snapshot = snapshot(at: point, pid: fallbackPID) { return snapshot }
        return systemWideSnapshot(at: point)
    }

    // MARK: The tree as the session began (specs/frozen-screen.md R174)

    /// The recording of one session, with what only this actor may hold: each node's element, and which
    /// nodes the app no longer lists.
    private struct Recorded {
        let session: Int
        var tree: TreeRecording
        var elements: [AXUIElement]
        /// A node its parent stopped listing. It does not come back: the pointer is the overlay's now.
        var gone: Set<Int> = []
        /// When a node was last seen listed, and a parent's children as last read.
        var listed: [Int: ContinuousClock.Instant] = [:]
        var kids: [Int: (stamp: ContinuousClock.Instant, elements: [AXUIElement])] = [:]
        /// From here on an answer is kept: the app dropped what it showed on hover when the overlay took
        /// the pointer, and whatever fade it runs is over.
        let settled: ContinuousClock.Instant
    }

    /// How long after the recording the app is still asked afresh whether a node is listed.
    private static let recordingSettle: Duration = .seconds(2)

    /// An answer read at `stamp` still holds at `now`: read after the app settled, or within `neighborTTL`.
    private static func holds(_ stamp: ContinuousClock.Instant, at now: ContinuousClock.Instant, settled: ContinuousClock.Instant) -> Bool {
        stamp >= settled || now - stamp < neighborTTL
    }

    private var recorded: Recorded?

    /// One message per node: everything a snapshot keeps, the page address, and the children.
    private static let recordedNames: [String] = [
        kAXRoleAttribute, kAXSubroleAttribute, kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute,
        kAXIdentifierAttribute, frameAttribute, "AXDOMClassList", "AXDOMIdentifier", "AXURL", kAXChildrenAttribute,
    ]

    private func recordedNode(_ element: AXUIElement) -> (attributes: AttributeSet, url: String?, children: [AXUIElement])? {
        var values: CFArray?
        let started = ContinuousClock.now
        let error = AXUIElementCopyMultipleAttributeValues(element, Self.recordedNames as CFArray, AXCopyMultipleAttributeOptions(rawValue: 0), &values)
        noteHang(error, since: started, on: element)
        guard error == .success, let values = values as? [AnyObject], values.count == Self.recordedNames.count else { return nil }
        // An attribute the element lacks comes back as an error value, which none of the readers below takes.
        let children = (values[10] as? [AnyObject] ?? []).compactMap { CFGetTypeID($0) == AXUIElementGetTypeID() ? ($0 as! AXUIElement) : nil }
        var attributes = AttributeSet(
            role: string(values[0]), subrole: string(values[1]), title: string(values[2]), description: string(values[3]),
            value: value(values[4]), identifier: string(values[5]), frame: frame(values[6]), childCount: children.count
        )
        if let classes = values[7] as? [String] {
            attributes.domClasses = classes
            attributes.domId = string(values[8])
        } else if let id = string(values[8]) {
            attributes.domClasses = []
            attributes.domId = id
        }
        return (attributes, attributes.role == "AXWebArea" ? webURL(values[9]) : nil, children)
    }

    /// The app that answers at `point`, as `snapshot(at:candidates:fallbackPID:)` finds it.
    private func answeringPID(at point: CGPoint, candidates: [Geometry.WindowRecord], fallbackPID: pid_t) -> pid_t {
        for window in candidates {
            let pid = window.ownerPID
            if !isHung(pid) {
                let app = AXUIElementCreateApplication(pid)
                enableAccessibilityIfNeeded(app: app, pid: pid)
                if let element = hit(app, at: point) {
                    let bounds = self.element(copy(element, kAXWindowAttribute)).flatMap { frame(copy($0, Self.frameAttribute)) }
                    if Geometry.answerIsVisible(frame: frame(copy(element, Self.frameAttribute))?.cgRect, window: bounds?.cgRect,
                                                owner: pid, at: point, candidates: candidates) { return pid }
                }
            }
            if window.layer == 0 { return pid }
        }
        return fallbackPID
    }

    /// R174: reads the tree of the app under `point`, nearest the point first, until `deadline`, the node
    /// limit, or nothing within `TreeRecording.radius` is left. Called before the overlay opens, while the
    /// app still shows what it showed on hover. Replaces the recording of the session before.
    func record(session: Int, around point: CGPoint, candidates: [Geometry.WindowRecord], fallbackPID: pid_t,
                until deadline: ContinuousClock.Instant) {
        recorded = nil
        let pid = answeringPID(at: point, candidates: candidates, fallbackPID: fallbackPID)
        guard pid > 0, pid != ProcessInfo.processInfo.processIdentifier, !isHung(pid) else { return }
        let app = AXUIElementCreateApplication(pid)
        guard let root = recordedNode(app) else { return }
        var tree = TreeRecording(pid: pid, nodes: [.init(attributes: root.attributes, parent: nil, depth: 0)])
        var elements = [app]
        var unread = [root.children]
        var open: [(index: Int, distance: Double)] = [(0, 0)]
        walk: while !open.isEmpty {
            var nearest = 0
            for index in open.indices where open[index].distance < open[nearest].distance { nearest = index }
            let parent = open.remove(at: nearest).index
            for kid in unread[parent] {
                guard tree.nodes.count < TreeRecording.nodeLimit, ContinuousClock.now < deadline, !isHung(pid) else { break walk }
                guard let read = recordedNode(kid) else { continue }
                let index = tree.nodes.count
                tree.nodes.append(.init(attributes: read.attributes, parent: parent, depth: tree.nodes[parent].depth + 1, url: read.url))
                tree.nodes[parent].children.append(index)
                elements.append(kid)
                unread.append(read.children)
                let distance = TreeRecording.distance(from: point, to: read.attributes.frame)
                if !read.children.isEmpty, distance <= TreeRecording.radius { open.append((index, distance)) }
            }
            unread[parent] = []
        }
        recorded = Recorded(session: session, tree: tree, elements: elements, settled: ContinuousClock.now + Self.recordingSettle)
    }

    /// The session's recording goes with it.
    func forgetRecording(session: Int) {
        if recorded?.session == session { recorded = nil }
    }

    /// Whether the app has dropped a recorded node: it, or a node above it, is no longer among its parent's
    /// children. A hidden view, an unmounted or undisplayed web node, and a closed window all go this way.
    private func isGone(_ index: Int) -> Bool {
        guard let tree = recorded?.tree, let elements = recorded?.elements, let settled = recorded?.settled else { return false }
        let now = ContinuousClock.now
        for node in tree.path(to: index) {
            if recorded?.gone.contains(node) == true { return true }
            guard let parent = tree.nodes[node].parent else { continue }
            if let seen = recorded?.listed[node], Self.holds(seen, at: now, settled: settled) { continue }
            let kids: [AXUIElement]
            if let cached = recorded?.kids[parent], Self.holds(cached.stamp, at: now, settled: settled) {
                kids = cached.elements
            } else {
                kids = children(of: elements[parent])
                recorded?.kids[parent] = (now, kids)
            }
            guard kids.contains(where: { CFEqual($0, elements[node]) }) else {
                recorded?.gone.insert(node)
                return true
            }
            recorded?.listed[node] = now
        }
        return false
    }

    /// R174: the recorded element at `point`, when the app has dropped it since. Nil where what was
    /// recorded there is still in the app, which then answers for itself.
    func recordedSnapshot(at point: CGPoint, candidates: [Geometry.WindowRecord]) -> ElementSnapshot? {
        guard let tree = recorded?.tree, !isHung(tree.pid) else { return nil }
        guard let hit = tree.hits(at: point).first(where: { tree.showed($0, among: candidates) && isGone($0) }) else { return nil }
        var snapshot = tree.snapshot(of: tree.refined(hit, at: point))
        snapshot.window = candidates.first { $0.ownerPID == tree.pid }
        return snapshot
    }

    /// R174, for a drawn frame: the recorded elements touching `region` that the app has dropped, and the
    /// frames of the outermost dropped nodes there, which hide what is behind them.
    func recordedElements(in region: CGRect) -> (snapshots: [ElementSnapshot], covers: [CGRect]) {
        guard let tree = recorded?.tree, !isHung(tree.pid) else { return ([], []) }
        var snapshots: [ElementSnapshot] = []
        var covers: [CGRect] = []
        for (index, node) in tree.nodes.enumerated() {
            guard let frame = node.attributes.frame, frame.w > 0, frame.h > 0, frame.cgRect.intersects(region), isGone(index) else { continue }
            // `gone` holds the node that was found unlisted, not what it held: the outermost.
            if recorded?.gone.contains(index) == true { covers.append(frame.cgRect) }
            if !ElementResolver.isContainer(node.attributes) { snapshots.append(tree.regionSnapshot(of: index)) }
        }
        return (snapshots, covers)
    }

    /// Per-app hit test. Nil when the app has nothing at the point, or answers with something that
    /// does not show there (see `Geometry.answerIsVisible`).
    private func snapshot(at point: CGPoint, pid: pid_t, candidates: [Geometry.WindowRecord] = []) -> ElementSnapshot? {
        guard !isHung(pid) else { return nil }
        let app = AXUIElementCreateApplication(pid)
        enableAccessibilityIfNeeded(app: app, pid: pid)
        guard let element = hit(app, at: point) else { return nil }
        let window = self.element(copy(element, kAXWindowAttribute)).flatMap { frame(copy($0, Self.frameAttribute)) }
        guard Geometry.answerIsVisible(frame: frame(copy(element, Self.frameAttribute))?.cgRect, window: window?.cgRect,
                                       owner: pid, at: point, candidates: candidates) else { return nil }
        let refined = refine(element, at: point)
        let reading = read(refined, at: point)
        if let over = overlay(at: point, hit: refined, read: reading) { return snapshot(of: over, at: point) }
        if let smaller = smallerSibling(at: point, read: reading) { return snapshot(of: smaller, at: point) }
        return reading.snapshot
    }

    /// R133: on Device Hub's simulated screen, the smallest sibling under the point answers for a hit whose
    /// frame hangs over it (`HitRefiner.smallerSibling`). Its element comes from the listing container's
    /// cached neighborhood, whose elements are in step with its first 60 nodes, the siblings as read. Nil
    /// off the screen, where nothing is read, or where no sibling answers.
    private func smallerSibling(at point: CGPoint, read: (snapshot: ElementSnapshot, ancestors: [AXUIElement])) -> AXUIElement? {
        guard let index = HitRefiner.smallerSibling(at: point, in: read.snapshot), let siblings = read.snapshot.siblings,
              let container = read.ancestors.first else { return nil }
        let hood = neighborhood(of: container, attributes: cachedAttributes(of: container))
        guard index < hood.nodes.count, index < hood.elements.count, hood.nodes[index] == siblings[index] else { return nil }
        return hood.elements[index]
    }

    /// specs/capture-shapes.md R133: on Device Hub's simulated screen the hit test answers from the
    /// screen-sized content group under the chrome drawn over it (the tab bar). The screen's direct child
    /// that answers instead (`HitRefiner.overlayIndex`), refined as a hit is. Nil off the screen, where
    /// nothing more is read, or where the hit stands.
    private func overlay(at point: CGPoint, hit: AXUIElement, read: (snapshot: ElementSnapshot, ancestors: [AXUIElement])) -> AXUIElement? {
        let chain = [read.snapshot.element] + read.snapshot.ancestors
        guard let index = chain.firstIndex(where: { $0.subrole == HitRefiner.simulatedScreenSubrole }),
              let screenFrame = chain[index].frame, screenFrame.w > 0, screenFrame.h > 0 else { return nil }
        let elements = [hit] + read.ancestors
        let screen = elements[index]
        // Keyed by the screen as read: a detached copy's chain entry carries its children's union instead.
        let hood = neighborhood(of: screen, attributes: index == 0 ? chain[0] : cachedAttributes(of: screen))
        // The cached children say whether any could answer at the point, whichever holds the hit; where none
        // can (the pointer in the content group, the common case), nothing more is asked.
        guard HitRefiner.overlayIndex(at: point, screen: screenFrame, children: hood.nodes, holding: nil) != nil else { return nil }
        // The cache's elements, in step with its nodes (the first `neighborLimit`), say which holds the hit.
        let kids = hood.elements.prefix(hood.nodes.count)
        let below = elements[..<index]
        let holding = kids.firstIndex { kid in below.contains { CFEqual($0, kid) } }
        guard let chosen = HitRefiner.overlayIndex(at: point, screen: screenFrame, children: hood.nodes, holding: holding) else { return nil }
        return refine(kids[chosen], at: point)
    }

    /// The system-wide hit test sees whatever is topmost, which under the overlay may be Locant
    /// itself; that answer is discarded.
    private func systemWideSnapshot(at point: CGPoint) -> ElementSnapshot? {
        guard let element = hit(AXUIElementCreateSystemWide(), at: point) else { return nil }
        var pid: pid_t = 0
        AXUIElementGetPid(element, &pid)
        guard pid != ProcessInfo.processInfo.processIdentifier else { return nil }
        return snapshot(of: refine(element, at: point), at: point)
    }

    /// R2 hover precision: a container hit is replaced by the best control among its descendants
    /// near the point (see `HitRefiner`). Descends only through nodes whose frame is near the point,
    /// so the walk stays small even on a large tree.
    private func refine(_ base: AXUIElement, at point: CGPoint) -> AXUIElement {
        let baseAttributes = attributes(of: base)
        guard ElementResolver.isContainer(baseAttributes) else { return base }
        let tolerance = HitRefiner.tolerance
        var candidates: [(element: AXUIElement, attributes: AttributeSet)] = []
        var stack: [(element: AXUIElement, depth: Int)] = []
        // First level: reuse the cached neighborhood when it lines up with the live children.
        let kids = children(of: base)
        let known = neighbors(of: base, attributes: baseAttributes)
        if known.count == kids.count {
            for (kid, attributes) in zip(kids, known) {
                guard let frame = attributes.frame, frame.cgRect.insetBy(dx: -tolerance, dy: -tolerance).contains(point) else { continue }
                candidates.append((kid, attributes))
                if ElementResolver.isContainer(attributes) { stack.append((kid, 2)) }
            }
            stack = stack.flatMap { container in children(of: container.element).map { ($0, 2) } }
        } else {
            stack = kids.map { ($0, 1) }
        }
        var visited = 0
        while let (node, depth) = stack.popLast(), visited < 400 {
            visited += 1
            guard let frame = frame(copy(node, Self.frameAttribute)),
                  frame.cgRect.insetBy(dx: -tolerance, dy: -tolerance).contains(point) else { continue }
            let nodeAttributes = lightAttributes(of: node)
            candidates.append((node, nodeAttributes))
            if depth < 12, ElementResolver.isContainer(nodeAttributes) {
                stack.append(contentsOf: children(of: node).map { ($0, depth + 1) })
            }
        }
        guard let chosen = HitRefiner.choose(from: candidates.map(\.attributes), replacing: baseAttributes, at: point),
              let match = candidates.first(where: { $0.attributes == chosen }) else { return base }
        return match.element
    }

    private func children(of element: AXUIElement) -> [AXUIElement] {
        elements(of: element, kAXChildrenAttribute)
    }

    private func elements(of element: AXUIElement, _ attribute: String) -> [AXUIElement] {
        guard let value = copy(element, attribute), let array = value as? [AnyObject] else { return [] }
        return array.compactMap { CFGetTypeID($0) == AXUIElementGetTypeID() ? ($0 as! AXUIElement) : nil }
    }

    /// v0.2 R12: every element of the app whose frame touches `region`, with its ancestors, walking
    /// only through nodes that intersect the region. Frameless roots (the application) are descended.
    /// specs/region-windows.md R136: of the app's windows, only those `Geometry.regionWindows` keeps
    /// for `window`, the bounds of the window the frame was drawn on.
    /// specs/library.md R204: with `pages`, each element under a web area carries the area's address; the DOM id is read
    /// only for elements whose role is in `domRoles`, since the light read leaves it out.
    func elements(in region: CGRect, pid: pid_t, window: CGRect? = nil, pages: Bool = false, domRoles: Set<String> = []) -> [ElementSnapshot] {
        guard !isHung(pid) else { return [] }
        let app = AXUIElementCreateApplication(pid)
        enableAccessibilityIfNeeded(app: app, pid: pid)
        var found: [ElementSnapshot] = []
        var visited = 0
        func walk(_ node: AXUIElement, ancestors: [AttributeSet], depth: Int, url: String?) {
            guard visited < 800, depth < 14 else { return }
            visited += 1
            let frame = frame(copy(node, Self.frameAttribute))
            if let frame, frame.w > 0, frame.h > 0, !frame.cgRect.intersects(region) { return }
            var attributes = lightAttributes(of: node)
            if let role = attributes.role, domRoles.contains(role) { readDOM(of: node, into: &attributes) }
            let url = pages && attributes.role == "AXWebArea" ? webURL(copy(node, "AXURL")) : url
            if frame != nil, !ElementResolver.isContainer(attributes) {
                var snapshot = ElementSnapshot(element: attributes, ancestors: Array(ancestors.prefix(ElementResolver.maxAncestors)))
                snapshot.url = url
                found.append(snapshot)
            }
            let nextAncestors = [attributes] + ancestors
            let kids = children(of: node)
            for child in depth == 0 ? regionWindows(among: kids, owner: window) : kids {
                walk(child, ancestors: nextAncestors, depth: depth + 1, url: url)
            }
        }
        walk(app, ancestors: [], depth: 0, url: nil)
        return found
    }

    /// specs/library.md R204: what the app answers to a hit test at `point`, asked of the app itself: the element hit, then
    /// its ancestors, nearest first, as far as `limit`. Empty when the app answers nothing.
    func hitChain(at point: CGPoint, pid: pid_t, limit: Int = 12) -> [AttributeSet] {
        guard !isHung(pid) else { return [] }
        let app = AXUIElementCreateApplication(pid)
        var chain: [AttributeSet] = []
        var node = hit(app, at: point)
        while let current = node, chain.count < limit {
            chain.append(lightAttributes(of: current))
            node = element(copy(current, kAXParentAttribute))
        }
        return chain
    }

    /// R136: the application's children with the windows a drawn frame does not read left out. The
    /// rest (the menu bar, the Finder desktop) stand.
    private func regionWindows(among kids: [AXUIElement], owner: CGRect?) -> [AXUIElement] {
        let windows = kids.filter { (copy($0, kAXRoleAttribute) as? String) == kAXWindowRole }
        let states = windows.map { Geometry.AppWindow(frame: frame(copy($0, Self.frameAttribute))?.cgRect,
                                                      minimized: (copy($0, kAXMinimizedAttribute) as? Bool) == true) }
        let kept = Geometry.regionWindows(states, owner: owner).map { windows[$0] }
        return kids.filter { kid in !windows.contains { CFEqual($0, kid) } || kept.contains { CFEqual($0, kid) } }
    }

    /// Title of the app's focused window, falling back to its main window.
    func focusedWindowTitle(pid: pid_t) -> String? {
        guard !isHung(pid) else { return nil }
        let app = AXUIElementCreateApplication(pid)
        guard let window = element(copy(app, kAXFocusedWindowAttribute)) ?? element(copy(app, kAXMainWindowAttribute)) else {
            return nil
        }
        return string(copy(window, kAXTitleAttribute))
    }

    // MARK: Paste into the agent (v0.8.1 R63)

    /// Title of an agent app's focused window, for the note field's target label. A short messaging
    /// timeout, so an app that does not answer costs a quarter second rather than the system's six.
    func agentWindowTitle(pid: pid_t) -> String? {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.25)
        guard let window = element(copy(app, kAXFocusedWindowAttribute)) ?? element(copy(app, kAXMainWindowAttribute)) else {
            return nil
        }
        AXUIElementSetMessagingTimeout(window, 0.25)
        return string(copy(window, kAXTitleAttribute))
    }

    /// Brings an app forward through accessibility when `activate()` was not honored, as for a
    /// window on another Space: the app becomes frontmost and its main window is raised.
    func raise(pid: pid_t) {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.25)
        AXUIElementSetAttributeValue(app, kAXFrontmostAttribute as CFString, kCFBooleanTrue)
        if let window = element(copy(app, kAXMainWindowAttribute)) {
            AXUIElementPerformAction(window, kAXRaiseAction as CFString)
        }
    }

    // MARK: The hand-off (specs/handoff.md R81–R83)

    /// R82: focus in the message box of the app's focused window. False when the only editable text
    /// there is a code editor, so a ⌘V would land in code. Usually the app already put focus back in
    /// its message box, and two reads settle it; otherwise the window is walked.
    func focusMessageBox(pid: pid_t) async -> Bool {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.25)
        if let focused = element(copy(app, kAXFocusedUIElementAttribute)), isEditable(focused),
           !editableArea(focused).isCodeEditor {
            return true
        }
        guard let window = element(copy(app, kAXFocusedWindowAttribute)) ?? element(copy(app, kAXMainWindowAttribute)) else {
            return true
        }
        let found = editableAreas(in: window)
        let areas = found.map(\.area)
        switch AgentPaste.messageBox(in: areas) {
        case .focused, .unknown:
            return true
        case .onlyCodeEditor:
            return false
        case .focus(let index):
            let box = found[index].element
            AXUIElementSetAttributeValue(box, kAXFocusedAttribute as CFString, kCFBooleanTrue)
            let took = await focusTakes(box)
            return AgentPaste.canPaste(focusTook: took, areas: areas)
        }
    }

    /// R82: Chromium applies a focus change a moment later (44 ms in Cursor on Oct 1, 2026; read back
    /// at once, it still says no), so the focus is read back every 40 ms for up to 400 ms, and once it
    /// took the page gets one more beat before the keys follow.
    private func focusTakes(_ element: AXUIElement) async -> Bool {
        for _ in 0..<10 {
            if (copy(element, kAXFocusedAttribute) as? Bool) == true {
                try? await Task.sleep(for: .milliseconds(60))
                return true
            }
            try? await Task.sleep(for: .milliseconds(40))
        }
        return false
    }

    /// R83: whether the app's caret is in a message box. False when nothing can be read.
    func isInMessageBox(pid: pid_t) -> Bool {
        Self.focus(pid: pid, perMessage: 0.25, limit: .seconds(1)).map(AgentPaste.isMessageBox) ?? false
    }

    /// R83: an app came forward while the clipboard holds a capture. Its tree is asked for (R169) and its
    /// focus read once, so the read at the key is quick: the first message to an app took 22 to 85 ms on
    /// Dec 16, 2026, and every later read under 1 ms.
    func prepareFocus(pid: pid_t) {
        warm(pid: pid)
        _ = Self.focus(pid: pid, perMessage: 0.25, limit: .seconds(1))
    }

    /// R83: the app's focused element, read on the caller's thread, since the key tap cannot wait for
    /// this actor. Nil without a focus, in Locant itself, and when any answer is late: a class list that
    /// did not arrive must not pass a code editor off as a message box.
    nonisolated static func focus(pid: pid_t, perMessage: Float = 0.1, limit: Duration = .milliseconds(150)) -> AgentPaste.Focus? {
        guard pid > 0, pid != getpid() else { return nil }
        let deadline = ContinuousClock.now + limit
        var late = false
        func read(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
            guard !late, ContinuousClock.now < deadline else {
                late = true
                return nil
            }
            AXUIElementSetMessagingTimeout(element, perMessage)
            var value: CFTypeRef?
            let error = AXUIElementCopyAttributeValue(element, attribute as CFString, &value)
            if error == .cannotComplete { late = true }
            return error == .success ? value : nil
        }
        func readElement(_ element: AXUIElement, _ attribute: String) -> AXUIElement? {
            guard let value = read(element, attribute), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
            return (value as! AXUIElement)
        }
        guard let focused = readElement(AXUIElementCreateApplication(pid), kAXFocusedUIElementAttribute),
              let role = read(focused, kAXRoleAttribute) as? String else { return nil }
        var size = CGSize.zero
        if let value = read(focused, kAXSizeAttribute), CFGetTypeID(value) == AXValueGetTypeID() {
            AXValueGetValue(value as! AXValue, .cgSize, &size)
        }
        var settable = DarwinBoolean(false)
        if !late { AXUIElementIsAttributeSettable(focused, kAXValueAttribute as CFString, &settable) }
        let classes = read(focused, "AXDOMClassList") as? [String] ?? []
        var ancestors: [[String]] = []
        var current = focused
        for _ in 0..<4 {
            guard let parent = readElement(current, kAXParentAttribute) else { break }
            ancestors.append(read(parent, "AXDOMClassList") as? [String] ?? [])
            current = parent
        }
        guard !late, ContinuousClock.now < deadline else { return nil }
        return AgentPaste.Focus(
            role: role, isSettable: settable.boolValue, width: size.width, height: size.height,
            classes: classes, ancestorClasses: ancestors
        )
    }

    /// Chromium exposes a contenteditable message box as a text area.
    private static let editableRoles: Set<String> = [kAXTextAreaRole, kAXTextFieldRole]

    private func isEditable(_ element: AXUIElement) -> Bool {
        string(copy(element, kAXRoleAttribute)).map { Self.editableRoles.contains($0) } ?? false
    }

    /// An editable element's classes and its four nearest ancestors' (R82's code-editor test), its
    /// focus, and its bottom edge.
    private func editableArea(_ element: AXUIElement) -> AgentPaste.EditableArea {
        let classes = copy(element, "AXDOMClassList") as? [String] ?? []
        let ancestors = ancestorClasses(of: element)
        let frame = frame(copy(element, Self.frameAttribute))
        return AgentPaste.EditableArea(
            isFocused: (copy(element, kAXFocusedAttribute) as? Bool) == true,
            isCodeEditor: AgentPaste.isCodeEditor(classes: classes, ancestorClasses: ancestors),
            bottom: frame.map { $0.y + $0.h } ?? 0
        )
    }

    private func ancestorClasses(of element: AXUIElement) -> [[String]] {
        var ancestors: [[String]] = []
        var current = element
        for _ in 0..<4 {
            guard let parent = self.element(copy(current, kAXParentAttribute)) else { break }
            ancestors.append(copy(parent, "AXDOMClassList") as? [String] ?? [])
            current = parent
        }
        return ancestors
    }

    /// Every editable text area in a window, breadth first, at most 3000 nodes; an editable area's own
    /// children (its text) are not walked.
    private func editableAreas(in window: AXUIElement) -> [(element: AXUIElement, area: AgentPaste.EditableArea)] {
        var found: [(element: AXUIElement, area: AgentPaste.EditableArea)] = []
        var queue: [AXUIElement] = [window]
        var head = 0
        while head < queue.count, head < 3000 {
            let node = queue[head]
            head += 1
            if isEditable(node) {
                found.append((node, editableArea(node)))
                continue
            }
            queue.append(contentsOf: children(of: node))
        }
        return found
    }

    /// specs/ball-edges.md R86: the Dock's tiles (its `AXList`), in CG coordinates. Nil without the
    /// Dock, without trust, or without a list. A hidden Dock (a full-screen Space, auto-hide) reports
    /// a frame off the bottom of the screen; its span along the edge is still right.
    func dockFrame() -> CGRect? {
        guard let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first else { return nil }
        let app = AXUIElementCreateApplication(dock.processIdentifier)
        AXUIElementSetMessagingTimeout(app, 0.25)
        let list = children(of: app).first { string(copy($0, kAXRoleAttribute)) == kAXListRole }
        return list.flatMap { frame(copy($0, Self.frameAttribute))?.cgRect }
    }

    // MARK: Reading

    private func hit(_ root: AXUIElement, at point: CGPoint) -> AXUIElement? {
        var out: AXUIElement?
        let started = ContinuousClock.now
        let error = AXUIElementCopyElementAtPosition(root, Float(point.x), Float(point.y), &out)
        noteHang(error, since: started, on: root)
        return error == .success ? out : nil
    }

    private func snapshot(of element: AXUIElement, at point: CGPoint) -> ElementSnapshot {
        read(element, at: point).snapshot
    }

    /// The snapshot of `element`, hit at `point`, and the elements of its ancestors, nearest first, one for
    /// each of `snapshot.ancestors`.
    private func read(_ element: AXUIElement, at point: CGPoint) -> (snapshot: ElementSnapshot, ancestors: [AXUIElement]) {
        let elementAttributes = attributes(of: element)
        // v0.8: a web node's ancestors are web nodes too; their DOM handles make the path grep-able.
        let web = elementAttributes.isWebNode
        var ancestors: [AttributeSet] = []
        var parents: [AXUIElement] = []
        var current = element
        for _ in 0..<ElementResolver.maxAncestors {
            guard let parent = self.element(copy(current, kAXParentAttribute)) else { break }
            parents.append(parent)
            ancestors.append(cachedAttributes(of: parent, web: web))
            current = parent
        }
        var snapshot = ElementSnapshot(element: elementAttributes, ancestors: ancestors)
        // R170: from the element, not from the last ancestor read: a node near the top of the page has its
        // web area among those ancestors, and a climb that starts above the web area never meets it.
        if web { snapshot.url = pageURL(above: element, pid: pidOf(element)) }
        // Flat trees (SwiftUI): read the neighbourhood so HitRefiner can form visual clusters, under any
        // container (specs/capture-shapes.md R128), not only one that spans the window.
        if ElementResolver.isContainer(elementAttributes) {
            snapshot.children = neighbors(of: element, attributes: elementAttributes)
        } else if let parent = parents.first, let parentAttributes = ancestors.first, ElementResolver.isContainer(parentAttributes) {
            // R133: Device Hub names the screen's content group as the parent of what the group inside it
            // holds. The siblings come from the container that lists the element, which joins the path. One
            // read of the parent's children, through the neighbor cache, serves the check and the siblings.
            // Only on the simulated screen, which the parents just read say; elsewhere the parent's children
            // are the siblings, as before.
            let listed = neighborhood(of: parent, attributes: parentAttributes)
            if HitRefiner.isOnSimulatedScreen(snapshot),
               let holder = listingParent(of: element, frame: elementAttributes.frame, below: parent, listing: listed.elements) {
                let holderAttributes = cachedAttributes(of: holder, web: web)
                snapshot.ancestors = Array(([holderAttributes] + ancestors).prefix(ElementResolver.maxAncestors))
                parents = Array(([holder] + parents).prefix(ElementResolver.maxAncestors))
                snapshot.siblings = neighbors(of: holder, attributes: holderAttributes)
            } else {
                snapshot.siblings = listed.nodes
            }
        }
        // specs/claude-simulator.md R270: its siblings are its parent's children, through the neighbor cache.
        if web {
            snapshot.streamedScreen = HitRefiner.streamedScreen(for: elementAttributes, siblings: {
                guard let parent = parents.first, let parentAttributes = ancestors.first else { return [] }
                return neighborhood(of: parent, attributes: parentAttributes).nodes
            }, booted: bootedSimulators)
        }
        // R133: a detached copy of the screen's group, the end of the chain, takes the frame of the real group
        // found from the window and that group's ancestors after it; else its children's union, read under the
        // copy as read, so the neighbor cache entry is the one the siblings and the overlay check use.
        if let index = snapshot.ancestors.firstIndex(where: HitRefiner.isDetachedScreen) {
            let copy = parents[index]
            let real = realScreen(pid: pidOf(element), at: point)
            if let frame = HitRefiner.detachedScreenFrame(found: real?.attributes.frame,
                                                          children: neighbors(of: copy, attributes: snapshot.ancestors[index])) {
                snapshot.ancestors[index].frame = frame
            }
            if let real {
                snapshot.ancestors = Array((snapshot.ancestors[...index] + real.ancestorAttributes).prefix(ElementResolver.maxAncestors))
                parents = Array((parents[...index] + real.ancestors).prefix(ElementResolver.maxAncestors))
            }
        }
        return (snapshot, parents)
    }

    private var bootedNames: (stamp: ContinuousClock.Instant, names: [String])?
    private static let bootedTTL: Duration = .seconds(5)

    /// specs/claude-simulator.md R270: the names of the simulators running now, read from the device set and kept for
    /// `bootedTTL`: hover asks at each step.
    private func bootedSimulators() -> [String] {
        let now = ContinuousClock.now
        if let bootedNames, now - bootedNames.stamp < Self.bootedTTL { return bootedNames.names }
        let names = SimulatorApps.booted().map(\.name)
        bootedNames = (now, names)
        return names
    }

    /// R133: the real screen group a detached copy stands for, with its own ancestors, nearest first.
    private struct RealScreen {
        let attributes: AttributeSet
        let ancestors: [AXUIElement]
        let ancestorAttributes: [AttributeSet]
    }

    private struct ScreenKey: Hashable {
        let pid: pid_t
        let window: Frame
    }

    /// The screen moves only with its window, so the search's answer, found or not, is kept per app and window
    /// frame for `realScreenTTL`: hover pays for it about once a session.
    private var realScreenCache: [ScreenKey: (stamp: ContinuousClock.Instant, screen: RealScreen?)] = [:]
    private static let realScreenTTL: Duration = .seconds(5)

    /// R133: the real screen group, from the app's window that holds `point`: depth first through containers
    /// whose frame holds the point, at most 10 levels and 150 nodes, to the first node with subrole
    /// `iOSContentGroup` and a non-empty frame. Nil when there is none.
    private func realScreen(pid: pid_t, at point: CGPoint) -> RealScreen? {
        guard !isHung(pid) else { return nil }
        let app = AXUIElementCreateApplication(pid)
        var window: (element: AXUIElement, frame: Frame)?
        for candidate in elements(of: app, kAXWindowsAttribute) {
            if let bounds = frame(copy(candidate, Self.frameAttribute)), bounds.cgRect.contains(point) {
                window = (candidate, bounds)
                break
            }
        }
        guard let window else { return nil }
        let key = ScreenKey(pid: pid, window: window.frame)
        let now = ContinuousClock.now
        if let cached = realScreenCache[key], now - cached.stamp < Self.realScreenTTL,
           cached.screen.map({ $0.attributes.frame?.cgRect.contains(point) ?? false }) ?? true {
            return cached.screen
        }
        var found: RealScreen?
        var stack: [(node: AXUIElement, depth: Int)] = [(window.element, 0)]
        var visited = 0
        while let (node, depth) = stack.popLast(), visited < 150 {
            visited += 1
            guard let nodeFrame = frame(copy(node, Self.frameAttribute)), nodeFrame.cgRect.contains(point) else { continue }
            let attributes = cachedAttributes(of: node)
            if attributes.subrole == HitRefiner.simulatedScreenSubrole, nodeFrame.w > 0, nodeFrame.h > 0 {
                var ancestors: [AXUIElement] = []
                var current = node
                for _ in 0..<ElementResolver.maxAncestors {
                    guard let parent = self.element(copy(current, kAXParentAttribute)) else { break }
                    ancestors.append(parent)
                    current = parent
                }
                var framed = attributes
                framed.frame = nodeFrame
                found = RealScreen(attributes: framed, ancestors: ancestors, ancestorAttributes: ancestors.map { cachedAttributes(of: $0) })
                break
            }
            if depth < 10, ElementResolver.isContainer(attributes) {
                stack.append(contentsOf: children(of: node).reversed().map { ($0, depth + 1) })
            }
        }
        if realScreenCache.count > 8 { realScreenCache.removeAll() }
        realScreenCache[key] = (now, found)
        return found
    }

    /// R133: the answer of `listingParent`, found or not, per element and reported parent for `neighborTTL`.
    /// Keyed by both, so an element whose reported parent changes (to the very container found before) is
    /// asked afresh and that container never joins the path twice.
    private struct ListingKey: Hashable {
        let pid: pid_t
        let element: CFHashCode
        let parent: CFHashCode
    }

    private var listingParentCache: [ListingKey: (stamp: ContinuousClock.Instant, parent: AXUIElement?)] = [:]

    /// R133: when `parent` does not list `element` among its children (`kids`, all of them, as the neighbor
    /// cache has them), the container below it that does. Depth first through containers whose frame holds
    /// the element's within 1 pt, at most 4 levels below `parent` and 200 nodes. Nil when `parent` lists the
    /// element or nothing below it does.
    private func listingParent(of element: AXUIElement, frame: Frame?, below parent: AXUIElement, listing kids: [AXUIElement]) -> AXUIElement? {
        let key = ListingKey(pid: pidOf(element), element: CFHash(element), parent: CFHash(parent))
        let now = ContinuousClock.now
        if let cached = listingParentCache[key], now - cached.stamp < Self.neighborTTL { return cached.parent }
        var found: AXUIElement?
        if let target = frame?.cgRect, !kids.contains(where: { CFEqual($0, element) }) {
            var stack: [(node: AXUIElement, depth: Int)] = kids.reversed().map { ($0, 1) }
            var visited = 0
            while let (node, depth) = stack.popLast(), visited < 200 {
                visited += 1
                guard let nodeFrame = self.frame(copy(node, Self.frameAttribute)),
                      nodeFrame.cgRect.insetBy(dx: -1, dy: -1).contains(target),
                      ElementResolver.isContainer(cachedAttributes(of: node)) else { continue }
                let grandchildren = children(of: node)
                if grandchildren.contains(where: { CFEqual($0, element) }) {
                    found = node
                    break
                }
                if depth < 4 { stack.append(contentsOf: grandchildren.reversed().map { ($0, depth + 1) }) }
            }
        }
        if listingParentCache.count > 256 { listingParentCache.removeAll() }
        listingParentCache[key] = (now, found)
        return found
    }

    // MARK: Attribute cache

    /// Reads cost about 2 ms each against the Simulator, and hover asks about the same ancestors
    /// dozens of times a second. Attributes are cached per element for `neighborTTL`.
    private struct ElementKey: Hashable {
        let pid: pid_t
        let hash: CFHashCode
    }

    private var attributeCache: [ElementKey: (stamp: ContinuousClock.Instant, attributes: AttributeSet)] = [:]

    private func cachedAttributes(of element: AXUIElement, web: Bool = false) -> AttributeSet {
        let key = ElementKey(pid: pidOf(element), hash: CFHash(element))
        let now = ContinuousClock.now
        if let cached = attributeCache[key], now - cached.stamp < Self.neighborTTL, !web || cached.attributes.domClasses != nil {
            return cached.attributes
        }
        var read = lightAttributes(of: element)
        if web { readDOM(of: element, into: &read) }
        if attributeCache.count > 256 { attributeCache.removeAll() }
        attributeCache[key] = (now, read)
        return read
    }

    private func pidOf(_ element: AXUIElement) -> pid_t {
        var pid: pid_t = 0
        AXUIElementGetPid(element, &pid)
        return pid
    }

    // MARK: Web nodes (v0.8)

    /// The DOM id and class list, which WebKit and Chromium publish on every web node and nothing
    /// else has. `domClasses` becomes non-nil exactly when the node is a web node.
    private func readDOM(of element: AXUIElement, into attributes: inout AttributeSet) {
        if let classes = copy(element, "AXDOMClassList") as? [String] {
            attributes.domClasses = classes
            attributes.domId = string(copy(element, "AXDOMIdentifier"))
        } else if let id = string(copy(element, "AXDOMIdentifier")) {
            attributes.domClasses = []
            attributes.domId = id
        }
    }

    /// The page address, from the web area above a web node. DOM trees run deeper than the ancestors
    /// a snapshot keeps, so this climbs on its own, and the answer is cached per app for `neighborTTL`
    /// since hover asks for it many times a second.
    private var urlCache: [pid_t: (stamp: ContinuousClock.Instant, url: String?)] = [:]

    private func pageURL(above start: AXUIElement, pid: pid_t) -> String? {
        let now = ContinuousClock.now
        if let cached = urlCache[pid], now - cached.stamp < Self.neighborTTL { return cached.url }
        var url: String?
        var node: AXUIElement? = start
        for _ in 0..<60 {
            guard let current = node else { break }
            if string(copy(current, kAXRoleAttribute)) == "AXWebArea" {
                url = webURL(copy(current, "AXURL"))
                break
            }
            node = element(copy(current, kAXParentAttribute))
        }
        urlCache[pid] = (now, url)
        return url
    }

    private func webURL(_ value: CFTypeRef?) -> String? {
        guard let value else { return nil }
        if CFGetTypeID(value) == CFURLGetTypeID() { return ((value as! CFURL) as URL).absoluteString }
        return string(value)
    }

    // MARK: Neighborhood cache

    /// Hover moves inside one container far more often than that container's children change, so a
    /// container's children are re-read at most every `neighborTTL`. Keyed by app, role, subrole, frame,
    /// and the container itself: Device Hub nests a group of the screen's frame in the screen's own group
    /// (R133), and the two must not share an entry.
    private struct NeighborKey: Hashable {
        let pid: pid_t
        let role: String?
        let subrole: String?
        let frame: Frame?
        let hash: CFHashCode
    }

    private var neighborCache: [NeighborKey: (stamp: ContinuousClock.Instant, elements: [AXUIElement], nodes: [AttributeSet])] = [:]
    private static let neighborTTL: Duration = .milliseconds(400)
    static let neighborLimit = 60

    /// A container's children: all of them as elements (they come in one read), so a check for one of them
    /// never misses a late child, and the first `neighborLimit` as attributes.
    private func neighborhood(of container: AXUIElement, attributes: AttributeSet) -> (elements: [AXUIElement], nodes: [AttributeSet]) {
        var pid: pid_t = 0
        AXUIElementGetPid(container, &pid)
        let key = NeighborKey(pid: pid, role: attributes.role, subrole: attributes.subrole, frame: attributes.frame, hash: CFHash(container))
        let now = ContinuousClock.now
        if let cached = neighborCache[key], now - cached.stamp < Self.neighborTTL {
            return (cached.elements, cached.nodes)
        }
        let elements = children(of: container)
        let nodes = elements.prefix(Self.neighborLimit).map { lightAttributes(of: $0) }
        if neighborCache.count > 32 { neighborCache.removeAll() }
        neighborCache[key] = (now, elements, nodes)
        return (elements, nodes)
    }

    private func neighbors(of container: AXUIElement, attributes: AttributeSet) -> [AttributeSet] {
        neighborhood(of: container, attributes: attributes).nodes
    }

    /// What clustering needs and nothing more: six reads instead of eight.
    private func lightAttributes(of element: AXUIElement) -> AttributeSet {
        let role = string(copy(element, kAXRoleAttribute))
        let title = string(copy(element, kAXTitleAttribute))
        let description = string(copy(element, kAXDescriptionAttribute))
        // specs/source-hints.md R158: on the Mac a text keeps its words in its value, and a row's title is
        // such a text beside the control. The value is read only for a text with no other name: in Device
        // Hub a text carries a description, and every read there is slow.
        let unnamed = role == (kAXStaticTextRole as String) && (title ?? "").isEmpty && (description ?? "").isEmpty
        return AttributeSet(
            role: role,
            subrole: string(copy(element, kAXSubroleAttribute)),
            title: title,
            description: description,
            value: unnamed ? value(copy(element, kAXValueAttribute)) : nil,
            identifier: string(copy(element, kAXIdentifierAttribute)),
            frame: frame(copy(element, Self.frameAttribute)),
            childCount: nil
        )
    }

    private func attributes(of element: AXUIElement) -> AttributeSet {
        var childCount: CFIndex = 0
        AXUIElementGetAttributeValueCount(element, kAXChildrenAttribute as CFString, &childCount)
        var read = AttributeSet(
            role: string(copy(element, kAXRoleAttribute)),
            subrole: string(copy(element, kAXSubroleAttribute)),
            title: string(copy(element, kAXTitleAttribute)),
            description: string(copy(element, kAXDescriptionAttribute)),
            value: value(copy(element, kAXValueAttribute)),
            identifier: string(copy(element, kAXIdentifierAttribute)),
            frame: frame(copy(element, Self.frameAttribute)),
            childCount: Int(childCount)
        )
        readDOM(of: element, into: &read)
        return read
    }

    private func copy(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
        var value: CFTypeRef?
        let started = ContinuousClock.now
        let error = AXUIElementCopyAttributeValue(element, attribute as CFString, &value)
        noteHang(error, since: started, on: element)
        return error == .success ? value : nil
    }

    private func element(_ value: CFTypeRef?) -> AXUIElement? {
        guard let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    private func string(_ value: CFTypeRef?) -> String? {
        guard let value, CFGetTypeID(value) == CFStringGetTypeID() else { return nil }
        return (value as! CFString) as String
    }

    private func frame(_ value: CFTypeRef?) -> Frame? {
        guard let value, CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        let axValue = value as! AXValue
        var rect = CGRect.zero
        guard AXValueGetType(axValue) == .cgRect, AXValueGetValue(axValue, .cgRect, &rect) else { return nil }
        return Frame(rect)
    }

    private func value(_ value: CFTypeRef?) -> ElementValue? {
        guard let value else { return nil }
        let typeID = CFGetTypeID(value)
        if typeID == CFStringGetTypeID() { return .string((value as! CFString) as String) }
        if typeID == CFBooleanGetTypeID() { return .bool(CFBooleanGetValue((value as! CFBoolean))) }
        if typeID == CFNumberGetTypeID() {
            var number = 0.0
            return CFNumberGetValue((value as! CFNumber), .doubleType, &number) ? .number(number) : nil
        }
        return nil
    }
}

/// The reader bound to the windows under one point, as the resolver's provider.
struct AppElementProvider: ElementProvider {
    let reader: AccessibilityReader
    let candidates: [Geometry.WindowRecord]
    let fallbackPID: pid_t

    func snapshot(at point: CGPoint) async -> ElementSnapshot? {
        await reader.snapshot(at: point, candidates: candidates, fallbackPID: fallbackPID)
    }
}
