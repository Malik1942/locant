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
}
