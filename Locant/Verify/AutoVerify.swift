import CoreGraphics
import Foundation

/// v0.6 R52: iterations are collected by themselves. After a Point capture in an app the user
/// builds, each launch or activation of that app within a day is a chance to capture the
/// element again. Pure: the decision, given the capture and the app that came forward.
enum AutoVerify {
    /// How long after a capture its app is watched.
    static let window: TimeInterval = 24 * 60 * 60
    /// The app has just come forward; let its window draw before the element is looked for.
    static let settle: Duration = .seconds(2)
    /// specs/library.md R204: an after is saved once two pictures this far apart agree, after at most this many more.
    static let stillInterval: Duration = .milliseconds(500)
    static let stillTries = 6

    /// Whether `capture` is worth refinding when the app with `bundleId` came forward at `now`:
    /// it is the user's own app (mode fix), the same app, it has one element (not a drawn frame),
    /// that element is one accessibility can find again (not computed: a cluster, or a line of text read
    /// from the screen, specs/capture-shapes.md R135), it is not a Shift set (one picture of several elements,
    /// specs/library.md R203), and the capture is under a day old.
    static func wants(_ capture: Capture, activated bundleId: String, now: Date = .now) -> Bool {
        // specs/library.md R203: a drawn frame (`elements`) is not looked for. Its `element` is the one element inside it
        // (RegionResolver.primary), whose picture alone is not the frame's.
        guard capture.mode == .fix, capture.source.app.bundleId == bundleId, capture.elements == nil,
              (capture.targets ?? []).count < 2 else { return false }
        guard let element = capture.element, element.role != ElementResolver.clusterRole,
              element.rawRole != ElementResolver.textRawRole else { return false }
        guard let created = ISO8601DateFormatter().date(from: capture.createdAt) else { return false }
        let age = now.timeIntervalSince(created)
        return age >= -60 && age <= window
    }

    /// specs/capture-shapes.md R134: the frame an iteration of `capture` is cut around, its element found again at
    /// `found`. On Device Hub's simulated screen (`screen`, from the tree the element was found in; nil elsewhere) a
    /// capture commits what is drawn inside the padded frame accessibility reports, so `found` is tightened by the
    /// ladder's rule (`HitRefiner.tightFrame(_:on:ink:)`), `ink` reading what is drawn from the crop just taken around
    /// it, and the two images show one outline. `found` as it is outside a simulator, and when the capture's frame is
    /// `found` itself: it committed the padded frame (clicked before the sample landed).
    static func afterFrame(of capture: Capture, found: CGRect, screen: CGRect?, ink: (CGRect) -> CGRect?) -> CGRect {
        guard capture.source.simulator != nil, let committed = capture.element?.frame,
              !HitRefiner.matches(committed, Frame(found)) else { return found }
        return HitRefiner.tightFrame(found, on: screen, ink: ink)
    }

    /// A picture an after is compared with: its file, the rectangle it covers, and the element's frame in it, global points.
    struct Version: Sendable, Equatable {
        var path: String
        var crop: Frame?
        var frame: Frame?
    }

    /// specs/library.md R206, R208: what the next picture is compared with, the latest iteration found by a handle, else
    /// the capture. An iteration without `match` came from the old rule, which let the nearest element stand in.
    static func previousVersion(of capture: Capture) -> Version {
        if let last = capture.iterations.last(where: { $0.match != nil }) {
            return Version(path: last.imagePath, crop: last.crop, frame: last.frame)
        }
        return Version(path: capture.image.path, crop: capture.image.crop, frame: capture.element?.frame)
    }

    /// specs/library.md R203: of captures agents marked done, in the order they came, those to look for in one walk: every
    /// one in the app of the first whose app `running`. `waiting` are the ids of the others whose app runs, for the next
    /// walk; captures whose app does not run are dropped, as one alone always was.
    static func nextResolved(_ captures: [Capture], running: (String) -> Bool) -> (captures: [Capture], waiting: [String]) {
        guard let app = captures.first(where: { running($0.source.app.bundleId) })?.source.app.bundleId else { return ([], []) }
        let others = captures.filter { $0.source.app.bundleId != app && running($0.source.app.bundleId) }
        return (captures.filter { $0.source.app.bundleId == app }, others.map(\.id))
    }

    /// One running copy of an app, and the elements in its windows.
    struct Copy: Sendable {
        var pid: pid_t
        var snapshots: [ElementSnapshot]
    }

