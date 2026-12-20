import XCTest
@testable import Locant

/// specs/annotate.md R216: the bar. Its words alone took clicks (Copy was 34 × 15 pt in a 31 pt bar), ⌘↩ stood on its own
/// between Copy and Clear, and the chevron sat on the baseline (Dec 19).
@MainActor
final class AnnotateBarTests: XCTestCase {
    private func bar(_ state: AnnotateRound.Bar) -> (AnnotateBarView, CGSize) {
        let view = AnnotateBarView(frame: .zero)
        let size = view.set(state, listOpen: false)
        view.frame = CGRect(origin: .zero, size: size)
        view.layoutSubtreeIfNeeded()
        return (view, size)
    }

    func testEveryActionTakesAClickAsTallAsTheBarAllows() {
        for state in [AnnotateRound.Bar.marking(3), .away(3), .empty, .cleared(3)] {
            let (view, size) = bar(state)
            let actions = [view.list, view.undo, view.resume, view.copy, view.clear, view.close].filter { !$0.isHidden }
            XCTAssertFalse(actions.isEmpty, "\(state)")
            for pill in actions {
                let frame = pill.convert(pill.bounds, to: view)
                XCTAssertEqual(frame.minY, AnnotateBarView.inset, accuracy: 0.5, "\(state) \(pill.title.stringValue)")
                XCTAssertEqual(frame.maxY, size.height - AnnotateBarView.inset, accuracy: 0.5, "\(state) \(pill.title.stringValue)")
                // A click on the pill's edge, away from its words, is the pill's, asked of the whole bar as a click is: a
                // hidden pill under it must not take it (Dec 19: hidden Continue took every click on "N marks").
                for point in [CGPoint(x: frame.minX + 3, y: frame.minY + 2), CGPoint(x: frame.midX, y: frame.midY)] {
                    XCTAssertTrue(view.hitTest(point) === pill, "\(state) \(pill.title.stringValue) at \(point)")
                }
            }
            // Pills stand an even gap apart.
            let frames = actions.map { $0.convert($0.bounds, to: view) }.sorted { $0.minX < $1.minX }
            for (left, right) in zip(frames, frames.dropFirst()) {
                XCTAssertEqual(right.minX - left.maxX, AnnotateBarView.gap, accuracy: 0.5, "\(state)")
            }
            XCTAssertEqual(size.width - frames.last!.maxX, AnnotateBarView.inset, accuracy: 0.5, "\(state): the last pill's end follows the bar's")
        }
    }

