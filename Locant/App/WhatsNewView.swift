import AppKit
import SwiftUI

/// specs/whats-new.md R232: what changed, once after an update, in Help's rows. Read it, close it, nothing to click through.
struct WhatsNewView: View {
    let pages: [WhatsNew.Page]
    var close: () -> Void = {}
    var act: (WhatsNew.Action) -> Void = { _ in }

    static let width: CGFloat = 560

    var body: some View {
        let action = pages.first?.action
        VStack(spacing: 0) {
            Form {
                ForEach(pages, id: \.version.description) { page in
                    Section {
                        ForEach(page.rows, id: \.title) { row in
                            HelpView.Row(symbol: row.symbol, title: row.title, detail: row.detail, key: row.key)
                        }
                    } header: {
                        Text("Locant \(page.version.description)")
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(.primary)
                    }
                }
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                Button("All changes") { NSWorkspace.shared.open(WhatsNew.changelogURL(version: UpdateCheck.currentVersion)) }
                    .buttonStyle(.link)
                Spacer()
                Button("Done", action: close)
                    .keyboardShortcut(action == nil ? .defaultAction : .cancelAction)
                if let action {
                    Button(action.title) { act(action) }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.defaultAction)
                }
            }
            .padding(20)
        }
        .frame(width: Self.width)
    }
}

/// The window that hosts `WhatsNewView`: one instance, its pages set each time it opens.
@MainActor
final class WhatsNewWindow {
    private var window: NSWindow?

    func show(_ pages: [WhatsNew.Page], act: @escaping (WhatsNew.Action) -> Void) {
        let window = window ?? Self.makeWindow()
        self.window = window
        Self.fill(window, with: WhatsNewView(pages: pages, close: { [weak window] in window?.close() }, act: act), on: NSScreen.main)
        if !window.isVisible { window.center() }
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    func close() {
        window?.close()
    }

    static func makeWindow() -> NSWindow {
        // Not resizable, as Help: the page is one size.
        let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
        window.title = "What’s New"
        window.isReleasedWhenClosed = false
        return window
    }

    /// As tall as the rows. On a display shorter than that, or after many skipped versions, the Form scrolls.
    static func fill(_ window: NSWindow, with view: WhatsNewView, on screen: NSScreen?) {
        let ideal = NSHostingController(rootView: view.fixedSize(horizontal: false, vertical: true)).view.fittingSize.height
        let height = min(ideal, (screen?.visibleFrame.height ?? 900) - 60)
        window.contentView = NSHostingView(rootView: view.frame(height: height))
        window.setContentSize(NSSize(width: WhatsNewView.width, height: height))
    }
}
