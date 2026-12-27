import CoreGraphics
import XCTest
@testable import Locant

/// specs/annotate.md R210, R211, R213, R214, R216, R219, R223: a round's rules, without windows or a clock.
final class AnnotateRoundTests: XCTestCase {
    private func round(notes: [String]) -> AnnotateRound {
        var round = AnnotateRound()
        for note in notes {
            let id = round.startMark()
            round.closeNote(note, how: .returnKey)
            XCTAssertNotNil(round.marks.first { $0.id == id })
        }
        return round
    }

    // MARK: R211, the keys

    func testWhileMarkingReturnGoesToTheAppAndCommandReturnFinishes() {
        let marking = AnnotateRound.KeyContext(state: .marking, note: nil, hasMarks: true)
        XCTAssertEqual(AnnotateRound.effect(of: .returnKey, in: marking), .passToApp)
        XCTAssertEqual(AnnotateRound.effect(of: .commandReturn, in: marking), .finish)
    }

    func testEscAndTheHotkeyLeaveAndWithNoMarksEndTheRound() {
        let some = AnnotateRound.KeyContext(state: .marking, note: nil, hasMarks: true)
        let none = AnnotateRound.KeyContext(state: .marking, note: nil, hasMarks: false)
        XCTAssertEqual(AnnotateRound.effect(of: .escape, in: some), .leave)
        XCTAssertEqual(AnnotateRound.effect(of: .hotkey, in: some), .leave)
        XCTAssertEqual(AnnotateRound.effect(of: .escape, in: none), .end)
        XCTAssertEqual(AnnotateRound.effect(of: .hotkey, in: none), .end)
    }

    func testWithANoteOpenTheFieldHasReturnAndEscButCommandReturnAndTheHotkeyAreOurs() {
        let note = AnnotateRound.KeyContext(state: .marking, note: .init(isNew: true, hasText: true), hasMarks: false)
        XCTAssertEqual(AnnotateRound.effect(of: .returnKey, in: note), .passToField)
        XCTAssertEqual(AnnotateRound.effect(of: .escape, in: note), .passToField)
        XCTAssertEqual(AnnotateRound.effect(of: .commandReturn, in: note), .saveAndFinish)
        XCTAssertEqual(AnnotateRound.effect(of: .hotkey, in: note), .closeNoteAndLeave(.hotkey))
    }

    func testAfterLeavingOnlyTheHotkeyIsOurs() {
        let away = AnnotateRound.KeyContext(state: .away, note: nil, hasMarks: true)
        XCTAssertEqual(AnnotateRound.effect(of: .hotkey, in: away), .comeBack)
        XCTAssertEqual(AnnotateRound.effect(of: .commandReturn, in: away), .passToApp)
        XCTAssertEqual(AnnotateRound.effect(of: .escape, in: away), .passToApp)
        XCTAssertEqual(AnnotateRound.effect(of: .returnKey, in: away), .passToApp)
    }

    // MARK: R211, R213, R214, R223: closing a note

    func testANewMarkIsSavedByReturnAndDroppedByEsc() {
        var round = AnnotateRound()
        round.startMark()
        round.closeNote("bigger", how: .returnKey)
        round.startMark()
        round.closeNote("typed, then Esc", how: .escape)
        XCTAssertEqual(round.marks.map(\.note), ["bigger"])
    }

    func testAMarkMayHaveAnEmptyNote() {
        var round = AnnotateRound()
        round.startMark()
        round.closeNote("", how: .returnKey)
        XCTAssertEqual(round.marks.count, 1)
    }

    func testEscOnAnOldMarkKeepsItsText() {
        var round = round(notes: ["bigger"])
        round.openMark(round.marks[0].id)
        round.closeNote("smaller", how: .escape)
        XCTAssertEqual(round.marks.map(\.note), ["bigger"])
    }

    func testTheHotkeySavesOnlyWhenThereIsText() {
        var round = AnnotateRound()
        round.startMark()
        round.closeNote("", how: .hotkey)
        XCTAssertTrue(round.marks.isEmpty)
        round.startMark()
        round.closeNote("kept", how: .hotkey)
        XCTAssertEqual(round.marks.map(\.note), ["kept"])
        round.openMark(round.marks[0].id)
        round.closeNote("", how: .hotkey)
        XCTAssertEqual(round.marks.map(\.note), ["kept"])
    }

    func testAClickElsewhereSavesANoteWithTextAndDropsAnEmptyNewOne() {
        var round = AnnotateRound()
        round.startMark()
        round.closeNote("", how: .clickElsewhere)
        XCTAssertTrue(round.marks.isEmpty, "the first click was a slip: the mark moves")
        round.startMark()
        round.closeNote("first", how: .clickElsewhere)
        round.openMark(round.marks[0].id)
        round.closeNote("", how: .clickElsewhere)
        XCTAssertEqual(round.marks.map(\.note), [""], "an old mark keeps what was typed, even nothing")
    }

