import XCTest
@testable import Locant

final class CaptureIndexTests: XCTestCase {
    /// specs/polish-1.6.md R256: the captures come newest first, ties broken by id, and each one's date is read once. A
    /// formatter for every comparison made each read of 141 sidecars take a quarter of a second (Dec 22, 2026).
    func testNewestFirstReadsEachDateOnce() throws {
        let formatter = ISO8601DateFormatter()
        // 200 captures over 100 minutes, two to a minute, so half the order comes from the tie on id.
        let entries = (0..<200).map { i in
            CaptureIndex.Entry(capture: Self.capture(id: String(format: "20261222-%04d", i),
                                                     createdAt: formatter.string(from: Date(timeIntervalSince1970: 1_797_900_000 + Double(i / 2) * 60))),
                               url: URL(filePath: "/tmp/\(i).json"))
        }
        var reads = 0
        let sorted = CaptureIndex.newestFirst(entries.shuffled()) { reads += 1; return formatter.date(from: $0) }
        XCTAssertEqual(sorted.map(\.capture.id), entries.reversed().map(\.capture.id))
        XCTAssertEqual(reads, entries.count)
    }

    private static func capture(id: String, createdAt: String) -> Capture {
        Capture(
            id: id, createdAt: createdAt, mode: .fix,
            image: ImageInfo(path: "", widthPt: 10, heightPt: 10, scale: 2, crop: nil),
            source: SourceInfo(app: AppInfo(bundleId: "com.apple.Safari", name: "Safari"), window: nil, url: nil, simulator: nil, projectRoot: nil),
            element: nil, note: ""
        )
    }

    /// `resolve_capture` rewrites the sidecar; the Finder tags and the pin `FileStore.write` and
    /// Lifecycle put on it must still be there afterwards (Nov 2 2026; the atomic write dropped them).
    func testResolveKeepsTheSidecarsTagsAndPin() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "LocantIndex-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let capture = Capture(
            id: "20260914-100000-aaaa", createdAt: "2026-09-14T10:00:00-07:00", mode: .fix,
            image: ImageInfo(path: "", widthPt: 10, heightPt: 10, scale: 2, crop: nil),
            source: SourceInfo(app: AppInfo(bundleId: "com.apple.iphonesimulator", name: "Simulator"), window: nil, url: nil, simulator: nil, projectRoot: "/Users/me/Code/Oryne"),
            element: nil, note: "round it"
        )
        let written = try FileStore(directory: dir).write(png: Data([0x89, 0x50, 0x4E, 0x47]), capture: capture)
        let sidecar = IterationStore.sidecarURL(forImage: URL(filePath: written.image.path))
        Lifecycle.pin([sidecar])
        let tags = ["Locant", "Simulator", "fix", "Oryne"]
        XCTAssertEqual(try sidecar.resourceValues(forKeys: [.tagNamesKey]).tagNames, tags)

        let index = CaptureIndex(folder: dir)
        let resolved = try index.resolve(id: capture.id)
        XCTAssertTrue(resolved.capture.resolved)
        XCTAssertEqual(try IterationStore.load(sidecar).resolved, true)
        XCTAssertEqual(try sidecar.resourceValues(forKeys: [.tagNamesKey]).tagNames, tags, "the JSON keeps the tags its PNG has")
        XCTAssertEqual(try URL(filePath: written.image.path).resourceValues(forKeys: [.tagNamesKey]).tagNames, tags)
        XCTAssertTrue(Lifecycle.isPinned(sidecar))

        // The helper on its own: every attribute comes back, and a file without any is just written.
        let plain = dir.appending(path: "plain.json")
        try FileStore.rewrite(Data("{}".utf8), at: plain)
        XCTAssertEqual(try String(contentsOf: plain, encoding: .utf8), "{}")
        XCTAssertNil(FileStore.extendedAttributes(of: plain)["com.apple.metadata:_kMDItemUserTags"])
        XCTAssertTrue(Set(FileStore.extendedAttributes(of: sidecar).keys).isSuperset(of: ["com.apple.metadata:_kMDItemUserTags", Lifecycle.pinAttribute]))
    }
}
