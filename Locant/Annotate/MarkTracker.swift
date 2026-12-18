import ApplicationServices
import CoreGraphics
import Foundation

/// specs/annotate.md R213 and R215, the parts that need no Accessibility: when a mark's number shows, where an
/// outline is drawn, what the number carries, and how the hover outline holds over a gap.
enum MarkTracker {
    /// R215: a number hides at the first scroll or changed frame and comes back when two reads this far apart agree.
    static let settleTime: TimeInterval = 0.2
    /// R213: over a gap, the hover outline stays this long before it goes.
    static let gapHold: TimeInterval = 0.15
    /// R215: the note on the number, in characters.
    static let badgeLength = 32

    /// One mark's reads, in order.
    struct Settle: Equatable, Sendable {
        private(set) var shown: CGRect?
        private var last: CGRect?
        private var since: TimeInterval

        /// Shown at once where it was marked.
        init(frame: CGRect?, at now: TimeInterval) {
            shown = frame
            last = frame
            since = now
        }

        /// A read: nil when the element is gone, off screen, or on another page.
        mutating func read(_ frame: CGRect?, at now: TimeInterval) {
            if frame != last {
                last = frame
                since = now
                shown = nil
            } else if let frame, shown == nil, now - since >= MarkTracker.settleTime - 0.000_1 {
                shown = frame
            }
        }

        mutating func scrolled(at now: TimeInterval) {
            shown = nil
            since = now
        }
    }

    /// R215, the size it was marked at: the outline follows the held element. When that element is not the outlined
    /// one (Point outlined a group drawn as one shape), the outline moves with it and keeps the size it was marked at.
    struct Outline: Equatable, Sendable {
        let offset: CGPoint
        let size: CGSize
        let sizeChange: CGSize
        let exact: Bool

        init(outlined: CGRect, held: CGRect, exact: Bool) {
            offset = CGPoint(x: outlined.minX - held.minX, y: outlined.minY - held.minY)
            size = outlined.size
            sizeChange = CGSize(width: outlined.width - held.width, height: outlined.height - held.height)
            self.exact = exact
        }

        func outline(forHeld frame: CGRect) -> CGRect {
            let origin = CGPoint(x: frame.minX + offset.x, y: frame.minY + offset.y)
            guard exact else { return CGRect(origin: origin, size: size) }
            return CGRect(origin: origin, size: CGSize(width: frame.width + sizeChange.width, height: frame.height + sizeChange.height))
        }
    }

    /// R215: nil for a frame clamped to the edge of its scroll area (a side of 0 or 1) or wholly outside its window.
    static func onScreen(_ frame: CGRect, window: CGRect?) -> CGRect? {
        guard frame.width > 1, frame.height > 1 else { return nil }
        if let window, !window.intersects(frame) { return nil }
        return frame
    }

    /// R213: the part of an outline inside its window. A sliver under 4 pt keeps the whole frame, so a mark never
    /// shrinks to a line.
    static func visible(_ frame: CGRect, in window: CGRect?) -> CGRect {
        guard let window else { return frame }
        let part = frame.intersection(window)
        return part.isNull || part.width < 4 || part.height < 4 ? frame : part
    }

    /// R215: the note after the number, one line of up to 32 characters (31 and "…" past that). Nil shows the
    /// number alone.
    static func badgeNote(_ note: String) -> String? {
        let line = note.split(whereSeparator: \.isNewline).joined(separator: " ").trimmingCharacters(in: .whitespaces)
        guard !line.isEmpty else { return nil }
        return line.count > badgeLength ? line.prefix(badgeLength - 1) + "…" : line
    }

    /// R215: true when a badge with its note would cover another mark or its number.
    static func covers(_ badge: CGRect, others: [CGRect]) -> Bool {
        others.contains { $0.intersects(badge) }
    }

    /// R213: the hover label on its usual side of the outline, or on the other side where the usual one would cover a
    /// mark's number and the other would not.
    static func labelSide(usual: CGRect, other: CGRect, numbers: [CGRect]) -> CGRect {
        covers(usual, others: numbers) && !covers(other, others: numbers) ? other : usual
    }

