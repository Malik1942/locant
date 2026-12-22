import XCTest
@testable import Locant

/// specs/annotate.md R217 to R219: the text a round copies, and the `round` key in the sidecar.
final class RoundMarkdownTests: XCTestCase {
    private func mark(_ order: Int, note: String, mode: CaptureMode = .fix, app: String = "Dia",
                      bundle: String = "company.thebrowser.dia", window: String = "Portfolio",
                      url: String? = "http://localhost:5173/", project: String? = nil, label: String = "About") -> Capture {
        var source = SourceInfo(app: AppInfo(bundleId: bundle, name: app), window: WindowInfo(title: window), url: url, simulator: nil)
        source.projectRoot = project
        let id = String(format: "20261217-1620%02d-k3f%d", order, order)
        return Capture(
            id: id,
            createdAt: String(format: "2026-12-17T16:20:%02d-08:00", order),
            mode: mode,
            image: ImageInfo(path: "/Users/malik/Pictures/Locant/locant-dia-\(id).png", widthPt: 120, heightPt: 60, scale: 2, crop: nil),
            source: source,
            element: ResolvedElement(role: "link", rawRole: "AXLink", label: label, identifier: nil, identifierSource: .unknown,
                                     value: nil, frame: Frame(x: 10, y: 20, w: 80, h: 20), path: [PathEntry(role: "link", identifier: nil)]),
            note: note,
            round: RoundInfo(id: "20261217-162001-k3f1", order: order)
        )
    }

    private func lines(_ text: String) -> [String] { text.components(separatedBy: "\n") }

    func testOneAppHasItsContextOnceAndEachMarkLeadsWithItsNote() throws {
        let text = MarkdownBuilder.buildRound([mark(1, note: "make this a bit bigger"), mark(2, note: "these two should line up")])
        let l = lines(text)
        XCTAssertEqual(Array(l.prefix(4)), [
            "## Locant annotations (2 marks, fix)",
            "App: Dia (company.thebrowser.dia) · Window: Portfolio",
            "URL: http://localhost:5173/",
            "Captured: 2026-12-17 16:20",
        ])
        XCTAssertEqual(Array(l[5...7]), ["### 1", "Note: make this a bit bigger", "Image: /Users/malik/Pictures/Locant/locant-dia-20261217-162001-k3f1.png"])
        let second = try XCTUnwrap(l.firstIndex(of: "### 2"))
        XCTAssertEqual(l[second + 1], "Note: these two should line up")
        XCTAssertEqual(text.components(separatedBy: "App: ").count, 2, "App once")
        XCTAssertTrue(text.contains("link \"About\""))
    }

    func testALaterMarkRepeatsOnlyWhatDiffersFromTheMarkBeforeIt() throws {
        let text = MarkdownBuilder.buildRound([
            mark(1, note: "a"),
            mark(2, note: "b", url: "http://localhost:5173/work"),
            mark(3, note: "c", url: "http://localhost:5173/work"),
            mark(4, note: "d", app: "Calculator", bundle: "com.apple.calculator", window: "Calculator", url: nil),
        ])
        let l = lines(text)
        let two = try XCTUnwrap(l.firstIndex(of: "### 2")), three = try XCTUnwrap(l.firstIndex(of: "### 3")), four = try XCTUnwrap(l.firstIndex(of: "### 4"))
        XCTAssertEqual(Array(l[two...two + 2]), ["### 2", "URL: http://localhost:5173/work", "Note: b"])
        XCTAssertEqual(Array(l[three...three + 1]), ["### 3", "Note: c"])
        XCTAssertEqual(Array(l[four...four + 2]), ["### 4", "App: Calculator (com.apple.calculator) · Window: Calculator", "Note: d"])
    }

    func testTheProjectLineAndItsAdviceAreInTheHeading() {
        let text = MarkdownBuilder.buildRound([mark(1, note: "a", project: "/Users/malik/Developer/site"), mark(2, note: "b", project: "/Users/malik/Developer/site")])
        XCTAssertTrue(text.contains("Project: /Users/malik/Developer/site\n" + MarkdownBuilder.projectAdvice + "\n\n### 1"))
        XCTAssertEqual(text.components(separatedBy: "Project: ").count, 2)
    }

    func testMixedModesNameTheModeInEachMark() {
        let text = MarkdownBuilder.buildRound([mark(1, note: "a"), mark(2, note: "b", mode: .reference)])
        XCTAssertTrue(text.hasPrefix("## Locant annotations (2 marks)\n"))
        XCTAssertTrue(text.contains("\n### 1 (fix)\n"))
        XCTAssertTrue(text.contains("\n### 2 (reference)\n"))
    }

    func testAMarkWithNoNoteHasNoNoteLine() {
        let text = MarkdownBuilder.buildRound([mark(1, note: "a"), mark(2, note: "  ")])
        let l = lines(text), two = l.firstIndex(of: "### 2")!
        XCTAssertTrue(l[two + 1].hasPrefix("Image: "))
    }

    func testOneMarkCopiesExactlyWhatPointWould() {
        let one = mark(1, note: "make this a bit bigger")
        XCTAssertEqual(MarkdownBuilder.buildRound([one]), MarkdownBuilder.build(one))
    }

    // MARK: R219

    func testTheRoundKeyRoundTripsAndOldSidecarsStillDecode() throws {
        let one = mark(3, note: "a")
        let data = try JSONEncoder().encode(one)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(json["round"] as? [String: AnyHashable], ["id": "20261217-162001-k3f1", "order": 3])
        XCTAssertEqual(try JSONDecoder().decode(Capture.self, from: data), one)

        var plain = one
        plain.round = nil
        let old = try JSONSerialization.jsonObject(with: try JSONEncoder().encode(plain)) as? [String: Any]
        XCTAssertNil(old?["round"], "a capture outside a round writes no key")
    }
}
