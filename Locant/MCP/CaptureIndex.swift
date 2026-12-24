import Foundation

/// v0.7.1 R53: the sidecars under the capture folder as the MCP server sees them. Nothing is
/// cached; every call reads the folder, so a capture made a second ago is already there.
struct CaptureIndex: Sendable {
    var folder: URL

    struct Entry: Sendable, Equatable {
        var capture: Capture
        var url: URL
    }

    enum Failure: Error, Equatable {
        case notFound(String)
        case unreadable(String)
    }

    /// Every capture under the folder, newest first: `createdAt`, ties broken by id (schema).
    func entries() -> [Entry] {
        let keys: [URLResourceKey] = [.isRegularFileKey]
        guard let enumerator = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: keys) else { return [] }
        var found: [Entry] = []
        let decoder = JSONDecoder()
        for case let url as URL in enumerator {
            let name = url.lastPathComponent
            guard url.pathExtension == "json", name.hasPrefix("locant-") || name.hasPrefix("deixis-"),
                  let data = try? Data(contentsOf: url),
                  let capture = try? decoder.decode(Capture.self, from: data),
                  capture.schemaVersion == 1 else { continue }
            found.append(Entry(capture: capture, url: url))
        }
        return Self.newestFirst(found)
    }

    /// Newest first: `createdAt`, ties broken by id (schema). specs/polish-1.6.md R256: each date is read once, before the
    /// sort; a new formatter in every comparison made reading 141 sidecars take a quarter of a second.
    static func newestFirst(_ entries: [Entry], date: (String) -> Date? = ISO8601DateFormatter().date(from:)) -> [Entry] {
        entries.map { (entry: $0, date: date($0.capture.createdAt)) }
            .sorted { a, b in
                if let da = a.date, let db = b.date, da != db { return da > db }
                return a.entry.capture.id > b.entry.capture.id
            }
            .map(\.entry)
    }

    func entry(id: String) -> Entry? {
        entries().first { $0.capture.id == id }
    }

    /// Sets `resolved: true` and rewrites the sidecar with every other key, and its Finder tags
    /// and pin, as they were.
    @discardableResult
    func resolve(id: String) throws -> Entry {
        guard let entry = entry(id: id) else { throw Failure.notFound(id) }
        guard let data = try? Data(contentsOf: entry.url),
              var object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw Failure.unreadable(entry.url.path(percentEncoded: false))
        }
        object["resolved"] = true
        let json = try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        try FileStore.rewrite(json, at: entry.url)
        var resolved = entry
        resolved.capture.resolved = true
        return resolved
    }

    /// specs/annotate.md R219: the marks of round `id` among `entries`, in their order.
    static func marks(ofRound id: String, among entries: [Entry]) -> [Entry] {
        entries.filter { $0.capture.round?.id == id }.sorted { ($0.capture.round?.order ?? 0) < ($1.capture.round?.order ?? 0) }
    }

    /// R219: each mark's number among the marks of its round left in `entries`, and how many there are, by capture id.
    static func places(among entries: [Entry]) -> [String: (number: Int, of: Int)] {
        var places: [String: (number: Int, of: Int)] = [:]
        for id in Set(entries.compactMap(\.capture.round?.id)) {
            let marks = self.marks(ofRound: id, among: entries)
            for (index, mark) in marks.enumerated() { places[mark.capture.id] = (index + 1, marks.count) }
        }
        return places
    }

    /// One line for `list_captures`: id, when, mode, app, the element in the payload's words, the round and the mark's
    /// place in it (R219), note, state.
    static func summaryLine(_ c: Capture, place: (number: Int, of: Int)? = nil) -> String {
        var parts = [c.id, c.createdAt, c.mode.rawValue, c.source.app.name, elementSummary(c)]
        if let round = c.round, let place { parts.append("round \(round.id), mark \(place.number) of \(place.of)") }
        if !c.note.isEmpty { parts.append("note: \"\(c.note)\"") }
        parts.append(c.resolved ? "resolved" : "unresolved")
        return parts.joined(separator: " · ")
    }

    static func elementSummary(_ c: Capture) -> String {
        if let targets = c.targets, targets.count > 1 {
            return "\(targets.count) elements: " + targets.map { $0.element.identifier ?? $0.element.domReadout ?? $0.element.label ?? $0.element.role }.joined(separator: ", ")
        }
        if let e = c.element {
            var s = e.role
            if let id = e.identifier { s += " id=\(id)" } else if let handle = e.domReadout { s += " \(handle)" } else if let label = e.label { s += " \"\(label)\"" } else { s += " (no identifier)" }
            return s
        }
        if let elements = c.elements, !elements.isEmpty { return "drawn frame with \(elements.count) elements" }
        return "no element"
    }
}