    enum HoverDraw: Equatable, Sendable {
        case draw(CGRect)
        case keep
        case hide
    }

    /// R213: the hover outline keeps up, does not blink, and holds still at a click.
    struct HoverHold: Equatable, Sendable {
        /// From a click until its mark shows: no other outline is drawn.
        var settling = false
        private var blankSince: TimeInterval?

        mutating func found(_ frame: CGRect?, at now: TimeInterval) -> HoverDraw {
            guard !settling else { return .keep }
            if let frame {
                blankSince = nil
                return .draw(frame)
            }
            let since = blankSince ?? now
            blankSince = since
            return now - since >= MarkTracker.gapHold - 0.000_1 ? .hide : .keep
        }
    }
}

// MARK: Holding a marked element (R213, R215, R223)

extension MarkTracker {
    /// What is held of a marked element between reads, read and used off the main actor. AXUIElement is a CF type that
    /// is safe to pass between threads.
    struct Handle: @unchecked Sendable {
        var element: AXUIElement
        var outline: Outline
        /// The page the element is on, when it is on one: a mark shows only on the page it was made on.
        var page: AXUIElement?
        var url: String?
        /// R223: what Open presses, the element or the nearest ancestor that presses.
        var press: AXUIElement?
        var isField = false
        var role = ""
        var domID: String?
        var identifier: String?
        var text: String?

        static let fieldRoles: Set<String> = ["AXTextField", "AXTextArea", "AXComboBox", "AXSearchField"]
        static let pressRoles: Set<String> = ["AXLink", "AXButton", "AXRadioButton", "AXCheckBox", "AXPopUpButton", "AXMenuItem",
                                              "AXMenuBarItem", "AXMenuButton", "AXDisclosureTriangle", "AXTab", "AXSwitch", "AXCell",
                                              "AXRow", "AXImage", "AXStaticText", "AXGroup"]

        /// The element under `point` whose frame is the outline, else the one hit; nil when nothing answers.
        static func at(_ point: CGPoint, pid: pid_t, outline: CGRect) -> Handle? {
            let app = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(app, 0.4)
            var hit: AXUIElement?
            guard AXUIElementCopyElementAtPosition(app, Float(point.x), Float(point.y), &hit) == .success, let hit else { return nil }
            var chain = [hit]
            var page: AXUIElement? = AX.role(hit) == "AXWebArea" ? hit : nil
            while page == nil, chain.count < 40, let up = AX.element(chain.last!, "AXParent") {
                let role = AX.role(up)
                if role == "AXWebArea" { page = up; break }
                if role == "AXWindow" || role == "AXApplication" { break }
                chain.append(up)
            }
            let frames = chain.map(AX.frame)
            let match = frames.firstIndex { frame in
                frame.map { AnnotateRound.clickTarget(element: outline, marks: [(0, $0)]) != nil } ?? false
            }
            let index = match ?? 0
            guard let held = frames[index] else { return nil }
            let element = chain[index]
            var handle = Handle(element: element, outline: Outline(outlined: outline, held: held, exact: match != nil))
            handle.page = page
            handle.url = page.flatMap(AX.url)
            handle.role = AX.role(element)
            handle.domID = AX.string(element, "AXDOMIdentifier")
            handle.identifier = AX.string(element, "AXIdentifier")
            handle.text = AX.text(element)
            for (i, candidate) in chain.prefix(7).enumerated() {
                let role = AX.role(candidate)
                let area = frames[i].map { $0.width * $0.height } ?? .infinity
                if fieldRoles.contains(role) { handle.isField = true; handle.press = candidate; break }
                if pressRoles.contains(role), AX.presses(candidate), area < 400_000 { handle.press = candidate; break }
            }
            return handle
        }

