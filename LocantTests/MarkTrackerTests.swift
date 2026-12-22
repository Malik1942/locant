import CoreGraphics
import XCTest
@testable import Locant

/// specs/annotate.md R213 and R215 on recorded reads: when a number shows, where, with what, and how the hover
/// outline holds.
final class MarkTrackerTests: XCTestCase {
    private let window = CGRect(x: 100, y: 100, width: 800, height: 600)
    private let button = CGRect(x: 200, y: 200, width: 80, height: 24)

    // MARK: R215: while it moves, nothing is shown

    func testANumberShowsOnlyWhenTwoReadsTwoHundredMillisecondsApartAgree() {
        var settle = MarkTracker.Settle(frame: button, at: 0)
        XCTAssertEqual(settle.shown, button, "shown at once where it was marked")
        settle.read(button.offsetBy(dx: 0, dy: -40), at: 1.0)
        XCTAssertNil(settle.shown)
        settle.read(button.offsetBy(dx: 0, dy: -40), at: 1.1)
        XCTAssertNil(settle.shown)
        settle.read(button.offsetBy(dx: 0, dy: -40), at: 1.2)
        XCTAssertEqual(settle.shown, button.offsetBy(dx: 0, dy: -40))
    }

    func testAScrollHidesTheNumberAtOnce() {
        var settle = MarkTracker.Settle(frame: button, at: 0)
        settle.scrolled(at: 5)
        XCTAssertNil(settle.shown)
        settle.read(button, at: 5.1)
        XCTAssertNil(settle.shown)
        settle.read(button, at: 5.2)
        XCTAssertEqual(settle.shown, button)
    }

    func testAMarkThatIsGoneStaysHidden() {
        var settle = MarkTracker.Settle(frame: button, at: 0)
        settle.read(nil, at: 1)
        settle.read(nil, at: 2)
        XCTAssertNil(settle.shown)
    }

    // MARK: R215: off screen is hidden

    func testAFrameClampedToTheEdgeOfItsScrollAreaIsOffScreen() {
        XCTAssertNil(MarkTracker.onScreen(CGRect(x: 200, y: 100, width: 80, height: 1), window: window))
        XCTAssertNil(MarkTracker.onScreen(CGRect(x: 200, y: 100, width: 0, height: 24), window: window))
    }

    func testAnElementWhollyOutsideItsWindowIsOffScreen() {
        XCTAssertNil(MarkTracker.onScreen(button.offsetBy(dx: 0, dy: 900), window: window))
        XCTAssertEqual(MarkTracker.onScreen(button, window: window), button)
    }

    // MARK: R213, R215: it stays in the window

    func testAnElementTallerThanItsWindowIsDrawnToTheWindowsEdge() {
        let link = CGRect(x: 120, y: -900, width: 300, height: 2057)
        XCTAssertEqual(MarkTracker.visible(link, in: window), CGRect(x: 120, y: 100, width: 300, height: 600))
        XCTAssertEqual(MarkTracker.visible(button, in: window), button)
        XCTAssertEqual(MarkTracker.visible(button, in: nil), button)
    }

    // MARK: R215: the size it was marked at

    func testAnOutlineHeldThroughAnotherElementMovesWithItAndKeepsItsSize() {
        let outlined = CGRect(x: 190, y: 190, width: 300, height: 60)
        let held = CGRect(x: 200, y: 200, width: 20, height: 20)
        let track = MarkTracker.Outline(outlined: outlined, held: held, exact: false)
        XCTAssertEqual(track.outline(forHeld: held.offsetBy(dx: 0, dy: -50)), outlined.offsetBy(dx: 0, dy: -50))
        XCTAssertEqual(track.outline(forHeld: CGRect(x: 200, y: 150, width: 40, height: 40)).size, outlined.size)
    }

    func testAnExactOutlineTakesTheElementsNewSize() {
        let track = MarkTracker.Outline(outlined: button, held: button, exact: true)
        XCTAssertEqual(track.outline(forHeld: CGRect(x: 200, y: 160, width: 120, height: 24)), CGRect(x: 200, y: 160, width: 120, height: 24))
    }