    func testOpenSavesTypedTextAndADoubleClickDropsTheMarkItsFirstClickMade() {
        var round = AnnotateRound()
        round.startMark()
        round.closeNote("", how: .open)
        XCTAssertTrue(round.marks.isEmpty)
        round.startMark()
        round.closeNote("go there", how: .open)
        XCTAssertEqual(round.marks.map(\.note), ["go there"])
        round.startMark()
        round.closeNote("", how: .doubleClick)
        XCTAssertEqual(round.marks.count, 1)
        round.openMark(round.marks[0].id)
        round.closeNote("go there", how: .doubleClick)
        XCTAssertEqual(round.marks.map(\.note), ["go there"], "a double-click leaves an old mark as it is")
    }

    // MARK: R213: a click

    func testAClickOnAMarkedElementOpensThatMark() {
        let marked = CGRect(x: 10, y: 10, width: 80, height: 20)
        XCTAssertEqual(AnnotateRound.clickTarget(element: marked.offsetBy(dx: 1, dy: -1), marks: [("a", marked)]), "a")
        XCTAssertNil(AnnotateRound.clickTarget(element: marked.insetBy(dx: 10, dy: 5), marks: [("a", marked)]))
    }

    // MARK: R213: the pointer

    func testTheTapHearsEveryMoveAndNeverKeepsOneFromTheApp() {
        XCTAssertTrue(AnnotateRound.tapped.contains(.mouseMoved))
        XCTAssertFalse(AnnotateRound.keeps(.mouseMoved, taking: true))
        XCTAssertFalse(AnnotateRound.keeps(.mouseMoved, taking: false))
    }

    func testADragAndAMouseUpGoWhereTheirMouseDownWent() {
        XCTAssertTrue(AnnotateRound.keeps(.leftMouseDragged, taking: true))
        XCTAssertTrue(AnnotateRound.keeps(.leftMouseUp, taking: true))
        XCTAssertFalse(AnnotateRound.keeps(.leftMouseDragged, taking: false))
        XCTAssertFalse(AnnotateRound.keeps(.leftMouseUp, taking: false))
    }

    // MARK: R223: a double-click

    func testTwoClicksWithinTheIntervalAndFivePointsAreADoubleClick() {
        let first = AnnotateRound.Click(time: 10, point: CGPoint(x: 100, y: 100))
        XCTAssertTrue(first.isFirstOfDouble(with: .init(time: 10.3, point: CGPoint(x: 103, y: 102)), interval: 0.5))
        XCTAssertFalse(first.isFirstOfDouble(with: .init(time: 10.6, point: CGPoint(x: 100, y: 100)), interval: 0.5))
        XCTAssertFalse(first.isFirstOfDouble(with: .init(time: 10.1, point: CGPoint(x: 106, y: 100)), interval: 0.5))
    }

    // MARK: R214: numbers after a removal

    func testRemovingAMarkClosesUpTheNumbersAndReturnsItForTheTrash() {
        var round = round(notes: ["a", "b", "c"])
        let b = round.marks[1].id, c = round.marks[2].id
        XCTAssertEqual(round.remove(b, at: 100).map(\.note), ["b"])
        XCTAssertEqual(round.number(of: c), 2)
        XCTAssertNil(round.number(of: b))
    }

    func testRemovingTheLastMarkIsClear() {
        var round = round(notes: ["a"])
        XCTAssertEqual(round.remove(round.marks[0].id, at: 100), [])
        XCTAssertEqual(round.bar, .cleared(1))
    }

    // MARK: R216: the bar, Clear, and Undo

    func testTheBarFollowsTheRound() {
        var round = AnnotateRound()
        XCTAssertEqual(round.bar, .empty)
        round.startMark()
        XCTAssertEqual(round.bar, .empty, "a mark counts once its note is saved")
        round.closeNote("a", how: .returnKey)
        XCTAssertEqual(round.bar, .marking(1))
        round.state = .away
        XCTAssertEqual(round.bar, .away(1))
        round.clear(at: 100)
        XCTAssertEqual(round.bar, .cleared(1))
    }

    func testClearClosesAnOpenNoteUnsavedAndUndoBringsTheMarksBack() {
        var round = round(notes: ["a", "b"])
        round.openMark(round.marks[0].id)
        round.clear(at: 100)
        XCTAssertNil(round.open)
        XCTAssertTrue(round.marks.isEmpty)
        round.undo()
        XCTAssertEqual(round.marks.map(\.note), ["a", "b"])
        XCTAssertEqual(round.bar, .marking(2))
    }

