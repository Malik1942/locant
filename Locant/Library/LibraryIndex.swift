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
        /// The capture's pixels per point, for a picture with no recorded crop.
        var scale: Double
        var captureID: String
        var sidecar: URL
        var kind: Kind
        var diffStat: String?
        var files: [String]
        /// R203.1: the sidecars of the captures whose pictures were identical to this one, so that only their notes show,
        /// on this version.
        var joined: [URL] = []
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
        /// What `page` is: Page, Simulator, or App.
        var pageTitle: String
        /// R191, R202: the folder's name, else the host and port, else the app.
        var project: String
        /// `project` is a page's host and port, as no project is known for it.
        var projectIsPort: Bool
        /// `Card.tsx:42`, in the mono face; nil when no single file is known.
        var sourceLine: String?
        /// The file `sourceLine` names, as recorded (absolute when Locant found it on this Mac).
        var sourceFile: String?
        /// It was there when the capture was made, and is not now.
        var sourceGone: Bool
        /// First to latest.
        var versions: [Version]
        /// Newest first.
        var notes: [Note]
        var role: String
        /// The sidecar of every capture that is part of it, oldest first, those whose note joined a version included.
        var sidecars: [URL]

        var latest: Date { versions.last?.date ?? .distantPast }
        var first: Date { versions.first?.date ?? .distantPast }

        /// R191: a search matches names, notes, pages, projects, and source files, each of its words in any of them; an empty one
        /// keeps everything.
        func matches(_ query: String) -> Bool {
            let words = query.split(whereSeparator: \.isWhitespace)
            guard !words.isEmpty else { return true }
            let texts = [name, page, project, sourceLine ?? "", sourceFile ?? ""] + notes.map(\.text)
            return words.allSatisfy { word in texts.contains { $0.localizedCaseInsensitiveContains(word) } }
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
        let projects = Self.projects(of: dated.map { ($0.source.capture, $0.date) }, paths: paths)
        let handles = dated.enumerated().map { index, item in
            ElementIdentity.handles(of: item.source.capture, project: projects[index], paths: paths)
        }
        let elements = ElementIdentity.group(handles).map { members in
            element(of: members.map { dated[$0] }, projects: members.map { projects[$0] }, paths: paths, formatter: formatter, identical: identical)
        }
        return LibraryIndex(elements: elements.sorted { $0.latest != $1.latest ? $0.latest > $1.latest : $0.id > $1.id })
    }

    /// The elements of every capture under `folder`, as `build` reads them.
    static func load(_ folder: URL, paths: Paths = .disk,
                     identical: (Version, Version) -> Bool = { a, b in Pictures.identical(a, b) }) -> LibraryIndex {
        build(CaptureIndex(folder: folder).entries().map { Source(capture: $0.capture, sidecar: $0.url) }, paths: paths, identical: identical)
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
                                        crop: capture.image.crop, frame: capture.element?.frame, scale: capture.image.scale, captureID: capture.id,
                                        sidecar: members[m].source.sidecar, kind: .capture, diffStat: nil, files: [])
                let joins = versions.last.map { identical($0, candidate) } ?? false
                if joins { versions[versions.count - 1].joined.append(members[m].source.sidecar) } else { versions.append(candidate) }
                let text = capture.note.trimmingCharacters(in: .whitespacesAndNewlines)
                if !text.isEmpty { notes.append(Note(text: text, version: versions.count, date: date)) }
            case .after(let m, let i, let date):
                let capture = members[m].source.capture
                let iteration = capture.iterations[i]
                versions.append(Version(id: "\(capture.id)-after-\(i + 1)", number: versions.count + 1, date: date,
                                        imagePath: iteration.imagePath, crop: iteration.crop, frame: iteration.frame, scale: capture.image.scale,
                                        captureID: capture.id,
                                        sidecar: members[m].source.sidecar, kind: .after(i), diffStat: iteration.diffStat, files: iteration.files))
            }
        }

        let latest = members.last!.source.capture
        let line = sourceLine(of: latest)
        return Element(
            id: members.first!.source.capture.id,
            name: name(of: latest),
            page: page(of: latest),
            pageTitle: latest.source.url != nil ? "Page" : latest.source.simulator != nil ? "Simulator" : "App",
            project: projectName(projects.last ?? nil, capture: latest),
            projectIsPort: latest.source.url.flatMap(ElementIdentity.hostAndPort).map { $0 == projects.last ?? nil } ?? false,
            sourceLine: line.map { "\(($0.file as NSString).lastPathComponent)\($0.line.map { ":\($0)" } ?? "")" },
            sourceFile: line?.file,
            sourceGone: line.map { $0.file.hasPrefix("/") && paths.isGone($0.file) } ?? false,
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
    /// of the capture nearest in time from the same host and port, else the host and port. An app's is its project folder;
    /// nil leaves the app to stand for it. Folders are read through their worktrees. Most projects run on 5173 or 3000:
    /// the newest project on a port took every older capture there (Dec 21).
    static func projects(of captures: [(capture: Capture, date: Date)], paths: Paths) -> [String?] {
        var found: [String?] = captures.map { capture, _ in
            guard capture.source.url != nil else { return capture.source.projectRoot.map(paths.repositoryPath) }
            if let root = capture.source.devServerRoot { return paths.repositoryPath(root) }
            let files = [capture.element?.sourceHint?.places.first?.file, capture.element?.component?.source?.file].compactMap { $0 }
            return files.filter { $0.hasPrefix("/") }.lazy.compactMap(paths.repository(of:)).first
        }
        var byHost: [String: [(date: Date, project: String)]] = [:]
        for ((capture, date), project) in zip(captures, found) {
            if let url = capture.source.url, let host = ElementIdentity.hostAndPort(of: url), let project {
                byHost[host, default: []].append((date, project))
            }
        }
        for (index, (capture, date)) in captures.enumerated() where found[index] == nil {
            guard let url = capture.source.url, let host = ElementIdentity.hostAndPort(of: url) else { continue }
            let nearest = byHost[host]?.min { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) }
            found[index] = nearest?.project ?? host
        }
        return found
    }
}

