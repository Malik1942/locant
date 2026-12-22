import Foundation

/// specs/whats-new.md: what changed for someone who updated. The pages are here, in the app; nothing is fetched.
enum WhatsNew {
    struct Row: Equatable {
        let symbol: String
        let title: String
        let detail: String
        var key: String?
    }

    /// What the window's default button starts.
    enum Action: Equatable {
        case annotate
        case library

        var title: String {
            switch self {
            case .annotate: "Try Annotate"
            case .library: "Open Library"
            }
        }
    }

    struct Page: Equatable {
        let version: AppVersion
        let rows: [Row]
        let action: Action?
    }

    /// R238: a release that adds, moves, or removes something a user reaches for gets its page here, newest first. A
    /// release of fixes gets none. The keys are the user's own.
    @MainActor
    static func pages(for preferences: Preferences) -> [Page] {
        [page1_6_0, page1_5_0(preferences)]
    }

    /// specs/polish-1.6.md R243.
    private static let page1_6_0 = Page(
        version: AppVersion("1.6.0")!,
        rows: [
            Row(symbol: "square.stack", title: "Library",
                detail: "Every version of what you point at, by day. In the menu bar, where Before & after was."),
            Row(symbol: "hand.point.up.left", title: "Point again, get a version",
                detail: "Point at the same element after a change, and it joins the earlier ones."),
        ],
        action: .library)

    /// R233.
    @MainActor
    private static func page1_5_0(_ preferences: Preferences) -> Page {
        let annotate = preferences.actionHotkeys["annotate"]
        var rows = [
            Row(symbol: "plus.bubble", title: "Annotate",
                detail: "Mark many things as you scroll and switch apps, then copy them all."
                    + (annotate == nil ? " Hold the ball and release left to start it." : ""),
                key: annotate?.symbol),
        ]
        if preferences.pointLostItsDefaultKey {
            let keys = Hotkey.pointKeys(capture: preferences.hotkey, action: preferences.actionHotkeys["point"])
            rows.append(Row(symbol: "hand.point.up.left", title: "Point moved",
                            detail: "⌃⌥1 used to open it. \(preferences.hotkey.spoken), or click the ball.",
                            key: Hotkey.names(keys)))
        }
        rows += [
            Row(symbol: "person.and.background.dotted", title: "Cut is gone",
                detail: "Annotate has its place on the ring. The images you saved are kept as before."),
            Row(symbol: "photo.on.rectangle", title: "Pastes keep the note and the image",
                detail: "In any agent’s message box, not only Cursor, Codex, and Grok Bot."),
        ]
        return Page(version: AppVersion("1.5.0")!, rows: rows, action: .annotate)
    }

    /// R234, R235: the pages after the last version that ran, up to this one, in the order given. `lastRun` is missing on
    /// a fresh install and on an update from 1.4.1 or earlier; `ranBefore` tells them apart.
    static func unseen(_ pages: [Page], lastRun: AppVersion?, current: AppVersion, ranBefore: Bool) -> [Page] {
        guard lastRun != nil || ranBefore else { return [] }
        return pages.filter { page in page.version <= current && lastRun.map { $0 < page.version } ?? true }
    }

    /// R236: the page Settings opens, whatever has been shown.
    static func newest(_ pages: [Page], current: AppVersion) -> Page? {
        pages.filter { $0.version <= current }.max { $0.version < $1.version }
    }

    /// R232: the changelog as the running version shipped it.
    static func changelogURL(version: AppVersion?) -> URL {
        URL(string: "https://github.com/Malik1942/locant/blob/\(version.map { "v\($0)" } ?? "main")/CHANGELOG.md")!
    }
}
