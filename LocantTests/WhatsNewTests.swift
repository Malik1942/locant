import XCTest
@testable import Locant

/// specs/whats-new.md R233 to R235: what the page says for this user's keys, and which pages they have not seen.
@MainActor
final class WhatsNewTests: XCTestCase {
    private func version(_ text: String) -> AppVersion { AppVersion(text)! }

    /// Three releases with a page; 1.5.1 has none.
    private var releases: [WhatsNew.Page] {
        ["1.7.0", "1.6.0", "1.5.0"].map { WhatsNew.Page(version: version($0), rows: [], action: nil) }
    }

    private func unseen(lastRun: String?, current: String, ranBefore: Bool = true) -> [String] {
        WhatsNew.unseen(releases, lastRun: lastRun.map(version), current: version(current), ranBefore: ranBefore).map(\.version.description)
    }

    // MARK: R234, R235, which pages

    func testAFreshInstallHasNothingNew() {
        XCTAssertEqual(unseen(lastRun: nil, current: "1.6.0", ranBefore: false), [])
    }

    func testAnUpdateFromBeforeTheKeySeesEveryPageUpToThisVersion() {
        XCTAssertEqual(unseen(lastRun: nil, current: "1.5.0"), ["1.5.0"])
        XCTAssertEqual(unseen(lastRun: nil, current: "1.6.0"), ["1.6.0", "1.5.0"], "newest first; 1.7.0 is not running yet")
    }

    func testOnlyVersionsAfterTheLastOneThatRan() {
        XCTAssertEqual(unseen(lastRun: "1.4.1", current: "1.5.0"), ["1.5.0"])
        XCTAssertEqual(unseen(lastRun: "1.5.0", current: "1.7.0"), ["1.7.0", "1.6.0"], "a skipped version is not lost")
        XCTAssertEqual(unseen(lastRun: "1.5.0", current: "1.5.0"), [], "the second launch shows nothing")
    }

    func testAVersionWithoutAPageAddsNothing() {
        XCTAssertEqual(unseen(lastRun: "1.5.0", current: "1.5.1"), [])
        XCTAssertEqual(unseen(lastRun: "1.4.1", current: "1.5.1"), ["1.5.0"])
    }

    func testGoingBackShowsNothing() {
        XCTAssertEqual(unseen(lastRun: "1.7.0", current: "1.5.0"), [])
    }

    // MARK: R236, from Settings

    func testSettingsOpensTheNewestPageThisVersionHas() {
        XCTAssertEqual(WhatsNew.newest(releases, current: version("1.5.1"))?.version, version("1.5.0"))
        XCTAssertEqual(WhatsNew.newest(releases, current: version("1.6.0"))?.version, version("1.6.0"))
        XCTAssertNil(WhatsNew.newest(releases, current: version("1.4.1")))
    }

    func testThePagesAreListedNewestFirstAndOnce() {
        let versions = WhatsNew.pages(for: Preferences(defaults: isolatedDefaults())).map(\.version)
        XCTAssertEqual(versions, versions.sorted(by: >))
        XCTAssertEqual(Set(versions.map(\.description)).count, versions.count)
        XCTAssertTrue(versions.contains(version("1.5.0")))
    }

    // MARK: specs/polish-1.6.md R243, 1.6.0's page

    func testThe160PageIsTheLibraryAndOpensIt() {
        let pages = WhatsNew.pages(for: Preferences(defaults: isolatedDefaults()))
        XCTAssertEqual(pages.map(\.version.description).prefix(2), ["1.6.0", "1.5.0"])
        let page = pages[0]
        XCTAssertEqual(page.rows.map(\.title), ["Library", "Point again, get a version"])
        XCTAssertEqual(page.rows.map(\.symbol), ["square.stack", "hand.point.up.left"])
        XCTAssertEqual(page.rows.map(\.key), [nil, nil])
        XCTAssertEqual(page.rows[0].detail, "Every version of what you point at, by day. In the menu bar, where Before & after was.")
        XCTAssertEqual(page.rows[1].detail, "Point at the same element after a change, and it joins the earlier ones.")
        XCTAssertEqual(page.action, .library)
        XCTAssertEqual(page.action?.title, "Open Library")
    }