// MARK: - The list (R189, R191)

extension LibraryIndex {
    /// R189: a day of the rail. Its rows are the elements with versions, its singles those with one, latest first.
    struct Day: Equatable, Identifiable {
        /// The day's first moment.
        var date: Date
        var rows: [Element]
        var singles: [Element]

        var id: Date { date }
        var count: Int { rows.count + singles.count }
    }

    /// R191: the projects shown in the filter, by latest version, and those past `count`, which go in a menu. A page's port
    /// with no known project goes there too, last, unless there is nothing else to show.
    func projectFilters(_ count: Int = 4) -> (shown: [String], more: [String]) {
        let ports = Set(elements.filter(\.projectIsPort).map(\.project))
        let named = projects.filter { !ports.contains($0) }
        let first = named.isEmpty ? projects : named
        return (Array(first.prefix(count)), Array(first.dropFirst(count)) + (named.isEmpty ? [] : projects.filter(ports.contains)))
    }

    /// R189, R191: the elements of `project` (all when nil) that match `query`, on the day of their latest version, newest
    /// day first. A day with nothing left is not there.
    func days(project: String?, query: String, calendar: Calendar = .current) -> [Day] {
        var days: [Day] = []
        for element in elements where (project == nil || element.project == project) && element.matches(query) {
            let date = calendar.startOfDay(for: element.latest)
            if days.last?.date != date { days.append(Day(date: date, rows: [], singles: [])) }
            if element.versions.count > 1 { days[days.count - 1].rows.append(element) } else { days[days.count - 1].singles.append(element) }
        }
        return days
    }

    /// The list's order, which the element page follows (R192): day by day, its rows, then its singles.
    func ordered(project: String?, query: String, calendar: Calendar = .current) -> [Element] {
        days(project: project, query: query, calendar: calendar).flatMap { $0.rows + $0.singles }
    }

    /// R192: where an element stands among those the list shows, and the ones beside it.
    struct Place: Equatable {
        var number: Int
        var count: Int
        var previous: String?
        var next: String?
    }

    func place(of id: String, project: String?, query: String, calendar: Calendar = .current) -> Place? {
        let order = ordered(project: project, query: query, calendar: calendar).map(\.id)
        guard let at = order.firstIndex(of: id) else { return nil }
        return Place(number: at + 1, count: order.count, previous: at > 0 ? order[at - 1] : nil, next: at + 1 < order.count ? order[at + 1] : nil)
    }
}

// MARK: - The element page (R192)

