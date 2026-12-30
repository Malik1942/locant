import AppKit
import ApplicationServices

/// specs/annotate.md: a round of marks on the live screen. Clicks are taken by an event tap and become numbered marks
/// with notes; a double-click or Open uses the page; ⌘↩ copies the round; Esc leaves it, with the marks kept. The
/// rules are `AnnotateRound`'s and `MarkTracker`'s; this class does what they say with windows, the tap, and the files.
@MainActor
final class AnnotateSession {
    struct Hooks {
        var signals: @MainActor (CaptureContext) -> ModeSignals
        var store: @MainActor () -> FileStore
        /// The round was copied: AppState keeps it for ⌘V in an agent and pastes it when that option is on.
        var copied: @MainActor (_ markdown: String, _ png: Data, _ anchor: CGRect) -> Void
        var feedback: @MainActor () -> Feedback?
        /// R221: Annotate's hotkey as Settings has it (⌃⌥1 by default); nil when it has none.
        var hotkey: @MainActor () -> Hotkey?
    }

    /// One mark while the round lasts. Its capture is written when its note is saved (R219).
    final class Live {
        let id: UUID
        let element: ResolvedElement
        let snapshot: ElementSnapshot?
        let point: CGPoint
        let pid: pid_t
        let windowID: CGWindowID
        let clickedAt = Date()
        let appName: String
        var windowTitle: String?
        var clip: CGRect?
        var handle: MarkTracker.Handle?
        var picture: Task<CroppedImage, any Error>
        var thumbnail: NSImage?
        var context: Task<CaptureContext?, Never>
        var component: Task<WebSourceLocator.Outcome, Never>?
        var corpus: Task<SourceHints.Corpus?, Never>?
        var settle: MarkTracker.Settle
        var lastFrame: CGRect?
        var lastLook: TimeInterval = 0
        /// The capture on disk, once written; chained so a later note change waits for the first write.
        var written: Task<Capture?, Never>?

        init(id: UUID, element: ResolvedElement, snapshot: ElementSnapshot?, point: CGPoint, pid: pid_t, windowID: CGWindowID,
             windowTitle: String?, picture: Task<CroppedImage, any Error>, context: Task<CaptureContext?, Never>) {
            self.id = id
            // R259: where it stands among the siblings that look like it (specs/source-hints.md R167), as Point records it.
            var placed = element
            placed.row = SourceHints.rowPosition(of: element.frame, rawRole: element.rawRole, among: snapshot?.siblings ?? [])
            self.element = placed
            self.snapshot = snapshot
            self.point = point
            self.pid = pid
            self.windowID = windowID
            self.windowTitle = windowTitle
            self.picture = picture
            self.context = context
            appName = NSRunningApplication(processIdentifier: pid)?.localizedName ?? "App"
            let frame = element.frame.cgRect
            settle = MarkTracker.Settle(frame: frame, at: ProcessInfo.processInfo.systemUptime)
            lastFrame = frame
        }

        /// What can be seen of it: an element longer than its window is drawn to the window's edge (R213).
        var seen: CGRect? { settle.shown.map { MarkTracker.visible($0, in: clip) } }
        var place: String { [appName, windowTitle].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ") }
    }

    private(set) var isActive = false
    private var round = AnnotateRound()
    private var live: [UUID: Live] = [:]
    private let reader: AccessibilityReader
    private let toast: Toast
    private let hooks: Hooks
    private let ownPID = ProcessInfo.processInfo.processIdentifier

    private var draws: [MarkDrawPanel] = []
    private let notePanel = AnnotateSession.panel(key: true)
    private let openPanel = AnnotateSession.panel()
    private let removePanel = AnnotateSession.panel()
    private let barPanel = AnnotateSession.panel()
    private let bar = AnnotateBarView(frame: .zero)
    private let listPanel = AnnotateSession.panel()
    private let list = MarkListView(frame: .zero)
    private var field: NoteFieldView?
    private var noteAbove = false

    /// Ends work that belongs to an earlier click, note, or round.
    private var generation = 0
    private var hold = MarkTracker.HoverHold()
    /// The click that holds hover still until its mark shows (R213).
    private var settlingTurn = 0
    private var hoverTick = 0
    private var windows: [Geometry.WindowRecord] = []
    private var levels: [ResolvedElement?] = []
    private var level = 0
    private var hoverSnapshot: ElementSnapshot?
    private var hoverElement: ResolvedElement?
    private var pendingHover: CGPoint?
    private var hovering = false
    private var scrolledAt: TimeInterval = 0
    private var optionDown = false
    private var lastDown: AnnotateRound.Click?
    private var passing = false
    private var taking = false
    private var reading = false
    private var tap: CFMachPort?
    private var tapSource: CFRunLoopSource?
    private var monitors: [Any] = []
    private var timer: Timer?
    private var clearTurn = 0
    /// R213: hover has Point's shapes and text lines (specs/capture-shapes.md R125–R135), read from a sample of the
    /// live screen. Sampled only while marking with no note open, and taken again after a scroll.
    private let sampler = ScreenSampler()
    private var shapeMemo = ShapeLookup.Memo()
    private let textReader = TextLineReader()

    init(reader: AccessibilityReader, toast: Toast, hooks: Hooks) {
        self.reader = reader
        self.toast = toast
        self.hooks = hooks
        barPanel.contentView = bar
        barPanel.isMovableByWindowBackground = true
        bar.onCopy = { [weak self] in self?.finish() }
        bar.onClose = { [weak self] in self?.close() }
        bar.onContinue = { [weak self] in self?.comeBack() }
        bar.onClear = { [weak self] in self?.clear() }
        bar.onUndo = { [weak self] in self?.undo() }
        bar.onList = { [weak self] in self?.toggleList() }
        listPanel.contentView = list
        list.onOpen = { [weak self] id in self?.go(to: id) }
        list.onRemove = { [weak self] id in self?.remove(id) }
        sampler.onUpdate = { [weak self] in self?.rehover() }
        textReader.onUpdate = { [weak self] in self?.rehover() }
    }

