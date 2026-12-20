import Foundation

/// specs/library.md R203: `resolve_capture` runs in the MCP server's own process, so after it rewrites the sidecar it tells
/// the app with a distributed notification whose object is the capture's id and nothing more: any process can read one.
/// It goes out for immediate delivery, and the app observes it with `.deliverImmediately`, since AppKit holds distributed
/// notifications for an app that is not active, and Locant almost never is.
enum ResolvedSignal {
    static let name = Notification.Name("com.malikzhang.deixis.resolved")

    static func post(id: String) {
        DistributedNotificationCenter.default().postNotificationName(name, object: id, userInfo: nil, deliverImmediately: true)
    }

    /// Calls `handler` on the main actor with the id of each capture resolved, for as long as the returned token lives.
    static func observe(_ handler: @escaping @MainActor @Sendable (String) -> Void) -> AnyObject {
        let observer = Observer(handler)
        DistributedNotificationCenter.default().addObserver(observer, selector: #selector(Observer.received(_:)), name: name,
                                                            object: nil, suspensionBehavior: .deliverImmediately)
        return observer
    }

    private final class Observer: NSObject, Sendable {
        let handler: @MainActor @Sendable (String) -> Void
        init(_ handler: @escaping @MainActor @Sendable (String) -> Void) { self.handler = handler }
        deinit { DistributedNotificationCenter.default().removeObserver(self) }

        @objc func received(_ note: Notification) {
            guard let id = note.object as? String, !id.isEmpty else { return }
            let handler = handler
            Task { @MainActor in handler(id) }
        }
    }
}
