import SwiftUI
import XCTest
@testable import Locant

/// specs/library.md R188–R192, R202, R203.1, R208: elements and their versions, from the sidecars.
final class LibraryIndexTests: XCTestCase {
    private let paths = Paths { folder in folder == "/Users/m/site" || folder == "/Users/m/Oryne" ? "" : nil }
    private let iso = ISO8601DateFormatter()

    private func element(role: String = "button", label: String? = "Save", identifier: String? = "save", value: ElementValue? = nil,
                         dom: DOMInfo? = nil, hint: SourceHint? = nil) -> ResolvedElement {
        ResolvedElement(role: role, rawRole: "AXButton", label: label, identifier: identifier, identifierSource: .declared, value: value,
                        frame: Frame(x: 10, y: 10, w: 80, h: 30), path: [], dom: dom, sourceHint: hint)
    }

    private func source(_ id: String, at time: String, element: ResolvedElement? = nil, note: String = "make it bigger", mode: CaptureMode = .fix,
                        url: String? = nil, devServerRoot: String? = nil, app: String = "com.malikzhang.oryne",
                        iterations: [Iteration] = []) -> LibraryIndex.Source {
        var capture = Capture(
            id: id, createdAt: time, mode: mode,
            image: ImageInfo(path: "/c/locant-oryne-\(id).png", widthPt: 100, heightPt: 50, scale: 2, crop: Frame(x: 0, y: 0, w: 100, h: 50)),
            source: SourceInfo(app: AppInfo(bundleId: app, name: url == nil ? "Oryne" : "Google Chrome"), window: nil, url: url, simulator: nil,
                               projectRoot: url == nil ? "/Users/m/Oryne" : nil, devServerRoot: devServerRoot),
            element: element ?? self.element(), note: note
        )
        capture.iterations = iterations
        return LibraryIndex.Source(capture: capture, sidecar: URL(filePath: "/c/locant-oryne-\(id).json"))
    }

    private func after(_ time: String, _ n: Int, match: ElementRefinder.Handle? = .identifier, diffStat: String? = nil) -> Iteration {
        Iteration(capturedAt: time, imagePath: "/c/after-\(n).png", gitBefore: nil, gitAfter: nil, diffStat: diffStat, files: [],
                  frame: Frame(x: 10, y: 10, w: 80, h: 30), match: match, crop: Frame(x: 0, y: 0, w: 100, h: 50))
    }

    private func build(_ sources: [LibraryIndex.Source], identical: @escaping (LibraryIndex.Version, LibraryIndex.Version) -> Bool = { _, _ in false }) -> LibraryIndex {
        LibraryIndex.build(sources, paths: paths, identical: identical)
    }

    // MARK: Versions

    func testVersionsAreNumberedFromOneInTheOrderTheyWereMade() throws {
        let index = build([source("20261211-021100-aaaa", at: "2026-12-11T02:11:00-08:00", iterations: [
            after("2026-12-11T02:30:00-08:00", 1, diffStat: "3 files, +12 −4"), after("2026-12-11T03:00:00-08:00", 2),
        ])])
        let only = try XCTUnwrap(index.elements.first)
        XCTAssertEqual(only.versions.map(\.number), [1, 2, 3])
        XCTAssertEqual(only.versions.map(\.imagePath), ["/c/locant-oryne-20261211-021100-aaaa.png", "/c/after-1.png", "/c/after-2.png"])
        XCTAssertEqual(only.versions[0].kind, .capture)
        XCTAssertEqual(only.versions[1].kind, .after(0))
        XCTAssertEqual(only.versions[1].diffStat, "3 files, +12 −4")
    }

    func testAnAfterOfTheOldRuleIsLeftOut() throws {
        let index = build([source("20261211-021100-aaaa", at: "2026-12-11T02:11:00-08:00", iterations: [
            after("2026-12-11T02:30:00-08:00", 1, match: nil), after("2026-12-11T03:00:00-08:00", 2, match: .label),
        ])])
        let only = try XCTUnwrap(index.elements.first)
        XCTAssertEqual(only.versions.map(\.imagePath), ["/c/locant-oryne-20261211-021100-aaaa.png", "/c/after-2.png"])
        XCTAssertEqual(only.versions[1].kind, .after(1), "it still names its place in the sidecar")
    }

    func testPointingAgainIsAVersionUnlessThePictureIsIdentical() throws {
        let first = source("20261211-021100-aaaa", at: "2026-12-11T02:11:00-08:00", note: "bigger")
        let again = source("20261211-021700-bbbb", at: "2026-12-11T02:17:00-08:00", note: "now rounder")
        let two = try XCTUnwrap(build([first, again]).elements.first)
        XCTAssertEqual(two.versions.count, 2)
        XCTAssertEqual(two.notes.map(\.text), ["now rounder", "bigger"], "newest first")
        XCTAssertEqual(two.notes.map(\.version), [2, 1])

        let one = try XCTUnwrap(build([first, again], identical: { _, _ in true }).elements.first)
        XCTAssertEqual(one.versions.count, 1)
        XCTAssertEqual(one.notes.map(\.text), ["now rounder", "bigger"])
        XCTAssertEqual(one.notes.map(\.version), [1, 1], "its note joins the version it looks like")
    }

    func testAfterOfAnEarlierCaptureComesInTheOrderItWasMade() throws {
        let first = source("20261211-021100-aaaa", at: "2026-12-11T02:11:00-08:00", iterations: [after("2026-12-11T05:00:00-08:00", 1)])
        let again = source("20261211-040000-bbbb", at: "2026-12-11T04:00:00-08:00")
        let element = try XCTUnwrap(build([again, first]).elements.first, "the order of the folder does not matter")
        XCTAssertEqual(element.versions.map(\.imagePath), ["/c/locant-oryne-20261211-021100-aaaa.png", "/c/locant-oryne-20261211-040000-bbbb.png", "/c/after-1.png"])
        XCTAssertEqual(element.id, "20261211-021100-aaaa", "an element is named by its first capture")
    }

    func testAnEmptyNoteIsNoNote() throws {
        let element = try XCTUnwrap(build([source("20261211-021100-aaaa", at: "2026-12-11T02:11:00-08:00", note: "  ")]).elements.first)
        XCTAssertEqual(element.notes, [])
    }

    // MARK: Elements

    func testElementsComeLatestVersionFirst() {
        let index = build([
            source("20261210-090000-aaaa", at: "2026-12-10T09:00:00-08:00", element: element(identifier: "a"), iterations: [after("2026-12-12T09:00:00-08:00", 1)]),
            source("20261211-090000-bbbb", at: "2026-12-11T09:00:00-08:00", element: element(identifier: "b")),
        ])
        XCTAssertEqual(index.elements.map(\.id), ["20261210-090000-aaaa", "20261211-090000-bbbb"])
        XCTAssertEqual(index.elements[0].latest, iso.date(from: "2026-12-12T09:00:00-08:00"), "a row stands on the day of its latest version")
    }

    func testAReferenceCaptureIsNotInTheLibrary() {
        XCTAssertEqual(build([source("20261211-090000-bbbb", at: "2026-12-11T09:00:00-08:00", mode: .reference)]).elements, [])
    }

    func testNames() {
        func name(_ e: ResolvedElement, note: String = "make it bigger\nand bolder") -> String? {
            build([source("20261211-090000-bbbb", at: "2026-12-11T09:00:00-08:00", element: e, note: note)]).elements.first?.name
        }
        XCTAssertEqual(name(element(label: "Save")), "Save")
        XCTAssertEqual(name(element(label: nil, value: .string("Weeknight noodles"))), "Weeknight noodles")
        XCTAssertEqual(name(element(label: nil, identifier: "saveButton")), "saveButton")
        XCTAssertEqual(name(element(label: nil, identifier: nil)), "make it bigger", "the first line of its note")
        XCTAssertEqual(name(element(label: nil, identifier: nil), note: ""), "button")
        XCTAssertEqual(name(element(label: "Two\nlines")), "Two", "never more than one line")
    }