    /// A click sent to the bar's window does what the pill it lands on says, and nothing else.
    func testAClickOnEachActionDoesThatAction() {
        for state in [AnnotateRound.Bar.marking(3), .away(3), .empty, .cleared(3)] {
            let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            let view = AnnotateBarView(frame: .zero)
            panel.contentView = view
            var done: [String] = []
            view.onList = { done.append("list") }
            view.onUndo = { done.append("undo") }
            view.onContinue = { done.append("resume") }
            view.onCopy = { done.append("copy") }
            view.onClear = { done.append("clear") }
            view.onClose = { done.append("close") }
            let size = view.set(state, listOpen: false)
            panel.setFrame(CGRect(origin: .zero, size: size), display: false)
            view.frame = CGRect(origin: .zero, size: size)
            view.layoutSubtreeIfNeeded()
            // A window takes mouse events only while it is on screen; unseen here.
            panel.alphaValue = 0
            panel.orderFrontRegardless()
            defer { panel.orderOut(nil) }
            let pills = ["list": view.list, "undo": view.undo, "resume": view.resume, "copy": view.copy, "clear": view.clear, "close": view.close]
            for (name, pill) in pills.sorted(by: { $0.key < $1.key }) where !pill.isHidden {
                done = []
                let center = pill.convert(CGPoint(x: pill.bounds.midX, y: pill.bounds.midY), to: nil)
                // A click, then the second click of a double-click, which does nothing (Dec 20: the bar changes under the
                // pointer after a click; after Undo, Copy stood where Undo was).
                for count in [1, 2] {
                    for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                        panel.sendEvent(NSEvent.mouseEvent(with: type, location: center, modifierFlags: [], timestamp: 0, windowNumber: panel.windowNumber,
                                                           context: nil, eventNumber: 0, clickCount: count, pressure: 1)!)
                    }
                }
                XCTAssertEqual(done, [name], "\(state)")
            }
        }
    }

    /// Dec 20: after Clear the bar narrowed around its middle and ✕ came under the pointer where Clear had been, so a second
    /// click ended the round and sent the marks to the Trash with no Undo. While Undo is offered there is no ✕, and what is
    /// under the pointer is Undo or nothing.
    func testAfterClearOnlyUndoCanBeUnderThePointer() {
        func spans(_ state: AnnotateRound.Bar) -> [(BarPill, ClosedRange<CGFloat>)] {
            let (view, size) = bar(state)
            return [view.list, view.undo, view.resume, view.copy, view.clear, view.close].filter { !$0.isHidden }.map { pill in
                let frame = pill.convert(pill.bounds, to: view)
                return (pill, (frame.minX - size.width / 2)...(frame.maxX - size.width / 2))
            }
        }
        for n in [1, 2, 3, 9, 12, 100] {
            XCTAssertTrue(bar(.cleared(n)).0.close.isHidden, "\(n)")
            for before in [AnnotateRound.Bar.marking(n), .away(n)] {
                let clear = spans(before).first { $0.0.title.stringValue == "Clear" }!.1
                let after = spans(.cleared(n))
                for x in stride(from: clear.lowerBound, through: clear.upperBound, by: 1) {
                    let under = after.first { $0.1.contains(x) }?.0.title.stringValue
                    XCTAssertTrue(under == nil || under == "Undo", "\(before) at \(x): \(under ?? "")")
                }
            }
        }
    }

    func testTheShortcutIsInsideCopyAndOnlyWhileMarking() {
        XCTAssertEqual(bar(.marking(3)).0.copy.symbols.map(\.0.name), ["command", "return"])
        XCTAssertEqual(bar(.away(3)).0.copy.symbols.map(\.0.name), [], "R216: ⌘↩ does not work while away")
    }

    func testSymbolsStandOnTheTitlesCapHeightMidline() {
        let (view, _) = bar(.marking(3))
        for pill in [view.list, view.copy] {
            let font = pill.title.font!
            let baseline = pill.title.frame.maxY - pill.title.firstBaselineOffsetFromTop
            let midline = baseline + font.capHeight / 2
            XCTAssertEqual(midline, BarPill.height / 2, accuracy: 0.5, "\(pill.title.stringValue): the words sit in the middle")
            for (symbol, image) in pill.symbols {
                XCTAssertEqual(image.frame.midY, midline, accuracy: 0.5, "\(pill.title.stringValue) \(symbol.name)")
            }
        }
        // ✕ alone is in the middle of its pill.
        let close = bar(.empty).0.close
        XCTAssertEqual(close.symbols.first!.1.frame.midY, BarPill.height / 2, accuracy: 0.5)
        XCTAssertEqual(close.symbols.first!.1.frame.midX, close.bounds.midX, accuracy: 0.5)
    }

    // R223: Open's arrow beside a mark stands on the word's cap-height midline too; on the baseline it sat about 2 pt low.
    func testTheOpenPillsArrowStandsOnTheWordsMidline() {
        let pill = MarkPill("Open", symbol: "arrow.up.right", tip: "Open")
        var attachments: [NSTextAttachment] = []
        let string = pill.text.attributedStringValue
        string.enumerateAttribute(.attachment, in: NSRange(location: 0, length: string.length)) { value, _, _ in
            if let attachment = value as? NSTextAttachment { attachments.append(attachment) }
        }
        XCTAssertEqual(attachments.count, 1)
        XCTAssertEqual(attachments.first!.bounds.midY, DesignTokens.sans.capHeight / 2, accuracy: 0.25)
    }

    func testTheDotSitsAtTheCenterOfTheBarsRoundedEnd() {
        let (view, size) = bar(.marking(3))
        let dot = view.subviews.first!.subviews.first { !($0 is BarPill) && !$0.isHidden }!
        let frame = dot.convert(dot.bounds, to: view)
        XCTAssertEqual(frame.midX, size.height / 2, accuracy: 0.5)
        XCTAssertEqual(frame.midY, size.height / 2, accuracy: 0.5)
    }
}
