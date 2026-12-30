import XCTest
@testable import Locant

final class IterationStoreTests: XCTestCase {
    func testAppendRoundTripsAndNamesAfterImages() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "LocantVerify-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let sidecar = dir.appending(path: "locant-simulator-20260913-180000-ab12.json")
        var capture = Capture(
            id: "20260913-180000-ab12", createdAt: "2026-09-13T18:00:00-07:00", mode: .fix,
            image: ImageInfo(path: dir.appending(path: "locant-simulator-20260913-180000-ab12.png").path(percentEncoded: false), widthPt: 10, heightPt: 10, scale: 2, crop: nil),
            source: SourceInfo(app: AppInfo(bundleId: "com.apple.iphonesimulator", name: "Simulator"), window: nil, url: nil, simulator: nil, projectRoot: "/tmp/x", gitCommit: "abc123"),
            element: nil, note: "round it", resolved: true
        )
        let encoder = JSONEncoder()
        try encoder.encode(capture).write(to: sidecar)
        FileStore.setFinderTags(["Locant", "Simulator", "fix"], on: sidecar)
        Lifecycle.pin([sidecar])

        XCTAssertEqual(IterationStore.afterImageURL(for: sidecar, index: 1).lastPathComponent, "locant-simulator-20260913-180000-ab12-after-1.png")
        XCTAssertEqual(IterationStore.sidecarURL(forImage: URL(filePath: capture.image.path)), sidecar)

        let first = Iteration(capturedAt: "2026-09-13T18:05:00-07:00", imagePath: "/tmp/after-1.png", gitBefore: "abc123", gitAfter: "def456", diffStat: " 1 file changed", files: ["Oryne/View.swift"], frame: Frame(x: 1, y: 2, w: 3, h: 4))
        let updated = try IterationStore.append(first, to: sidecar)
        XCTAssertEqual(updated.iterations, [first])
        XCTAssertTrue(updated.resolved)