    func testTheNameComesFromTheLatestCapture() {
        let index = build([
            source("20261211-090000-aaaa", at: "2026-12-11T09:00:00-08:00", element: element(label: "Save")),
            source("20261211-100000-bbbb", at: "2026-12-11T10:00:00-08:00", element: element(label: "Save draft")),
        ])
        XCTAssertEqual(index.elements.map(\.name), ["Save draft"])
    }

    // MARK: Projects (R202)

    func testTheProjectOfAPage() {
        let page = "http://localhost:5173/"
        let hint = SourceHint(kind: .only, strings: ["Save"], places: [SourcePlace(file: "/Users/m/site/src/Card.tsx", lines: [4])], fileCount: 1)
        XCTAssertEqual(build([source("20261211-090000-aaaa", at: "2026-12-11T09:00:00-08:00", url: page, devServerRoot: "/Users/m/site/.claude/worktrees/x")])
            .elements.first?.project, "site", "the dev server's folder, read through its worktree")
        XCTAssertEqual(build([source("20261211-090000-aaaa", at: "2026-12-11T09:00:00-08:00", element: element(hint: hint), url: page)])
            .elements.first?.project, "site", "the repository of the hint's file")
        let borrowed = build([
            source("20261211-090000-aaaa", at: "2026-12-11T09:00:00-08:00", element: element(identifier: "a"), url: page, devServerRoot: "/Users/m/site"),
            source("20261211-100000-bbbb", at: "2026-12-11T10:00:00-08:00", element: element(identifier: "b"), url: "http://localhost:5173/about"),
        ])
        XCTAssertEqual(borrowed.elements.map(\.project), ["site", "site"], "another capture from the same host and port")
        XCTAssertEqual(build([source("20261211-090000-aaaa", at: "2026-12-11T09:00:00-08:00", url: "http://localhost:3000/")]).elements.first?.project,
                       "localhost:3000")
    }

    // R202: most projects run on 5173 or 3000, so a capture borrows the project of the one nearest in time on its port,
    // not the newest: the newest took every older capture there (Dec 21).
    func testAPageBorrowsTheProjectNearestInTimeOnItsPort() {
        let index = build([
            source("20261201-090000-aaaa", at: "2026-12-01T09:00:00-08:00", element: element(identifier: "a"), url: "http://localhost:5173/"),
            source("20261202-090000-bbbb", at: "2026-12-02T09:00:00-08:00", element: element(identifier: "b"), url: "http://localhost:5173/",
                   devServerRoot: "/Users/m/portfolio"),
            source("20261219-090000-cccc", at: "2026-12-19T09:00:00-08:00", element: element(identifier: "c"), url: "http://localhost:5173/"),
            source("20261220-090000-dddd", at: "2026-12-20T09:00:00-08:00", element: element(identifier: "d"), url: "http://localhost:5173/",
                   devServerRoot: "/Users/m/tearsheet"),
        ])
        XCTAssertEqual(index.elements.map(\.project), ["tearsheet", "tearsheet", "portfolio", "portfolio"])
    }

    /// R192: the page says where the element is from, and what that is.
    func testWhereAnElementIsFrom() throws {
        func from(_ source: LibraryIndex.Source) throws -> [String] {
            let element = try XCTUnwrap(build([source]).elements.first)
            return [element.pageTitle, element.page]
        }
        let time = "2026-12-11T09:00:00-08:00"
        XCTAssertEqual(try from(source("20261211-090000-aaaa", at: time, url: "http://localhost:5173/settings")), ["Page", "localhost:5173/settings"])
        XCTAssertEqual(try from(source("20261211-090000-aaaa", at: time)), ["App", "Oryne"])
        var simulator = source("20261211-090000-aaaa", at: time)
        simulator.capture.source.simulator = SimulatorInfo(device: "iPhone 17 Pro", appBundleId: "com.malikzhang.oryne")
        XCTAssertEqual(try from(simulator), ["Simulator", "iPhone 17 Pro"])
    }

    func testTheProjectOfAnApp() {
        XCTAssertEqual(build([source("20261211-090000-aaaa", at: "2026-12-11T09:00:00-08:00")]).elements.first?.project, "Oryne")
    }

    func testOnePageInTwoBrowsersIsOneElement() {
        let dom = DOMInfo(id: "save", classes: [])
        let index = build([
            source("20261211-090000-aaaa", at: "2026-12-11T09:00:00-08:00", element: element(identifier: nil, dom: dom), url: "http://localhost:5173/",
                   devServerRoot: "/Users/m/site", app: "com.google.Chrome"),
            source("20261211-100000-bbbb", at: "2026-12-11T10:00:00-08:00", element: element(identifier: nil, dom: dom), url: "http://localhost:5174/",
                   devServerRoot: "/Users/m/site", app: "company.thebrowser.dia"),
        ])
        XCTAssertEqual(index.elements.count, 1)
        XCTAssertEqual(index.elements.first?.page, "localhost:5174/", "the page of its latest capture")
    }

    // MARK: Search (R191)

    func testSearchMatchesNamesNotesPagesAndSourceFiles() throws {
        let hint = SourceHint(kind: .only, strings: ["Save"], places: [SourcePlace(file: "Oryne/Views/Bar.swift", lines: [18])], fileCount: 1)
        let element = try XCTUnwrap(build([source("20261211-090000-aaaa", at: "2026-12-11T09:00:00-08:00", element: element(hint: hint), note: "rounder corners")]).elements.first)
        XCTAssertEqual(element.sourceLine, "Bar.swift:18")
        for query in ["save", "ROUNDER", "bar.swift", "oryne"] { XCTAssertTrue(element.matches(query), query) }
        XCTAssertFalse(element.matches("noodles"))
        XCTAssertTrue(element.matches("  "), "an empty search keeps everything")
    }

    /// The words of a search were one phrase in one place: a project with a word of a note, or two words apart in a note, found
    /// nothing (Dec 28, 2026).
    func testASearchFindsItsWordsWhereverTheyStand() throws {
        let element = try XCTUnwrap(build([source("20261211-090000-aaaa", at: "2026-12-11T09:00:00-08:00", note: "make the corners rounder")]).elements.first)
        for query in ["make rounder", "ROUNDER  corners", "oryne corners", " rounder save "] { XCTAssertTrue(element.matches(query), query) }
        XCTAssertFalse(element.matches("rounder noodles"), "every word counts")
    }

    // MARK: The list (R189, R191)

