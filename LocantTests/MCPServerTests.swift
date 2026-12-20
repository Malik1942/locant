import XCTest
@testable import Locant

final class MCPServerTests: XCTestCase {
    private var dir: URL!
    private var server: MCPServer!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appending(path: "LocantMCP-\(UUID().uuidString)")
        server = MCPServer(index: CaptureIndex(folder: dir), version: "0.7.1")
        server.onResolved = { _ in } // no distributed notification from a test
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dir)
    }

    // MARK: Fixtures

    private static let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])

    private func write(id: String, createdAt: String, note: String = "", identifier: String? = "saveButton", resolved: Bool = false,
                       round: RoundInfo? = nil) throws -> Capture {
        let element = ResolvedElement(
            role: "button", rawRole: "AXButton", label: "Save", identifier: identifier,
            identifierSource: identifier == nil ? .unknown : .declared, value: nil,
            frame: Frame(x: 10, y: 20, w: 100, h: 30),
            path: [PathEntry(role: "window", identifier: nil), PathEntry(role: "button", identifier: identifier)]
        )
        var capture = Capture(
            id: id, createdAt: createdAt, mode: .fix,
            image: ImageInfo(path: "", widthPt: 100, heightPt: 30, scale: 2, crop: nil),
            source: SourceInfo(app: AppInfo(bundleId: "com.apple.iphonesimulator", name: "Simulator"), window: WindowInfo(title: "iPhone 17 Pro"), url: nil, simulator: nil),
            element: element, note: note
        )
        capture.resolved = resolved
        capture.round = round
        return try FileStore(directory: dir).write(png: Self.png, capture: capture)
    }

    private func request(_ id: Int, _ method: String, _ params: [String: Any] = [:]) -> [String: Any] {
        ["jsonrpc": "2.0", "id": id, "method": method, "params": params]
    }

    private func call(_ name: String, _ arguments: [String: Any] = [:]) -> [String: Any] {
        let response = server.handle(request(7, "tools/call", ["name": name, "arguments": arguments]))
        return response?["result"] as? [String: Any] ?? [:]
    }

    private func text(_ result: [String: Any]) -> String {
        let content = result["content"] as? [[String: Any]] ?? []
        return content.first?["text"] as? String ?? ""
    }

    // 1
    func testInitializeNegotiatesVersionAndOffersToolsOnly() throws {
        let response = try XCTUnwrap(server.handle(request(1, "initialize", ["protocolVersion": "2025-03-26", "capabilities": [:], "clientInfo": ["name": "test", "version": "1"]])))
        let result = try XCTUnwrap(response["result"] as? [String: Any])
        XCTAssertEqual(result["protocolVersion"] as? String, "2025-03-26")
        XCTAssertEqual((result["capabilities"] as? [String: Any])?.keys.sorted(), ["tools"])
        XCTAssertEqual((result["serverInfo"] as? [String: Any])?["name"] as? String, "locant")
        XCTAssertEqual((result["serverInfo"] as? [String: Any])?["version"] as? String, "0.7.1")
        let instructions = result["instructions"] as? String ?? ""
        XCTAssertTrue(instructions.contains("Call latest_capture first when the user:"))
        XCTAssertTrue(instructions.contains("before asking them for a screenshot"))
        XCTAssertTrue(instructions.contains("resolve_capture"))

        let unknown = try XCTUnwrap(server.handle(request(2, "initialize", ["protocolVersion": "1999-01-01"])))
        XCTAssertEqual((unknown["result"] as? [String: Any])?["protocolVersion"] as? String, "2025-06-18")
        XCTAssertEqual((server.handle(request(3, "ping"))?["result"] as? [String: Any])?.isEmpty, true)
    }

    // 2
    func testToolsListNamesTheFourTools() throws {
        let response = try XCTUnwrap(server.handle(request(1, "tools/list")))
        let tools = try XCTUnwrap((response["result"] as? [String: Any])?["tools"] as? [[String: Any]])
        XCTAssertEqual(tools.map { $0["name"] as? String }, ["latest_capture", "list_captures", "get_capture", "resolve_capture"])
        for tool in tools {
            let schema = try XCTUnwrap(tool["inputSchema"] as? [String: Any], "\(tool["name"] ?? "")")
            XCTAssertEqual(schema["type"] as? String, "object")
            XCTAssertFalse((tool["description"] as? String ?? "").isEmpty)
        }
        // R185: each description says when to call it; tool search ranks on these words.
        for tool in tools {
            XCTAssertTrue((tool["description"] as? String ?? "").hasPrefix("Call this "), "\(tool["name"] ?? "")")
        }
        let latest = try XCTUnwrap(tools.first { $0["name"] as? String == "latest_capture" })["description"] as? String ?? ""
        for word in ["screen", "this button", "screenshot", "UI", "note"] { XCTAssertTrue(latest.contains(word), word) }
        let get = try XCTUnwrap(tools.first { $0["name"] as? String == "get_capture" })
        XCTAssertEqual((get["inputSchema"] as? [String: Any])?["required"] as? [String], ["id"])
        XCTAssertEqual((get["annotations"] as? [String: Any])?["readOnlyHint"] as? Bool, true)
    }

    // 3
    func testListCapturesIsNewestFirstAndFiltersResolved() throws {
        _ = try write(id: "20260914-100000-aaaa", createdAt: "2026-09-14T10:00:00-07:00", note: "older")
        _ = try write(id: "20260914-110000-bbbb", createdAt: "2026-09-14T11:00:00-07:00", note: "newer", resolved: true)
        _ = try write(id: "20260914-103000-cccc", createdAt: "2026-09-14T17:30:00Z", note: "utc, between")

        let all = text(call("list_captures"))
        let lines = all.split(separator: "\n").map(String.init)
        XCTAssertTrue(lines[0].hasPrefix("3 captures in "), lines[0])
        XCTAssertTrue(lines[1].hasPrefix("- 20260914-110000-bbbb"), lines[1])
        XCTAssertTrue(lines[2].hasPrefix("- 20260914-103000-cccc"), lines[2])
        XCTAssertTrue(lines[3].hasPrefix("- 20260914-100000-aaaa"), lines[3])
        XCTAssertTrue(lines[1].contains("resolved"), lines[1])
        XCTAssertTrue(lines[1].contains("· button id=saveButton ·"), lines[1])
        XCTAssertTrue(lines[1].contains("note: \"newer\""), lines[1])

        let unresolved = text(call("list_captures", ["unresolved_only": true, "limit": 1]))
        XCTAssertTrue(unresolved.hasPrefix("2 captures in "), unresolved)
        XCTAssertTrue(unresolved.contains("(first 1)"), unresolved)
        XCTAssertTrue(unresolved.contains("20260914-103000-cccc"))
        XCTAssertFalse(unresolved.contains("20260914-110000-bbbb"))
    }

    // MARK: specs/annotate.md R219: rounds

    /// Three marks of one round (the mark with order 3 was removed), after an older capture of its own.
    @discardableResult
    private func writeRound() throws -> [Capture] {
        _ = try write(id: "20261217-150000-zzzz", createdAt: "2026-12-17T15:00:00-08:00", note: "alone")
        let round = "20261217-162011-k3f9"
        return [
            try write(id: round, createdAt: "2026-12-17T16:20:11-08:00", note: "make this blue", round: RoundInfo(id: round, order: 1)),
            try write(id: "20261217-162030-m2aa", createdAt: "2026-12-17T16:20:30-08:00", note: "shorter text", round: RoundInfo(id: round, order: 2)),
            try write(id: "20261217-162105-q9bb", createdAt: "2026-12-17T16:21:05-08:00", note: "line these up", round: RoundInfo(id: round, order: 4)),
        ]
    }

    func testLatestCaptureOfARoundIsTheWholeRoundWithEachMarksId() throws {
        let marks = try writeRound()
        let result = call("latest_capture")
        let payload = text(result)
        XCTAssertTrue(payload.hasPrefix("## Locant annotations (3 marks, fix)\n"), payload)
        var rest = Substring(payload)
        for (number, mark) in marks.enumerated() {
            let block = try XCTUnwrap(rest.range(of: "### \(number + 1)\nCapture id: \(mark.id)\nNote: \(mark.note)\nImage: \(mark.image.path)\n"), payload)
            rest = rest[block.upperBound...]
        }
        XCTAssertFalse(payload.contains("alone"))
        XCTAssertFalse(payload.contains("### Sidecar"), "get_capture has each mark's sidecar")
        XCTAssertEqual((result["content"] as? [[String: Any]])?.count, 1)

        let withImages = call("latest_capture", ["include_image": true])
        let content = try XCTUnwrap(withImages["content"] as? [[String: Any]])
        XCTAssertEqual(content.map { $0["type"] as? String }, ["text", "image", "image", "image"], "each mark's picture")
    }

    func testUnresolvedOnlyLeavesTheResolvedMarksOfARoundOut() throws {
        let marks = try writeRound()
        _ = try server.index.resolve(id: marks[1].id)
        let payload = text(call("latest_capture", ["unresolved_only": true]))
        XCTAssertTrue(payload.hasPrefix("## Locant annotations (2 marks, fix)\n"), payload)
        XCTAssertFalse(payload.contains(marks[1].id))
        XCTAssertTrue(text(call("latest_capture")).hasPrefix("## Locant annotations (3 marks, fix)\n"))
    }

    func testGetCaptureReturnsOneMarkAndListCapturesNamesTheRound() throws {
        let marks = try writeRound()
        XCTAssertTrue(text(call("get_capture", ["id": marks[1].id])).hasPrefix("## Locant capture (fix)\n"))
        let lines = text(call("list_captures")).split(separator: "\n").map(String.init)
        XCTAssertTrue(lines[1].contains("· round 20261217-162011-k3f9, mark 3 of 3 ·"), lines[1])
        XCTAssertTrue(lines[2].contains("· round 20261217-162011-k3f9, mark 2 of 3 ·"), lines[2])
        XCTAssertTrue(lines[3].contains("· round 20261217-162011-k3f9, mark 1 of 3 ·"), lines[3])
        XCTAssertFalse(lines[4].contains("round"), lines[4])
    }

    func testTheInstructionsAndLatestCaptureSayOneOrSeveral() throws {
        XCTAssertTrue(MCPServer.instructions.contains("one or several"))
        let response = try XCTUnwrap(server.handle(request(1, "tools/list")))
        let tools = try XCTUnwrap((response["result"] as? [String: Any])?["tools"] as? [[String: Any]])
        let latest = try XCTUnwrap(tools.first { $0["name"] as? String == "latest_capture" })["description"] as? String ?? ""
        XCTAssertTrue(latest.contains("one or several"), latest)
    }

    // 4
    func testLatestCaptureIsTheMarkdownPayloadWithThePathFirst() throws {
        _ = try write(id: "20260914-100000-aaaa", createdAt: "2026-09-14T10:00:00-07:00")
        let newest = try write(id: "20260914-110000-bbbb", createdAt: "2026-09-14T11:00:00-07:00", note: "make this rounded")

        let result = call("latest_capture")
        XCTAssertEqual(result["isError"] as? Bool, false)
        let payload = text(result)
        XCTAssertTrue(payload.hasPrefix("## Locant capture (fix)\nImage: \(newest.image.path)\n"), "expected \(newest.image.path)")
        XCTAssertTrue(payload.contains("button \"Save\" · id=saveButton"), payload)
        XCTAssertTrue(payload.contains("make this rounded"), payload)
        XCTAssertTrue(payload.contains("### Sidecar\n/"), payload)
        XCTAssertTrue(payload.contains("/locant-simulator-20260914-110000-bbbb.json\n```json\n{"), payload)
        XCTAssertTrue(payload.contains("\"resolved\" : false"), payload)
        XCTAssertEqual((result["content"] as? [[String: Any]])?.count, 1)
        XCTAssertNil(result["structuredContent"])

        _ = try server.index.resolve(id: newest.id)
        XCTAssertTrue(text(call("latest_capture", ["unresolved_only": true])).contains("20260914-100000-aaaa"))
    }

    // 5
    func testIncludeImageAddsOneImageBlock() throws {
        let capture = try write(id: "20260914-100000-aaaa", createdAt: "2026-09-14T10:00:00-07:00")
        let result = call("get_capture", ["id": capture.id, "include_image": true])
        let content = try XCTUnwrap(result["content"] as? [[String: Any]])
        XCTAssertEqual(content.count, 2)
        XCTAssertEqual(content[0]["type"] as? String, "text")
        XCTAssertEqual(content[1]["type"] as? String, "image")
        XCTAssertEqual(content[1]["mimeType"] as? String, "image/png")
        XCTAssertEqual(content[1]["data"] as? String, Self.png.base64EncodedString())
        XCTAssertNil(result["structuredContent"])

        let plain = call("get_capture", ["id": capture.id])
        XCTAssertEqual((plain["content"] as? [[String: Any]])?.count, 1)
    }

    // 6
    func testResolveFlipsOnlyResolved() throws {
        let capture = try write(id: "20260914-100000-aaaa", createdAt: "2026-09-14T10:00:00-07:00", note: "keep me")
        let url = URL(filePath: capture.image.path).deletingPathExtension().appendingPathExtension("json")
        let before = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]

        let result = call("resolve_capture", ["id": capture.id])
        XCTAssertEqual(result["isError"] as? Bool, false)
        XCTAssertTrue(text(result).contains("Resolved 20260914-100000-aaaa"))

        let after = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        XCTAssertEqual(after["resolved"] as? Bool, true)
        var expected = before ?? [:]
        expected["resolved"] = true
        XCTAssertEqual(after as NSDictionary, expected as NSDictionary)
        XCTAssertEqual(try JSONDecoder().decode(Capture.self, from: Data(contentsOf: url)).note, "keep me")
        XCTAssertTrue(text(call("list_captures")).contains("· resolved"))
    }

    // 6b: specs/library.md R203: resolving tells the app which capture, so it looks at the element again. A capture
    // that is not there tells it nothing.
    func testResolvingTellsTheAppWhichCapture() throws {
        let told = Told()
        server.onResolved = { told.add($0) }
        let capture = try write(id: "20260914-100000-aaaa", createdAt: "2026-09-14T10:00:00-07:00")
        _ = call("resolve_capture", ["id": capture.id])
        _ = call("resolve_capture", ["id": "20260101-000000-zzzz"])
        XCTAssertEqual(told.ids, [capture.id])
        XCTAssertEqual(ResolvedSignal.name.rawValue, "com.malikzhang.deixis.resolved")
    }

    // 7
    func testUnknownIdIsAToolError() throws {
        _ = try write(id: "20260914-100000-aaaa", createdAt: "2026-09-14T10:00:00-07:00")
        for name in ["get_capture", "resolve_capture"] {
            let result = call(name, ["id": "20260101-000000-zzzz"])
            XCTAssertEqual(result["isError"] as? Bool, true, name)
            XCTAssertTrue(text(result).contains("No capture with id 20260101-000000-zzzz"), name)
        }
        XCTAssertEqual(call("get_capture")["isError"] as? Bool, true)
    }

    // 8
    func testProtocolErrorsAndNotifications() throws {
        let unknown = try XCTUnwrap(server.handle(request(1, "resources/list")))
        XCTAssertEqual((unknown["error"] as? [String: Any])?["code"] as? Int, -32601)
        XCTAssertNil(server.handle(["jsonrpc": "2.0", "method": "notifications/initialized"]))
        let bad = try XCTUnwrap(server.handle(line: "{not json"))
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: bad) as? [String: Any])
        XCTAssertEqual((object["error"] as? [String: Any])?["code"] as? Int, -32700)
        XCTAssertTrue(object["id"] is NSNull)
        let badTool = try XCTUnwrap(server.handle(request(2, "tools/call", ["name": "delete_everything"])))
        XCTAssertEqual((badTool["error"] as? [String: Any])?["code"] as? Int, -32602)
        // One line out, no newline inside.
        let line = try XCTUnwrap(server.handle(line: #"{"jsonrpc":"2.0","id":3,"method":"tools/list"}"#))
        XCTAssertFalse(String(decoding: line, as: UTF8.self).contains("\n"))
        XCTAssertNil(MCPServer.Options(arguments: ["Locant"]))
        XCTAssertEqual(MCPServer.Options(arguments: ["Locant", "--mcp", "--folder", "/tmp/x"])?.folder?.path(percentEncoded: false), "/tmp/x/")
    }

    // 9
    func testEmptyFolderAnswersWithASentence() throws {
        for name in ["latest_capture", "list_captures"] {
            let result = call(name)
            XCTAssertEqual(result["isError"] as? Bool, false, name)
            XCTAssertTrue(text(result).hasPrefix("No captures in "), name)
            XCTAssertTrue(text(result).contains("⌃⌃"), name)
        }
        _ = try write(id: "20260914-100000-aaaa", createdAt: "2026-09-14T10:00:00-07:00", resolved: true)
        XCTAssertTrue(text(call("latest_capture", ["unresolved_only": true])).hasPrefix("Every capture in "))
    }

    // 10: sidecars from before the rename and in subfolders count too.
    func testFindsPreRenameAndNestedSidecars() throws {
        let nested = try write(id: "20260914-100000-aaaa", createdAt: "2026-09-14T10:00:00-07:00")
        let sub = dir.appending(path: "old", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: sub, withIntermediateDirectories: true)
        let old = sub.appending(path: "deixis-finder-20260913-090000-zzzz.json")
        let text = try String(contentsOf: URL(filePath: nested.image.path).deletingPathExtension().appendingPathExtension("json"), encoding: .utf8)
            .replacing("20260914-100000-aaaa", with: "20260913-090000-zzzz")
            .replacing("2026-09-14T10:00:00-07:00", with: "2026-09-13T09:00:00-07:00")
        try text.write(to: old, atomically: true, encoding: .utf8)
        try "not a capture".write(to: sub.appending(path: "locant-notes.json"), atomically: true, encoding: .utf8)
        XCTAssertEqual(server.index.entries().map(\.capture.id), ["20260914-100000-aaaa", "20260913-090000-zzzz"])
    }

    // MARK: Sidecars as the schema allows them (the same fixtures CI validates against schema/capture.schema.json)

    private func fixture(_ name: String) throws -> Data {
        try Data(contentsOf: try XCTUnwrap(Bundle(for: Self.self).url(forResource: name, withExtension: "json"), "fixture \(name)"))
    }

    // 11: a sidecar with only the keys the schema requires is read. `iterations` and the rest are optional there,
    // whatever the model defaults to; the synthesized decoder wanted them, so such a sidecar reached no tool.
    func testASidecarWithOnlyTheRequiredKeysIsRead() throws {
        let data = try fixture("sidecar-minimal")
        let keys = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any]).keys.sorted()
        XCTAssertEqual(keys, ["createdAt", "element", "id", "image", "mode", "note", "resolved", "schemaVersion", "source"], "the schema's required list, nothing more")
        let capture = try JSONDecoder().decode(Capture.self, from: data)
        XCTAssertEqual(capture.id, "20261102-093000-r3qd")
        XCTAssertEqual(capture.element?.identifier, "Eight")
        XCTAssertEqual(capture.iterations, [])
        XCTAssertNil(capture.ocr)
        XCTAssertNil(capture.image.crop)
        XCTAssertNil(capture.elements)
        XCTAssertNil(capture.nearby)
        XCTAssertNil(capture.targets)

        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try data.write(to: dir.appending(path: "locant-calculator-20261102-093000-r3qd.json"))
        XCTAssertEqual(server.index.entries().map(\.capture.id), ["20261102-093000-r3qd"])
        XCTAssertTrue(text(call("list_captures")).contains("20261102-093000-r3qd · 2026-11-02T09:30:00-08:00 · reference · Calculator · button id=Eight"))
        let payload = text(call("get_capture", ["id": "20261102-093000-r3qd"]))
        XCTAssertTrue(payload.hasPrefix("## Locant capture (reference)\nImage: /Users/malik/Pictures/Locant/locant-calculator-20261102-093000-r3qd.png\n"), payload)
    }

    // 12: the richer sidecars the app writes (a Shift set with an iteration, a drawn frame) decode and round-trip.
    func testSidecarFixturesRoundTrip() throws {
        for name in ["sidecar-shift-set", "sidecar-drawn-frame", "sidecar-source-hint", "sidecar-web-text", "sidecar-web-classes", "sidecar-round-mark",
                     "sidecar-iteration-match"] {
            let data = try fixture(name)
            let capture = try JSONDecoder().decode(Capture.self, from: data)
            let written = try JSONEncoder().encode(capture)
            XCTAssertEqual(try JSONDecoder().decode(Capture.self, from: written), capture, name)
            let readKeys = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any]).keys.sorted()
            let writtenKeys = try XCTUnwrap(JSONSerialization.jsonObject(with: written) as? [String: Any]).keys.sorted()
            XCTAssertEqual(writtenKeys, readKeys, "\(name): every key read is written back, none invented")
        }
        let set = try JSONDecoder().decode(Capture.self, from: try fixture("sidecar-shift-set"))
        XCTAssertEqual(set.targets?.count, 2)
        XCTAssertEqual(set.targets?[1].element.dom?.classes, ["pill", "pill-primary"])
        XCTAssertEqual(set.targets?[1].element.path.last?.dom, ".pill")
        XCTAssertEqual(set.targets?[1].imagePath, "/Users/malik/Pictures/Locant/locant-simulator-20261102-093512-q7xk-2.png")
        XCTAssertEqual(set.iterations.first?.frame, Frame(x: 43, y: 893.7, w: 370, h: 50.3))
        XCTAssertEqual(set.source.projectRoot, "/Users/malik/Documents/Oryne")
        let frame = try JSONDecoder().decode(Capture.self, from: try fixture("sidecar-drawn-frame"))
        XCTAssertEqual(frame.elements?.count, 2)
        XCTAssertEqual(frame.element?.members?.count, 2)
        XCTAssertEqual(frame.ocr, "Shortcut\nAction Button")
        XCTAssertTrue(frame.resolved)
        // specs/library.md R206: an iteration says how its element was found and what its picture covers.
        let found = try XCTUnwrap(JSONDecoder().decode(Capture.self, from: try fixture("sidecar-iteration-match")).iterations.first)
        XCTAssertEqual(found.match, .label)
        XCTAssertEqual(found.crop, Frame(x: 1080, y: 77, w: 96, h: 96))
        // specs/library.md R202: a page's dev server folder, an optional key.
        XCTAssertEqual(try JSONDecoder().decode(Capture.self, from: try fixture("sidecar-iteration-match")).source.devServerRoot, "/Users/malik/Portfolio")
        XCTAssertNil(set.source.devServerRoot)
        XCTAssertNil(set.iterations.first?.match, "an iteration of the old rule has none")
        XCTAssertNil(set.iterations.first?.crop)
    }
}

/// What `onResolved` was called with, from whichever thread.
private final class Told: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: [String] = []
    func add(_ id: String) { lock.withLock { stored.append(id) } }
    var ids: [String] { lock.withLock { stored } }
}
