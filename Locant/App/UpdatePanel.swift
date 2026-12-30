import AppKit

/// specs/in-app-update.md R177: the small panel while an update downloads and is checked. Cancel stops
/// it; nothing else is shown after a cancel.
@MainActor
final class UpdatePanel: NSObject {
    let panel: NSPanel
    private let label = NSTextField(labelWithString: "")
    let bar = NSProgressIndicator()
    let cancel = NSButton(title: "Cancel", target: nil, action: nil)
    private var onCancel: (@MainActor () -> Void)?

    override init() {
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 360, height: 110), styleMask: [.titled], backing: .buffered, defer: true)
        super.init()
        panel.title = "Locant Update"
        panel.isReleasedWhenClosed = false
        panel.level = .floating
        bar.style = .bar
        bar.minValue = 0
        bar.maxValue = 1
        bar.isIndeterminate = true
        cancel.target = self
        cancel.action = #selector(cancelClicked)
        cancel.keyEquivalent = "\u{1b}"
        // specs/polish-1.6.md R239: each view pinned on its own. A vertical NSStackView aligned .trailing
        // ignored its right inset on macOS 26.6 and pushed the bar and Cancel against the right edge.
        let content = NSView()
        for view in [label, bar, cancel] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(view)
        }
        NSLayoutConstraint.activate([
            content.widthAnchor.constraint(equalToConstant: 360),
            label.topAnchor.constraint(equalTo: content.topAnchor, constant: 20),
            label.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 20),
            label.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -20),
            bar.topAnchor.constraint(equalTo: label.bottomAnchor, constant: 12),
            bar.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 20),
            bar.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -20),
            cancel.topAnchor.constraint(equalTo: bar.bottomAnchor, constant: 12),
            cancel.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -20),
            cancel.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -16),
        ])
        panel.contentView = content
    }

    func show(_ text: String, onCancel: @escaping @MainActor () -> Void) {
        self.onCancel = onCancel
        setText(text)
        panel.center()
        NSApp.activate()
        panel.makeKeyAndOrderFront(nil)
    }

    /// A new step: the bar spins until progress arrives.
    func setText(_ text: String) {
        label.stringValue = text
        setProgress(nil)
    }

    /// nil while the size is unknown.
    func setProgress(_ fraction: Double?) {
        if let fraction {
            bar.stopAnimation(nil)
            bar.isIndeterminate = false
            bar.doubleValue = fraction
        } else {
            bar.isIndeterminate = true
            bar.startAnimation(nil)
        }
    }

    func close() {
        onCancel = nil
        bar.stopAnimation(nil)
        panel.orderOut(nil)
    }

    @objc private func cancelClicked() {
        let cancel = onCancel
        close()
        cancel?()
    }
}
