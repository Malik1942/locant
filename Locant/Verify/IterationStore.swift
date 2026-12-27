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

    /// specs/annotate.md R258: a mark's note, changed after its capture was written.
    static func setNote(_ note: String, in sidecar: URL) throws {
        var capture = try load(sidecar)
        capture.note = note
        try write(capture, to: sidecar)
    }

    enum Failure: Error, Equatable {
        /// No entry of the sidecar has this after's file: it already left.
        case noEntry(String)
    }

    /// specs/library.md R193: Move to Trash takes an after's entry out; the others keep their order. The entry is found by
    /// its file, not its place, so a second Move to Trash from a Library that has not read the sidecar again finds nothing
    /// and takes nothing (Dec 21: by place it took the next entry, or ran past the end). Returns where it was, for undo.
    @discardableResult
    static func remove(imagePath: String, from sidecar: URL) throws -> (index: Int, iteration: Iteration) {
        var capture = try load(sidecar)
        guard let index = capture.iterations.firstIndex(where: { $0.imagePath == imagePath }) else { throw Failure.noEntry(imagePath) }
        let removed = capture.iterations.remove(at: index)
        try write(capture, to: sidecar)
        return (index, removed)
    }

    /// R193: undo puts an entry back where it was.
    static func insert(_ iteration: Iteration, at index: Int, into sidecar: URL) throws {
        var capture = try load(sidecar)
        capture.iterations.insert(iteration, at: min(index, capture.iterations.count))
        try write(capture, to: sidecar)
    }

    /// R193: undo of an after's Move to Trash. Its picture comes back from `trashed` under its own name, or under the next
    /// free one when an after saved since took that name, and its entry goes back where it was, naming where the picture
    /// is. A picture that cannot come back (the Trash was emptied) brings no entry back. On Dec 21 the entry came back
    /// naming the newer after's picture, while its own stayed in the Trash.
    @discardableResult
    static func restore(_ iteration: Iteration, at index: Int, from trashed: URL, into sidecar: URL) throws -> Iteration {
        var back = iteration
        var place = URL(filePath: iteration.imagePath)
        if FileManager.default.fileExists(atPath: place.path(percentEncoded: false)) {
            place = try nextAfterImageURL(for: sidecar)
            back.imagePath = place.path(percentEncoded: false)
        }
        try FileManager.default.moveItem(at: trashed, to: place)
        try insert(back, at: index, into: sidecar)
        return back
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