extension LibraryIndex {
    /// R192: which two versions the stage compares, by number. The picked one is on the right; the one before it is on the
    /// left until another is chosen. The first has none before it: it is compared with the second, and stays on the left.
    struct Pick: Equatable {
        private(set) var picked: Int
        private var chosen: Int?
        /// The side of the stage you clicked last, and the one Flip shows.
        private(set) var side = Side.picked
        let count: Int

        enum Side { case picked, compared }

        init(picked: Int, count: Int) {
            self.count = max(count, 1)
            self.picked = min(max(picked, 1), self.count)
        }

        /// The one the picked one is compared with: the chosen one, else the one before it, and for the first the second.
        var compared: Int? {
            if let chosen, chosen != picked { return chosen }
            return picked > 1 ? picked - 1 : count > 1 ? 2 : nil
        }

        /// The versions on the stage, left to right.
        var sides: [Int] {
            guard let compared else { return [picked] }
            return picked == 1 ? [picked, compared] : [compared, picked]
        }

        /// They are every version: this comparison and all versions are one picture (R193).
        var showsAll: Bool { sides.count == count }

        /// The arrows, the strip, and ⌫ are the compared one's. Of two versions there is no other to compare with.
        var movesCompared: Bool { side == .compared && !showsAll }

        /// The version they are for.
        var selected: Int { movesCompared ? compared ?? picked : picked }

        /// A click on one of the two on the stage.
        mutating func select(_ number: Int) {
            guard sides.contains(number) else { return }
            side = number == picked ? .picked : .compared
        }

        /// A click in the strip: the version comes to the selected side. The picked one is on the stage already.
        mutating func pick(_ number: Int) {
            if movesCompared, number != picked { return compare(number) }
            if movesCompared { return select(number) }
            side = .picked
            picked = min(max(number, 1), count)
            chosen = nil
        }

        /// An ⌥-click in the strip. A version is never compared with itself.
        mutating func compare(_ number: Int) {
            guard (1...count).contains(number), number != picked else { return }
            chosen = number
        }

        /// ← and →: the selected side moves. The compared one passes over the picked one and stops at the ends; when the
        /// picked one moves, a chosen left one stays.
        mutating func move(by step: Int) {
            if movesCompared, let compared {
                return compare(compared + step == picked ? compared + 2 * step : compared + step)
            }
            side = .picked
            picked = min(max(picked + step, 1), count)
        }

        /// The same comparison after the versions were read again: a version is its picture's file, and its number changes when
        /// one before it leaves. When the picked one left, the next one still there takes its place, else the last; when the
        /// compared one did, it is the one before the picked one again.
        func kept(from old: [Version], to new: [Version]) -> Pick {
            func now(_ version: Version) -> Int? { new.first { $0.imagePath == version.imagePath }?.number }
            var pick = Pick(picked: old.dropFirst(picked - 1).lazy.compactMap(now).first ?? new.count, count: new.count)
            pick.chosen = old.first { $0.number == chosen }.flatMap(now)
            pick.side = side
            return pick
        }
    }

    /// R192: the versions one key would bring to the stage, for their pictures to be read before: → and ←, inside the element
    /// and past its ends, then D and A.
    func ahead(of element: Element, pick: Pick, place: Place?) -> [Version] {
        func shown(_ element: Element, _ pick: Pick) -> [Version] { pick.sides.map { element.versions[$0 - 1] } }
        func moved(_ step: Int) -> [Version] {
            var pick = pick
            pick.move(by: step)
            return shown(element, pick)
        }
        func opened(_ id: String?, version: Int? = nil) -> [Version] {
            elements.first { $0.id == id }.map { shown($0, Pick(picked: version ?? $0.versions.count, count: $0.versions.count)) } ?? []
        }
        return moved(1) + moved(-1) + opened(place?.next, version: 1) + opened(place?.previous) + opened(place?.next)
    }

    /// R192: what an element's page says about it. With one version it says each thing once: the stage has its date.
    struct Facts: Equatable {
        /// How many versions, First and Latest, the strip, and a number over each picture and beside each note.
        var versions: Bool
        /// Not when the name is the note's first line (R190): the note says it, whole.
        var name: Bool
        /// A date above each note, unless the one note was made with the one version.
        var noteDates: Bool