    private static func panel(key: Bool = false) -> NSPanel {
        let panel: NSPanel = key
            ? KeyPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            : NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        float(panel)
        return panel
    }

    fileprivate static func float(_ panel: NSPanel) {
        panel.level = .screenSaver
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.animationBehavior = .none
    }

    final class KeyPanel: NSPanel { override var canBecomeKey: Bool { true } }

    // MARK: Starting, leaving, ending (R210, R211)

    /// The menu item and the hotkey: starts a round, leaves it, or comes back to it.
    func toggle() {
        guard isActive else { start(); return }
        switch round.state {
        case .marking:
            if round.open != nil { closeNote(how: .hotkey) }
            leave()
        case .away:
            comeBack()
        }
    }

    private func start() {
        guard AccessibilityReader.isTrusted(prompt: false), installTap() else {
            toast.show(HudText.plain(CaptureError.noAccessibilityPermission.message), atBottomOf: NSEvent.mouseLocation, life: 2.5)
            return
        }
        isActive = true
        round = AnnotateRound()
        live = [:]
        windows = WindowList.onScreen()
        draws = NSScreen.screens.map(MarkDrawPanel.init)
        draws.forEach { $0.orderFrontRegardless() }
        layoutBar(center: true)
        barPanel.orderFrontRegardless()
        if let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier { Task { await reader.warm(pid: pid) } }
        listen()
        sample()
        hover(Self.pointer)
    }

    private func leave() {
        generation += 1
        showHover(nil, nil)
        stopSampling()
        guard round.hasMarks else { close(); return }
        round.state = .away
        layoutBar()
    }

    private func comeBack() {
        guard isActive else { return }
        round.state = .marking
        layoutBar()
        sample()
        hover(Self.pointer)
    }

    /// The round ends. Marks that were cleared and not brought back go to the Trash now.
    private func close() {
        generation += 1
        clearTurn += 1
        if round.open != nil { closeNote(how: .escape) }
        trash(round.expireClear(at: .infinity))
        isActive = false
        stopSampling()
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        timer?.invalidate()
        timer = nil
        removeTap()
        draws.forEach { $0.orderOut(nil) }
        draws = []
        for panel in [barPanel, listPanel, notePanel, openPanel, removePanel] { panel.orderOut(nil) }
        levels = []
        live = [:]
        round = AnnotateRound()
    }

    private func layoutBar(center: Bool = false) {
        let size = bar.set(round.bar, listOpen: listPanel.isVisible)
        let old = barPanel.frame
        let anchor = center ? NSEvent.mouseLocation : CGPoint(x: old.midX, y: old.midY)
        let screen = NSScreen.screens.first { $0.frame.contains(anchor) } ?? NSScreen.main
        guard let screen else { return }
        let midX = center ? screen.visibleFrame.midX : old.midX
        let y = center ? screen.visibleFrame.minY + DesignTokens.spaceL : old.minY
        barPanel.setFrame(CGRect(x: midX - size.width / 2, y: y, width: size.width, height: size.height), display: true)
        bar.frame = CGRect(origin: .zero, size: size)
        if listPanel.isVisible { layoutList() }
    }

    // MARK: The list, Clear, and Undo (R214, R216)

    private func toggleList() {
        if listPanel.isVisible { listPanel.orderOut(nil) } else { layoutList(); listPanel.orderFrontRegardless() }
        layoutBar()
    }

    private func layoutList() {
        let rows = round.marks.enumerated().compactMap { index, mark -> MarkListView.Row? in
            guard let item = live[mark.id] else { return nil }
            return MarkListView.Row(id: mark.id, number: index + 1, picture: item.thumbnail, note: mark.note, place: item.place,
                                    onScreen: item.settle.shown != nil)
        }
        guard !rows.isEmpty else { listPanel.orderOut(nil); return }
        let size = list.set(rows)
        let barFrame = barPanel.frame
        listPanel.setFrame(CGRect(x: barFrame.midX - size.width / 2, y: barFrame.maxY + DesignTokens.spaceM, width: size.width, height: size.height),
                           display: true)
        list.frame = CGRect(origin: .zero, size: size)
    }

    private func clear() {
        if round.open != nil { closeNote(how: .escape) }
        round.clear(at: Self.now)
        listPanel.orderOut(nil)
        renderMarks()
        layoutBar()
        clearTurn += 1
        let turn = clearTurn
        Task {
            try? await Task.sleep(for: .seconds(AnnotateRound.undoTime))
            guard turn == clearTurn, isActive else { return }
            trash(round.expireClear(at: Self.now))
            if round.isOver { close() } else { layoutBar() }
        }
    }

    private func undo() {
        clearTurn += 1
        round.undo()
        renderMarks()
        layoutBar()
    }

    private func remove(_ id: UUID) {
        trash(round.remove(id, at: Self.now))
        if round.open == nil { hideNote() }
        if round.marks.isEmpty, round.hasMarks { clear(); return } // the last mark: Clear, with Undo
        renderMarks()
        layoutBar()
    }

    /// The files of marks that are gone for good, once each has been written.
    private func trash(_ marks: [AnnotateRound.Mark]) {
        for mark in marks {
            guard let item = live.removeValue(forKey: mark.id) else { continue }
            let written = item.written
            Task.detached {
                if let capture = await written?.value { FileStore.trash(capture) }
            }
        }
    }

