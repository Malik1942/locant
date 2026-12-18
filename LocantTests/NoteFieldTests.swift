import AppKit
import XCTest
@testable import Locant

/// The note field while an input method composes (pinyin, kana): AppKit sends no text-did-change until the
/// word is chosen, so the hint stayed under the letters and the field stayed one line tall.
@MainActor
final class NoteFieldTests: XCTestCase {
    private let field = NoteFieldView(frame: CGRect(x: 0, y: 0, width: 320, height: NoteFieldView.minHeight))

    private var hintIsHidden: Bool? {
        field.subviews.compactMap { $0 as? NSTextField }.first { $0.stringValue == "What should change?" }?.isHidden
    }

    private func compose(_ text: String) {
        field.textView.setMarkedText(text, selectedRange: NSRange(location: text.utf16.count, length: 0),
                                     replacementRange: NSRange(location: NSNotFound, length: 0))
    }

    func testTheHintLeavesWithTheFirstComposedLetter() {
        XCTAssertEqual(hintIsHidden, false)
        compose("d")
        XCTAssertTrue(field.textView.hasMarkedText())
        XCTAssertEqual(hintIsHidden, true)
    }

    func testTheHintComesBackWhenTheCompositionIsCanceled() {
        compose("da")
        compose("")
        XCTAssertEqual(hintIsHidden, false)
    }

    func testTheFieldGrowsWhileALongWordIsComposed() {
        var height: CGFloat = 0
        field.onHeightChange = { [field] in height = field.preferredHeight }
        compose(String(repeating: "zhuang ", count: 20))
        XCTAssertGreaterThan(height, NoteFieldView.minHeight)
    }
}
