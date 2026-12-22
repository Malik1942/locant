import XCTest
@testable import Locant

/// specs/library.md R199, R254: how the Library window comes forward.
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
}
