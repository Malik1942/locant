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
        guard capture.mode == .fix, capture.source.app.bundleId == bundleId, (capture.targets ?? []).count < 2 else { return false }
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

    /// The toast over a kept iteration: "After #n · summary". specs/first-run.md R143: the `first` one
    /// Locant ever keeps says instead what happened and where to see it, since nobody asked for it.
    static func iterationToast(index: Int, summary: String, first: Bool) -> String {
        first ? "Your app changed; Locant captured it again · Show before & after in the menu bar" : "After #\(index) · \(summary)"
    }

    /// specs/library.md R203: one walk shows at most one toast. One after says which and what changed; several say how
    /// many; the first Locant ever keeps says what happened, as before (R143). Nil when nothing was saved.
    static func walkToast(saved: [(index: Int, summary: String)], first: Bool) -> String? {
        guard let one = saved.first else { return nil }
        if first || saved.count == 1 { return iterationToast(index: one.index, summary: one.summary, first: first) }
        return "\(saved.count) afters saved"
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
