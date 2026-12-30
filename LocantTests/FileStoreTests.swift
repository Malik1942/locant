import XCTest
@testable import Locant

final class FileStoreTests: XCTestCase {
    // 1
    func testSlug() {
        XCTAssertEqual(FileStore.slug("Simulator"), "simulator")
        XCTAssertEqual(FileStore.slug("Google Chrome"), "googlechrome")
        XCTAssertEqual(FileStore.slug("My Very Long Application Name"), "myverylongapplic")
        XCTAssertEqual(FileStore.slug("!!!"), "app")
    }

    // 2
    func testIDShape() throws {
        let date = Date(timeIntervalSince1970: 1_789_000_000)
        let tz = TimeZone(identifier: "America/Los_Angeles")!
        let id = FileStore.makeID(date: date, timeZone: tz, suffix: "k7q2")
        let regex = try NSRegularExpression(pattern: "^[0-9]{8}-[0-9]{6}-[a-z0-9]{4}$")
        XCTAssertEqual(regex.numberOfMatches(in: id, range: NSRange(id.startIndex..., in: id)), 1, id)
        XCTAssertTrue(id.hasSuffix("-k7q2"))
        XCTAssertEqual(FileStore.randomSuffix().count, 4)
        XCTAssertEqual(FileStore.isoTimestamp(date: date, timeZone: tz).count, "2026-09-12T14:03:12-07:00".count)
        XCTAssertTrue(FileStore.isoTimestamp(date: date, timeZone: tz).hasPrefix(String(FileStore.stamp(date: date, timeZone: tz).prefix(4))))
    }