        /// R215: where the element is now, as an outline, with what changed in the handle. `look`: the page or the
        /// element may be searched for again, at most every 0.4 s.
        func read(pid: pid_t, look: Bool) -> (frame: CGRect?, handle: Handle, looked: Bool) {
            var handle = self
            if let page {
                // A browser keeps the page you left alive for Back: its elements still answer, but it is in no window.
                var url = AX.element(page, "AXWindow") == nil ? nil : AX.url(page)
                if url == nil, look, let area = Self.webArea(pid: pid) {
                    handle.page = area
                    url = AX.url(area)
                }
                guard let url, url == self.url else { return (nil, handle, url == nil && look) }
            }
            if let frame = AX.frame(handle.element) {
                return (frame.width > 1 && frame.height > 1 ? handle.outline.outline(forHeld: frame) : nil, handle, false)
            }
            // The element went with its page. On the same page again, find it by its id or its text.
            guard look, let root = handle.page ?? AX.element(AXUIElementCreateApplication(pid), "AXFocusedWindow"),
                  let found = Self.find(like: handle, in: root) else { return (nil, handle, look) }
            handle.element = found
            return (AX.frame(found).map(handle.outline.outline(forHeld:)), handle, true)
        }

        /// The same element after its page came back: one match by id or text, or nothing.
        static func find(like handle: Handle, in root: AXUIElement) -> AXUIElement? {
            guard handle.domID != nil || handle.identifier != nil || handle.text != nil else { return nil }
            var queue = [root]
            var index = 0
            var found: AXUIElement?
            while index < queue.count, index < 6000 {
                let element = queue[index]
                index += 1
                if AX.role(element) == handle.role {
                    let same = handle.domID != nil ? AX.string(element, "AXDOMIdentifier") == handle.domID
                        : handle.identifier != nil ? AX.string(element, "AXIdentifier") == handle.identifier
                        : AX.text(element) == handle.text
                    if same {
                        guard found == nil else { return nil }
                        found = element
                    }
                }
                queue += AX.children(element)
            }
            return found
        }

        static func webArea(pid: pid_t) -> AXUIElement? {
            let app = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(app, 0.4)
            guard let window = AX.element(app, "AXFocusedWindow") ?? AX.element(app, "AXMainWindow") else { return nil }
            var queue = [window]
            var index = 0
            while index < queue.count, index < 1500 {
                let element = queue[index]
                index += 1
                if AX.role(element) == "AXWebArea" { return element }
                queue += AX.children(element)
            }
            return nil
        }
    }

    /// Accessibility reads for the handle; each blocks, so they run off the main actor.
    enum AX {
        static func copy(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
            var value: CFTypeRef?
            return AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success ? value : nil
        }
        static func element(_ element: AXUIElement, _ attribute: String) -> AXUIElement? {
            guard let value = copy(element, attribute), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
            return (value as! AXUIElement)
        }
        static func string(_ element: AXUIElement, _ attribute: String) -> String? {
            (copy(element, attribute) as? String).flatMap { $0.isEmpty ? nil : $0 }
        }
        static func url(_ element: AXUIElement) -> String? {
            let value = copy(element, "AXURL")
            return (value as? URL)?.absoluteString ?? value as? String
        }
        static func role(_ element: AXUIElement) -> String { string(element, "AXRole") ?? "" }
        static func children(_ element: AXUIElement) -> [AXUIElement] { copy(element, "AXChildren") as? [AXUIElement] ?? [] }
        static func text(_ element: AXUIElement) -> String? {
            string(element, "AXTitle") ?? string(element, "AXDescription") ?? string(element, "AXValue")
        }
        static func frame(_ element: AXUIElement) -> CGRect? {
            guard let position = copy(element, "AXPosition"), let size = copy(element, "AXSize"),
                  CFGetTypeID(position) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID() else { return nil }
            var origin = CGPoint.zero
            var extent = CGSize.zero
            guard AXValueGetValue(position as! AXValue, .cgPoint, &origin), AXValueGetValue(size as! AXValue, .cgSize, &extent) else { return nil }
            return CGRect(origin: origin, size: extent)
        }
        static func presses(_ element: AXUIElement) -> Bool {
            var names: CFArray?
            return AXUIElementCopyActionNames(element, &names) == .success && ((names as? [String]) ?? []).contains(kAXPressAction)
        }
    }
}
