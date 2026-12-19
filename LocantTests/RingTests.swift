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
        XCTAssertEqual(Ring.Segment.annotate.symbol, "text.bubble")
        XCTAssertEqual(Ring.Segment.annotate.actionName, "annotate")
        XCTAssertFalse(Ring.Segment.annotate.acceptsClipboardOnly)
    }
}
