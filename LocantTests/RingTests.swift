import XCTest
@testable import Locant

final class RingTests: XCTestCase {
    // v0.5 R39: a slower click on the ball is still a click; the ring waits AppKit's press default.
    func testHoldDelayIsAppKitPressDefault() {
        XCTAssertEqual(Ring.Tokens.holdDelay, 0.5)
    }

    func testSegmentsByDirectionAndCenterCancel() {
        XCTAssertNil(Ring.segment(for: CGPoint(x: 5, y: -5)))
        XCTAssertEqual(Ring.segment(for: CGPoint(x: 0, y: 60)), .snap)
        XCTAssertEqual(Ring.segment(for: CGPoint(x: 60, y: 10)), .text)
        XCTAssertEqual(Ring.segment(for: CGPoint(x: -10, y: -60)), .color)
        XCTAssertEqual(Ring.segment(for: CGPoint(x: -60, y: 20)), .annotate, "specs/annotate.md R212: where Cut was")
        XCTAssertEqual(Ring.segment(for: CGPoint(x: 40, y: 40)), .snap, "the diagonal belongs to the vertical segment")
    }

    // specs/annotate.md R212, R220: Annotate takes Cut's place; nothing is called Cut.
    func testTheLeftSegmentIsAnnotate() {
        XCTAssertEqual(Ring.Segment.allCases.map(\.title), ["Snap", "Text", "Color", "Annotate"])
        XCTAssertEqual(Ring.Segment.annotate.symbol, "plus.bubble", "text.bubble looked like Text's text.viewfinder (Dec 19)")
        XCTAssertEqual(Ring.Segment.annotate.actionName, "annotate")
        XCTAssertFalse(Ring.Segment.annotate.acceptsClipboardOnly)
    }

    // R29, specs/annotate.md R212: each symbol, name, and hotkey stays in its own wedge, inside the rim and off the center.
    // On one line "Annotate  ⌃⌥1" ran past the rim on the left and over the center disc (Dec 19).
    @MainActor
    func testEveryLabelStaysInItsWedge() {
        let side = Ring.Tokens.outerRadius * 2
        let view = RingView(frame: NSRect(x: 0, y: 0, width: side, height: side))
        view.setHints([.annotate: "⌃⌥1", .snap: "⌃⌥2", .text: "⌃⌥3", .color: "⌃⌥4"])
        let center = CGPoint(x: side / 2, y: side / 2)
        for segment in Ring.Segment.allCases {
            let parts: [(String, NSView?)] = [("symbol", view.icons[segment]), ("name", view.labels[segment]), ("hotkey", view.hintLabels[segment])]
            for (part, field) in parts {
                guard let field else { return XCTFail("\(segment) has no \(part)") }
                if part == "hotkey" { XCTAssertFalse((field as? NSTextField)?.stringValue.isEmpty ?? true, "\(segment) shows no hotkey") }
                // A label pads its text by 2 pt on each side.
                let ink = part == "symbol" ? field.frame : field.frame.insetBy(dx: 2, dy: 0)
                for point in Self.edge(of: ink) {
                    let delta = CGPoint(x: point.x - center.x, y: point.y - center.y)
                    XCTAssertLessThan(hypot(delta.x, delta.y), Ring.Tokens.outerRadius - 2, "\(segment) \(part) runs past the rim")
                    XCTAssertEqual(Ring.segment(for: delta, innerRadius: Ring.Tokens.innerRadius + 1), segment,
                                   "\(segment) \(part) leaves its wedge or covers the center at \(point)")
                }
            }
        }
    }

    /// Points along a rectangle's edge, one per point.
    private static func edge(of rect: NSRect) -> [CGPoint] {
        let xs = stride(from: rect.minX, through: rect.maxX, by: 1), ys = stride(from: rect.minY, through: rect.maxY, by: 1)
        return xs.flatMap { [CGPoint(x: $0, y: rect.minY), CGPoint(x: $0, y: rect.maxY)] }
            + ys.flatMap { [CGPoint(x: rect.minX, y: $0), CGPoint(x: rect.maxX, y: $0)] }
    }
}
