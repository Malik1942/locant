import Foundation

/// R34: iterations live in the capture's own sidecar. The file is rewritten whole, keeping its
/// Finder tags and pin; last writer wins, and the app never caches sidecars.
enum IterationStore {
    static func load(_ sidecar: URL) throws -> Capture {
        try JSONDecoder().decode(Capture.self, from: Data(contentsOf: sidecar))
    }

    @discardableResult
    static func append(_ iteration: Iteration, to sidecar: URL) throws -> Capture {
        var capture = try load(sidecar)
        capture.iterations.append(iteration)
        try write(capture, to: sidecar)
        return capture
    }

    /// specs/library.md R193: Move to Trash takes an after's entry out; the others keep their order.
    @discardableResult
    static func remove(iterationAt index: Int, from sidecar: URL) throws -> Iteration {
        var capture = try load(sidecar)
        let removed = capture.iterations.remove(at: index)
        try write(capture, to: sidecar)
        return removed
    }

    /// R193: undo puts an entry back where it was.
    static func insert(_ iteration: Iteration, at index: Int, into sidecar: URL) throws {
        var capture = try load(sidecar)
        capture.iterations.insert(iteration, at: min(index, capture.iterations.count))
        try write(capture, to: sidecar)
    }

    /// The next after's file: the first `-after-<n>.png` from one past the entries that no file holds, so an after taken by
    /// the Trash (R193) never lets a new one overwrite another.
    static func nextAfterImageURL(for sidecar: URL) throws -> URL {
        var index = try load(sidecar).iterations.count + 1
        while FileManager.default.fileExists(atPath: afterImageURL(for: sidecar, index: index).path(percentEncoded: false)) { index += 1 }
        return afterImageURL(for: sidecar, index: index)
    }

    /// `locant-<slug>-<id>-after-<n>.png` beside the sidecar.
    static func afterImageURL(for sidecar: URL, index: Int) -> URL {
        let base = sidecar.deletingPathExtension().lastPathComponent
        return sidecar.deletingLastPathComponent().appending(path: "\(base)-after-\(index).png")
    }

    static func sidecarURL(forImage png: URL) -> URL {
        png.deletingPathExtension().appendingPathExtension("json")
    }

    private static func write(_ capture: Capture, to sidecar: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try FileStore.rewrite(encoder.encode(capture), at: sidecar)
    }
}