    /// A row: opens the mark's note where the mark is, after bringing its app forward and scrolling to it when needed.
    private func go(to id: UUID) {
        guard let item = live[id] else { return }
        if round.open != nil { closeNote(how: .open) }
        if round.state == .away { comeBack() }
        generation += 1
        let turn = generation
        Task {
            if item.settle.shown == nil {
                NSRunningApplication(processIdentifier: item.pid)?.activate()
                if let element = item.handle?.element {
                    Task.detached { _ = AXUIElementPerformAction(element, "AXScrollToVisible" as CFString) }
                }
                for _ in 0..<15 where item.settle.shown == nil { try? await Task.sleep(for: .milliseconds(100)) }
            }
            guard turn == generation else { return }
            guard item.settle.shown != nil else {
                toast.show(HudText.plain("That mark is on another page: \(item.windowTitle ?? item.appName)"), atBottomOf: NSEvent.mouseLocation, life: 2.5)
                return
            }
            round.openMark(id)
            edit(item, turn: turn)
        }
    }

    // MARK: Input (R211, R213, R223)

    private func installTap() -> Bool {
        guard tap == nil else { return true }
        let mask = AnnotateRound.tapped.reduce(CGEventMask(0)) { $0 | (1 << CGEventMask($1.rawValue)) }
        let callback: CGEventTapCallBack = { _, type, event, refcon in
            guard let refcon else { return Unmanaged.passUnretained(event) }
            let session = Unmanaged<AnnotateSession>.fromOpaque(refcon).takeUnretainedValue()
            let taken = MainActor.assumeIsolated { session.take(type, event) }
            return taken ? nil : Unmanaged.passUnretained(event)
        }
        guard let port = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                           eventsOfInterest: mask, callback: callback,
                                           userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return false }
        let source = CFMachPortCreateRunLoopSource(nil, port, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        tap = port
        tapSource = source
        return true
    }

