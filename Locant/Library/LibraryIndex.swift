import CoreGraphics
import Foundation
import ImageIO

/// specs/library.md R188: elements and their versions, computed from the sidecars each time they are read. There is no
/// second database; the sidecars stay the only record.
struct LibraryIndex: Sendable, Equatable {
    struct Source: Sendable, Equatable {
        var capture: Capture
        var sidecar: URL
    }

    /// A picture of the element that differs from the one before it: a capture, or an after found by a handle (R203, R208).
    struct Version: Identifiable, Sendable, Equatable {
        enum Kind: Sendable, Equatable {
            case capture
            /// Its place in the capture's `iterations`.
            case after(Int)
        }

        var id: String
        /// From 1, in the order the versions were made.
        var number: Int
        var date: Date
        var imagePath: String
        /// The rectangle the picture covers and the element's frame in it, global points, when they were recorded.
        var crop: Frame?
        var frame: Frame?
        var captureID: String
        var sidecar: URL
        var kind: Kind
        var diffStat: String?
        var files: [String]
    }

    struct Note: Sendable, Equatable {
        var text: String
        /// The version it was written on.
        var version: Int
        var date: Date
    }

    struct Element: Identifiable, Sendable, Equatable {
        /// Its first capture's id.
        var id: String
        /// R190.
        var name: String
        /// The latest capture's page, `localhost:5173/settings`; for an app, the app.
        var page: String
        /// R191, R202: the folder's name, else the host and port, else the app.
        var project: String
        /// `Card.tsx:42`, in the mono face; nil when no single file is known.
        var sourceLine: String?
        /// The file `sourceLine` names, as recorded (absolute when Locant found it on this Mac).
        var sourceFile: String?
        /// First to latest.
        var versions: [Version]
        /// Newest first.
        var notes: [Note]
        var role: String
        /// The sidecar of every capture that is part of it, oldest first, those whose note joined a version included.
        var sidecars: [URL]

        var latest: Date { versions.last?.date ?? .distantPast }
        var first: Date { versions.first?.date ?? .distantPast }

        /// R191: a search matches names, notes, pages, and source files; an empty one keeps everything.
        func matches(_ query: String) -> Bool {
            let words = query.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !words.isEmpty else { return true }
            return ([name, page, project, sourceLine ?? "", sourceFile ?? ""] + notes.map(\.text))
                .contains { $0.localizedCaseInsensitiveContains(words) }
        }
    }

    /// Latest version first.
    var elements: [Element]

    /// The elements of `sources`. Reference captures are not in the Library. `identical` says whether a capture looks
    /// exactly like the version before it over the element's frame, in which case its note joins that version (R203.1).
    static func build(_ sources: [Source], paths: Paths = .disk,
                      identical: (Version, Version) -> Bool = { a, b in Pictures.identical(a, b) }) -> LibraryIndex {
        let formatter = ISO8601DateFormatter()
        let dated: [(source: Source, date: Date)] = sources
            .filter { $0.capture.mode == .fix }
            .compactMap { source in formatter.date(from: source.capture.createdAt).map { (source, $0) } }
            .sorted { $0.date != $1.date ? $0.date < $1.date : $0.source.capture.id < $1.source.capture.id }
        let projects = Self.projects(of: dated.map(\.source.capture), paths: paths)
        let handles = dated.enumerated().map { index, item in
            ElementIdentity.handles(of: item.source.capture, project: projects[index], paths: paths)
        }
        let elements = ElementIdentity.group(handles).map { members in
            element(of: members.map { dated[$0] }, projects: members.map { projects[$0] }, paths: paths, formatter: formatter, identical: identical)
        }
        return LibraryIndex(elements: elements.sorted { $0.latest != $1.latest ? $0.latest > $1.latest : $0.id > $1.id })
    }

    /// The projects for R191's filter, by latest version.
    var projects: [String] {
        var seen: [String] = []
        for element in elements where !seen.contains(element.project) { seen.append(element.project) }
        return seen
    }

    // MARK: Private