    // MARK: R215: the note on the number

    func testTheNoteOnTheNumberIsOneLineOfUpTo32Characters() {
        XCTAssertEqual(MarkTracker.badgeNote("these two should line up"), "these two should line up")
        XCTAssertEqual(MarkTracker.badgeNote("first line\nsecond"), "first line second")
        let long = String(repeating: "a", count: 40)
        XCTAssertEqual(MarkTracker.badgeNote(long), String(repeating: "a", count: 31) + "…")
        XCTAssertEqual(MarkTracker.badgeNote(String(repeating: "b", count: 32)), String(repeating: "b", count: 32))
        XCTAssertNil(MarkTracker.badgeNote("  "))
    }

    func testTheWideBadgeShowsOnlyTheNumberWhenItWouldCoverAnotherMark() {
        let wide = CGRect(x: 200, y: 180, width: 200, height: 18)
        XCTAssertTrue(MarkTracker.covers(wide, others: [CGRect(x: 300, y: 170, width: 50, height: 50)]))
        XCTAssertFalse(MarkTracker.covers(wide, others: [CGRect(x: 600, y: 170, width: 50, height: 50)]))
    }

    // MARK: R213: the hover label leaves the numbers clear

    func testTheHoverLabelMovesToTheOtherSideWhenItsUsualSideCoversANumber() {
        let usual = CGRect(x: 200, y: 230, width: 90, height: 18)
        let other = CGRect(x: 200, y: 176, width: 90, height: 18)
        let number = CGRect(x: 180, y: 232, width: 120, height: 18)
        XCTAssertEqual(MarkTracker.labelSide(usual: usual, other: other, numbers: [number]), other)
        XCTAssertEqual(MarkTracker.labelSide(usual: usual, other: other, numbers: []), usual)
        XCTAssertEqual(MarkTracker.labelSide(usual: usual, other: other, numbers: [CGRect(x: 600, y: 232, width: 20, height: 18)]), usual)
    }

    func testTheHoverLabelStaysOnItsUsualSideWhenBothSidesCoverANumber() {
        let usual = CGRect(x: 200, y: 230, width: 90, height: 18)
        let other = CGRect(x: 200, y: 176, width: 90, height: 18)
        let numbers = [CGRect(x: 180, y: 232, width: 40, height: 18), CGRect(x: 180, y: 178, width: 40, height: 18)]
        XCTAssertEqual(MarkTracker.labelSide(usual: usual, other: other, numbers: numbers), usual)
    }

    // MARK: R213: the hover outline does not blink

    func testOverAGapTheOutlineWaits150MillisecondsBeforeItGoes() {
        var hold = MarkTracker.HoverHold()
        XCTAssertEqual(hold.found(button, at: 0), .draw(button))
        XCTAssertEqual(hold.found(nil, at: 0.05), .keep)
        XCTAssertEqual(hold.found(nil, at: 0.199), .keep, "150 ms from the first read that found nothing")
        XCTAssertEqual(hold.found(nil, at: 0.2), .hide)
    }

    func testAnOutlineFoundAgainWithinTheWaitGlidesThereWithoutGoing() {
        var hold = MarkTracker.HoverHold()
        _ = hold.found(button, at: 0)
        _ = hold.found(nil, at: 0.05)
        let next = button.offsetBy(dx: 100, dy: 0)
        XCTAssertEqual(hold.found(next, at: 0.1), .draw(next))
        XCTAssertEqual(hold.found(nil, at: 0.2), .keep, "the wait starts again from the last gap")
    }

    func testNothingIsDrawnWhileAClickSettles() {
        var hold = MarkTracker.HoverHold()
        _ = hold.found(button, at: 0)
        hold.settling = true
        XCTAssertEqual(hold.found(button.offsetBy(dx: 50, dy: 0), at: 0.1), .keep)
        hold.settling = false
        XCTAssertEqual(hold.found(button.offsetBy(dx: 50, dy: 0), at: 0.2), .draw(button.offsetBy(dx: 50, dy: 0)))
    }
}
