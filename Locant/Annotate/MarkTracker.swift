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
