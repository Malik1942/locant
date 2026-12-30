import Foundation

/// specs/library.md R201: which captures are one element. Pure: the handles a capture carries, how strongly two of them
/// match, and the elements a list of captures makes. Splitting one element in two is the accepted cost; joining two is not.
enum ElementIdentity {
    /// Strongest last, so `max` picks it.
    enum Strength: Int, Comparable, Sendable {
        case label = 1, dom, sourceLine, identifier

        static func < (a: Strength, b: Strength) -> Bool { a.rawValue < b.rawValue }
    }

    /// What R201 reads of one capture.
    struct Handles: Equatable, Sendable {
        struct Line: Hashable, Sendable {
            var file: String
            var line: Int
        }

        /// The app, the one inside the Simulator for a simulated app; for a page, its project (R202).
        var place: String
        /// R201's page; nil outside a browser.
        var page: String?
        var role: String
        var identifier: String?
        /// The node's id, or for a text its parent's.
        var domID: String?
        /// `domID` is a text's parent's, which every text under that parent shares.
        var domIDIsParents: Bool = false
        /// The file a source line comes from, even when it gives no single line, so two files keep two elements apart.
        var sourceFile: String?
        var source: Line?
        /// The label, else the text.
        var name: String?
        /// One of a row (R167): every item of a list shares its line.
        var inRow: Bool
    }

    /// A style, markup, or string file is not a source line: `global.css:130` joined three different elements.
    static let notSourceExtensions: Set<String> = ["css", "scss", "sass", "less", "html", "json", "strings", "xcstrings", "md"]

    /// The handles of `capture`, its page's project being `project` (R202). Nil for a capture that is never joined: no
    /// element, a drawn frame, a cluster, read text, or a Shift set, each its own element with one version.
    static func handles(of capture: Capture, project: String?, paths: Paths) -> Handles? {
        guard capture.elements == nil, (capture.targets ?? []).count < 2, let element = capture.element,
              element.role != ElementResolver.clusterRole, element.rawRole != ElementResolver.textRawRole else { return nil }
        let source = capture.source
        let place: String
        if let url = source.url {
            place = project ?? hostAndPort(of: url) ?? source.app.bundleId
        } else {
            place = source.simulator?.appBundleId ?? source.app.bundleId
        }
        let file = sourceFile(of: element, projectRoot: source.projectRoot, paths: paths)
        // R201: only a text takes its parent's id. `dom.parent` is filled for any web node with no id and no class
        // (source-hints.md R171), and two such buttons in one `#toolbar` were one element (Dec 21).
        let ownID = nonEmpty(element.dom?.id)
        let parentsID = element.rawRole == "AXStaticText" ? nonEmpty(element.dom?.parent?.id) : nil
        return Handles(
            place: place,
            page: source.url.flatMap(page(of:)),
            role: element.role,
            identifier: nonEmpty(element.identifier),
            domID: ownID ?? parentsID,
            domIDIsParents: ownID == nil && parentsID != nil,
            sourceFile: file?.file,
            source: file.flatMap { found in found.line.map { Handles.Line(file: found.file, line: $0) } },
            name: name(of: element),
            inRow: element.row != nil
        )
    }

    /// How strongly `a` and `b` match; nil when they do not. Two captures with different identifiers, DOM ids, or source
    /// files never match by anything weaker; different lines of one file may, since an edit above moves the line.
    static func strength(_ a: Handles, _ b: Handles) -> Strength? {
        guard !differ(a.identifier, b.identifier), !differ(a.domID, b.domID), !differ(a.sourceFile, b.sourceFile) else { return nil }
        let samePlace = a.place == b.place && a.page == b.page
        if samePlace, let id = a.identifier, id == b.identifier { return .identifier }
        if samePlace, let line = a.source, line == b.source {
            let names = (a.inRow || b.inRow) ? (a.name != nil && a.name == b.name) : contain(a.name, b.name)
            if names { return .sourceLine }
        }
        if samePlace, let id = a.domID, id == b.domID, !(a.domIDIsParents || b.domIDIsParents) || contain(a.name, b.name) { return .dom }
        if samePlace, a.role == b.role, let name = a.name, name == b.name { return .label }
        return nil
    }

    /// Captures read oldest first, each joining the element it matches most strongly and differs from in nothing, the
    /// latest element on a tie, or starting one. `nil` handles start their own. Elements as indexes into `handles`, in the
    /// order they started.
    static func group(_ handles: [Handles?]) -> [[Int]] {
        var groups: [[Int]] = []
        for (index, item) in handles.enumerated() {
            guard let item else { groups.append([index]); continue }
            var best: (group: Int, strength: Strength)?
            for (g, members) in groups.enumerated() {
                var strongest: Strength?
                var clash = false
                for member in members {
                    guard let other = handles[member] else { clash = true; break }
                    if conflict(item, other) { clash = true; break }
                    if let s = strength(item, other) { strongest = max(strongest ?? s, s) }
                }
                guard !clash, let strongest else { continue }
                if best == nil || strongest >= best!.strength { best = (g, strongest) }
            }
            if let best { groups[best.group].append(index) } else { groups.append([index]) }
        }
        return groups
    }

