import AppKit

/// specs/annotate.md R216: the bar at the bottom of the screen, its list of every mark, and the pills beside a mark's
/// number (R223: Open; R214: Remove). All of them take a click without taking focus from the app being marked.

/// A `label.bg` pill that can be clicked, beside a mark's number.
@MainActor
final class MarkPill: NSVisualEffectView {
    var action: (() -> Void)?
    let text = NSTextField(labelWithString: "")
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
            // On the baseline the arrow sat about 2 pt below the word's middle; centered on the cap height, as in the bar.
            attachment.bounds = CGRect(x: 0, y: (DesignTokens.sans.capHeight - image.size.height) / 2,
                                       width: image.size.width, height: image.size.height)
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

/// R216: one part of the bar. An action is a capsule as tall as the bar allows, so a click anywhere on it counts (the words
/// alone were 15 pt of a 31 pt bar, and a click beside them dragged the bar), with a wash under the pointer. Its symbols
/// stand on the title's cap-height midline, as SF Symbols are drawn to sit beside text, not on the baseline.
@MainActor
final class BarPill: NSView {
    enum Look {
        /// Words only: no click, no wash, and the bar can be dragged by them.
        case label
        case plain
        /// The bar's main action: a fill at rest.
        case filled
    }

    struct Symbol: Equatable {
        let name: String
        var size: CGFloat = 8
        var weight: NSFont.Weight = .bold
        var secondary = true
        /// Room before it: after the title, or after the symbol before it.
        var gap: CGFloat = 4
    }

    static let height: CGFloat = 23
    static let padding: CGFloat = 10

    var action: (() -> Void)?
    private let look: Look
    let title = NSTextField(labelWithString: "")
    private(set) var symbols: [(Symbol, NSImageView)] = []
    private var size = CGSize.zero
    private var hovering = false { didSet { needsDisplay = true } }
    private var pressing = false { didSet { needsDisplay = true } }

    init(_ text: String, symbols: [Symbol] = [], look: Look = .plain, tip: String? = nil) {
        self.look = look
        super.init(frame: .zero)
        title.font = .systemFont(ofSize: 12, weight: look == .label ? .regular : .medium)
        title.textColor = .labelColor
        addSubview(title)
        toolTip = tip
        if look != .label {
            setAccessibilityElement(true)
            setAccessibilityRole(.button)
            addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
        }
        set(text, symbols: symbols)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    /// New words and symbols, and the size they need.
    func set(_ text: String, symbols new: [Symbol]) {
        title.stringValue = text
        title.isHidden = text.isEmpty
        setAccessibilityLabel(text.isEmpty ? toolTip : text)
        if new != symbols.map(\.0) {
            symbols.forEach { $0.1.removeFromSuperview() }
            symbols = new.map { symbol in
                let view = NSImageView()
                view.image = NSImage(systemSymbolName: symbol.name, accessibilityDescription: nil)?
                    .withSymbolConfiguration(.init(pointSize: symbol.size, weight: symbol.weight))
                view.image?.isTemplate = true
                view.contentTintColor = symbol.secondary ? .secondaryLabelColor : .labelColor
                addSubview(view)
                return (symbol, view)
            }
        }
        layOut()
    }

    /// A label pads its text by 2 pt on each side; the pill's padding is measured to the ink.
    private func layOut() {
        let middle = Self.height / 2
        let font = title.font ?? .systemFont(ofSize: 12)
        let padding = title.isHidden ? Self.padding - 2 : Self.padding
        var x = padding
        if !title.isHidden {
            title.sizeToFit()
            let baseline = middle - font.capHeight / 2
            title.frame.origin = CGPoint(x: x - 2, y: baseline - (title.frame.height - title.firstBaselineOffsetFromTop))
            x += title.frame.width - 4
        }
        for (index, (symbol, view)) in symbols.enumerated() {
            let size = view.image?.size ?? .zero
            if index > 0 || !title.isHidden { x += symbol.gap }
            view.frame = CGRect(x: x, y: middle - size.height / 2, width: size.width, height: size.height)
            x += size.width
        }
        size = CGSize(width: x + padding, height: Self.height)
        frame.size = size
        invalidateIntrinsicContentSize()
        needsDisplay = true
    }

    override var intrinsicContentSize: NSSize { size }

    override func draw(_ dirtyRect: NSRect) {
        let alpha: CGFloat = switch look {
        case .label: 0
        case .plain: pressing ? 0.16 : hovering ? 0.10 : 0
        case .filled: pressing ? 0.26 : hovering ? 0.20 : 0.14
        }
        guard alpha > 0 else { return }
        NSColor.labelColor.withAlphaComponent(alpha).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: bounds.height / 2, yRadius: bounds.height / 2).fill()
    }