        init(_ element: Element) {
            versions = element.versions.count > 1
            let first = element.notes.first?.text.split(whereSeparator: \.isNewline).first?.trimmingCharacters(in: .whitespaces)
            name = versions || first != element.name
            noteDates = versions || element.notes.count > 1 || element.notes.contains { $0.date != element.latest }
        }
    }

    /// R192: where each picture sits in a cell so that all are drawn at one scale, in points, with the elements' top left
    /// corners level. `pixels` is each picture's size in pixels.
    static func stage(_ pictures: [(version: Version, pixels: CGSize)]) -> (cell: CGSize, pictures: [CGRect]) {
        let placed = pictures.map { version, pixels -> (size: CGSize, offset: CGPoint) in
            (version.points(pixels), version.elementInPicture?.origin ?? .zero)
        }
        let left = placed.map(\.offset.x).max() ?? 0, top = placed.map(\.offset.y).max() ?? 0
        let rects = placed.map { CGRect(x: left - $0.offset.x, y: top - $0.offset.y, width: $0.size.width, height: $0.size.height) }
        return (CGSize(width: rects.map(\.maxX).max() ?? 0, height: rects.map(\.maxY).max() ?? 0), rects)
    }

    /// R192: how large the stage draws pictures that share `cell`: as large as fits `available`, but no larger than sharp, one
    /// pixel of a screen with `display` pixels to a point for each of their own. That never makes one smaller than its element
    /// was on screen, as it would a capture from a screen with fewer pixels.
    static func stageScale(_ pictures: [(version: Version, pixels: CGSize)], cell: CGSize, in available: CGSize, display: CGFloat) -> CGFloat {
        let own = pictures.map { version, pixels in pixels.width / max(version.points(pixels).width, 1) }.min() ?? 1
        let sharp = max(own / max(display, 1), 1)
        return max(min(available.width / max(cell.width, 1), available.height / max(cell.height, 1), sharp), 0.05)
    }

    /// R192: what Slide shows of a picture whose place is `picture`: up to the line on side 0, the left one, and from the line on
    /// on side 1. With none of it there, it is the line itself, 1 pt wide.
    static func part(of picture: CGRect, side: Int, line: CGFloat) -> CGRect {
        let left = side == 0 ? picture.minX : max(picture.minX, line), right = side == 0 ? min(picture.maxX, line) : picture.maxX
        return CGRect(x: left < right ? left : line - 0.5, y: picture.minY, width: left < right ? right - left : 1, height: picture.height)
    }

    /// R192: the stage's cell as it is drawn, and how much of it shows in the room it has. The rest is reached by scrolling.
    /// Whole points, never less than the pictures need: during a pinch SwiftUI drops a scroll it is asked for where its scroll
    /// view, rounded, comes out half a point narrower than what is in it.
    struct Fit: Equatable {
        let cell: CGSize
        let view: CGSize

        init(cell: CGSize, in room: CGSize) {
            func whole(_ length: CGFloat) -> CGFloat { (length - 0.01).rounded(.up) }
            self.cell = CGSize(width: whole(cell.width), height: whole(cell.height))
            view = CGSize(width: min(self.cell.width, room.width), height: min(self.cell.height, room.height))
        }

        var hidden: CGSize { CGSize(width: cell.width - view.width, height: cell.height - view.height) }

        /// Where to scroll after a zoom from `old`, scrolled to `place`, for the picture to grow or shrink around `point`, which
        /// is given from the middle of what shows: what was there stays there, as far as the picture goes.
        func scrolled(from old: Fit, at place: CGPoint, around point: CGPoint) -> CGPoint {
            func along(_ axis: KeyPath<CGPoint, CGFloat>, _ size: KeyPath<CGSize, CGFloat>) -> CGFloat {
                let under = min(place[keyPath: axis], old.hidden[keyPath: size]) + old.view[keyPath: size] / 2 + point[keyPath: axis]
                let now = under / max(old.cell[keyPath: size], 1) * cell[keyPath: size]
                return min(max(now - view[keyPath: size] / 2 - point[keyPath: axis], 0), hidden[keyPath: size])
            }
            return CGPoint(x: along(\.x, \.width), y: along(\.y, \.height))
        }
    }
}

// MARK: - The small pictures (R261)