    private func removeTap() {
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let tapSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), tapSource, .commonModes) }
        tap = nil
        tapSource = nil
    }

    private func listen() {
        monitors = [
            NSEvent.addGlobalMonitorForEvents(matching: [.scrollWheel]) { [weak self] _ in
                MainActor.assumeIsolated { self?.scrolled() }
            },
            NSEvent.addGlobalMonitorForEvents(matching: [.flagsChanged]) { [weak self] event in
                let flags = event.modifierFlags
                MainActor.assumeIsolated { self?.flagsChanged(flags) }
            },
        ].compactMap { $0 }
        let timer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.track() } }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    /// The tap: true swallows the event.
    private func take(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return false
        }
        if AgentPaste.isOwnEvent(userData: event.getIntegerValueField(.eventSourceUserData)) { return false }
        guard isActive else { return false }
        if type == .keyDown { return key(event) }
        guard round.state == .marking else { return false }
        switch type {
        case .leftMouseDown:
            passing = false
            taking = false
            let click = AnnotateRound.Click(time: ProcessInfo.processInfo.systemUptime, point: event.location)
            if let last = lastDown, last.isFirstOfDouble(with: click, interval: NSEvent.doubleClickInterval) {
                // R223: the second click of a double-click goes to the app as a single click, and the mark the first
                // one started is dropped.
                lastDown = nil
                passing = true
                event.setIntegerValueField(.mouseEventClickState, value: 1)
                generation += 1
                settlingTurn = 0
                hold.settling = false
                closeNote(how: .doubleClick)
                return false
            }
            if isOurs(click.point) { return false }
            taking = true
            lastDown = click
            DispatchQueue.main.async { self.click(at: click.point) }
            return true
        case .leftMouseUp:
            if passing {
                event.setIntegerValueField(.mouseEventClickState, value: 1)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { self.hover(Self.pointer) }
            }
            return AnnotateRound.keeps(type, taking: taking)
        case .mouseMoved:
            hover(event.location)
            return AnnotateRound.keeps(type, taking: taking)
        default:
            return AnnotateRound.keeps(type, taking: taking)
        }
    }

    private func key(_ event: CGEvent) -> Bool {
        let code = event.getIntegerValueField(.keyboardEventKeycode)
        let modifiers = event.flags.intersection([.maskCommand, .maskControl, .maskAlternate, .maskShift])
        let key: AnnotateRound.Key
        switch (code, modifiers) {
        case _ where isHotkey(code, event.flags): key = .hotkey
        case (36, .maskCommand), (76, .maskCommand): key = .commandReturn
        case (36, []), (76, []): key = .returnKey
        case (53, []): key = .escape
        default: return false
        }
        let context = AnnotateRound.KeyContext(
            state: round.state,
            note: round.open.map { AnnotateRound.NoteState(isNew: $0.isNew, hasText: !(field?.text ?? "").isEmpty) },
            hasMarks: round.hasMarks
        )
        let repeated = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
        switch AnnotateRound.effect(of: key, in: context) {
        case .passToApp, .passToField:
            return false
        case .finish, .saveAndFinish:
            if !repeated { DispatchQueue.main.async { self.finish() } }
        case .leave:
            if !repeated { DispatchQueue.main.async { self.leave() } }
        case .end:
            if !repeated { DispatchQueue.main.async { self.close() } }
        case .comeBack:
            if !repeated { DispatchQueue.main.async { self.comeBack() } }
        case .closeNoteAndLeave(let how):
            if !repeated { DispatchQueue.main.async { self.closeNote(how: how); self.leave() } }
        }
        return true
    }

    /// R221: the key is Annotate's hotkey from Settings, whichever it is.
    private func isHotkey(_ code: Int64, _ flags: CGEventFlags) -> Bool {
        guard case .chord(let wanted, let modifiers, _) = hooks.hotkey() else { return false }
        return HotkeyMonitor.matches(keyCode: UInt16(truncatingIfNeeded: code), flags: NSEvent.ModifierFlags(rawValue: UInt(flags.rawValue)),
                                     wantedCode: wanted, wantedModifiers: modifiers)
    }

    /// True over Locant's own windows, which take their own clicks: the bar, the list, the note, and the pills.
    private func isOurs(_ point: CGPoint) -> Bool {
        let drawn = Set(draws.map { CGWindowID($0.windowNumber) })
        let infos = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        return infos.contains { info in
            guard let pid = info[kCGWindowOwnerPID as String] as? pid_t, pid == ownPID,
                  let id = info[kCGWindowNumber as String] as? CGWindowID, !drawn.contains(id),
                  (info[kCGWindowAlpha as String] as? Double ?? 1) > 0,
                  let bounds = (info[kCGWindowBounds as String]).flatMap({ CGRect(dictionaryRepresentation: $0 as! CFDictionary) })
            else { return false }
            return bounds.contains(point)
        }
    }

    private func flagsChanged(_ flags: NSEvent.ModifierFlags) {
        let down = flags.contains(.option)
        defer { optionDown = down }
        guard down, !optionDown, round.state == .marking, round.open == nil, !flags.contains(.control), levels.count > 1 else { return }
        level = (level + 1) % levels.count
        renderHover()
    }

    private func scrolled() {
        guard isActive else { return }
        scrolledAt = ProcessInfo.processInfo.systemUptime
        showHover(nil, nil)
        // The page moved under the sample: its shapes are where things were.
        if sampling { sampler.stop(); sampler.start() }
        for item in live.values { item.settle.scrolled(at: scrolledAt) }
        renderMarks()
    }

    // MARK: Hover (R213)

    private func hover(_ point: CGPoint) {
        guard isActive, round.state == .marking else { return }
        pendingHover = point
        guard !hovering else { return }
        hovering = true
        Task {
            defer { hovering = false }
            while isActive, round.state == .marking, let point = pendingHover {
                pendingHover = nil
                if hold.settling {
                    if pendingHover == nil { pendingHover = point }
                    try? await Task.sleep(for: .milliseconds(16))
                    continue
                }
                if round.open != nil || isOurs(point) {
                    showHover(nil, nil)
                    levels = []
                    try? await Task.sleep(for: .milliseconds(60))
                    continue
                }
                windows = WindowList.onScreen()
                let snapshot = await reader.snapshot(at: point, candidates: candidates(at: point), fallbackPID: 0)
                guard isActive, round.state == .marking, round.open == nil, !hold.settling else { continue }
                let next = await shapeLevels(for: snapshot, at: point)
                guard isActive, round.state == .marking, round.open == nil, !hold.settling else { continue }
                let first = next.first ?? nil
                let isContainer = first.map { ElementResolver.containerRoles.contains($0.role) } ?? true
                if !(isContainer && HitRefiner.sticks(hoverElement, to: point)) {
                    level = HitRefiner.nextLevel(level, from: levels, in: hoverSnapshot, to: next, in: snapshot)
                    levels = next
                    hoverSnapshot = snapshot
                    hoverElement = first
                }
                renderHover()
                try? await Task.sleep(for: .milliseconds(10))
                if pendingHover == nil, AppState.isUnbuilt(first), let pid = owner(at: point), await reader.isWarming(pid: pid) {
                    try? await Task.sleep(for: .milliseconds(150))
                    if pendingHover == nil { pendingHover = point }
                }
            }
        }
    }

    /// Point's ladder with the shapes under the pointer once a sample of their area has landed, and on Device Hub's
    /// screen the line of text under it (R213), and what is in a simulator's picture (specs/claude-simulator.md R272).
    /// Until then, the ladder without them.
    private func shapeLevels(for snapshot: ElementSnapshot?, at point: CGPoint) async -> [ResolvedElement?] {
        guard let snapshot else { return [] }
        let bound = HitRefiner.simulatedScreen(in: snapshot) ?? snapshot.streamedScreen?.cgRect
            ?? Geometry.windowOwner(at: point, windows: windows, excludingPID: ownPID)?.bounds
            ?? SelectionOverlay.displayFrameCG(containing: point)
        sampler.want(bound)
        guard let grid = sampler.image(for: bound) else { return HitRefiner.selectionLevels(for: snapshot, at: point) }
        let (levels, kept) = await ShapeLookup.levels(for: snapshot, at: point, in: grid, bound: bound, memo: shapeMemo,
                                                      holding: hoverElement, lines: textReader.screenLines(for: snapshot, in: grid))
        guard sampling else { return levels }
        shapeMemo = kept
        return textReader.addingLine(for: snapshot, at: point, in: grid, ahead: levels)
    }

    private var sampling = false

    private func sample() {
        guard !sampling, isActive, round.state == .marking, round.open == nil else { return }
        sampling = true
        sampler.start()
        textReader.start()
    }

    private func stopSampling() {
        sampling = false
        sampler.stop()
        textReader.stop()
        shapeMemo = ShapeLookup.Memo()
    }

    /// A sample, or the lines read from it, landed: the spot under the pointer is read again with it.
    private func rehover() {
        guard sampling, isActive, round.state == .marking, round.open == nil else { return }
        hover(pendingHover ?? Self.pointer)
    }

    private func candidates(at point: CGPoint) -> [Geometry.WindowRecord] {
        Geometry.windowCandidates(at: point, windows: windows, excludingPID: ownPID)
    }

    private func owner(at point: CGPoint) -> pid_t? {
        Geometry.windowOwner(at: point, windows: windows, excludingPID: ownPID)?.ownerPID
    }

    private var selected: ResolvedElement? { levels.indices.contains(level) ? levels[level] : nil }

    private func showHover(_ rect: CGRect?, _ readout: Readout?) {
        hoverTick += 1
        draws.forEach { $0.showHover(rect, readout) }
    }

    private func renderHover() {
        let now = ProcessInfo.processInfo.systemUptime
        guard now - scrolledAt > MarkTracker.gapHold else { showHover(nil, nil); return }
        let frame = selected.map { MarkTracker.visible($0.frame.cgRect, in: hoverSnapshot?.window?.bounds) }
        switch hold.found(frame, at: now) {
        case .draw(let rect):
            var readout = Readout.describing(selected)
            if level > 0 { readout.suffix = [readout.suffix, "↑\(level)"].compactMap { $0 }.joined(separator: " · ") }
            showHover(rect, readout)
        case .hide:
            showHover(nil, nil)
        case .keep:
            // A gap between two elements: the outline waits a moment, then glides to the next one instead of blinking.
            guard frame == nil, !hold.settling else { return }
            let tick = hoverTick
            DispatchQueue.main.asyncAfter(deadline: .now() + MarkTracker.gapHold) {
                guard tick == self.hoverTick, case .hide = self.hold.found(nil, at: ProcessInfo.processInfo.systemUptime) else { return }
                self.showHover(nil, nil)
            }
        }
    }

    // MARK: A click (R213)

    private func click(at point: CGPoint) {
        guard isActive, round.state == .marking else { return }
        toast.hide()
        hooks.feedback()?.clicked()
        if round.open != nil { closeNote(how: .clickElsewhere) }
        generation += 1
        let turn = generation
        hold.settling = true
        settlingTurn = turn
        if selected.map({ !$0.frame.cgRect.contains(point) }) ?? true { showHover(nil, nil) }
        Task {
            // Only this click's own end lets hover draw again; a later click has taken over the hold.
            defer { if settlingTurn == turn { hold.settling = false } }
            var element = selected
            var snapshot = hoverSnapshot
            if element.map({ !$0.frame.cgRect.insetBy(dx: -4, dy: -4).contains(point) }) ?? true {
                windows = WindowList.onScreen()
                let provider = AppElementProvider(reader: reader, candidates: candidates(at: point), fallbackPID: 0)
                snapshot = await ElementResolver.snapshotWithRetry(at: point, using: provider)
                element = snapshot.flatMap { HitRefiner.selectionLevels(for: $0, at: point).first ?? nil }
                // specs/source-hints.md R169: a click that beat a lazy tree waits for it.
                while AppState.isUnbuilt(element), let pid = owner(at: point), await reader.isWarming(pid: pid), turn == generation {
                    try? await Task.sleep(for: .milliseconds(150))
                    snapshot = await ElementResolver.snapshotWithRetry(at: point, using: provider, retries: 0) ?? snapshot
                    element = snapshot.flatMap { HitRefiner.selectionLevels(for: $0, at: point).first ?? nil }
                }
            }
            guard turn == generation, isActive, round.state == .marking else { return }
            guard let element else {
                toast.show(HudText.plain("Nothing to mark here"), near: CGRect(origin: point, size: .zero))
                hooks.feedback()?.play(.missed)
                showHover(nil, nil)
                return
            }
            let rect = element.frame.cgRect
            // One element, one note: a marked element opens its note again.
            let shown = round.marks.compactMap { mark in live[mark.id]?.settle.shown.map { (mark.id, $0) } }
            if let id = AnnotateRound.clickTarget(element: rect, marks: shown), let item = live[id] {
                showHover(nil, nil)
                round.openMark(id)
                edit(item, turn: turn)
                return
            }
            let window = snapshot?.window ?? Geometry.windowOwner(at: point, windows: windows, excludingPID: ownPID)
            let pid = window?.ownerPID ?? 0
            let display = SelectionOverlay.displayFrameCG(containing: point)
            let cropRect = Geometry.cropRect(element: rect, clickPoint: point, window: window?.bounds, display: display)
            // The picture first, then the note field (R213); the screen is live, so it is taken now.
            let picture = Task.detached { try await ScreenCapture.crop(cropRect) }
            let isNormalWindow = (window?.layer ?? 0) == 0
            let title: ContextCollector.WindowTitle = isNormalWindow ? .focused : .known(snapshot.flatMap(Self.windowTitle(in:)))
            let reader = reader
            let context = Task { Self.markContext(await ContextCollector.collect(reader: reader, pid: pid, windowTitle: title), page: snapshot) }
            let id = round.startMark()
            let item = Live(id: id, element: element, snapshot: snapshot, point: point, pid: pid, windowID: window?.windowID ?? 0,
                            windowTitle: snapshot.flatMap(Self.windowTitle(in:)), picture: picture, context: context)
            item.clip = window?.bounds
            live[id] = item
            showHover(nil, nil)
            renderMarks()
            async let held = Task.detached { MarkTracker.Handle.at(point, pid: pid, outline: rect) }.value
            if let image = try? await picture.value { item.thumbnail = NSImage(data: image.png) }
            item.handle = await held
            if let collected = await context.value {
                item.windowTitle = collected.source.window?.title ?? item.windowTitle
                item.component = CaptureMaker.askPage(about: element, snapshot: snapshot, bundleId: collected.source.app.bundleId,
                                                      point: point, pid: pid)
                item.corpus = CaptureMaker.readSource(signals: hooks.signals(collected), url: snapshot?.url ?? collected.source.url)
            }
            guard turn == generation, round.open?.id == id else { return }
            edit(item, turn: turn)
        }
    }

    /// R253: a mark's context with its page's address, which the window does not give: Point fills it the same way (v0.8).
    /// The localhost rule of mode inference reads it, and R218's text shows it.
    nonisolated static func markContext(_ collected: CaptureContext?, page snapshot: ElementSnapshot?) -> CaptureContext? {
        guard var context = collected else { return nil }
        if let url = snapshot?.url { context.source.url = url }
        return context
    }

    private static func windowTitle(in snapshot: ElementSnapshot) -> String? {
        ([snapshot.element] + snapshot.ancestors)
            .first { ElementResolver.mapRole($0.role ?? "", subrole: $0.subrole) == "window" }
            .flatMap { ElementResolver.nonEmpty($0.title) }
    }

    // MARK: The note (R214, R223)

    private func edit(_ item: Live, turn: Int) {
        guard turn == generation, isActive, round.state == .marking, let open = round.open, open.id == item.id else { return }
        stopSampling() // as in Point, nothing is sampled while a note is typed
        let note = NoteFieldView(frame: CGRect(x: 0, y: 0, width: DesignTokens.fieldMinWidth, height: NoteFieldView.minHeight))
        note.onCommit = { [weak self] _ in self?.closeNote(how: .returnKey) }
        note.onCancel = { [weak self] in self?.closeNote(how: .escape) }
        note.onHeightChange = { [weak self] in self?.layoutNote() }
        let holder = NSView()
        holder.addSubview(note)
        field = note
        notePanel.contentView = holder
        if !open.isNew, let mark = round.marks.first(where: { $0.id == item.id }) {
            note.textView.string = mark.note
            note.textDidChange(Notification(name: NSText.didChangeNotification))
            note.textView.selectAll(nil)
        }
        openPanel.orderOut(nil)
        removePanel.orderOut(nil)
        if item.handle?.press != nil {
            let pill = MarkPill("Open", symbol: "arrow.up.right", tip: "Open (double-click)")
            pill.action = { [weak self] in self?.open() }
            openPanel.setContentSize(pill.frame.size)
            openPanel.contentView = pill
        }
        if !open.isNew {
            let pill = MarkPill("Remove", tip: "Remove this mark")
            pill.action = { [weak self] in self?.remove(item.id) }
            removePanel.setContentSize(pill.frame.size)
            removePanel.contentView = pill
        }
        layoutNote()
        let shown = [notePanel] + (item.handle?.press != nil ? [openPanel] : []) + (open.isNew ? [] : [removePanel])
        renderMarks()
        shown.forEach { $0.alphaValue = 0; $0.orderFrontRegardless() }
        notePanel.makeKey()
        notePanel.makeFirstResponder(note.textView)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = DesignTokens.reveal
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            shown.forEach { $0.animator().alphaValue = 1 }
        }
    }

    private func layoutNote() {
        guard let open = round.open, let item = live[open.id], let field,
              let rect = item.seen ?? item.lastFrame.map({ MarkTracker.visible($0, in: item.clip) }) else { return }
        let display = SelectionOverlay.displayFrameCG(containing: CGPoint(x: rect.midX, y: rect.midY))
        let high = SelectionOverlay.currentPrimaryHeight()
        guard let draw = draws.first(where: { Geometry.cgRect(fromAppKit: $0.frame, primaryHeight: high) == display }) ?? draws.first else { return }
        let local = draw.local(rect)
        noteAbove = local.minY < DesignTokens.flipMargin
        let size = CGSize(width: max(min(rect.width, 560), DesignTokens.fieldMinWidth), height: field.preferredHeight)
        notePanel.setFrame(draw.place(size, local).offsetBy(dx: draw.frame.minX, dy: draw.frame.minY), display: true)
        field.frame = CGRect(origin: .zero, size: size)
        let badge = HudLabel()
        badge.set(NSAttributedString(string: "\(round.number(of: open.id) ?? 0)", attributes: HudText.monoAttributes))
        var x = badge.hudSize.width + DesignTokens.spaceS
        for panel in [openPanel, removePanel] where panel === openPanel ? item.handle?.press != nil : !open.isNew {
            let row = draw.rowRect(rect, size: panel.frame.size, x: x, below: noteAbove)
            panel.setFrameOrigin(Geometry.appKitRect(fromCG: row, primaryHeight: high).origin)
            x += panel.frame.width + DesignTokens.spaceS
        }
    }

    private func closeNote(how: AnnotateRound.Close) {
        guard let open = round.open else { return }
        field?.textView.unmarkText()
        let text = (field?.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let before = round.marks.first { $0.id == open.id }?.note
        trash(round.closeNote(text, how: how))
        hideNote()
        let saved = round.marks.first { $0.id == open.id }
        if open.isNew {
            if let saved { write(saved) } else { live.removeValue(forKey: open.id) }
        } else if let saved, saved.note != before {
            rewrite(saved)
        }
        renderMarks()
        if isActive { layoutBar() }
    }

    private func hideNote() {
        generation += 1
        field = nil
        for panel in [notePanel, openPanel, removePanel] { panel.orderOut(nil) }
        sample()
    }

    /// R219: the mark becomes a capture on disk as its note is saved.
    private func write(_ mark: AnnotateRound.Mark) {
        guard let item = live[mark.id] else { return }
        let captureID = FileStore.makeID(date: item.clickedAt)
        round.setCaptureID(captureID, for: mark.id)
        let info = RoundInfo(id: round.id ?? captureID, order: mark.order)
        let store = hooks.store()
        let signals = hooks.signals
        let (contextTask, picture, element, component, corpus) = (item.context, item.picture, item.element, item.component, item.corpus)
        let neighbors = item.snapshot.map { snapshot in
            SourceHints.neighborLabels(of: item.element.frame, among: snapshot.siblings ?? snapshot.children ?? [])
        } ?? []
        let note = mark.note
        let clickedAt = item.clickedAt
        item.written = Task {
            guard let context = await contextTask.value else { return nil }
            let locked = LockedCapture(context: context, crop: picture, element: element, component: component,
                                       neighborLabels: neighbors, corpus: corpus)
            return try? await CaptureMaker.make(locked, note: note, id: captureID, createdAt: clickedAt, round: info,
                                                signals: signals(context), store: store).capture
        }
    }

    /// R214, R258: a saved mark's note changed; it goes into the sidecar once the first write is done.
    private func rewrite(_ mark: AnnotateRound.Mark) {
        guard let item = live[mark.id], let earlier = item.written else { return }
        let note = mark.note
        item.written = Task.detached {
            guard var capture = await earlier.value else { return nil }
            capture.note = note
            try? FileStore.saveNote(of: capture)
            return capture
        }
    }

    /// R223, Open: the press action where the element offers it, else a click at the marked point.
    private func open() {
        guard let open = round.open, let item = live[open.id], let handle = item.handle, let target = handle.press else { return }
        closeNote(how: .open)
        let point = item.point
        Task.detached {
            let result = handle.isField ? AXError.actionUnsupported : AXUIElementPerformAction(target, kAXPressAction as CFString)
            guard result != .success else { return }
            await MainActor.run { AnnotateSession.clickThrough(at: point) }
        }
    }

    /// A click the tap lets through, with the pointer put back where it was.
    private static func clickThrough(at point: CGPoint) {
        let back = pointer
        for type in [CGEventType.leftMouseDown, .leftMouseUp] {
            guard let event = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: .left) else { continue }
            event.setIntegerValueField(.eventSourceUserData, value: AgentPaste.eventMarker)
            event.post(tap: .cghidEventTap)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { CGWarpMouseCursorPosition(back) }
    }

    // MARK: Numbers (R215)

    private func renderMarks() {
        var shown: [MarkDrawPanel.Badge] = round.marks.enumerated().compactMap { index, mark in
            guard let item = live[mark.id], let rect = item.seen else { return nil }
            let isOpen = round.open?.id == mark.id
            return MarkDrawPanel.Badge(id: mark.id, number: index + 1, note: isOpen ? nil : MarkTracker.badgeNote(mark.note),
                                       rect: rect, below: isOpen && noteAbove)
        }
        if let open = round.open, open.isNew, let rect = live[open.id]?.seen {
            shown.append(MarkDrawPanel.Badge(id: open.id, number: round.number(of: open.id) ?? 0, note: nil, rect: rect, below: noteAbove))
        }
        draws.forEach { $0.showMarks(shown) }
        if listPanel.isVisible { layoutList() }
    }

    private func track() {
        guard isActive, !reading else { return }
        var ids = round.marks.map(\.id)
        if let open = round.open, open.isNew { ids.append(open.id) }
        ids = ids.filter { live[$0] != nil }
        let items = ids.compactMap { live[$0] }
        guard !items.isEmpty else { return }
        reading = true
        let now = ProcessInfo.processInfo.systemUptime
        let jobs = items.map { (handle: $0.handle, pid: $0.pid, look: now - $0.lastLook > 0.4) }
        Task {
            let results = await Task.detached { jobs.map { job in job.handle.map { $0.read(pid: job.pid, look: job.look) } } }.value
            apply(results, to: ids)
        }
    }

    private func apply(_ results: [(frame: CGRect?, handle: MarkTracker.Handle, looked: Bool)?], to ids: [UUID]) {
        reading = false
        guard isActive else { return }
        let items = ids.map { live[$0] }
        let now = ProcessInfo.processInfo.systemUptime
        let windowList = WindowList.onScreen()
        var changed = false
        var moved = false
        for (item, result) in zip(items, results) {
            guard let item, let result else { continue }
            item.handle = result.handle
            if result.looked { item.lastLook = now }
            var frame = result.frame.flatMap { MarkTracker.onScreen($0, window: item.clip) }
            if let rect = frame {
                // Hidden when another window covers it, or it is scrolled out of its window.
                if item.windowID != 0, let window = windowList.first(where: { $0.windowID == item.windowID }), item.clip != window.bounds {
                    item.clip = window.bounds
                }
                let part = MarkTracker.visible(rect, in: item.clip)
                let top = Geometry.windowOwner(at: CGPoint(x: part.midX, y: part.midY), windows: windowList, excludingPID: ownPID)
                if top?.ownerPID != item.pid { frame = nil }
            }
            let was = item.settle.shown
            item.lastFrame = frame ?? item.lastFrame
            item.settle.read(frame, at: now)
            if item.settle.shown != was {
                changed = true
                if round.open?.id == item.id, item.settle.shown != nil { moved = true }
            }
        }
        if moved { layoutNote() }
        if changed { renderMarks() }
    }

    // MARK: Finish (R217, R218)

    private func finish() {
        guard isActive else { return }
        if round.open != nil { closeNote(how: .commandReturn) }
        let marks = round.marks
        guard !marks.isEmpty else { close(); return }
        let items = marks.compactMap { live[$0.id] }
        let anchor = CGRect(origin: Self.pointer, size: .zero)
        close()
        Task {
            var captures: [Capture] = []
            var pictures: [MarkSheet.Picture] = []
            var pngs: [Data] = []
            for item in items {
                guard let capture = await item.written?.value else { continue }
                captures.append(capture)
                if let image = try? await item.picture.value {
                    pngs.append(image.png)
                    if let cgImage = NSBitmapImageRep(data: image.png)?.cgImage {
                        pictures.append(MarkSheet.Picture(number: captures.count, image: cgImage,
                                                          size: CGSize(width: image.widthPt, height: image.heightPt)))
                    }
                }
            }
            guard !captures.isEmpty else {
                toast.show(HudText.plain("Nothing was copied"), atBottomOf: NSEvent.mouseLocation, life: 2)
                hooks.feedback()?.play(.missed)
                return
            }
            let markdown = MarkdownBuilder.buildRound(captures)
            let png = captures.count == 1 ? pngs.first : MarkSheet.png(pictures, limit: MarkSheet.limit)
            guard let png else {
                PasteboardWriter.write(string: markdown)
                toast.show(HudText.plain("Copied the text only"), atBottomOf: NSEvent.mouseLocation, life: 1.6)
                return
            }
            PasteboardWriter.write(markdown: markdown, png: png)
            toast.show(HudText.plain(captures.count == 1 ? "Copied" : "Copied · \(captures.count) marks"), atBottomOf: NSEvent.mouseLocation, life: 1.6)
            hooks.feedback()?.play(.landed)
            hooks.copied(markdown, png, anchor)
        }
    }

    // MARK: Helpers

    private static var pointer: CGPoint { CGEvent(source: nil)?.location ?? .zero }
    private static var now: TimeInterval { ProcessInfo.processInfo.systemUptime }
}