    /// A hidden pill takes no click: the stack keeps hidden pills as subviews at their last frame, and a hidden Continue
    /// at the bar's start took every click on "N marks" (Dec 19).
    override func hitTest(_ point: NSPoint) -> NSView? {
        !isHidden && look != .label && frame.contains(point) ? self : nil
    }
    override var mouseDownCanMoveWindow: Bool { look == .label }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false; pressing = false }
    /// An action takes a single click. The bar changes under the pointer after a click (after Undo, Copy stood where Undo
    /// was), so the second click of a double-click does nothing (Dec 20).
    override func mouseDown(with event: NSEvent) { pressing = event.clickCount <= 1 }
    override func mouseUp(with event: NSEvent) {
        pressing = false
        if event.clickCount <= 1, bounds.contains(convert(event.locationInWindow, from: nil)) { action?() }
    }
    override func accessibilityPerformPress() -> Bool { action?(); return true }
    override func resetCursorRects() { if look != .label { addCursorRect(bounds, cursor: .pointingHand) } }
}

/// R216: four states. Empty: what to do. Marking: the count, Copy with its shortcut, and Clear. Away: Continue as well.
/// Cleared: Undo for 6 s. ✕ shows only when there are no marks and no Undo, so a round with marks ends by Copy or by Clear,
/// and Clear's marks can come back until their 6 s are over.
@MainActor
final class AnnotateBarView: NSVisualEffectView {
    var onCopy: (() -> Void)?
    var onClose: (() -> Void)?
    var onContinue: (() -> Void)?
    var onClear: (() -> Void)?
    var onUndo: (() -> Void)?
    var onList: (() -> Void)?

    /// Every pill stands this far inside the bar, top, bottom, and at an end without the dot, so its ends follow the bar's.
    static let inset: CGFloat = 4
    static let gap: CGFloat = 2

    /// ⌘↩ inside Copy: on its own, between Copy and Clear, it read as a third action, and ↩ as Undo beside Clear.
    static let shortcut = [BarPill.Symbol(name: "command", size: 10, weight: .regular, gap: 7),
                           BarPill.Symbol(name: "return", size: 10, weight: .regular, gap: 2)]

    private let stack = NSStackView()
    private let dot = NSView()
    let text = BarPill("", look: .label)
    private(set) lazy var list = pill("", tip: "Show every mark") { [weak self] in self?.onList?() }
    private(set) lazy var copy = pill("Copy", look: .filled, tip: "Copy every mark (⌘Return)") { [weak self] in self?.onCopy?() }
    private(set) lazy var resume = pill("Continue", tip: "Mark again") { [weak self] in self?.onContinue?() }
    private(set) lazy var clear = pill("Clear", tip: "Remove every mark") { [weak self] in self?.onClear?() }
    private(set) lazy var undo = pill("Undo", tip: "Bring the marks back") { [weak self] in self?.onUndo?() }
    private(set) lazy var close = pill("", symbols: [BarPill.Symbol(name: "xmark", size: 9, weight: .semibold, secondary: false)],
                                       tip: "Close") { [weak self] in self?.onClose?() }

    override init(frame: NSRect) {
        super.init(frame: frame)
        material = .hudWindow
        blendingMode = .behindWindow
        state = .active
        wantsLayer = true
        layer?.masksToBounds = true
        dot.wantsLayer = true
        dot.layer?.cornerRadius = 3.5
        dot.widthAnchor.constraint(equalToConstant: 7).isActive = true
        dot.heightAnchor.constraint(equalToConstant: 7).isActive = true
        stack.setViews([dot, text, list, undo, resume, copy, clear, close], in: .leading)
        stack.alignment = .centerY
        stack.spacing = Self.gap
        stack.setCustomSpacing(Self.inset, after: dot)
        addSubview(stack)
        setAccessibilityElement(true)
        setAccessibilityRole(.toolbar)
        setAccessibilityLabel("Annotate")
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    private func pill(_ title: String, symbols: [BarPill.Symbol] = [], look: BarPill.Look = .plain, tip: String,
                      action: @escaping () -> Void) -> BarPill {
        let pill = BarPill(title, symbols: symbols, look: look, tip: tip)
        pill.action = action
        return pill
    }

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
        text.set(cleared > 0 ? "Cleared \(Self.many(cleared))" : "Click to mark, double-click to open", symbols: [])
        list.isHidden = marks == 0
        list.set(Self.many(marks), symbols: [BarPill.Symbol(name: listOpen ? "chevron.down" : "chevron.up")])
        undo.isHidden = cleared == 0
        resume.isHidden = marking || marks == 0
        copy.isHidden = marks == 0
        // R216: the shortcut hides while away, where it would not work.
        copy.set("Copy", symbols: marking ? Self.shortcut : [])
        clear.isHidden = marks == 0
        // Not beside Undo: after Clear the bar narrowed and ✕ came under the pointer where Clear had been, so a second
        // click ended the round and sent the marks to the Trash with no Undo (Dec 20).
        close.isHidden = marks > 0 || cleared > 0
        // The dot sits at the center of the bar's rounded end.
        let dotInset = (BarPill.height / 2 + Self.inset) - 3.5
        stack.edgeInsets = NSEdgeInsets(top: Self.inset, left: marking ? dotInset : Self.inset, bottom: Self.inset, right: Self.inset)
        let size = stack.fittingSize
        stack.frame = CGRect(origin: .zero, size: size)
        layer?.cornerRadius = size.height / 2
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
