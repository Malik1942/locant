import XCTest

/// specs/polish-1.6.md R251: no alert of the app state's own runs without first ordering out the panels the overlay is
/// still fading. Showing a real overlay and an alert here would cover the screen of whoever runs the tests, and take its
/// clicks, so this reads the source instead: every alert goes through `SelectionOverlay.runAlert(_:)`.
final class AlertOverlayTests: XCTestCase {
    func testTheAppStateRunsNoAlertOfItsOwn() throws {
        let appState = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Locant/App/AppState.swift")
        let lines = try String(contentsOf: appState, encoding: .utf8).components(separatedBy: "\n")
        let direct = lines.enumerated().compactMap { index, line -> String? in
            let code = line.trimmingCharacters(in: .whitespaces)
            guard code.contains(".runModal()"), !code.hasPrefix("//") else { return nil }
            return "line \(index + 1): \(code)"
        }
        XCTAssertEqual(direct, [], "Run an alert with overlay.runAlert(_:), which orders out the fading panels first (R251)")
    }
}