extension LibraryIndex {
    /// The size of a version's small picture in a line `height` tall: the capture's own proportions, so nothing stands
    /// around it. A very narrow one is not drawn narrower than `tileNarrowest` of the height; a wide one stops at
    /// `tileWidest` and is lower instead, down to `tileLowest`. `tile` cuts what then does not fit.
    static func tileSize(_ version: Version, height: CGFloat) -> CGSize {
        // The proportions come from the recorded crop, so the list has its places before a picture is read. Every capture
        // records one; a picture without one is cut to 16 by 9.
        let ratio = version.crop.flatMap { $0.w > 0 && $0.h > 0 ? $0.w / $0.h : nil } ?? 16 / 9
        let widest = LibraryTokens.tileWidest * height
        guard ratio * height > widest else {
            return CGSize(width: (max(ratio, LibraryTokens.tileNarrowest) * height).rounded(), height: height)
        }
        return CGSize(width: widest.rounded(), height: max(widest / ratio, LibraryTokens.tileLowest * height).rounded())
    }

    /// Where a version's whole picture is drawn in a small one of `tile`'s size: it covers the tile, and what is cut off is
    /// what lies farthest from the element. `pixels` is the picture's size in pixels.
    static func tile(_ version: Version, pixels: CGSize, in tile: CGSize) -> CGRect {
        let picture = version.points(pixels)
        guard picture.width > 0, picture.height > 0 else { return CGRect(origin: .zero, size: tile) }
        let bounds = CGRect(origin: .zero, size: picture)
        let scale = max(tile.width / picture.width, tile.height / picture.height)
        // A frame that is not in its picture says nothing about it.
        let element = version.elementInPicture?.intersection(bounds) ?? bounds
        let middle = element.isEmpty ? bounds : element
        func origin(_ tile: CGFloat, _ picture: CGFloat, _ middle: CGFloat) -> CGFloat {
            min(max(tile / 2 - middle * scale, tile - picture * scale), 0)
        }
        return CGRect(x: origin(tile.width, picture.width, middle.midX), y: origin(tile.height, picture.height, middle.midY),
                      width: picture.width * scale, height: picture.height * scale)
    }
}

extension LibraryIndex.Version {
    /// The picture's size in points: its crop's, else its pixels by the capture's scale.
    func points(_ pixels: CGSize) -> CGSize {
        crop.map { CGSize(width: $0.w, height: $0.h) } ?? CGSize(width: pixels.width / max(scale, 1), height: pixels.height / max(scale, 1))
    }

    /// The element's frame in the picture, in points, when both were recorded.
    var elementInPicture: CGRect? {
        guard let crop, let frame else { return nil }
        return CGRect(x: frame.x - crop.x, y: frame.y - crop.y, width: frame.w, height: frame.h)
    }
}

// MARK: - Move to Trash (R193)

extension LibraryIndex {
    /// What Move to Trash takes for a version.
    struct TrashPlan: Equatable {
        /// The files that go to the Trash.
        var files: [URL]
        /// The entry an after leaves in its capture's sidecar, by its image's path: found by its file, not its place.
        var removesIteration: String?
        /// How many of the afters that go with a capture the Library shows, which an alert says first. Old afters
        /// (R208) go too, uncounted: the alert said "27 versions" of a capture the Library showed with 3 (Dec 21).
        var afters: Int
    }

    /// A capture whose note joined a version (R203.1), as Move to Trash reads it: what it is, its sidecar, and its folder.
    struct Joined {
        var capture: Capture
        var sidecar: URL
        var folderListing: [URL]
    }

    /// R193: an after goes alone, and its entry leaves the sidecar. A capture goes with its sidecar, its note, the further
    /// crops of its set (v0.8 R58), and every after saved from it, those the Library does not show included.
    /// `folderListing` is the capture's folder. Either goes with the captures whose notes `joined` it (R203.1), each as a
    /// capture goes: left behind, the first of them came back as the version just taken (Dec 21).
    static func trash(_ version: Version, capture: Capture, folderListing: [URL], joined: [Joined] = []) -> TrashPlan {
        var plan = if case .after = version.kind {
            TrashPlan(files: [URL(filePath: version.imagePath)], removesIteration: version.imagePath, afters: 0)
        } else {
            whole(capture, sidecar: version.sidecar, folderListing: folderListing)
        }
        for other in joined {
            let more = whole(other.capture, sidecar: other.sidecar, folderListing: other.folderListing)
            plan.files += more.files
            plan.afters += more.afters
        }
        return plan
    }