    /// specs/library.md R252, R260: of the processes `pids` that run under one bundle ID, those that own an ordinary window
    /// in `windows`, front to back as the window server lists them. Headless Chrome of a test runner or an agent's tool runs
    /// as Chrome too, with no window. With none on screen, the first, so the walk can say the app has no window.
    static func processes(among pids: [pid_t], windows: [Geometry.WindowRecord]) -> [pid_t] {
        var shown: [pid_t] = []
        for window in windows where window.layer == 0 && pids.contains(window.ownerPID) && !shown.contains(window.ownerPID) {
            shown.append(window.ownerPID)
        }
        return shown.isEmpty ? Array(pids.prefix(1)) : shown
    }

    /// specs/library.md R260: whether `capture` is looked for in every copy of its app. A page is, since its address tells
    /// the copies apart. An app only in the copy in front: the installed one behind a Debug build still has the element as it
    /// was, and would be saved as the newest version (R204).
    static func looksInEveryCopy(_ capture: Capture) -> Bool { capture.source.url != nil }

    /// R260: the first of `copies`, front to back, that has the element of `capture` on its page.
    static func find(_ capture: Capture, among copies: [Copy]) -> (copy: Copy, found: ElementRefinder.Found)? {
        guard let element = capture.element else { return nil }
        for copy in looksInEveryCopy(capture) ? copies : Array(copies.prefix(1)) {
            if let found = ElementRefinder.match(element, page: capture.source.url, among: copy.snapshots) { return (copy, found) }
        }
        return nil
    }

    /// One element looked for again: the capture whose element is looked for and whose sidecar its after goes into, and
    /// the picture the new one is compared with.
    struct Look: Sendable, Equatable {
        var captureID: String
        var previous: Version
    }

    /// specs/library.md R203, R206: the captures of one element (R201) are looked for once, as the newest of them, and the
    /// new picture is compared with the element's latest version, whichever capture saved it; otherwise each capture of
    /// the element would save the same change again. The looks keep the order of `captures`, whatever it is. `index` is
    /// built with no capture joining another's version, so every capture is one of its element's versions; a capture it
    /// does not hold is looked for alone, against its own latest version.
    static func looks(at captures: [Capture], in index: LibraryIndex) -> [Look] {
        let watched = Set(captures.map(\.id))
        var looked: Set<String> = []
        var looks: [Look] = []
        for capture in captures {
            guard let element = index.elements.first(where: { $0.versions.contains { $0.captureID == capture.id } }),
                  let latest = element.versions.last else {
                looks.append(Look(captureID: capture.id, previous: previousVersion(of: capture)))
                continue
            }
            guard looked.insert(element.id).inserted else { continue }
            let newest = element.versions.last { $0.kind == .capture && watched.contains($0.captureID) }?.captureID ?? capture.id
            looks.append(Look(captureID: newest, previous: Version(path: latest.imagePath, crop: latest.crop, frame: latest.frame)))
        }
        return looks
    }

    /// specs/library.md R198.3: the toast over a saved version, numbered as the Library numbers it. The `first` one Locant
    /// ever saves (first-run.md R143) says what happened and where to see it, since nobody asked for it.
    static func versionToast(number: Int, name: String, first: Bool) -> String {
        first ? "Saved version \(number) of \(name) · Library in the menu bar" : "Version \(number) · \(name)"
    }

    /// R198.3: the hint the first saved version shows once. Not 1.x's "iteration", which said nothing of the Library.
    static let firstVersionHint = "libraryVersion"

    /// specs/library.md R203: one walk shows at most one toast. One version says which; several say how many; the first
    /// Locant ever saves says where to see it. Nil when nothing was saved.
    static func walkToast(saved: [(number: Int, name: String)], first: Bool) -> String? {
        guard let one = saved.first else { return nil }
        if first || saved.count == 1 { return versionToast(number: one.number, name: one.name, first: first) }
        return "\(saved.count) versions saved"
    }

    /// specs/library.md R203: the sidecars of every capture that may still be looked for, newest first. A capture under a
    /// day old has a sidecar written within the day; a set's extra crops ride in its own entry (v0.8 R58), and Snap
    /// and after-images have no sidecar.
    static func recentSidecars(among entries: [LifecycleEntry], now: Date = .now) -> [URL] {
        entries
            .filter { now.timeIntervalSince($0.modified) <= window }
            .sorted { $0.modified > $1.modified }
            .compactMap { $0.urls.first { $0.pathExtension == "json" } }
    }
}
