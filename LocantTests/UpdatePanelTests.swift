import AppKit
import XCTest
@testable import Locant

/// specs/polish-1.6.md R239: the update panel keeps a 20-pt margin on both sides.
@MainActor
final class UpdatePanelTests: XCTestCase {
    /// In the panel's own coordinates, as the screen would show it.
    private func frame(_ view: NSView) -> NSRect {
        view.convert(view.bounds, to: nil)
    }

    func testTheBarAndCancelStayInsideTheMargins() {
        let update = UpdatePanel()
        update.setText("Checking Locant 1.6.0…")
        update.panel.layoutIfNeeded()
        let width = update.panel.contentLayoutRect.width
        XCTAssertEqual(width, 360)
        XCTAssertEqual(frame(update.bar).minX, 20, accuracy: 0.5)
        XCTAssertEqual(frame(update.bar).maxX, width - 20, accuracy: 0.5)
        XCTAssertEqual(frame(update.cancel).maxX, width - 20, accuracy: 0.5)
        update.close()
    }
}