    // MARK: R233, 1.5.0's rows

    private func rows(_ change: (Preferences) -> Void = { _ in }) -> [WhatsNew.Row] {
        let preferences = Preferences(defaults: isolatedDefaults())
        change(preferences)
        return WhatsNew.pages(for: preferences).first { $0.version == version("1.5.0") }!.rows
    }

    private func chord(_ key: String, _ code: UInt16) -> Hotkey { .chord(keyCode: code, modifiers: [.control, .option], key: key) }

    func testTheRowsWithTheKeysLocantShips() {
        let rows = rows()
        XCTAssertEqual(rows.map(\.title), ["Annotate", "Point moved", "Cut is gone", "Pastes keep the note and the image"])
        XCTAssertEqual(rows.map(\.symbol), ["plus.bubble", "hand.point.up.left", "person.and.background.dotted", "photo.on.rectangle"])
        XCTAssertEqual(rows.map(\.key), ["⌃⌥1", "⌃⌃", nil, nil])
        XCTAssertEqual(rows[1].detail, "⌃⌥1 used to open it. Double-tap Control, or click the ball.")
        XCTAssertFalse(rows[0].detail.contains("Hold the ball"))
    }

    func testPointsRowIsOnlyForSomeoneWhoLostTheKey() {
        let recorded = rows { $0.setActionHotkey(self.chord("9", 25), for: "point") }
        XCTAssertFalse(recorded.map(\.title).contains("Point moved"), "a recorded second key stays Point's")
        let taken = rows { $0.setActionHotkey(self.chord("1", 18), for: "snap") }
        XCTAssertFalse(taken.map(\.title).contains("Point moved"), "⌃⌥1 was already Snap's")
    }

    func testAKeyClearedIn141WasNotPoints() {
        let defaults = isolatedDefaults()
        // As 1.4.1 stored a cleared second key: a departure from its default with no hotkey.
        defaults.set(try! JSONEncoder().encode(["point": Preferences.ActionHotkeySetting(hotkey: nil)]), forKey: "actionHotkeySettings")
        let rows = WhatsNew.pages(for: Preferences(defaults: defaults)).first { $0.version == version("1.5.0") }!.rows
        XCTAssertFalse(rows.map(\.title).contains("Point moved"))
    }

    func testAnnotateWithoutAKeySaysHowToStartIt() {
        let row = rows { $0.setActionHotkey(self.chord("1", 18), for: "snap") }[0]
        XCTAssertNil(row.key)
        XCTAssertTrue(row.detail.hasSuffix("Hold the ball and release left to start it."), row.detail)
    }

    func testPointsRowNamesTheUsersOwnHotkey() {
        let row = rows { $0.hotkey = .doubleTap(.option) }[1]
        XCTAssertEqual(row.key, "⌥⌥")
        XCTAssertTrue(row.detail.contains(Hotkey.doubleTap(.option).spoken), row.detail)
    }

    // MARK: R232, All changes

    func testAllChangesOpensTheChangelogOfThisVersion() {
        XCTAssertEqual(WhatsNew.changelogURL(version: version("1.5.0")).absoluteString,
                       "https://github.com/Malik1942/locant/blob/v1.5.0/CHANGELOG.md")
        XCTAssertEqual(WhatsNew.changelogURL(version: nil).absoluteString, "https://github.com/Malik1942/locant/blob/main/CHANGELOG.md")
    }

    // MARK: R235, the stored key

    func testTheLastVersionIsKeptAndNeverGoesBack() {
        let defaults = isolatedDefaults()
        let p = Preferences(defaults: defaults)
        XCTAssertNil(p.lastRunVersion)
        p.markRun(version("1.6.0"))
        p.markRun(version("1.5.0"))
        XCTAssertEqual(p.lastRunVersion, version("1.6.0"))
        XCTAssertEqual(Preferences(defaults: defaults).lastRunVersion, version("1.6.0"))
    }
}