        let second = Iteration(capturedAt: "2026-09-13T18:10:00-07:00", imagePath: "/tmp/after-2.png", gitBefore: "def456", gitAfter: "def456", diffStat: nil, files: [])
        let again = try IterationStore.append(second, to: sidecar)
        XCTAssertEqual(again.iterations.count, 2)
        capture.iterations = [first, second]
        XCTAssertEqual(try IterationStore.load(sidecar), capture)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: sidecar)) as? [String: Any])
        XCTAssertEqual((json["source"] as? [String: Any])?["gitCommit"] as? String, "abc123")
        // The rewrite kept the sidecar's Finder tags and its pin (Nov 2 2026; the atomic write dropped them).
        XCTAssertEqual(try sidecar.resourceValues(forKeys: [.tagNamesKey]).tagNames, ["Locant", "Simulator", "fix"])
        XCTAssertTrue(Lifecycle.isPinned(sidecar))
    }

    private func sidecar(in dir: URL, iterations: [Iteration]) throws -> URL {
        let sidecar = dir.appending(path: "locant-oryne-20261211-021100-aaaa.json")
        var capture = Capture(
            id: "20261211-021100-aaaa", createdAt: "2026-12-11T02:11:00-08:00", mode: .fix,
            image: ImageInfo(path: dir.appending(path: "locant-oryne-20261211-021100-aaaa.png").path(percentEncoded: false), widthPt: 10, heightPt: 10, scale: 2, crop: nil),
            source: SourceInfo(app: AppInfo(bundleId: "com.malikzhang.oryne", name: "Oryne"), window: nil, url: nil, simulator: nil, projectRoot: nil),
            element: nil, note: "round it"
        )
        capture.iterations = iterations
        try JSONEncoder().encode(capture).write(to: sidecar)
        return sidecar
    }

    private func after(_ n: Int) -> Iteration {
        Iteration(capturedAt: "2026-12-11T0\(n):00:00-08:00", imagePath: "/c/after-\(n).png", gitBefore: nil, gitAfter: nil, diffStat: nil, files: [])
    }

    // specs/library.md R193: an after taken by the Trash leaves a gap; the next after never takes a name still in use.
    func testTheNextAfterTakesTheFirstFreeName() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "LocantVerify-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let sidecar = try sidecar(in: dir, iterations: [after(1), after(3)])
        for n in [1, 3] { try Data().write(to: IterationStore.afterImageURL(for: sidecar, index: n)) }
        XCTAssertEqual(try IterationStore.nextAfterImageURL(for: sidecar).lastPathComponent, "locant-oryne-20261211-021100-aaaa-after-4.png")
        try FileManager.default.removeItem(at: IterationStore.afterImageURL(for: sidecar, index: 3))
        XCTAssertEqual(try IterationStore.nextAfterImageURL(for: sidecar).lastPathComponent, "locant-oryne-20261211-021100-aaaa-after-3.png")
    }

    // R193: Move to Trash takes an after's entry out of the sidecar, and undo puts it back where it was.
    func testAnEntryLeavesAndComesBack() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "LocantVerify-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let sidecar = try sidecar(in: dir, iterations: [after(1), after(2), after(3)])
        let removed = try IterationStore.remove(imagePath: "/c/after-2.png", from: sidecar)
        XCTAssertEqual(removed.index, 1)
        XCTAssertEqual(removed.iteration, after(2))
        XCTAssertEqual(try IterationStore.load(sidecar).iterations, [after(1), after(3)])
        try IterationStore.insert(removed.iteration, at: removed.index, into: sidecar)
        XCTAssertEqual(try IterationStore.load(sidecar).iterations, [after(1), after(2), after(3)])
    }

    // R193: undo brings an after's picture back under a free name when an after saved since took its own, and its entry
    // names that picture. On Dec 21 the entry came back naming the newer after's picture.
    func testUndoBringsThePictureBackUnderAFreeName() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "LocantVerify-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let bin = dir.appending(path: "bin")
        try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
        func entry(_ n: Int, _ url: URL) -> Iteration {
            Iteration(capturedAt: "2026-12-11T0\(n):00:00-08:00", imagePath: url.path(percentEncoded: false), gitBefore: nil, gitAfter: nil, diffStat: nil, files: [])
        }
        let sidecar = try sidecar(in: dir, iterations: [])
        let one = IterationStore.afterImageURL(for: sidecar, index: 1), two = IterationStore.afterImageURL(for: sidecar, index: 2)
        try Data("one".utf8).write(to: one)
        try Data("old two".utf8).write(to: two)
        try IterationStore.append(entry(1, one), to: sidecar)
        try IterationStore.append(entry(2, two), to: sidecar)

        // Move to Trash takes the second after; a bin folder stands in for the Trash.
        let removed = try IterationStore.remove(imagePath: two.path(percentEncoded: false), from: sidecar)
        let trashed = bin.appending(path: two.lastPathComponent)
        try FileManager.default.moveItem(at: two, to: trashed)
        // A newer after takes the free name.
        let next = try IterationStore.nextAfterImageURL(for: sidecar)
        XCTAssertEqual(next, two)
        try Data("new".utf8).write(to: next)
        try IterationStore.append(entry(3, next), to: sidecar)

        let back = try IterationStore.restore(removed.iteration, at: removed.index, from: trashed, into: sidecar)
        let three = IterationStore.afterImageURL(for: sidecar, index: 3)
        XCTAssertEqual(back.imagePath, three.path(percentEncoded: false))
        XCTAssertEqual(try String(contentsOf: three, encoding: .utf8), "old two")
        XCTAssertEqual(try String(contentsOf: two, encoding: .utf8), "new", "the newer after keeps its picture")
        XCTAssertEqual(try IterationStore.load(sidecar).iterations.map(\.imagePath), [one, three, two].map { $0.path(percentEncoded: false) })

        // Its own name free, it comes back as it was.
        let again = try IterationStore.remove(imagePath: three.path(percentEncoded: false), from: sidecar)
        try FileManager.default.moveItem(at: three, to: trashed)
        XCTAssertEqual(try IterationStore.restore(again.iteration, at: again.index, from: trashed, into: sidecar), again.iteration)
        XCTAssertThrowsError(try IterationStore.restore(again.iteration, at: again.index, from: trashed, into: sidecar), "the Trash no longer has it")
        XCTAssertEqual(try IterationStore.load(sidecar).iterations.count, 3, "and no entry came back for it")
    }

    // R193: a second Move to Trash of the same after, from a Library that has not read the sidecar again, takes nothing.
    // By place it took the next entry, or ran past the end of the list and stopped the app (Dec 21).
    func testAnEntryThatLeftIsNotTakenAgain() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "LocantVerify-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let sidecar = try sidecar(in: dir, iterations: [after(1), after(2)])
        _ = try IterationStore.remove(imagePath: "/c/after-2.png", from: sidecar)
        XCTAssertThrowsError(try IterationStore.remove(imagePath: "/c/after-2.png", from: sidecar)) { error in
            XCTAssertEqual(error as? IterationStore.Failure, .noEntry("/c/after-2.png"))
        }
        XCTAssertEqual(try IterationStore.load(sidecar).iterations, [after(1)])
    }
}