    private static func whole(_ capture: Capture, sidecar: URL, folderListing: [URL]) -> TrashPlan {
        let image = URL(filePath: capture.image.path)
        let base = image.deletingPathExtension().lastPathComponent
        let set = folderListing.filter { url in
            let name = url.deletingPathExtension().lastPathComponent
            guard url.pathExtension == "png", name.hasPrefix(base + "-") else { return false }
            return Int(name.dropFirst(base.count + 1)) != nil
        }
        let afters = capture.iterations.map { URL(filePath: $0.imagePath) }
        let shown = capture.iterations.filter { $0.match != nil }.count
        return TrashPlan(files: [image, sidecar] + set + afters, removesIteration: nil, afters: shown)
    }
}

/// R189, R197: the Library's words for days, counts, and times. English, as the app is; the hours as
/// the Mac is set, 12 or 24.
enum LibraryText {
    static func day(_ day: Date, now: Date, calendar: Calendar = .current) -> String {
        if calendar.isDate(day, inSameDayAs: now) { return "Today" }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(day, inSameDayAs: yesterday) { return "Yesterday" }
        let sameYear = calendar.component(.year, from: day) == calendar.component(.year, from: now)
        return format(day, sameYear ? "MMM d" : "MMM d, yyyy", calendar)
    }

    static func place(_ number: Int, of count: Int) -> String { "Element \(number) of \(count)" }
    static func elements(_ count: Int) -> String { count == 1 ? "1 element" : "\(count) elements" }
    static func versions(_ count: Int) -> String { count == 1 ? "1 version" : "\(count) versions" }
    static func singles(_ count: Int) -> String { "\(count) with one version" }
    /// R194: a search with no result, in one project or in all of them, and the way to what the others have.
    static func noMatches(in project: String?) -> String { project.map { "No matches in \($0)" } ?? "No matches" }
    static func inAll(_ count: Int) -> String { "Show \(count) in All" }

    /// R262: an element's latest note on one line, as the list shows it; nil when it has none or when it is also its name.
    static func note(of element: LibraryIndex.Element) -> String? {
        let line = element.notes.first?.text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: " ")
        return line == element.name ? nil : line
    }

    /// R262: a row's first line, and the name under it: your note leads, and the name does when there is none.
    static func heading(of element: LibraryIndex.Element) -> (lead: String, name: String?) {
        note(of: element).map { ($0, element.name) } ?? (element.name, nil)
    }

    /// R262: what the line of elements with one version ends with: their count, or what the one pointed at has to say. With
    /// no rows above it the rail has said the count, so `count` is nil and nothing is said twice (R189).
    static func singles(_ count: Int?, pointed: LibraryIndex.Element?) -> String {
        guard let pointed else { return count.map(singles) ?? "" }
        return note(of: pointed) ?? pointed.name
    }

    /// A version's time, with its date when it is from another day than its row's.
    static func time(_ date: Date, rowDay: Date, now: Date, calendar: Calendar = .current, locale: Locale = .current) -> String {
        calendar.isDate(date, inSameDayAs: rowDay) ? format(date, hours(locale), calendar) : self.date(date, now: now, calendar: calendar, locale: locale)
    }

    /// "Dec 11, 10:19 PM", with the year when it is not this one.
    static func date(_ date: Date, now: Date, calendar: Calendar = .current, locale: Locale = .current) -> String {
        format(date, dated("MMM d", date, now, calendar) + ", " + hours(locale), calendar)
    }

    /// R197: what VoiceOver reads for a version.
    static func spoken(name: String, number: Int, of count: Int, date: Date, now: Date, calendar: Calendar = .current, locale: Locale = .current) -> String {
        "\(name), version \(number) of \(count), \(format(date, dated("MMMM d", date, now, calendar) + ", " + hours(locale), calendar))"
    }

    private static func dated(_ pattern: String, _ date: Date, _ now: Date, _ calendar: Calendar) -> String {
        calendar.isDate(date, equalTo: now, toGranularity: .year) ? pattern : pattern + ", yyyy"
    }

    /// The Mac's 12 or 24-hour setting.
    private static func hours(_ locale: Locale) -> String {
        [.oneToTwelve, .zeroToEleven].contains(locale.hourCycle) ? "h:mm a" : "HH:mm"
    }

    private static func format(_ date: Date, _ pattern: String, _ calendar: Calendar) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = pattern
        return formatter.string(from: date)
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
