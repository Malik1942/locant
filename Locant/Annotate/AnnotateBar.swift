import AppKit

/// specs/annotate.md R216: the bar at the bottom of the screen, its list of every mark, and the pills beside a mark's
/// number (R223: Open; R214: Remove). All of them take a click without taking focus from the app being marked.

/// A `label.bg` pill that can be clicked, beside a mark's number.
@MainActor
final class MarkPill: NSVisualEffectView {
    var action: (() -> Void)?
    private let text = NSTextField(labelWithString: "")
    private let wash = CALayer()

    init(_ title: String, symbol: String? = nil, tip: String) {
        super.init(frame: .zero)
        material = .hudWindow
        blendingMode = .behindWindow
        state = .active
        wantsLayer = true
        layer?.cornerRadius = DesignTokens.labelRadius
        layer?.masksToBounds = true
        let string = NSMutableAttributedString(string: title, attributes: HudText.sansAttributes)
        if let symbol, let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 9, weight: .semibold).applying(.init(hierarchicalColor: .secondaryLabelColor))) {
            let attachment = NSTextAttachment()
            attachment.image = image
            string.append(NSAttributedString(string: " ", attributes: HudText.sansAttributes))
            string.append(NSAttributedString(attachment: attachment))
        }
        text.attributedStringValue = string
        text.sizeToFit()
        text.frame.origin = CGPoint(x: DesignTokens.spaceM, y: DesignTokens.spaceS)
        addSubview(text)
        frame.size = CGSize(width: text.frame.width + 2 * DesignTokens.spaceM, height: text.frame.height + 2 * DesignTokens.spaceS)
        wash.backgroundColor = NSColor.labelColor.withAlphaComponent(0.10).cgColor
        wash.opacity = 0
        wash.frame = bounds
        layer?.addSublayer(wash)
        toolTip = tip
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(title)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { frame.contains(point) ? self : nil }
    override func mouseEntered(with event: NSEvent) { wash.opacity = 1 }
    override func mouseExited(with event: NSEvent) { wash.opacity = 0 }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) { action?() }
    }
    override func accessibilityPerformPress() -> Bool { action?(); return true }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }
}

@MainActor
final class BarButton: NSButton {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }
}

/// R216: four states. Empty: what to do. Marking: the count, Copy, and Clear. Away: Continue as well. Cleared: Undo for
/// 6 s. ✕ shows only when there are no marks, so a round with marks ends by Copy or by Clear.
@MainActor
final class AnnotateBarView: NSVisualEffectView {
    var onCopy: (() -> Void)?
    var onClose: (() -> Void)?
    var onContinue: (() -> Void)?
    var onClear: (() -> Void)?
    var onUndo: (() -> Void)?
    var onList: (() -> Void)?