    /// One element from its captures, oldest first.
    private static func element(of members: [(source: Source, date: Date)], projects: [String?], paths: Paths,
                                formatter: ISO8601DateFormatter, identical: (Version, Version) -> Bool) -> Element {
        enum Event { case capture(Int), after(Int, Int, Date) }
        var events: [(date: Date, event: Event)] = []
        for (m, member) in members.enumerated() {
            events.append((member.date, .capture(m)))
            for (i, iteration) in member.source.capture.iterations.enumerated() where iteration.match != nil {
                guard let date = formatter.date(from: iteration.capturedAt) else { continue }
                events.append((date, .after(m, i, date)))
            }
        }
        events.sort { $0.date < $1.date }

        var versions: [Version] = []
        var notes: [Note] = []
        for (date, event) in events {
            switch event {
            case .capture(let m):
                let capture = members[m].source.capture
                let candidate = Version(id: capture.id, number: versions.count + 1, date: date, imagePath: capture.image.path,
                                        crop: capture.image.crop, frame: capture.element?.frame, captureID: capture.id,
                                        sidecar: members[m].source.sidecar, kind: .capture, diffStat: nil, files: [])
                let joins = versions.last.map { identical($0, candidate) } ?? false
                if !joins { versions.append(candidate) }
                let text = capture.note.trimmingCharacters(in: .whitespacesAndNewlines)
                if !text.isEmpty { notes.append(Note(text: text, version: versions.count, date: date)) }
            case .after(let m, let i, let date):
                let capture = members[m].source.capture
                let iteration = capture.iterations[i]
                versions.append(Version(id: "\(capture.id)-after-\(i + 1)", number: versions.count + 1, date: date,
                                        imagePath: iteration.imagePath, crop: iteration.crop, frame: iteration.frame, captureID: capture.id,
                                        sidecar: members[m].source.sidecar, kind: .after(i), diffStat: iteration.diffStat, files: iteration.files))
            }
        }

        let latest = members.last!.source.capture
        let line = sourceLine(of: latest)
        return Element(
            id: members.first!.source.capture.id,
            name: name(of: latest),
            page: page(of: latest),
            project: projectName(projects.last ?? nil, capture: latest),
            sourceLine: line.map { "\(($0.file as NSString).lastPathComponent)\($0.line.map { ":\($0)" } ?? "")" },
            sourceFile: line?.file,
            versions: versions,
            notes: notes.reversed(),
            role: latest.element?.role ?? "element",
            sidecars: members.map(\.source.sidecar)
        )
    }

    /// R190: the label, else its text, else its identifier, else the first line of its note, else its role. One line.
    static func name(of capture: Capture) -> String {
        func line(_ text: String?) -> String? {
            guard let first = text?.split(whereSeparator: \.isNewline).first?.trimmingCharacters(in: .whitespaces), !first.isEmpty else { return nil }
            return first
        }
        guard let element = capture.element else { return line(capture.note) ?? "Frame" }
        return ElementIdentity.name(of: element) ?? line(element.identifier) ?? line(capture.note) ?? element.role
    }

    private static func page(of capture: Capture) -> String {
        if let url = capture.source.url, let host = ElementIdentity.hostAndPort(of: url), let path = ElementIdentity.page(of: url) {
            return host + path
        }
        if let simulator = capture.source.simulator { return simulator.device }
        return capture.source.app.name
    }

    /// The file and line R189 shows: `component.source`, else a hint in one file only.
    private static func sourceLine(of capture: Capture) -> (file: String, line: Int?)? {
        guard let element = capture.element else { return nil }
        if let location = element.component?.source { return (location.file, location.line) }
        if let hint = element.sourceHint, hint.kind == .only, hint.places.count == 1 {
            let place = hint.places[0]
            return (place.file, place.lines.count == 1 ? place.lines[0] : nil)
        }
        return nil
    }

    private static func projectName(_ project: String?, capture: Capture) -> String {
        guard let project else { return capture.source.simulator?.appBundleId ?? capture.source.app.name }
        return project.hasPrefix("/") ? (project as NSString).lastPathComponent : project
    }

    /// R202: a page's project is the folder its dev server ran in, else the repository of its source hint's file, else that
    /// of another capture from the same host and port, else the host and port. An app's is its project folder; nil
    /// leaves the app to stand for it. Folders are read through their worktrees.
    static func projects(of captures: [Capture], paths: Paths) -> [String?] {
        var found: [String?] = captures.map { capture in
            guard capture.source.url != nil else { return capture.source.projectRoot.map(paths.repositoryPath) }
            if let root = capture.source.devServerRoot { return paths.repositoryPath(root) }
            let files = [capture.element?.sourceHint?.places.first?.file, capture.element?.component?.source?.file].compactMap { $0 }
            return files.filter { $0.hasPrefix("/") }.lazy.compactMap(paths.repository(of:)).first
        }
        var byHost: [String: String] = [:]
        for (capture, project) in zip(captures, found) {
            if let url = capture.source.url, let host = ElementIdentity.hostAndPort(of: url), let project { byHost[host] = project }
        }
        for (index, capture) in captures.enumerated() where found[index] == nil {
            guard let url = capture.source.url, let host = ElementIdentity.hostAndPort(of: url) else { continue }
            found[index] = byHost[host] ?? host
        }
        return found
    }
}

/// specs/library.md R203.1: whether two versions are the same picture over the element's frame.
enum Pictures {
    static func identical(_ a: LibraryIndex.Version, _ b: LibraryIndex.Version) -> Bool {
        guard let pa = picture(a), let pb = picture(b) else { return false }
        return ImageDiff.elementIdentical(pa, pb)
    }

    static func picture(_ version: LibraryIndex.Version) -> ImageDiff.Picture? {
        guard let crop = version.crop, let frame = version.frame, let image = image(at: version.imagePath) else { return nil }
        return ImageDiff.Picture(image: image, crop: crop.cgRect, element: frame.cgRect)
    }

    static func image(at path: String) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(URL(filePath: path) as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }
}