    private var pacific: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        return calendar
    }

    private func date(_ text: String) -> Date { iso.date(from: text)! }

    /// Three elements: two versions on Dec 11, one version on Dec 11 (both Oryne), two versions ending Dec 9 (a page).
    private var threeElements: LibraryIndex {
        build([
            source("20261123-042900-aaaa", at: "2026-11-23T04:29:00-08:00", element: element(label: "Malik Zhang", identifier: "name"),
                   iterations: [after("2026-12-11T02:11:00-08:00", 1)]),
            source("20261211-030000-bbbb", at: "2026-12-11T03:00:00-08:00", element: element(label: "Projects", identifier: "projects")),
            source("20261209-090000-cccc", at: "2026-12-09T09:00:00-08:00", element: element(label: "Resurfacing", identifier: "resurfacing"),
                   url: "http://localhost:5180/", app: "com.google.Chrome", iterations: [after("2026-12-09T09:30:00-08:00", 2)]),
        ])
    }

    func testADayHoldsTheElementsWhoseLatestVersionIsOnIt() {
        let days = threeElements.days(project: nil, query: "", calendar: pacific)
        XCTAssertEqual(days.map(\.date), [date("2026-12-11T00:00:00-08:00"), date("2026-12-09T00:00:00-08:00")])
        XCTAssertEqual(days[0].rows.map(\.name), ["Malik Zhang"], "a row is an element with versions")
        XCTAssertEqual(days[0].singles.map(\.name), ["Projects"], "one version shares the line after the rows")
        XCTAssertEqual(days[1].rows.map(\.name), ["Resurfacing"])
        XCTAssertEqual(days[0].count, 2)
    }

    func testWhatDoesNotMatchLeavesAndTakesAnEmptyDayWithIt() {
        let index = threeElements
        XCTAssertEqual(index.days(project: nil, query: "resurf", calendar: pacific).map(\.count), [1])
        XCTAssertEqual(index.days(project: "Oryne", query: "", calendar: pacific).map(\.count), [2])
        XCTAssertEqual(index.days(project: "Oryne", query: "resurf", calendar: pacific).count, 0)
    }

    func testTheListOrderIsDayByDayRowsThenSingles() {
        let index = threeElements
        let order = index.ordered(project: nil, query: "", calendar: pacific).map(\.name)
        XCTAssertEqual(order, ["Malik Zhang", "Projects", "Resurfacing"])
        let ids = order.map { name in index.elements.first { $0.name == name }!.id }
        func place(_ id: String, project: String? = nil, query: String = "") -> LibraryIndex.Place? {
            index.place(of: id, project: project, query: query, calendar: pacific)
        }
        XCTAssertEqual(place(ids[0]), .init(number: 1, count: 3, previous: nil, next: ids[1]))
        XCTAssertEqual(place(ids[1]), .init(number: 2, count: 3, previous: ids[0], next: ids[2]))
        XCTAssertEqual(place(ids[2]), .init(number: 3, count: 3, previous: ids[1], next: nil))
        XCTAssertEqual(place(ids[2], query: "resurf"), .init(number: 1, count: 1, previous: nil, next: nil), "among those that match")
        XCTAssertNil(place(ids[0], query: "resurf"), "one the list does not show has no place in it")
        XCTAssertEqual(LibraryText.place(2, of: 3), "Element 2 of 3")
    }

    func testProjectsPastTheFourthGoInAMenu() {
        let names = ["a", "b", "c", "d", "e", "f"]
        let index = build(names.enumerated().map { i, name in
            source("2026121\(i)-090000-aaaa", at: "2026-12-1\(i)T09:00:00-08:00", element: element(label: name, identifier: name),
                   url: "http://localhost:300\(i)/", app: "com.google.Chrome")
        })
        let filters = index.projectFilters()
        XCTAssertEqual(filters.shown, ["localhost:3005", "localhost:3004", "localhost:3003", "localhost:3002"], "by latest version")
        XCTAssertEqual(filters.more, ["localhost:3001", "localhost:3000"])
    }

    /// R191: a port no project is known for says little, so it does not take a named project's place.
    func testAPortWithNoProjectGoesInTheMenuAfterTheNamedOnes() {
        func page(_ day: Int, _ port: Int, root: String? = nil) -> LibraryIndex.Source {
            source("202612\(day)-090000-aaaa", at: "2026-12-\(day)T09:00:00-08:00", element: element(label: "\(port)", identifier: "\(port)"),
                   url: "http://localhost:\(port)/", devServerRoot: root, app: "com.google.Chrome")
        }
        let index = build([page(20, 5190), page(19, 5173, root: "/Users/m/site"), page(18, 8766),
                           source("20261217-090000-aaaa", at: "2026-12-17T09:00:00-08:00")])
        XCTAssertEqual(index.projects, ["localhost:5190", "site", "localhost:8766", "Oryne"], "by latest version")
        XCTAssertEqual(index.projectFilters().shown, ["site", "Oryne"])
        XCTAssertEqual(index.projectFilters().more, ["localhost:5190", "localhost:8766"])
        XCTAssertEqual(index.projectFilters(1).shown, ["site"], "a narrow window shows fewer")
        XCTAssertEqual(index.projectFilters(1).more, ["Oryne", "localhost:5190", "localhost:8766"])
        XCTAssertEqual(index.projectFilters(0).shown, [])
    }

    func testDayTitles() {
        let now = date("2026-12-20T15:00:00-08:00")
        XCTAssertEqual(LibraryText.day(date("2026-12-20T00:00:00-08:00"), now: now, calendar: pacific), "Today")
        XCTAssertEqual(LibraryText.day(date("2026-12-19T00:00:00-08:00"), now: now, calendar: pacific), "Yesterday")
        XCTAssertEqual(LibraryText.day(date("2026-12-11T00:00:00-08:00"), now: now, calendar: pacific), "Dec 11")
        XCTAssertEqual(LibraryText.day(date("2025-12-11T00:00:00-08:00"), now: now, calendar: pacific), "Dec 11, 2025")
        XCTAssertEqual(LibraryText.elements(1), "1 element")
        XCTAssertEqual(LibraryText.elements(9), "9 elements")
        XCTAssertEqual(LibraryText.singles(8), "8 with one version")
    }

    private let twelve = Locale(identifier: "en_US"), twentyFour = Locale(identifier: "en_GB")

    func testAVersionFromAnotherDayCarriesItsDate() {
        let rowDay = date("2026-12-11T00:00:00-08:00"), now = date("2026-12-27T12:00:00-08:00")
        XCTAssertEqual(LibraryText.time(date("2026-11-23T04:29:00-08:00"), rowDay: rowDay, now: now, calendar: pacific, locale: twentyFour), "Nov 23, 04:29")
        XCTAssertEqual(LibraryText.time(date("2026-12-11T01:22:00-08:00"), rowDay: rowDay, now: now, calendar: pacific, locale: twentyFour), "01:22")
        XCTAssertEqual(LibraryText.date(date("2026-12-11T02:11:00-08:00"), now: now, calendar: pacific, locale: twentyFour), "Dec 11, 02:11")
    }

    /// R189: times follow the Mac's 12 or 24-hour setting; the words around them stay English.
    func testTimesFollowTheMacsHours() {
        let rowDay = date("2026-12-11T00:00:00-08:00"), now = date("2026-12-27T12:00:00-08:00"), night = date("2026-12-11T22:19:00-08:00")
        XCTAssertEqual(LibraryText.time(night, rowDay: rowDay, now: now, calendar: pacific, locale: twelve), "10:19 PM")
        XCTAssertEqual(LibraryText.date(night, now: now, calendar: pacific, locale: twelve), "Dec 11, 10:19 PM")
        XCTAssertEqual(LibraryText.date(night, now: now, calendar: pacific, locale: twentyFour), "Dec 11, 22:19")
        XCTAssertEqual(LibraryText.date(night, now: now, calendar: pacific, locale: Locale(identifier: "zh_CN")), "Dec 11, 22:19")
    }

    /// R189: in January, last month's versions say which year they are from, as the days do.
    func testADateFromAnotherYearSaysWhich() {
        let now = date("2027-01-11T09:00:00-08:00"), old = date("2026-12-23T22:19:00-08:00")
        XCTAssertEqual(LibraryText.date(old, now: now, calendar: pacific, locale: twelve), "Dec 23, 2026, 10:19 PM")
        XCTAssertEqual(LibraryText.time(old, rowDay: date("2027-01-10T00:00:00-08:00"), now: now, calendar: pacific, locale: twelve), "Dec 23, 2026, 10:19 PM")
        XCTAssertEqual(LibraryText.date(date("2027-01-02T08:05:00-08:00"), now: now, calendar: pacific, locale: twelve), "Jan 2, 8:05 AM")
    }

    func testVoiceOverReadsAVersion() {
        let made = date("2026-12-11T02:11:00-08:00")
        XCTAssertEqual(LibraryText.spoken(name: "Malik Zhang", number: 5, of: 6, date: made, now: date("2026-12-27T12:00:00-08:00"), calendar: pacific, locale: twentyFour),
                       "Malik Zhang, version 5 of 6, December 11, 02:11")
        XCTAssertEqual(LibraryText.spoken(name: "Malik Zhang", number: 5, of: 6, date: made, now: date("2027-01-11T12:00:00-08:00"), calendar: pacific, locale: twelve),
                       "Malik Zhang, version 5 of 6, December 11, 2026, 2:11 AM")
    }

    // MARK: Notes in the list (R262)

    func testARowShowsItsLatestNoteOnOneLine() throws {
        let twice = [source("20261211-090000-aaaa", at: "2026-12-11T09:00:00-08:00", note: "rounder corners"),
                     source("20261211-100000-bbbb", at: "2026-12-11T10:00:00-08:00", note: "2 options:\n\n  1. a card\r\n2. a row\n")]
        XCTAssertEqual(LibraryText.note(of: try XCTUnwrap(build(twice).elements.first)), "2 options: 1. a card 2. a row")
        // The latest capture had no note: the one before it still says something.
        let quiet = [twice[0], source("20261211-100000-bbbb", at: "2026-12-11T10:00:00-08:00", note: "")]
        XCTAssertEqual(LibraryText.note(of: try XCTUnwrap(build(quiet).elements.first)), "rounder corners")
        let none = try XCTUnwrap(build([source("20261211-090000-aaaa", at: "2026-12-11T09:00:00-08:00", note: " ")]).elements.first)
        XCTAssertNil(LibraryText.note(of: none))
    }

    func testANoteThatIsTheNameIsNotRepeated() throws {
        let bare = element(label: nil, identifier: nil)
        let named = try XCTUnwrap(build([source("20261211-090000-aaaa", at: "2026-12-11T09:00:00-08:00", element: bare, note: "delete this")]).elements.first)
        XCTAssertEqual(named.name, "delete this")
        XCTAssertNil(LibraryText.note(of: named))
    }

    func testARowLeadsWithTheNoteAndTheNameStandsUnderIt() throws {
        func heading(_ element: ResolvedElement, note: String) throws -> (lead: String, name: String?) {
            let sources = [source("20261211-090000-aaaa", at: "2026-12-11T09:00:00-08:00", element: element, note: note)]
            return LibraryText.heading(of: try XCTUnwrap(build(sources).elements.first))
        }
        let noted = try heading(self.element(), note: "rounder\ncorners")
        XCTAssertEqual(noted.lead, "rounder corners")
        XCTAssertEqual(noted.name, "Save")
        let quiet = try heading(self.element(), note: "")
        XCTAssertEqual(quiet.lead, "Save", "with no note, the name leads")
        XCTAssertNil(quiet.name)
        let named = try heading(self.element(label: nil, identifier: nil), note: "delete this")
        XCTAssertEqual(named.lead, "delete this")
        XCTAssertNil(named.name, "a note that is the name is not repeated")
    }

    /// The count is smaller than a note. The line must stay as tall, or everything below it moves under the pointer.
    @MainActor
    func testTheLineOfSinglesIsAsTallWithACountAsWithANote() throws {
        func height(_ note: String?, count: Int? = 8) throws -> CGFloat {
            let pointed = try note.map { note in
                try XCTUnwrap(build([source("20261211-090000-aaaa", at: "2026-12-11T09:00:00-08:00", note: note)]).elements.first)
            }
            return NSHostingView(rootView: SinglesText(count: count, pointed: pointed).fixedSize()).fittingSize.height
        }
        let count = try height(nil)
        XCTAssertGreaterThan(count, 0)
        XCTAssertEqual(try height("rounder corners"), count)
        XCTAssertEqual(try height("这两个数字还是很confusing，简化"), count)
        XCTAssertEqual(try height(nil, count: nil), count, "nor when the count is not repeated")
    }

    /// R263: a new note under the pointer lays out nothing around it. It once laid out its line and the list around the line,
    /// about 20 ms each time, while the list scrolled (Dec 27, 2026).
    @MainActor
    func testANewNoteLaysOutNothingAroundIt() throws {
        let element = try XCTUnwrap(build([source("20261211-090000-aaaa", at: "2026-12-11T09:00:00-08:00", note: "rounder corners")]).elements.first)
        let pointer = ListPointer(), last = LastPointed(), measured = Measured.Count()
        let host = NSHostingView(rootView: Measured(count: measured) {
            SinglesNote(singles: [element], count: 8, pointer: pointer, last: last)
        }.frame(width: 400, height: 60))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 60), styleMask: .borderless, backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentView = host
        func settle() {
            for _ in 0..<5 {
                RunLoop.main.run(until: .now + 0.02)
                host.layoutSubtreeIfNeeded()
            }
        }
        settle()
        XCTAssertGreaterThan(measured.times, 0)
        measured.times = 0
        settle()
        XCTAssertEqual(measured.times, 0, "at rest it lays out nothing")
        pointer.enter(element.versions[0].id)
        settle()
        XCTAssertEqual(last.element, element.id, "the note is the one pointed at")
        XCTAssertEqual(measured.times, 0)
    }

    /// Lays its one view out and counts how often it is asked to.
    private struct Measured: Layout {
        final class Count: @unchecked Sendable { var times = 0 }
        let count: Count

        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
            count.times += 1
            return subviews[0].sizeThatFits(proposal)
        }

        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
            count.times += 1
            subviews[0].place(at: bounds.origin, proposal: proposal)
        }
    }

    func testTheLineOfSinglesSaysTheNoteOfTheOnePointedAt() throws {
        let noted = try XCTUnwrap(build([source("20261211-090000-aaaa", at: "2026-12-11T09:00:00-08:00", note: "rounder\ncorners")]).elements.first)
        let bare = try XCTUnwrap(build([source("20261211-090000-aaaa", at: "2026-12-11T09:00:00-08:00", note: "")]).elements.first)
        XCTAssertEqual(LibraryText.singles(8, pointed: nil), "8 with one version")
        XCTAssertEqual(LibraryText.singles(8, pointed: noted), "rounder corners")
        XCTAssertEqual(LibraryText.singles(8, pointed: bare), "Save", "with no note, its name")
        // R189: on a day with nothing else the rail has said the count.
        XCTAssertEqual(LibraryText.singles(nil, pointed: nil), "")
        XCTAssertEqual(LibraryText.singles(nil, pointed: noted), "rounder corners")
    }

    /// The count or note is the last item. What it says must not move anything.
    @MainActor
    func testTheLineOfSinglesDoesNotMoveWithItsText() {
        let flow = Flow(spacing: 10, tailSpacing: 20, tailMinimum: 240)
        let picture = CGSize(width: 66, height: 42)
        func places(_ count: Int, tail: CGFloat, width: CGFloat = 1016) -> [CGRect] {
            flow.places(Array(repeating: picture, count: count) + [CGSize(width: tail, height: 16)], width: width)
        }
        let short = places(4, tail: 120), long = places(4, tail: 5000)
        XCTAssertEqual(short, long)
        XCTAssertEqual(short[1], CGRect(x: 76, y: 0, width: 66, height: 42))
        XCTAssertEqual(short[4], CGRect(x: 314, y: 13, width: 702, height: 16), "what is left of the line, level with the pictures' middle")
        // 11 pictures leave 170 pt: the text gets a line of its own.
        XCTAssertEqual(places(11, tail: 120)[11], CGRect(x: 0, y: 52, width: 1016, height: 16))
        XCTAssertEqual(places(11, tail: 5000), places(11, tail: 120))
        // The pictures wrap, and the text follows the last line of them.
        let wrapped = places(15, tail: 120)
        XCTAssertEqual(wrapped[13].origin, CGPoint(x: 0, y: 52))
        XCTAssertEqual(wrapped[15], CGRect(x: 162, y: 65, width: 854, height: 16))
        // A window too narrow for 240 pt still gives the text a line.
        XCTAssertEqual(places(1, tail: 120, width: 200)[1], CGRect(x: 0, y: 52, width: 200, height: 16))
        XCTAssertEqual(places(2, tail: 120, width: .infinity)[2].width, 120, "asked for its ideal size, it is its text's")
    }

    // MARK: The element page (R192)

    func testTheOneBeforeIsComparedUntilAnotherIsChosen() {
        var pick = LibraryIndex.Pick(picked: 5, count: 6)
        XCTAssertEqual(pick.compared, 4)
        pick.move(by: 1)
        XCTAssertEqual(pick.picked, 6)
        XCTAssertEqual(pick.compared, 5, "it follows the picked one")
        pick.compare(2)
        pick.move(by: -1)
        XCTAssertEqual(pick.picked, 5)
        XCTAssertEqual(pick.compared, 2, "a chosen one stays")
        pick.move(by: 9)
        XCTAssertEqual(pick.picked, 6, "the strip ends")
        XCTAssertNil(LibraryIndex.Pick(picked: 1, count: 1).compared, "one version alone")
    }

    /// The first has none before it, so it is compared with the second. It stays on the left: ← from the second moves the blue
    /// and leaves both pictures where they are.
    func testTheFirstIsComparedWithTheSecondAndStaysOnTheLeft() {
        var pick = LibraryIndex.Pick(picked: 2, count: 4)
        XCTAssertEqual(pick.sides, [1, 2])
        pick.move(by: -1)
        XCTAssertEqual(pick.picked, 1)
        XCTAssertEqual(pick.compared, 2)
        XCTAssertEqual(pick.sides, [1, 2])
        pick.compare(4)
        XCTAssertEqual(pick.sides, [1, 4])
        pick.pick(3)
        XCTAssertEqual(pick.sides, [2, 3])
        XCTAssertEqual(LibraryIndex.Pick(picked: 1, count: 1).sides, [1])
    }

    func testPickingTheComparedOneSwapsNothingAway() {
        var pick = LibraryIndex.Pick(picked: 5, count: 6)
        pick.pick(4)
        XCTAssertEqual(pick.picked, 4)
        XCTAssertEqual(pick.compared, 3)
        pick.compare(4)
        XCTAssertEqual(pick.compared, 3, "a version is never compared with itself")
    }

    /// R192: the side you click is the one that moves, and the other stays: the right one, blue, until you click the left.
    func testTheSideYouClickIsTheOneThatMoves() {
        var pick = LibraryIndex.Pick(picked: 3, count: 4)
        XCTAssertEqual(pick.selected, 3)
        pick.select(2)
        XCTAssertEqual(pick.selected, 2)
        pick.move(by: -1)
        XCTAssertEqual(pick.sides, [1, 3])
        pick.move(by: -1)
        XCTAssertEqual(pick.sides, [1, 3], "it stops at the first")
        pick.move(by: 1)
        XCTAssertEqual(pick.sides, [2, 3])
        pick.move(by: 1)
        XCTAssertEqual(pick.sides, [4, 3], "past the one it is compared with, and still on the left")
        pick.move(by: 1)
        XCTAssertEqual(pick.sides, [4, 3], "and at the last")
        XCTAssertEqual(pick.selected, 4)
        pick.move(by: -1)
        pick.select(3)
        pick.move(by: 1)
        XCTAssertEqual(pick.sides, [2, 4], "the right one moves, and the left one stays")
    }

    /// R192: a click in the strip goes to the side you clicked last, and one on the blue version goes back to the right side.
    func testAClickInTheStripGoesToTheSideYouClicked() {
        var pick = LibraryIndex.Pick(picked: 4, count: 4)
        pick.select(3)
        pick.pick(1)
        XCTAssertEqual(pick.sides, [1, 4])
        XCTAssertEqual(pick.selected, 1)
        pick.pick(4)
        XCTAssertEqual(pick.sides, [1, 4])
        XCTAssertEqual(pick.selected, 4)
        pick.pick(3)
        XCTAssertEqual(pick.sides, [2, 3], "as before on the right side")
    }

    /// Of two versions there is no other to put on the left: the arrows and ⌫ are the picked one's, also with the other one
    /// shown in Flip.
    func testOfTwoVersionsThePickedOneMoves() {
        var pick = LibraryIndex.Pick(picked: 2, count: 2)
        pick.select(1)
        XCTAssertEqual(pick.side, .compared, "Flip shows it")
        XCTAssertFalse(pick.movesCompared)
        XCTAssertEqual(pick.selected, 2)
        pick.move(by: -1)
        XCTAssertEqual(pick.picked, 1)
        XCTAssertEqual(pick.side, .picked)
        pick.select(2)
        pick.pick(2)
        XCTAssertEqual(pick.picked, 2)
        XCTAssertEqual(pick.side, .picked)
    }

    /// R192: after the folder is read again the comparison is of the same pictures, whatever their numbers are now.
    func testAComparisonIsOfPicturesNotOfNumbers() {
        func versions(_ pictures: String) -> [LibraryIndex.Version] {
            pictures.enumerated().map { index, name in
                LibraryIndex.Version(id: "\(index)", number: index + 1, date: .now, imagePath: "/\(name).png", crop: nil, frame: nil, scale: 2,
                                     captureID: "c", sidecar: URL(filePath: "/c.json"), kind: .capture, diffStat: nil, files: [])
            }
        }
        /// The two on the stage, then the picked one, then the side the arrows move.
        func kept(_ picked: Int, _ compared: Int?, of old: String, in new: String) -> String {
            var pick = LibraryIndex.Pick(picked: picked, count: old.count)
            if let compared { pick.compare(compared); pick.select(compared) }
            let now = pick.kept(from: versions(old), to: versions(new)), names = new.map(String.init)
            return now.sides.map { names[$0 - 1] }.joined() + " " + names[now.picked - 1] + (now.movesCompared ? " compared" : " picked")
        }
        XCTAssertEqual(kept(4, 2, of: "abcde", in: "abcde"), "bd d compared")
        XCTAssertEqual(kept(4, 2, of: "abcde", in: "abcdef"), "bd d compared", "a new one")
        XCTAssertEqual(kept(4, 2, of: "abcde", in: "bcde"), "bd d compared", "one before both left")
        XCTAssertEqual(kept(4, 2, of: "abcde", in: "acde"), "cd d compared", "the compared one left: the one before the picked one, as at first")
        XCTAssertEqual(kept(4, 2, of: "abcde", in: "abce"), "be e compared", "the picked one left: the one after it")
        XCTAssertEqual(kept(5, 2, of: "abcde", in: "abcd"), "bd d compared", "or the last")
        XCTAssertEqual(kept(3, nil, of: "abcdef", in: "def"), "de d picked", "a capture left with the versions saved from it")
        XCTAssertEqual(kept(4, 2, of: "abcde", in: "d"), "d d picked")
        XCTAssertEqual(kept(3, nil, of: "abc", in: "abcd"), "bc c picked", "none was chosen, so it is the one before still")
    }

    /// R192: the stage reads ahead what one key would bring: → and ←, then D and A.
    func testThePicturesOneKeyAwayAreReadAhead() throws {
        // Newest first: "a" with one version, "b" with four, "c" with three.
        func element(_ name: String, _ count: Int, _ day: Int) -> [LibraryIndex.Source] {
            [source("202612\(day)-090000-\(name)", at: "2026-12-\(day)T09:00:00-08:00", element: self.element(label: name, identifier: name),
                    iterations: (1..<max(count, 1)).map { n in
                        Iteration(capturedAt: "2026-12-\(day)T1\(n):00:00-08:00", imagePath: "/c/\(name)\(n + 1).png", gitBefore: nil, gitAfter: nil, diffStat: nil, files: [],
                                  frame: Frame(x: 10, y: 10, w: 80, h: 30), match: .identifier, crop: Frame(x: 0, y: 0, w: 100, h: 50))
                    })]
        }
        let index = build(element("a", 1, 13) + element("b", 4, 12) + element("c", 3, 11))
        XCTAssertEqual(index.elements.map(\.versions.count), [1, 4, 3])
        func ahead(_ at: Int, _ pick: LibraryIndex.Pick) -> [String] {
            let element = index.elements[at]
            return index.ahead(of: element, pick: pick, place: index.place(of: element.id, project: nil, query: ""))
                .map { version in version.kind == .capture ? "\(version.captureID.last!)1" : String(version.imagePath.dropFirst(3).dropLast(4)) }
        }
        var middle = LibraryIndex.Pick(picked: 3, count: 4)
        XCTAssertEqual(ahead(1, middle), ["b3", "b4", "b1", "b2", "c1", "c2", "a1", "c2", "c3"], "→, ←, → past its last, ← past its first, D")
        middle.select(2)
        XCTAssertEqual(Array(ahead(1, middle).prefix(4)), ["b4", "b3", "b1", "b3"], "the arrows move the compared one")
        XCTAssertEqual(ahead(0, LibraryIndex.Pick(picked: 1, count: 1)), ["a1", "a1", "b1", "b2", "b3", "b4"], "none before the first")
        XCTAssertEqual(ahead(2, LibraryIndex.Pick(picked: 3, count: 3)), ["c2", "c3", "c1", "c2", "b3", "b4"], "or after the last")
    }

    /// R192: with one version the page says each thing once.
    func testOneVersionSaysEachThingOnce() throws {
        let label = element(), bare = element(label: nil, identifier: nil)
        func facts(_ sources: [LibraryIndex.Source], joined: Bool = false) throws -> LibraryIndex.Facts {
            LibraryIndex.Facts(try XCTUnwrap(build(sources, identical: { _, _ in joined }).elements.first))
        }
        let nine = source("20261211-090000-aaaa", at: "2026-12-11T09:00:00-08:00", element: label, note: "rounder corners")
        let ten = source("20261211-100000-bbbb", at: "2026-12-11T10:00:00-08:00", element: label, note: "a card")

        let one = try facts([nine])
        XCTAssertFalse(one.versions, "no count, First, Latest, or strip")
        XCTAssertTrue(one.name)
        XCTAssertFalse(one.noteDates, "the stage has said when")

        let two = try facts([nine, ten])
        XCTAssertTrue(two.versions)
        XCTAssertTrue(two.name)
        XCTAssertTrue(two.noteDates)

        // The name is the note's first line: the note says it, whole.
        let said = try facts([source("20261211-090000-aaaa", at: "2026-12-11T09:00:00-08:00", element: bare, note: "\n delete this\nand that")])
        XCTAssertFalse(said.name)
        let twice = try facts([source("20261211-090000-aaaa", at: "2026-12-11T09:00:00-08:00", element: bare, note: "delete this")]
            + [source("20261212-090000-bbbb", at: "2026-12-12T09:00:00-08:00", element: label, note: "delete this")])
        XCTAssertTrue(twice.name)

        // A note that joined the version later (R203.1) keeps its date, and with it the others.
        XCTAssertTrue(try facts([nine, ten], joined: true).noteDates)
        let quiet = source("20261211-090000-aaaa", at: "2026-12-11T09:00:00-08:00", element: label, note: "")
        XCTAssertTrue(try facts([quiet, ten], joined: true).noteDates)
    }

    /// R193: Export asks what to save only when this comparison is not every version already.
    func testExportOffersAChoiceOnlyWhenThereIsOne() {
        XCTAssertTrue(LibraryIndex.Pick(picked: 1, count: 1).showsAll)
        XCTAssertTrue(LibraryIndex.Pick(picked: 2, count: 2).showsAll)
        XCTAssertFalse(LibraryIndex.Pick(picked: 3, count: 3).showsAll)
    }

    /// R192: a picture fills the stage only as far as it stays sharp: one screen pixel for each of its own. A capture made on
    /// a screen with fewer pixels is not made smaller than it was there.
    func testAPictureIsNotDrawnPastItsOwnPixels() {
        let stage = CGSize(width: 824, height: 632)
        func scale(_ size: CGSize, pixelsPerPoint: CGFloat, display: CGFloat) -> CGFloat {
            let version = pictured(size, element: nil, scale: pixelsPerPoint)
            return LibraryIndex.stageScale([(version, CGSize(width: size.width * pixelsPerPoint, height: size.height * pixelsPerPoint))],
                                           cell: size, in: stage, display: display)
        }
        XCTAssertEqual(scale(CGSize(width: 200, height: 40), pixelsPerPoint: 2, display: 2), 1, "a small one at its own size")
        XCTAssertEqual(scale(CGSize(width: 200, height: 40), pixelsPerPoint: 2, display: 1), 2, "on a screen with half the pixels, all of its own")
        XCTAssertEqual(scale(CGSize(width: 200, height: 40), pixelsPerPoint: 1, display: 2), 1)
        XCTAssertEqual(scale(CGSize(width: 1648, height: 400), pixelsPerPoint: 2, display: 2), 0.5, "a large one still fits")
        // Two versions share one scale: the one with fewer pixels sets it.
        let fine = pictured(CGSize(width: 200, height: 40), element: nil), coarse = pictured(CGSize(width: 200, height: 40), element: nil, scale: 1)
        XCTAssertEqual(LibraryIndex.stageScale([(fine, CGSize(width: 400, height: 80)), (coarse, CGSize(width: 200, height: 40))],
                                               cell: CGSize(width: 200, height: 40), in: stage, display: 1), 1)
    }

    /// R196.3: a version's number has one color everywhere on its page: blue when it is the picked one, gray when it is the one
    /// compared with. Beside a note the compared one's was in the ink.
    @MainActor
    func testANumberHasOneColorEverywhere() {
        let blue = LibraryTokens.blue, gray = LibraryTokens.secondary, ink = LibraryTokens.ink
        XCTAssertEqual((1...5).map { LibraryIndex.Pick(picked: 4, count: 5).color(of: $0) }, [ink, ink, gray, blue, ink])
        XCTAssertEqual((1...2).map { LibraryIndex.Pick(picked: 1, count: 2).color(of: $0) }, [blue, gray])
    }

    /// R192: a zoom keeps what is in the middle there, or what is under the fingers of a pinch, as far as the picture goes.
    func testAZoomKeepsWhatIsUnderThePoint() {
        let room = CGSize(width: 800, height: 500)
        func fit(_ zoom: CGFloat) -> LibraryIndex.Fit {
            LibraryIndex.Fit(cell: CGSize(width: 600 * zoom, height: 300 * zoom), in: room)
        }
        func zoomed(_ place: CGPoint, _ from: CGFloat, _ to: CGFloat, around point: CGPoint = .zero) -> CGPoint {
            let place = fit(to).scrolled(from: fit(from), at: place, around: point)
            return CGPoint(x: place.x.rounded(), y: place.y.rounded())
        }
        XCTAssertEqual(fit(1).view, CGSize(width: 600, height: 300), "it all shows")
        XCTAssertEqual(fit(2).view, room)
        let odd = LibraryIndex.Fit(cell: CGSize(width: 361.6, height: 500.0000001), in: room)
        XCTAssertEqual(odd.view, CGSize(width: 362, height: 500), "in whole points, and all of it shows")
        XCTAssertEqual(odd.hidden, .zero)
        XCTAssertEqual(zoomed(.zero, 1, 2), CGPoint(x: 200, y: 50), "the middle, from a picture that fitted")
        XCTAssertEqual(zoomed(CGPoint(x: 200, y: 50), 2, 4), CGPoint(x: 800, y: 350))
        XCTAssertEqual(zoomed(CGPoint(x: 100, y: 20), 2, 4), CGPoint(x: 600, y: 290), "the middle of what shows, not of the picture")
        XCTAssertEqual(zoomed(CGPoint(x: 600, y: 290), 4, 2), CGPoint(x: 100, y: 20), "and back")
        // Fingers 200 pt left of the middle and 100 pt below it.
        let fingers = CGPoint(x: -200, y: 100), pinched = zoomed(CGPoint(x: 200, y: 50), 2, 3, around: fingers)
        XCTAssertEqual((pinched.x + 200) / 1800, (200 + 200) / 1200, accuracy: 0.001)
        XCTAssertEqual((pinched.y + 350) / 900, (50 + 350) / 600, accuracy: 0.001)
        XCTAssertEqual(zoomed(CGPoint(x: 0, y: 0), 2, 1.5), .zero, "not past the picture's edge")
        XCTAssertEqual(zoomed(CGPoint(x: 400, y: 100), 2, 1.5), CGPoint(x: 100, y: 0))
        XCTAssertEqual(zoomed(CGPoint(x: 900, y: 900), 1, 2), CGPoint(x: 200, y: 50), "a place left by another picture says nothing")
    }

    func testTheStageLevelsTheElementsTopLeftCorners() {
        func version(crop: Frame?, frame: Frame?, scale: Double = 2) -> LibraryIndex.Version {
            LibraryIndex.Version(id: "v", number: 1, date: .now, imagePath: "/v.png", crop: crop, frame: frame, scale: scale, captureID: "c",
                                 sidecar: URL(filePath: "/c.json"), kind: .capture, diffStat: nil, files: [])
        }
        // A: the element sits 20, 10 into a 200×100 picture. B: 5, 30 into a 160×120 picture, the element wider.
        let a = version(crop: Frame(x: 100, y: 100, w: 200, h: 100), frame: Frame(x: 120, y: 110, w: 80, h: 30))
        let b = version(crop: Frame(x: 300, y: 300, w: 160, h: 120), frame: Frame(x: 305, y: 330, w: 120, h: 30))
        let stage = LibraryIndex.stage([(a, CGSize(width: 400, height: 200)), (b, CGSize(width: 320, height: 240))])
        XCTAssertEqual(stage.pictures, [CGRect(x: 0, y: 20, width: 200, height: 100), CGRect(x: 15, y: 0, width: 160, height: 120)])
        XCTAssertEqual(stage.cell, CGSize(width: 200, height: 120))
        // Without a recorded crop, the picture's points come from its pixels and the capture's scale, and the corners meet.
        let old = version(crop: nil, frame: nil, scale: 2)
        XCTAssertEqual(LibraryIndex.stage([(old, CGSize(width: 300, height: 100))]).pictures, [CGRect(x: 0, y: 0, width: 150, height: 50)])
    }

    /// R192: what Slide shows of a picture ends at the line, or at the picture's own edge when that comes first. With the line past
    /// it there is nothing of it, and what is marked is the line.
    func testSlideShowsAPictureAsFarAsTheLine() {
        let picture = CGRect(x: 10, y: 5, width: 100, height: 40)
        func part(_ side: Int, line: CGFloat) -> CGRect { LibraryIndex.part(of: picture, side: side, line: line) }
        XCTAssertEqual(part(0, line: 40), CGRect(x: 10, y: 5, width: 30, height: 40))
        XCTAssertEqual(part(1, line: 40), CGRect(x: 40, y: 5, width: 70, height: 40))
        XCTAssertEqual(part(0, line: 150), picture)
        XCTAssertEqual(part(1, line: 150), CGRect(x: 149.5, y: 5, width: 1, height: 40))
        XCTAssertEqual(part(0, line: 4), CGRect(x: 3.5, y: 5, width: 1, height: 40))
        XCTAssertEqual(part(1, line: 4), picture)
    }

    // MARK: The small pictures (R261)

    private func pictured(_ size: CGSize, element: CGRect?, scale: Double = 2) -> LibraryIndex.Version {
        // The crop sits somewhere on the screen, not at its origin.
        LibraryIndex.Version(id: "v", number: 1, date: .now, imagePath: "/v.png",
                             crop: Frame(x: 700, y: -300, w: size.width, h: size.height),
                             frame: element.map { Frame(x: 700 + $0.minX, y: -300 + $0.minY, w: $0.width, h: $0.height) },
                             scale: scale, captureID: "c", sidecar: URL(filePath: "/c.json"), kind: .capture, diffStat: nil, files: [])
    }

    /// The tile a picture of `size` gets in a line 88 pt tall, and where the picture and the element are in it.
    private func tiled(_ size: CGSize, element: CGRect? = nil, height: CGFloat = 88) -> (tile: CGSize, picture: CGRect, element: CGRect) {
        let version = pictured(size, element: element)
        let tile = LibraryIndex.tileSize(version, height: height)
        let picture = LibraryIndex.tile(version, pixels: CGSize(width: size.width * 2, height: size.height * 2), in: tile)
        let scale = picture.width / size.width, element = element ?? CGRect(origin: .zero, size: size)
        XCTAssertEqual(picture.height, size.height * scale, accuracy: 0.001, "never stretched")
        XCTAssertTrue(picture.insetBy(dx: -0.001, dy: -0.001).contains(CGRect(origin: .zero, size: tile)), "no ground beside the picture: \(picture) in \(tile)")
        return (tile, picture, CGRect(x: picture.minX + element.minX * scale, y: picture.minY + element.minY * scale,
                                      width: element.width * scale, height: element.height * scale))
    }

    // Malik, Dec 27, 2026: a tile of one size put a frame of empty ground around most pictures.
    func testASmallPictureHasItsPicturesOwnProportions() {
        for (size, tile) in [(CGSize(width: 640, height: 900), CGSize(width: 63, height: 88)), (CGSize(width: 600, height: 300), CGSize(width: 176, height: 88)),
                             (CGSize(width: 100, height: 100), CGSize(width: 88, height: 88)), (CGSize(width: 20, height: 16), CGSize(width: 110, height: 88))] {
            let at = tiled(size)
            XCTAssertEqual(at.tile, tile)
            XCTAssertTrue(CGRect(origin: .zero, size: tile).insetBy(dx: -1, dy: -1).contains(at.picture), "whole, but for rounding: \(at.picture)")
        }
        XCTAssertEqual(tiled(CGSize(width: 600, height: 300), height: 42).tile, CGSize(width: 84, height: 42))
    }

    func testAWidePictureIsLowerAndOnlyAVeryWideOneLosesItsEnds() {
        let wide = tiled(CGSize(width: 1000, height: 200))
        XCTAssertEqual(wide.tile, CGSize(width: 242, height: 48), "as wide as a line lets one be, and whole")
        XCTAssertEqual(wide.picture.width, 242, accuracy: 2)
        // The link at the right of a strip 1800 pt wide stays in sight.
        let strip = tiled(CGSize(width: 1800, height: 100), element: CGRect(x: 1500, y: 30, width: 150, height: 30))
        XCTAssertEqual(strip.tile, CGSize(width: 242, height: 35))
        XCTAssertTrue(CGRect(origin: .zero, size: strip.tile).contains(strip.element), "\(strip.element)")
    }

    func testAVeryTallPictureLosesWhatIsFarFromItsElement() {
        let tall = tiled(CGSize(width: 200, height: 1000), element: CGRect(x: 40, y: 900, width: 120, height: 60))
        XCTAssertEqual(tall.tile, CGSize(width: 53, height: 88))
        XCTAssertTrue(CGRect(origin: .zero, size: tall.tile).contains(tall.element), "\(tall.element)")
    }

    func testAPictureIsCutAroundItsMiddleWhenItsElementIsNotInIt() {
        let size = CGSize(width: 200, height: 1000)
        let middle = tiled(size).picture
        XCTAssertEqual(middle.midY, 44, accuracy: 0.001)
        XCTAssertEqual(tiled(size, element: CGRect(x: 900, y: 1900, width: 50, height: 20)).picture, middle, "a frame outside its crop says nothing")
        // A heading 1044 pt wide in a picture 672 pt wide counts as the part inside.
        XCTAssertEqual(tiled(CGSize(width: 672, height: 200), element: CGRect(x: 22, y: 40, width: 1044, height: 26)).picture.minX, 0, accuracy: 1)
        // With no recorded crop the proportions are not known before the picture is read.
        var old = pictured(size, element: nil)
        old.crop = nil
        XCTAssertEqual(LibraryIndex.tileSize(old, height: 88), CGSize(width: 156, height: 88))
    }

    func testALowPictureIsNotRoundIntoAButton() {
        XCTAssertEqual(LibraryTokens.radius(88), 8)
        XCTAssertEqual(LibraryTokens.radius(500), 8)
        XCTAssertEqual(LibraryTokens.radius(42), 5, accuracy: 0.1)
        XCTAssertEqual(LibraryTokens.radius(17), 3)
    }

    // MARK: Source (R192)

    // A sidecar's source path opens in its app only when opening cannot run it.
    func testASourceClickOpensOnlyWhatCannotRun() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "source-click-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        func file(_ name: String, executable: Bool = false) throws -> URL {
            let url = folder.appending(path: name)
            try Data("x".utf8).write(to: url)
            if executable { try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path) }
            return url
        }
        XCTAssertEqual(SourceClick.action(for: try file("Card.tsx")), .open)
        XCTAssertEqual(SourceClick.action(for: try file("Bar.swift")), .open)
        XCTAssertEqual(SourceClick.action(for: try file("App.vue")), .open, "a type no app claims opens as before")
        XCTAssertEqual(SourceClick.action(for: try file("run.command")), .showInFinder, "Terminal runs it")
        XCTAssertEqual(SourceClick.action(for: try file("serve.py")), .showInFinder, "a launcher may run it")
        XCTAssertEqual(SourceClick.action(for: try file("Shell.terminal")), .showInFinder)
        XCTAssertEqual(SourceClick.action(for: try file("tool", executable: true)), .showInFinder)
        let app = folder.appending(path: "Thing.app")
        try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)
        XCTAssertEqual(SourceClick.action(for: app), .showInFinder)
        let link = folder.appending(path: "Link.swift")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: try file("Real.swift"))
        XCTAssertEqual(SourceClick.action(for: link), .open, "a link is read through")
        XCTAssertEqual(SourceClick.action(for: folder.appending(path: "Gone.swift")), .nothing)
    }

    /// R192: a source file that is gone is known when the folder is read. One that macOS keeps from Locant is not gone, and neither is
    /// one named only from its project's folder, which was never a link.
    func testASourceFileThatIsGoneIsKnown() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "source-gone-\(UUID().uuidString)"), shut = folder.appending(path: "shut")
        try FileManager.default.createDirectory(at: shut, withIntermediateDirectories: true)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: shut.path)
            try? FileManager.default.removeItem(at: folder)
        }
        for file in [folder.appending(path: "Card.swift"), shut.appending(path: "Bar.swift")] { try Data("x".utf8).write(to: file) }
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: shut.path)
        for (file, gone) in [("Card.swift", false), ("Chip.swift", true), ("Card.swift/Chip.swift", true), ("shut/Bar.swift", false)] {
            let path = folder.appending(path: file).path(percentEncoded: false)
            let hint = SourceHint(kind: .only, strings: ["Save"], places: [SourcePlace(file: path, lines: [18])], fileCount: 1)
            let element = try XCTUnwrap(build([source("20261211-090000-aaaa", at: "2026-12-11T09:00:00-08:00", element: element(hint: hint))]).elements.first)
            XCTAssertEqual(element.sourceFile, path)
            XCTAssertEqual(element.sourceGone, gone, file)
        }
        let hint = SourceHint(kind: .only, strings: ["Save"], places: [SourcePlace(file: "Views/Chip.swift", lines: [18])], fileCount: 1)
        XCTAssertEqual(build([source("20261211-090000-aaaa", at: "2026-12-11T09:00:00-08:00", element: element(hint: hint))]).elements.first?.sourceGone, false)
    }

    // MARK: Move to Trash (R193)

    func testAnAfterGoesAloneAndLeavesTheSidecar() throws {
        let source = source("20261211-021100-aaaa", at: "2026-12-11T02:11:00-08:00", iterations: [
            after("2026-12-11T02:30:00-08:00", 1), after("2026-12-11T03:00:00-08:00", 2),
        ])
        let element = try XCTUnwrap(build([source]).elements.first)
        let plan = LibraryIndex.trash(element.versions[2], capture: source.capture, folderListing: [])
        XCTAssertEqual(plan.files.map(\.path), ["/c/after-2.png"])
        XCTAssertEqual(plan.removesIteration, "/c/after-2.png", "by its file, not its place")
        XCTAssertEqual(plan.afters, 0)
    }

    // R193, R203.1: a version goes with the captures whose notes joined it, each as a capture goes. Left behind, the first
    // of them came back as the version just taken (Dec 21).
    func testAVersionGoesWithTheCapturesWhoseNotesJoinedIt() throws {
        let a = source("20261211-021100-aaaa", at: "2026-12-11T02:11:00-08:00", iterations: [after("2026-12-11T02:30:00-08:00", 1)])
        let b = source("20261211-024000-bbbb", at: "2026-12-11T02:40:00-08:00", note: "rounder", iterations: [after("2026-12-11T03:00:00-08:00", 2)])
        let index = build([a, b], identical: { _, candidate in candidate.captureID == b.capture.id })
        let element = try XCTUnwrap(index.elements.first)
        XCTAssertEqual(element.versions.map(\.id), [a.capture.id, "\(a.capture.id)-after-1", "\(b.capture.id)-after-1"])
        XCTAssertEqual(element.versions[1].joined, [b.sidecar], "b's picture was the after's, so only its note shows, on version 2")

        let joined = [LibraryIndex.Joined(capture: b.capture, sidecar: b.sidecar, folderListing: [])]
        let plan = LibraryIndex.trash(element.versions[1], capture: a.capture, folderListing: [], joined: joined)
        XCTAssertEqual(plan.files.map(\.path), ["/c/after-1.png", "/c/locant-oryne-20261211-024000-bbbb.png", "/c/locant-oryne-20261211-024000-bbbb.json", "/c/after-2.png"])
        XCTAssertEqual(plan.removesIteration, "/c/after-1.png")
        XCTAssertEqual(plan.afters, 1, "b's own after goes with it, so the alert counts it")
        XCTAssertEqual(LibraryIndex.trash(element.versions[0], capture: a.capture, folderListing: []).files.count, 3, "none joined the capture")
    }

    func testACaptureGoesWithItsSidecarItsSetAndItsAfters() throws {
        let source = source("20261211-021100-aaaa", at: "2026-12-11T02:11:00-08:00", iterations: [
            after("2026-12-11T02:30:00-08:00", 1), after("2026-12-11T03:00:00-08:00", 2, match: nil),
        ])
        let element = try XCTUnwrap(build([source]).elements.first)
        let listing = ["/c/locant-oryne-20261211-021100-aaaa.png", "/c/locant-oryne-20261211-021100-aaaa.json", "/c/locant-oryne-20261211-021100-aaaa-2.png",
                       "/c/locant-oryne-20261211-021100-aaaa-after-1.png", "/c/locant-oryne-20261211-021100-bbbb.png", "/c/locant-oryne-20261211-021100-aaaa-20.txt"]
            .map { URL(filePath: $0) }
        let plan = LibraryIndex.trash(element.versions[0], capture: source.capture, folderListing: listing)
        XCTAssertEqual(Set(plan.files.map(\.path)), ["/c/locant-oryne-20261211-021100-aaaa.png", "/c/locant-oryne-20261211-021100-aaaa.json",
                                                    "/c/locant-oryne-20261211-021100-aaaa-2.png", "/c/after-1.png", "/c/after-2.png"])
        XCTAssertNil(plan.removesIteration)
        XCTAssertEqual(plan.afters, 1, "an old after goes too, uncounted: the alert counts what the Library shows")
    }
}