    func testOrganizationFoldersAndTags() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "LocantTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        var capture = Capture(
            id: "20260913-173457-dvv6", createdAt: "2026-09-13T17:34:57-07:00", mode: .fix,
            image: ImageInfo(path: "", widthPt: 10, heightPt: 10, scale: 2, crop: nil),
            source: SourceInfo(app: AppInfo(bundleId: "com.apple.iphonesimulator", name: "Simulator"), window: nil, url: nil, simulator: nil, projectRoot: "/Users/me/Code/Oryne"),
            element: nil, note: ""
        )
        XCTAssertEqual(FileStore(directory: dir, organization: .none).folder(for: capture), dir)
        XCTAssertEqual(FileStore(directory: dir, organization: .byApp).folder(for: capture).lastPathComponent, "simulator")
        XCTAssertEqual(FileStore(directory: dir, organization: .byProject).folder(for: capture).lastPathComponent, "Oryne")
        XCTAssertEqual(FileStore(directory: dir, organization: .byMonth).folder(for: capture).lastPathComponent, "2026-09")
        XCTAssertEqual(FileStore.tags(for: capture), ["Locant", "Simulator", "fix", "Oryne"])
        capture.source.projectRoot = nil
        XCTAssertEqual(FileStore(directory: dir, organization: .byProject).folder(for: capture).lastPathComponent, "simulator", "no project: fall back to the app")
        XCTAssertEqual(FileStore.tags(for: capture), ["Locant", "Simulator", "fix"])

        let written = try FileStore(directory: dir, organization: .byMonth).write(png: Data([0x89, 0x50]), capture: capture)
        XCTAssertTrue(written.image.path.hasSuffix("/2026-09/locant-simulator-20260913-173457-dvv6.png"))
        let tags = try URL(filePath: written.image.path).resourceValues(forKeys: [.tagNamesKey]).tagNames
        XCTAssertEqual(tags, ["Locant", "Simulator", "fix"])
    }

    func testWriteProducesPNGAndSidecarWithPath() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "LocantTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = FileStore(directory: dir)
        let capture = Capture(
            id: "20260912-140312-k7q2", createdAt: "2026-09-12T14:03:12-07:00", mode: .fix,
            image: ImageInfo(path: "", widthPt: 10, heightPt: 10, scale: 2, crop: nil),
            source: SourceInfo(app: AppInfo(bundleId: "com.apple.iphonesimulator", name: "Simulator"), window: nil, url: nil, simulator: nil),
            element: nil, note: ""
        )
        let written = try store.write(png: Data([0x89, 0x50, 0x4E, 0x47]), capture: capture)
        XCTAssertEqual(written.image.path, dir.appending(path: "locant-simulator-20260912-140312-k7q2.png").path(percentEncoded: false))
        XCTAssertTrue(FileManager.default.fileExists(atPath: written.image.path))
        let json = try Data(contentsOf: dir.appending(path: "locant-simulator-20260912-140312-k7q2.json"))
        let decoded = try JSONDecoder().decode(Capture.self, from: json)
        XCTAssertEqual(decoded, written)
    }

    // specs/annotate.md R214, R219: a mark's note changed after it was saved, and a removed mark's files.
    private func writtenMark(in dir: URL, targets: Bool = false) throws -> Capture {
        var capture = Capture(
            id: "20261217-162011-k3f9", createdAt: "2026-12-17T16:20:11-08:00", mode: .fix,
            image: ImageInfo(path: "", widthPt: 10, heightPt: 10, scale: 2, crop: nil),
            source: SourceInfo(app: AppInfo(bundleId: "company.thebrowser.dia", name: "Dia"), window: nil, url: nil, simulator: nil),
            element: nil, note: "first", round: RoundInfo(id: "20261217-162011-k3f9", order: 1)
        )
        let store = FileStore(directory: dir)
        if targets {
            let extra = try store.writeExtraImage(png: Data([0x89, 0x50]), capture: capture, index: 2)
            let element = ResolvedElement(role: "button", rawRole: "AXButton", label: nil, identifier: nil, identifierSource: .unknown,
                                          value: nil, frame: Frame(x: 0, y: 0, w: 1, h: 1), path: [])
            capture.targets = [CaptureTarget(element: element, app: capture.source.app, window: nil, url: nil),
                               CaptureTarget(element: element, app: capture.source.app, window: nil, url: nil, imagePath: extra.path(percentEncoded: false))]
        }
        return try store.write(png: Data([0x89, 0x50]), capture: capture)
    }

    func testANewNoteRewritesTheSidecarAndKeepsItsTags() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "LocantTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        var mark = try writtenMark(in: dir)
        mark.note = "second"
        try FileStore.saveNote(of: mark)
        let json = URL(filePath: mark.image.path).deletingPathExtension().appendingPathExtension("json")
        XCTAssertEqual(try JSONDecoder().decode(Capture.self, from: Data(contentsOf: json)).note, "second")
        XCTAssertEqual(try json.resourceValues(forKeys: [.tagNamesKey]).tagNames, ["Locant", "Dia", "fix"])
    }

    // specs/annotate.md R258: a mark on a local page is a fix capture, so it can get versions and be marked done while its
    // round lasts. Its note, changed afterwards, wrote the capture over that as it was first saved.
    func testANewNoteKeepsTheVersionsAndTheResolvedFlagSavedSince() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "LocantTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        var mark = try writtenMark(in: dir)
        let json = IterationStore.sidecarURL(forImage: URL(filePath: mark.image.path))
        try IterationStore.append(version(of: mark), to: json)
        try CaptureIndex(folder: dir).resolve(id: mark.id)
        mark.note = "second"
        try FileStore.saveNote(of: mark)
        let saved = try IterationStore.load(json)
        XCTAssertEqual(saved.note, "second")
        XCTAssertEqual(saved.iterations.map(\.imagePath), [version(of: mark).imagePath])
        XCTAssertTrue(saved.resolved)
    }

    func testANewNoteBringsNoSidecarBackThatWentToTheTrash() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "LocantTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        var mark = try writtenMark(in: dir)
        let json = IterationStore.sidecarURL(forImage: URL(filePath: mark.image.path))
        try FileManager.default.removeItem(at: json)
        mark.note = "second"
        XCTAssertThrowsError(try FileStore.saveNote(of: mark))
        XCTAssertFalse(FileManager.default.fileExists(atPath: json.path(percentEncoded: false)))
    }

    func testTrashTakesTheVersionsOfTheMarkToo() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "LocantTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let mark = try writtenMark(in: dir)
        let png = URL(filePath: mark.image.path)
        let json = IterationStore.sidecarURL(forImage: png)
        try IterationStore.append(version(of: mark), to: json)
        XCTAssertEqual(FileStore.files(of: mark), [png, json, URL(filePath: version(of: mark).imagePath)])
    }

    /// The first after of `mark`, as a look again saves it.
    private func version(of mark: Capture) -> Iteration {
        let json = IterationStore.sidecarURL(forImage: URL(filePath: mark.image.path))
        return Iteration(capturedAt: "2026-12-17T16:30:00-08:00", imagePath: IterationStore.afterImageURL(for: json, index: 1).path(percentEncoded: false),
                         gitBefore: nil, gitAfter: nil, diffStat: nil, files: [])
    }

    func testTrashTakesEveryFileOfTheCapture() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "LocantTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let mark = try writtenMark(in: dir, targets: true)
        let png = URL(filePath: mark.image.path)
        let files = [png, png.deletingPathExtension().appendingPathExtension("json"), URL(filePath: mark.targets![1].imagePath!)]
        XCTAssertTrue(files.allSatisfy { FileManager.default.fileExists(atPath: $0.path(percentEncoded: false)) })
        XCTAssertEqual(FileStore.files(of: mark), files)
        var moved: [URL] = []
        FileStore.trash(mark) { moved.append($0) } // never the real Trash in a test
        XCTAssertEqual(moved, files)
    }
}