    private let stack = NSStackView()
    private let dot = NSView()
    private let text = NSTextField(labelWithString: "")
    private let hint = NSTextField(labelWithString: "⌘↩")
    private(set) lazy var list = button("", #selector(tapList), tip: "Show every mark")
    private(set) lazy var copy = button("Copy", #selector(tapCopy), tip: "Copy every mark (⌘Return)")
    private(set) lazy var resume = button("Continue", #selector(tapContinue), tip: "Mark again")
    private(set) lazy var clear = button("Clear", #selector(tapClear), tip: "Remove every mark")
    private(set) lazy var undo = button("Undo", #selector(tapUndo), tip: "Bring the marks back")
    private(set) lazy var close = button("✕", #selector(tapClose), tip: "Close")

    override init(frame: NSRect) {
        super.init(frame: frame)
        material = .hudWindow
        blendingMode = .behindWindow
        state = .active
        wantsLayer = true
        layer?.cornerRadius = 17
        layer?.masksToBounds = true
        dot.wantsLayer = true
        dot.layer?.cornerRadius = 3.5
        dot.widthAnchor.constraint(equalToConstant: 7).isActive = true
        dot.heightAnchor.constraint(equalToConstant: 7).isActive = true
        text.font = DesignTokens.sans
        hint.font = DesignTokens.sans
        hint.textColor = .secondaryLabelColor
        list.imagePosition = .imageTrailing
        stack.setViews([dot, text, list, undo, resume, copy, hint, clear, close], in: .leading)
        stack.spacing = DesignTokens.spaceM
        for view in [text, list, undo, resume, hint] { stack.setCustomSpacing(14, after: view) }
        stack.edgeInsets = NSEdgeInsets(top: DesignTokens.spaceM, left: 14, bottom: DesignTokens.spaceM, right: 14)
        addSubview(stack)
        setAccessibilityElement(true)
        setAccessibilityRole(.toolbar)
        setAccessibilityLabel("Annotate")
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    private func button(_ title: String, _ selector: Selector, tip: String) -> BarButton {
        let button = BarButton(title: title, target: self, action: selector)
        button.isBordered = false
        button.font = .systemFont(ofSize: 12, weight: title == "✕" ? .regular : .medium)
        button.refusesFirstResponder = true
        button.toolTip = tip
        return button
    }

    @objc private func tapCopy() { onCopy?() }
    @objc private func tapClose() { onClose?() }
    @objc private func tapContinue() { onContinue?() }
    @objc private func tapClear() { onClear?() }
    @objc private func tapUndo() { onUndo?() }
    @objc private func tapList() { onList?() }

    override var mouseDownCanMoveWindow: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    static func many(_ n: Int) -> String { n == 1 ? "1 mark" : "\(n) marks" }

    /// The bar for `bar`, and its size.
    func set(_ bar: AnnotateRound.Bar, listOpen: Bool) -> CGSize {
        let marks: Int
        var marking = false
        var cleared = 0
        switch bar {
        case .empty: marks = 0; marking = true
        case .marking(let n): marks = n; marking = true
        case .away(let n): marks = n
        case .cleared(let n): marks = 0; cleared = n
        }
        dot.isHidden = !marking
        dot.layer?.backgroundColor = NSColor.controlAccentColor.cgColor
        text.isHidden = marks > 0
        text.stringValue = cleared > 0 ? "Cleared \(Self.many(cleared))" : "Click to mark, double-click to open"
        list.isHidden = marks == 0
        list.title = Self.many(marks)
        list.image = NSImage(systemSymbolName: listOpen ? "chevron.down" : "chevron.up", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 8, weight: .bold).applying(.init(hierarchicalColor: .secondaryLabelColor)))
        undo.isHidden = cleared == 0
        resume.isHidden = marking || marks == 0
        copy.isHidden = marks == 0
        hint.isHidden = !marking || marks == 0
        clear.isHidden = marks == 0
        close.isHidden = marks > 0
        let size = stack.fittingSize
        stack.frame = CGRect(origin: .zero, size: size)
        return size
    }
}

/// R216: every mark of the round, whether or not it is on screen now: its number, picture, note, and where it is.
@MainActor
final class MarkListView: NSVisualEffectView {
    struct Row {
        let id: UUID
        let number: Int
        let picture: NSImage?
        let note: String
        let place: String
        let onScreen: Bool
    }

    static let width: CGFloat = 340
    static let rowHeight: CGFloat = 46
    static let most = 6

    var onOpen: ((UUID) -> Void)?
    var onRemove: ((UUID) -> Void)?
    private let scroll = NSScrollView()
    private let rows = Flipped()

    final class Flipped: NSView { override var isFlipped: Bool { true } }

    final class RowView: NSView {
        let remove = BarButton(title: "✕", target: nil, action: nil)
        var onOpen: (() -> Void)?
        var onRemove: (() -> Void)?
        private let wash = CALayer()

        init(_ row: Row) {
            super.init(frame: CGRect(x: 0, y: 0, width: MarkListView.width, height: MarkListView.rowHeight))
            wantsLayer = true
            wash.backgroundColor = NSColor.labelColor.withAlphaComponent(0.08).cgColor
            wash.cornerRadius = DesignTokens.labelRadius
            wash.frame = bounds.insetBy(dx: 6, dy: 1)
            wash.opacity = 0
            layer?.addSublayer(wash)
            let height = MarkListView.rowHeight
            let textWidth = MarkListView.width - 96 - 36
            label("\(row.number)", DesignTokens.mono, .secondaryLabelColor, CGRect(x: 14, y: (height - 15) / 2, width: 20, height: 15))
            let image = NSImageView(frame: CGRect(x: 38, y: (height - 32) / 2, width: 48, height: 32))
            image.imageScaling = .scaleProportionallyUpOrDown
            image.image = row.picture
            image.wantsLayer = true
            image.layer?.cornerRadius = 3
            image.layer?.masksToBounds = true
            addSubview(image)
            let note = row.note.replacingOccurrences(of: "\n", with: " ")
            label(note.isEmpty ? "No note" : note, DesignTokens.sans, note.isEmpty ? .tertiaryLabelColor : .labelColor,
                  CGRect(x: 96, y: height / 2, width: textWidth, height: 16))
            label((row.onScreen ? "" : "Not on screen · ") + row.place, .systemFont(ofSize: 11), .secondaryLabelColor,
                  CGRect(x: 96, y: height / 2 - 16, width: textWidth, height: 15))
            remove.isBordered = false
            remove.font = .systemFont(ofSize: 11)
            remove.contentTintColor = .secondaryLabelColor
            remove.refusesFirstResponder = true
            remove.toolTip = "Remove this mark"
            remove.setAccessibilityLabel("Remove mark \(row.number)")
            remove.target = self
            remove.action = #selector(tapRemove)
            remove.frame = CGRect(x: MarkListView.width - 34, y: (height - 20) / 2, width: 20, height: 20)
            addSubview(remove)
            setAccessibilityElement(true)
            setAccessibilityRole(.button)
            setAccessibilityLabel("Mark \(row.number): \(note.isEmpty ? "no note" : note)")
            addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
        }

        @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

        private func label(_ string: String, _ font: NSFont, _ color: NSColor, _ frame: CGRect) {
            let field = NSTextField(labelWithString: string)
            field.font = font
            field.textColor = color
            field.lineBreakMode = .byTruncatingTail
            field.frame = frame
            addSubview(field)
        }

        @objc private func tapRemove() { onRemove?() }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func hitTest(_ point: NSPoint) -> NSView? {
            let local = convert(point, from: superview)
            return remove.frame.insetBy(dx: -4, dy: -6).contains(local) ? remove : bounds.contains(local) ? self : nil
        }
        override func mouseEntered(with event: NSEvent) { wash.opacity = 1 }
        override func mouseExited(with event: NSEvent) { wash.opacity = 0 }
        override func mouseDown(with event: NSEvent) {}
        override func mouseUp(with event: NSEvent) {
            if bounds.contains(convert(event.locationInWindow, from: nil)) { onOpen?() }
        }
        override func accessibilityPerformPress() -> Bool { onOpen?(); return true }
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        material = .hudWindow
        blendingMode = .behindWindow
        state = .active
        wantsLayer = true
        layer?.cornerRadius = 12
        layer?.masksToBounds = true
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        scroll.documentView = rows
        addSubview(scroll)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    /// Up to six rows show; more scroll.
    func set(_ list: [Row]) -> CGSize {
        rows.subviews.forEach { $0.removeFromSuperview() }
        for (index, row) in list.enumerated() {
            let view = RowView(row)
            view.frame.origin.y = CGFloat(index) * Self.rowHeight
            view.onOpen = { [weak self] in self?.onOpen?(row.id) }
            view.onRemove = { [weak self] in self?.onRemove?(row.id) }
            rows.addSubview(view)
        }
        rows.frame.size = CGSize(width: Self.width, height: CGFloat(list.count) * Self.rowHeight)
        let size = CGSize(width: Self.width, height: CGFloat(min(list.count, Self.most)) * Self.rowHeight + 12)
        scroll.frame = CGRect(x: 0, y: 6, width: size.width, height: size.height - 12)
        return size
    }
}