/// One per display: the hover outline with its label, and every mark's outline and number. Clicks go through it.
@MainActor
final class MarkDrawPanel: NSPanel {
    struct Badge {
        let id: UUID
        let number: Int
        let note: String?
        let rect: CGRect
        let below: Bool
    }

    private let hover = HighlightView()
    private let label = HudLabel()
    private var views: [UUID: (outline: HighlightView, badge: HudLabel)] = [:]

    init(screen: NSScreen) {
        super.init(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        AnnotateSession.float(self)
        ignoresMouseEvents = true
        let view = NSView(frame: NSRect(origin: .zero, size: screen.frame.size))
        view.wantsLayer = true
        contentView = view
        hover.isHidden = true
        label.isHidden = true
        view.addSubview(hover)
        view.addSubview(label)
    }

    /// Global CG rect → this panel's view.
    func local(_ rect: CGRect) -> CGRect {
        Geometry.appKitRect(fromCG: rect, primaryHeight: SelectionOverlay.currentPrimaryHeight()).offsetBy(dx: -frame.minX, dy: -frame.minY)
    }

    /// A label of `size` beside `rect` (local), under it unless that is off the bottom; `otherSide` swaps the two.
    func place(_ size: CGSize, _ rect: CGRect, otherSide: Bool = false) -> CGRect {
        guard let bounds = contentView?.bounds else { return .zero }
        let under = rect.minY - DesignTokens.spaceM - size.height
        let over = rect.maxY + DesignTokens.spaceM
        var origin = CGPoint(x: rect.minX, y: (rect.minY < DesignTokens.flipMargin) != otherSide ? over : under)
        origin.x = min(max(origin.x, DesignTokens.spaceM), bounds.width - size.width - DesignTokens.spaceM)
        origin.y = min(max(origin.y, DesignTokens.spaceM), bounds.height - size.height - DesignTokens.spaceM)
        return CGRect(origin: origin, size: size)
    }

    func showHover(_ rect: CGRect?, _ readout: Readout?) {
        guard let rect, let readout, let bounds = contentView?.bounds, bounds.intersects(local(rect)) else {
            hover.isHidden = true
            label.isHidden = true
            return
        }
        let target = local(rect)
        let fresh = hover.isHidden
        hover.isFallback = readout.isFallback
        label.set(HudText.readout(readout))
        let labelFrame = MarkTracker.labelSide(usual: place(label.hudSize, target), other: place(label.hudSize, target, otherSide: true),
                                               numbers: views.values.map(\.badge.frame))
        hover.isHidden = false
        label.isHidden = false
        NSAnimationContext.runAnimationGroup { context in
            context.duration = fresh ? 0 : DesignTokens.hover
            hover.animator().frame = target
            label.animator().frame = labelFrame
        }
        hover.needsDisplay = true
    }

    func showMarks(_ marks: [Badge]) {
        guard let content = contentView else { return }
        var kept: [UUID: (outline: HighlightView, badge: HudLabel)] = [:]
        for mark in marks {
            let target = local(mark.rect)
            guard content.bounds.intersects(target) else { continue }
            let view = views.removeValue(forKey: mark.id) ?? {
                let outline = HighlightView()
                let badge = HudLabel()
                content.addSubview(outline, positioned: .below, relativeTo: hover)
                content.addSubview(badge)
                return (outline, badge)
            }()
            view.outline.frame = target
            let number = NSAttributedString(string: "\(mark.number)", attributes: HudText.monoAttributes)
            if let note = mark.note {
                let text = NSMutableAttributedString(attributedString: number)
                text.append(NSAttributedString(string: "  " + note, attributes: HudText.sansAttributes))
                view.badge.set(text)
                // R215: the note shows where it covers no other mark or number; the list has it either way.
                let wide = rowRect(mark.rect, size: view.badge.hudSize, x: 0, below: mark.below)
                let others = marks.filter { $0.id != mark.id }.flatMap { other in
                    [other.rect, rowRect(other.rect, size: CGSize(width: 28, height: wide.height), x: 0, below: other.below)]
                }
                if MarkTracker.covers(wide, others: others) { view.badge.set(number) }
            } else {
                view.badge.set(number)
            }
            view.badge.frame = local(rowRect(mark.rect, size: view.badge.hudSize, x: 0, below: mark.below))
            kept[mark.id] = view
        }
        views.values.forEach { $0.outline.removeFromSuperview(); $0.badge.removeFromSuperview() }
        views = kept
    }

    /// The number's row: above the outline, or below it when the note field is above. Global CG points.
    func rowRect(_ rect: CGRect, size: CGSize, x: CGFloat, below: Bool) -> CGRect {
        let screen = Geometry.cgRect(fromAppKit: frame, primaryHeight: SelectionOverlay.currentPrimaryHeight())
        var origin = CGPoint(x: rect.minX + x, y: below ? rect.maxY + DesignTokens.spaceS : rect.minY - DesignTokens.spaceS - size.height)
        origin.x = min(max(origin.x, screen.minX + DesignTokens.spaceS + x), screen.maxX - size.width - DesignTokens.spaceS)
        origin.y = min(max(origin.y, screen.minY + DesignTokens.spaceS), screen.maxY - size.height - DesignTokens.spaceS)
        return CGRect(origin: origin, size: size)
    }
}