    /// R201: a page is the URL's path. Port, query, and a plain fragment are ignored; a fragment that begins `#/` or `#!`
    /// is a route and counts.
    static func page(of url: String) -> String? {
        guard let parsed = URLComponents(string: url), parsed.scheme != nil else { return nil }
        var path = parsed.path
        while path.count > 1, path.hasSuffix("/") { path.removeLast() }
        if path.isEmpty { path = "/" }
        if let fragment = parsed.fragment, fragment.hasPrefix("/") || fragment.hasPrefix("!") {
            let route = fragment.split(separator: "?", maxSplits: 1).first.map(String.init) ?? fragment
            path += "#" + route
        }
        return path
    }

    /// `localhost:5173`, the last stand-in for a page's project (R202).
    static func hostAndPort(of url: String) -> String? {
        guard let parsed = URLComponents(string: url), let host = parsed.host, !host.isEmpty else { return nil }
        return parsed.port.map { "\(host):\($0)" } ?? host
    }

    /// R190's first two: the label, else the text, on one line.
    static func name(of element: ResolvedElement) -> String? {
        if let label = nonEmpty(element.label) { return label }
        if case .string(let text)? = element.value { return nonEmpty(text) }
        return nil
    }

    // MARK: Private

    /// The file and, when it gives exactly one, the line: `component.source`, else a hint that is in one file only. A
    /// hint's paths are relative to the project folder outside a browser.
    private static func sourceFile(of element: ResolvedElement, projectRoot: String?, paths: Paths) -> (file: String, line: Int?)? {
        func absolute(_ file: String) -> String {
            guard !file.hasPrefix("/"), let projectRoot else { return file }
            return (projectRoot as NSString).appendingPathComponent(file)
        }
        func counts(_ file: String) -> Bool {
            !notSourceExtensions.contains((file as NSString).pathExtension.lowercased())
        }
        if let location = element.component?.source, counts(location.file) {
            return (paths.repositoryPath(absolute(location.file)), location.line)
        }
        if let hint = element.sourceHint, hint.kind == .only, hint.places.count == 1, counts(hint.places[0].file) {
            let place = hint.places[0]
            return (paths.repositoryPath(absolute(place.file)), place.lines.count == 1 ? place.lines[0] : nil)
        }
        return nil
    }

    private static func differ(_ a: String?, _ b: String?) -> Bool {
        guard let a, let b else { return false }
        return a != b
    }

    private static func conflict(_ a: Handles, _ b: Handles) -> Bool {
        differ(a.identifier, b.identifier) || differ(a.domID, b.domID) || differ(a.sourceFile, b.sourceFile)
    }

    /// One contains the other, or one has none.
    private static func contain(_ a: String?, _ b: String?) -> Bool {
        guard let a, let b else { return true }
        return a.localizedCaseInsensitiveContains(b) || b.localizedCaseInsensitiveContains(a)
    }

    private static func nonEmpty(_ text: String?) -> String? {
        guard let line = text?.split(whereSeparator: \.isNewline).first?.trimmingCharacters(in: .whitespaces), !line.isEmpty else { return nil }
        return line
    }
}

/// specs/library.md R201, R202: where a path's repository is. A path in a worktree (`.claude/worktrees/<name>/`,
/// `.worktrees/<name>/`, or a folder whose `.git` is a file) is read as the same path in its repository.
struct Paths: Sendable {
    /// What `.git` is in a folder: nil when there is none, "" for a directory, the file's text for a file.
    var gitEntry: @Sendable (String) -> String?
    /// Whether a file is gone. One that macOS keeps from Locant is not.
    var isGone: @Sendable (String) -> Bool = { access($0, F_OK) != 0 && [ENOENT, ENOTDIR].contains(errno) }

    static let disk = Paths { folder in
        let git = (folder as NSString).appendingPathComponent(".git")
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: git, isDirectory: &isDirectory) else { return nil }
        return isDirectory.boolValue ? "" : ((try? String(contentsOfFile: git, encoding: .utf8)) ?? "")
    }

    func repositoryPath(_ path: String) -> String {
        for marker in ["/.claude/worktrees/", "/.worktrees/"] {
            guard let range = path.range(of: marker) else { continue }
            let rest = path[range.upperBound...].drop { $0 != "/" }
            return String(path[..<range.lowerBound]) + rest
        }
        var folder = path
        while folder.count > 1 {
            if let entry = gitEntry(folder) {
                // A worktree's `.git` file reads `gitdir: <repository>/.git/worktrees/<name>`.
                guard let line = entry.split(whereSeparator: \.isNewline).first, line.hasPrefix("gitdir:") else { return path }
                let target = line.dropFirst("gitdir:".count).trimmingCharacters(in: .whitespaces)
                guard let marker = target.range(of: "/.git/worktrees/") else { return path }
                return String(target[..<marker.lowerBound]) + path.dropFirst(folder.count)
            }
            folder = (folder as NSString).deletingLastPathComponent
        }
        return path
    }

    /// The repository a file is in, read through any worktree; nil outside one.
    func repository(of file: String) -> String? {
        var folder = (file as NSString).deletingLastPathComponent
        while folder.count > 1 {
            if gitEntry(folder) != nil { return repositoryPath(folder) }
            folder = (folder as NSString).deletingLastPathComponent
        }
        return nil
    }
}
