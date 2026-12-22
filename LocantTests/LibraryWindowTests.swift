import SwiftUI
import XCTest
@testable import Locant

/// specs/library.md R199, R254: how the Library window comes forward. R255: what sets its size.
final class LibraryWindowTests: XCTestCase {
    func testAClickInTheMenuActivatesLocantAtOnceAndOnlyAnActiveLocantTakesTheDockStep() {
        // A click in the menu bar menu: Locant is an accessory app and not active.
        XCTAssertEqual(LibraryWindow.activation(regular: false, active: false), .now)
        // A reopen, or a click in Help or Settings: Locant is active as the policy changes, and the menus need the Dock step.
        XCTAssertEqual(LibraryWindow.activation(regular: false, active: true), .dockFirst)
        // The window is open already, or the policy is regular for another reason: no change of policy, no Dock step.
        XCTAssertEqual(LibraryWindow.activation(regular: true, active: false), .now)
        XCTAssertEqual(LibraryWindow.activation(regular: true, active: true), .now)
    }

    /// R255: the hosting view measures nothing for the window's size; two fixed constraints below the title bar row keep the
    /// minimum. (With no sizing options the hosting view sets the window's contentMinSize to zero once shown, so that cannot.)
    @MainActor
    func testTheHostingViewMeasuresNothingAndFixedConstraintsKeepTheMinimum() throws {
        let model = LibraryModel(folder: { FileManager.default.temporaryDirectory.appending(path: UUID().uuidString) })
        let window = LibraryWindow.makeWindow(LibraryRoot(model: model, point: {}))
        let hosting = try XCTUnwrap(window.contentView as? NSHostingView<LibraryRoot>)
        XCTAssertEqual(hosting.sizingOptions, [])
        let minimum = hosting.constraints.filter {
            ($0.firstItem as? NSLayoutGuide) === hosting.safeAreaLayoutGuide && $0.relation == .greaterThanOrEqual && $0.isActive
        }
        XCTAssertEqual(minimum.first { $0.firstAttribute == .width }?.constant, LibraryTokens.windowMinimum.width)
        XCTAssertEqual(minimum.first { $0.firstAttribute == .height }?.constant, LibraryTokens.windowMinimum.height)
    }
}
