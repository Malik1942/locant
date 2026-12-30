import CoreGraphics
import Foundation

/// specs/library.md R204: the same element again, in the rebuilt app, or nothing. Exactly one element on the capture's page
/// has its identifier; without one, its DOM id; without either, its role and label. When several do, the capture's place in
/// its row (R167) picks one. Nothing nearby stands in. Pure over snapshots; the driver in `AppState` supplies retries.
enum ElementRefinder {
    static let retryInterval: Duration = .milliseconds(500)
    static let retries = 10

    /// How the element was found, strongest first. Recorded on the iteration as `match` (R206).
    enum Handle: String, Codable, Sendable { case identifier, dom, label }

    struct Found: Sendable, Equatable {
        var element: ResolvedElement
        var match: Handle
    }

    /// `target` among `snapshots`, on `page` (the capture's URL; nil for an app that is not a web page).
    static func match(_ target: ResolvedElement, page: String?, among snapshots: [ElementSnapshot]) -> Found? {
        guard target.role != ElementResolver.clusterRole else { return nil }
        let candidates = snapshots
            .filter { page == nil || samePage($0.url, page) }
            .compactMap(ElementResolver.resolve)
        if let identifier = target.identifier {
            let byIdentifier = candidates.filter { $0.identifier == identifier }
            let sameRole = byIdentifier.filter { $0.role == target.role }
            return one(of: sameRole.isEmpty ? byIdentifier : sameRole, for: target).map { Found(element: $0, match: .identifier) }
        }
        if let id = ElementResolver.nonEmpty(target.dom?.id) {
            return one(of: candidates.filter { $0.role == target.role && $0.dom?.id == id }, for: target).map { Found(element: $0, match: .dom) }
        }
        if let name = name(of: target) {
            return one(of: candidates.filter { $0.role == target.role && self.name(of: $0) == name }, for: target).map { Found(element: $0, match: .label) }
        }
        return nil
    }

    /// The element's label, else the words a text keeps in its value (specs/source-hints.md R158).
    static func name(of element: ResolvedElement) -> String? {
        if let label = ElementResolver.nonEmpty(element.label) { return label }
        if case .string(let words)? = element.value { return ElementResolver.nonEmpty(words) }
        return nil
    }

    /// The only candidate, or the one at the target's place in its row when the row still has the length it had. The
    /// place is compared, not made a range: a sidecar written by hand with a row of 0 trapped on `1...0` (Dec 21).
    private static func one(of candidates: [ResolvedElement], for target: ResolvedElement) -> ResolvedElement? {
        if candidates.count == 1 { return candidates[0] }
        guard let row = target.row, row.count == candidates.count, row.index >= 1, row.index <= row.count else { return nil }
        let ordered = candidates.sorted { a, b in
            switch row.axis {
            case .column: (a.frame.y, a.frame.x) < (b.frame.y, b.frame.x)
            case .row: (a.frame.x, a.frame.y) < (b.frame.x, b.frame.y)
            }
        }
        return ordered[row.index - 1]
    }

    // MARK: The page (R201, R204)

    /// One page: the same host and port, and the page the Library joins by (`ElementIdentity.page`): the same path, a
    /// trailing slash aside, and the same route, a fragment that begins `#/` or `#!`. The query, a route's included, and a
    /// plain fragment are ignored. Two addresses that are both nil are one app.
    static func samePage(_ a: String?, _ b: String?) -> Bool {
        guard let a, let b else { return a == nil && b == nil }
        return pageKey(a) == pageKey(b)
    }

    /// The Library and the look again read a page by one rule: a route's query counted here and not there, so an element
    /// that joined as one page was never found again once the query changed (Dec 21).
    private static func pageKey(_ address: String) -> [String] {
        guard let parts = URLComponents(string: address), let page = ElementIdentity.page(of: address) else { return [address] }
        return [parts.host ?? "", parts.port.map(String.init) ?? "", page]
    }

    // MARK: On screen and on top (R204)

    /// Whether `frame` lies inside its window's part of the display, give or take half a point of rounding.
    static func isVisible(_ frame: CGRect, in window: CGRect, display: CGRect) -> Bool {
        let area = window.intersection(display).insetBy(dx: -0.5, dy: -0.5)
        return !area.isNull && area.contains(frame)
    }

    /// Whether the windows in front of a window, `above`, cover it entirely, leaving no piece a point wide. Such a window is
    /// not pictured (R205): on Dec 20, 2026 a Chrome window covered entirely showed nothing of a change its page made while
    /// covered, in its picture or its accessibility tree; with a strip of it showing, its picture had the change.
    static func isCovered(_ window: CGRect, by above: [CGRect]) -> Bool {
        var showing = [window]
        for cover in above {
            showing = showing.flatMap { piece -> [CGRect] in
                let hidden = piece.intersection(cover)
                guard !hidden.isNull, !hidden.isEmpty else { return [piece] }
                return [
                    CGRect(x: piece.minX, y: piece.minY, width: piece.width, height: hidden.minY - piece.minY),
                    CGRect(x: piece.minX, y: hidden.maxY, width: piece.width, height: piece.maxY - hidden.maxY),
                    CGRect(x: piece.minX, y: hidden.minY, width: hidden.minX - piece.minX, height: hidden.height),
                    CGRect(x: hidden.maxX, y: hidden.minY, width: piece.maxX - hidden.maxX, height: hidden.height),
                ].filter { $0.width >= 1 && $0.height >= 1 }
            }
            if showing.isEmpty { return true }
        }
        return false
    }

    /// Whether the app's answer to a hit test at the element's center, `chain` (the element hit, then its ancestors), is
    /// the element or something inside it: a menu, a sheet, or a dimmed page over it is neither.
    static func lands(on found: ResolvedElement, chain: [AttributeSet]) -> Bool {
        chain.contains { node in
            guard let frame = node.frame, ElementResolver.mapRole(node.role ?? "", subrole: node.subrole) == found.role else { return false }
            return abs(frame.x - found.frame.x) <= 1 && abs(frame.y - found.frame.y) <= 1
                && abs(frame.w - found.frame.w) <= 1 && abs(frame.h - found.frame.h) <= 1
        }
    }
}