    func testAfterSixSecondsTheClearedMarksGoToTheTrashAndUndoIsGone() {
        var round = round(notes: ["a", "b"])
        round.clear(at: 100)
        XCTAssertEqual(round.expireClear(at: 105.9), [])
        XCTAssertEqual(round.expireClear(at: 106).map(\.note), ["a", "b"])
        XCTAssertEqual(round.bar, .empty)
        round.undo()
        XCTAssertTrue(round.marks.isEmpty)
    }

    func testAwayTheRoundEndsWhenTheUndoTimeIsOver() {
        var round = round(notes: ["a"])
        round.state = .away
        round.clear(at: 100)
        XCTAssertFalse(round.isOver)
        _ = round.expireClear(at: 106)
        XCTAssertTrue(round.isOver)
    }

    func testANewMarkEndsTheChanceToUndoAndTrashesWhatWasCleared() {
        var round = round(notes: ["a"])
        round.clear(at: 100)
        round.startMark()
        XCTAssertEqual(round.closeNote("b", how: .returnKey).map(\.note), ["a"])
        round.undo()
        XCTAssertEqual(round.marks.map(\.note), ["b"])
    }

    // MARK: R219: the round's id and order

    func testTheRoundIdIsTheFirstMarksAndStaysWhenThatMarkIsRemoved() {
        var round = AnnotateRound()
        round.startMark()
        round.closeNote("a", how: .returnKey)
        round.setCaptureID("20261217-162011-k3f9", for: round.marks[0].id)
        round.startMark()
        round.closeNote("b", how: .returnKey)
        round.setCaptureID("20261217-162030-aaaa", for: round.marks[1].id)
        _ = round.remove(round.marks[0].id, at: 100)
        XCTAssertEqual(round.id, "20261217-162011-k3f9")
    }

    func testOrderOnlyGrows() {
        var round = round(notes: ["a", "b"])
        _ = round.remove(round.marks[1].id, at: 100)
        round.startMark()
        round.closeNote("c", how: .returnKey)
        XCTAssertEqual(round.marks.map(\.order), [1, 3])
        XCTAssertEqual(round.marks.map { round.number(of: $0.id) }, [1, 2])
    }

    // MARK: R253, the page

    // A mark's context comes from the window, which gives no address; Point takes it from the element's page. In 1.5.0 a
    // mark on a local page was written as a reference capture with no URL, and never got a version (Dec 21).
    func testAMarkHasItsPageAndALocalPageIsFix() {
        let source = SourceInfo(app: AppInfo(bundleId: "com.google.Chrome", name: "Google Chrome"), window: WindowInfo(title: "Walk"),
                                url: nil, simulator: nil)
        let collected = CaptureContext(source: source, frontPID: 42)
        var page = ElementSnapshot(element: AttributeSet(role: "AXButton"), ancestors: [])
        page.url = "http://127.0.0.1:8791/page.html"

        let marked = AnnotateSession.markContext(collected, page: page)
        XCTAssertEqual(marked?.source.url, "http://127.0.0.1:8791/page.html")
        let signals = ModeClassifier.signals(for: marked!, myApps: [], userTeamIDs: [])
        XCTAssertEqual(ModeInference.infer(signals).mode, .fix)

        var known = collected
        known.source.url = "http://localhost:5173/"
        XCTAssertEqual(AnnotateSession.markContext(known, page: ElementSnapshot(element: AttributeSet(role: "AXButton"), ancestors: []))?.source.url,
                       "http://localhost:5173/", "an element with no page keeps the window's address")
        XCTAssertNil(AnnotateSession.markContext(nil, page: page))
    }

    // MARK: R259, the place in its row

    // Point records where an element stands among the siblings like it (specs/source-hints.md R167). A mark did not, so a
    // look again could not tell alike rows apart, its text had no Position line, and unnamed rows of one source line joined.
    func testAMarkHasItsPlaceInItsRow() throws {
        let rows = [100.0, 140, 180].map { AttributeSet(role: "AXButton", frame: Frame(x: 20, y: $0, w: 200, h: 32)) }
        let snapshot = ElementSnapshot(element: rows[2], ancestors: [], siblings: rows)
        XCTAssertEqual(mark(on: try XCTUnwrap(ElementResolver.resolve(snapshot)), in: snapshot).element.row,
                       RowPosition(index: 3, count: 3, axis: .column))

        let alone = ElementSnapshot(element: rows[0], ancestors: [], siblings: [rows[0]])
        XCTAssertNil(mark(on: try XCTUnwrap(ElementResolver.resolve(alone)), in: alone).element.row, "nothing like it beside it")
    }

    private func mark(on element: ResolvedElement, in snapshot: ElementSnapshot) -> AnnotateSession.Live {
        AnnotateSession.Live(id: UUID(), element: element, snapshot: snapshot, point: .zero, pid: 0, windowID: 0, windowTitle: nil,
                             picture: Task { throw CancellationError() }, context: Task { nil })
    }
}
