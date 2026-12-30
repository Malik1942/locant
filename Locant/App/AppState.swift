import AppKit
import Observation
import os

/// The five Settings tabs, in toolbar order.
enum SettingsTab: Hashable, Sendable {
    case general, hotkeys, captures, myApps, agents
}

/// The only shared object. Owns the system-resource objects (overlay, hotkey, toast, reader) and
/// runs one capture session at a time: hover → click → note → write.
@Observable
@MainActor
final class AppState {
    enum Phase: Equatable {
        case idle, hovering, resolving, noting, writing
    }

    /// R22: which action the overlay is open for.
    enum Action: Equatable {
        case point, snap, text

        var overlayMode: OverlayMode {
            switch self {
            case .point: .point
            case .snap: .snap
            case .text: .text
            }
        }

        /// specs/first-run.md R144: as the log and Diagnostics name it.
        var title: String {
            switch self {
            case .point: "Point"
            case .snap: "Snap"
            case .text: "Text"
            }
        }
    }

    private(set) var phase: Phase = .idle {
        didSet {
            // specs/capture-shapes.md R126: the screen sample is for hover. It stops, and is dropped with its
            // memo, as soon as the session leaves hover: a click, a drawn frame, Snap, Text, or the end.
            // Shift-click pins stay in hover and keep it.
            if phase != .hovering {
                sampler.stop()
                shapeMemo = ShapeLookup.Memo()
                textReader.stop() // R135: the lines read from the sample go with it
            }
        }
    }
    let preferences = Preferences()
    /// Which Settings tab shows next. The help page sets it before opening Settings, so a row
    /// there lands on the tab that owns it.
    var settingsTab: SettingsTab = .general

    @ObservationIgnored private let reader = AccessibilityReader()
    @ObservationIgnored private var userTeamIDs: Set<String> = []
    @ObservationIgnored private let overlay = SelectionOverlay()
    @ObservationIgnored private let toast = Toast()
    @ObservationIgnored private var hotkeys: HotkeyMonitor?
    @ObservationIgnored private var ball: FloatingBall?
    /// v0.8.1 R59, R60: taps and sounds; made in `start()`, before the ball that shares it.
    @ObservationIgnored private var feedback: Feedback?
    @ObservationIgnored private var context: CaptureContext?
    @ObservationIgnored private var windows: [Geometry.WindowRecord] = []
    @ObservationIgnored private var hoverTask: Task<Void, Never>?
    @ObservationIgnored private var pendingHover: CGPoint?
    @ObservationIgnored private var lastHoverPoint: CGPoint = .zero
    @ObservationIgnored private var lastHoverSnapshot: ElementSnapshot?
    @ObservationIgnored private var lastHoverElement: ResolvedElement?
    /// What Option cycles through for the hovered spot (see `HitRefiner.selectionLevels`).
    @ObservationIgnored private var levels: [ResolvedElement?] = []
    @ObservationIgnored private var levelIndex = 0
    /// v0.8.1 R59: whether the drawn outline moved since the last redraw; reset with each session.
    @ObservationIgnored private var outlineMoves = OutlineMoves()
    /// R126: the screen under the pointer, read for the shapes hover lands on; stopped whenever `phase`
    /// leaves hover. While the screen is frozen (specs/frozen-screen.md R119), cut from the frozen image: the
    /// freeze is read on the main actor, awaited, and cut off it; a session without one samples live.
    @ObservationIgnored private lazy var sampler = ScreenSampler(capture: ScreenSampler.frozenFirst { [weak self] in
        let freezing = await self?.freezing
        return await freezing?.value
    })
    /// R127: the last fill and the shapes found around rectangles, while the sample stays the same.
    @ObservationIgnored private var shapeMemo = ShapeLookup.Memo()
    /// specs/capture-shapes.md R135: the lines of text inside an element that merges them, read from the sample;
    /// started and stopped with it.
    @ObservationIgnored private let textReader = TextLineReader()
    @ObservationIgnored private var lockedElement: ResolvedElement?
    /// specs/web-source.md R146: the page's own answer about the locked web element, asked at the click.
    @ObservationIgnored private var componentTask: Task<WebSourceLocator.Outcome, Never>?
    /// R156: the last lookup and how it ended, for Diagnostics.
    @ObservationIgnored private var lastWebSource: Diagnostics.WebSource?
    @ObservationIgnored private var lockedElements: [RegionElement]?
    @ObservationIgnored private var lockedNearby: [RegionElement]?
    /// specs/source-hints.md R158: the labels around the locked element, nearest first.
    @ObservationIgnored private var lockedNeighborLabels: [String] = []
    /// specs/source-hints.md R163: the project's source, read while the note is typed.
    @ObservationIgnored private var corpusTask: Task<SourceHints.Corpus?, Never>?
    /// v0.8 R58: the elements added with Shift so far, the context of the first, and the set locked
    /// at the final click with the crops for elements after the first.
    @ObservationIgnored private var pinned: [CaptureTarget] = []
    @ObservationIgnored private var pinnedContext: CaptureContext?
    @ObservationIgnored private var lockedTargets: [CaptureTarget]?
    @ObservationIgnored private var extraCropTasks: [Task<CroppedImage, any Error>] = []
    @ObservationIgnored private var action: Action = .point
    @ObservationIgnored private var colorSession: ColorPickerSession?
    @ObservationIgnored private var clipboardOnlyPreset = false
    @ObservationIgnored private var sweepTask: Task<Void, Never>?
    @ObservationIgnored private var updateTask: Task<Void, Never>?
    /// specs/in-app-update.md R177–R180: an install under way, from Install and Relaunch to the quit.
    @ObservationIgnored private var installTask: Task<Void, Never>?
    /// R52: NSWorkspace launch and activation observers, and whether an iteration is being collected.
    @ObservationIgnored private var appObservers: [any NSObjectProtocol] = []
    /// specs/library.md R203: the observer of `resolve_capture`'s notification, kept for as long as the app runs.
    @ObservationIgnored private var resolvedObserver: AnyObject?
    @ObservationIgnored private var collecting = false
    /// specs/library.md R203: captures an agent marked done while a check ran, by id in the order they came; looked at
    /// once it ends.
    @ObservationIgnored private var resolvedWhileCollecting: [String] = []
    /// v0.8.1 R63: the agent app that came forward last, by pid; `lastAgent` checks it is still that app.
    @ObservationIgnored private var lastAgentPID: pid_t?
    /// specs/handoff.md R83: the newest capture as Return wrote it, and the clipboard's change count while it
    /// still holds that item; what a ⌘V in a message box is completed from. In memory only.
    @ObservationIgnored private var lastCapture: (markdown: String, png: Data, clipboardCount: Int)?
    /// v0.8.1 R63: a reader of its own for the target label, so a slow agent never holds up hover.
    @ObservationIgnored private let agentReader = AccessibilityReader()
    /// v0.8.1 R63: pastes under way; auto-verify ignores activations while any is. A count, since two
    /// quick Returns can overlap.
    @ObservationIgnored private var pastesInFlight = 0
    /// specs/library.md R188: the Library, which replaces the Before & After window.
    @ObservationIgnored private(set) lazy var library = LibraryWindow(folder: { [unowned self] in preferences.captureFolderURL },
                                                                   point: { [unowned self] in beginCapture() })
    @ObservationIgnored private let help = HelpWindow()
    @ObservationIgnored private let whatsNew = WhatsNewWindow()
    /// R25: the last ten picked colors, in memory only.
    @ObservationIgnored private(set) var recentColors: [ColorValue] = []
    @ObservationIgnored private var clickPoint: CGPoint = .zero
    @ObservationIgnored private var cropTask: Task<CroppedImage, any Error>?
    /// specs/frozen-screen.md R119: every display as the session began; crops wait on it (R120).
    @ObservationIgnored private var freezing: Task<FrozenScreen?, Never>?
    /// R121: the overlay shows the frozen screen, so a window that closed since still shows there.
    @ObservationIgnored private var isFrozen = false
    /// R174: names the session whose tree the reader holds, so a session that ended drops only its own.
    @ObservationIgnored private var recordingSession = 0
    /// specs/capture-recovery.md R112: a restart is under way; a stuck failure meanwhile only shows the toast.
    @ObservationIgnored private var restartingCapture = false
    @ObservationIgnored private var openedSettingsPanes: Set<String> = []
    @ObservationIgnored private let ownPID = ProcessInfo.processInfo.processIdentifier
    /// Settings recorders listening right now; the real hotkeys stay off while any is, and come back
    /// when the last one ends, whichever order they end in.
    @ObservationIgnored private var pausedRecorders = 0
    @ObservationIgnored private var trustTask: Task<Void, Never>?
    /// specs/license-in-app.md R227.
    @ObservationIgnored private var licenseTask: Task<Void, Never>?
    /// specs/first-run.md R144: each failure's reason, public, in the unified log under the bundle id. Read with
    /// `log show --predicate 'subsystem == "com.malikzhang.deixis"'`.
    @ObservationIgnored private let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "com.malikzhang.deixis", category: "capture")
    /// R144: the newest failure that showed a toast or an alert, for Diagnostics. In memory only.
    @ObservationIgnored private var lastFailure: Diagnostics.Failure?

    var captureDirectory: URL { preferences.captureFolderURL }

    func start() {
        feedback = Feedback(preferences: preferences)
        Task.detached { [weak self] in
            let teams = CodeSigning.userTeamIDs()
            await MainActor.run { self?.userTeamIDs = teams }
        }
        preferences.onHotkeyChange = { [weak self] in self?.restartHotkey() }
        preferences.onActionHotkeysChange = { [weak self] in self?.restartHotkey() }
        preferences.onBallEnabledChange = { [weak self] in self?.updateBall() }
        preferences.onBallAutoHideChange = { [weak self] in
            guard let self else { return }
            self.ball?.autoHide = self.preferences.ballAutoHide
        }
        updateBall()
        showWhatsNewAfterUpdate() // before Help counts itself as shown: that count tells an update from a fresh install
        showHelpOnFirstLaunch()
        scheduleSweeps()
        scheduleUpdateChecks()
        scheduleLicenseReminders()
        // As the test host, leave the real temporary folder alone: a real install's files live there.
        if !AppDelegate.isTestHost {
            let bundle = Bundle.main.bundleURL
            Task.detached { UpdateInstaller.removeLeftovers(beside: bundle) } // R182
            reportSwapThatDidNotHappen()
        }
        watchAppsForIterations()
        watchAgentApps()
        overlay.onHover = { [weak self] point in self?.hover(point) }
        overlay.onClick = { [weak self] point, shift in self?.click(point, shift: shift) }
        overlay.onShiftPressed = { [weak self] in self?.showShiftHintIfNeeded() }
        overlay.onReturn = { [weak self] in self?.confirmSetIfAny() ?? false }
        overlay.onCancel = { [weak self] in self?.cancel() }
        overlay.onCommit = { [weak self] note in self?.commit(note: note) }
        overlay.onOptionPressed = { [weak self] in self?.optionPressed() }
        overlay.onRegion = { [weak self] rect, start in self?.region(rect, start: start) }
        sampler.onUpdate = { [weak self] in self?.rehover() }
        textReader.onUpdate = { [weak self] in self?.rehover() }
        restartHotkey()
        watchAccessibilityTrust()
    }

    /// One monitor for the capture hotkey and every action hotkey (R29). None while a Settings
    /// recorder listens; `resumeHotkey` builds it again.
    private func restartHotkey() {
        hotkeys?.stop()
        hotkeys = nil
        ball?.ringHints = ringHints()
        guard pausedRecorders == 0 else { return }
        var bindings = [HotkeyMonitor.Binding(preferences.hotkey) { [weak self] in self?.beginCapture() }]
        for (name, key) in preferences.actionHotkeys {
            guard let fire = fire(forAction: name) else { continue }
            bindings.append(HotkeyMonitor.Binding(key, fire: fire))
        }
        let monitor = HotkeyMonitor(bindings: bindings)
        monitor.onKey = { [weak self] event in self?.completePasteIfOurs(event) }
        monitor.start()
        hotkeys = monitor
    }

    /// The event tap needs Accessibility trust, and on a first launch the grant comes after `start()`:
    /// until the monitor is rebuilt, a chord fires Locant and still reaches the frontmost app, and the
    /// paste completion (specs/handoff.md R83) hears nothing. The grant is polled, often while it is
    /// missing and rarely once it is held, and the monitor is rebuilt when it changes: the tap is in
    /// place as soon as the user is back from System Settings, and monitors take over if trust goes.
    private func watchAccessibilityTrust() {
        trustTask?.cancel()
        trustTask = Task { [weak self] in
            var trusted = AccessibilityReader.isTrusted(prompt: false)
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(trusted ? 15 : 2))
                guard let self else { return }
                let now = AccessibilityReader.isTrusted(prompt: false)
                guard now != trusted else { continue }
                trusted = now
                self.restartHotkey()
            }
        }
    }

    /// What an action hotkey starts, by the action's name in `Preferences.hotkeyActions`.
    private func fire(forAction name: String) -> (@MainActor () -> Void)? {
        switch name {
        case "point": return { [weak self] in self?.beginCapture() }
        case "annotate": return { [weak self] in self?.toggleAnnotate() }
        case "snap": return { [weak self] in self?.beginAction(.snap) }
        case "text": return { [weak self] in self?.beginAction(.text) }
        case "color": return { [weak self] in self?.beginColorPick() }
        default: return nil
        }
    }

    /// The action hotkeys, shown on the ring beside each segment's name.
    private func ringHints() -> [Ring.Segment: String] {
        var hints: [Ring.Segment: String] = [:]
        for segment in Ring.Segment.allCases {
            if let hotkey = preferences.actionHotkeys[segment.actionName] { hints[segment] = hotkey.symbol }
        }
        return hints
    }

    /// v0.3 R20: the ball follows the Settings toggle; first launch places it on the right edge, an
    /// eighth of the way down (specs/ball-findable.md R102).
    private func updateBall() {
        if preferences.ballEnabled {
            guard ball == nil else { return }
            let firstLaunch = preferences.ballPosition == nil
            // specs/ball-edges.md R86: a reader of its own for the Dock, as the agent label has.
            let newBall = FloatingBall(origin: preferences.ballPosition, reader: AccessibilityReader())
            newBall.autoHide = preferences.ballAutoHide
            newBall.onPoint = { [weak self] in self?.beginCapture() }
            newBall.onMoved = { [weak self] origin in self?.preferences.ballPosition = origin }
            newBall.onAction = { [weak self] segment, clipboardOnly in self?.beginRingAction(segment, clipboardOnly: clipboardOnly) }
            newBall.ringHints = ringHints()
            newBall.feedback = feedback
            newBall.show(firstLaunch: firstLaunch)
            ball = newBall
        } else {
            ball?.hide()
            ball = nil
        }
    }

    /// While a Settings recorder listens, the real hotkeys must not fire. Counted, so two recorders
    /// ending in either order leave the hotkeys running, and a recorder ending twice changes nothing.
    func pauseHotkey() {
        pausedRecorders += 1
        restartHotkey()
    }
    func resumeHotkey() {
        pausedRecorders = max(0, pausedRecorders - 1)
        restartHotkey()
    }

    // MARK: Annotate (specs/annotate.md)

    /// R210: starts a round of marks, leaves it, or comes back to it. Not while another action's session is open.
    func toggleAnnotate() {
        guard phase == .idle, NSApp.modalWindow == nil else { return }
        annotate.toggle()
    }

    @ObservationIgnored private lazy var annotate = AnnotateSession(reader: reader, toast: toast, hooks: AnnotateSession.Hooks(
        signals: { [unowned self] context in
            ModeClassifier.signals(for: context, myApps: preferences.myApps, userTeamIDs: userTeamIDs)
        },
        store: { [unowned self] in FileStore(directory: preferences.captureFolderURL, organization: preferences.organization) },
        copied: { [unowned self] markdown, png, anchor in
            // As Return in Point: kept for ⌘V in an agent (specs/handoff.md R83), and pasted when that option is on (R63).
            lastCapture = (markdown, png, NSPasteboard.general.changeCount)
            library.reload()
            Task {
                if preferences.pastesIntoAgent {
                    await pasteIntoAgent(near: anchor, markdown: markdown, png: png)
                } else {
                    showAgentHintIfNeeded()
                }
            }
        },
        feedback: { [unowned self] in feedback },
        hotkey: { [unowned self] in preferences.actionHotkeys["annotate"] }
    ))

    // MARK: Session

    /// R1/R5: collect context for the app the user was looking at, then show the overlay.
    func beginCapture() {
        beginAction(.point)
    }

    /// R27: a ring segment chosen on the ball.
    func beginRingAction(_ segment: Ring.Segment, clipboardOnly: Bool) {
        switch segment {
        case .snap: clipboardOnlyPreset = clipboardOnly; beginAction(.snap)
        case .text: beginAction(.text)
        case .color: beginColorPick()
        case .annotate: toggleAnnotate()
        }
    }

    // MARK: Lifecycle (R28)

    /// Sweep on launch and every 24 hours; the folder is read recursively.
    private func scheduleSweeps() {
        // The test host runs on the installed Locant's settings: its sweep would move real captures to the real Trash.
        guard !AppDelegate.isTestHost else { return }
        sweepTask?.cancel()
        sweepTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                let folder = self.preferences.captureFolderURL
                let days = self.preferences.retentionDays
                _ = await Task.detached { Lifecycle.sweep(folder: folder, retentionDays: days) }.value
                try? await Task.sleep(for: Lifecycle.sweepInterval)
            }
        }
    }

    // MARK: Iterations (v0.6 R52)

    /// The captured app launching or coming forward is the moment to look at the element again.
    private func watchAppsForIterations() {
        resolvedObserver = ResolvedSignal.observe { [weak self] id in self?.captureResolved(id: id) }
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didActivateApplicationNotification] {
            appObservers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                      let bundleId = app.bundleIdentifier else { return }
                let pid = app.processIdentifier
                MainActor.assumeIsolated { self?.appCameForward(bundleId: bundleId, pid: pid) }
            })
        }
    }

    // MARK: Paste into the agent (v0.8.1 R63)

    /// Remembers the agent app that came forward last, and readies any app a capture may be pasted into
    /// (specs/handoff.md R83). An observer of its own: `appCameForward` returns early while iterations are
    /// off or a capture runs, and would drop these.
    private func watchAgentApps() {
        let center = NSWorkspace.shared.notificationCenter
        appObservers.append(center.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  let bundleId = app.bundleIdentifier else { return }
            let pid = app.processIdentifier
            MainActor.assumeIsolated {
                if AgentPaste.isAgent(bundleId: bundleId) { self?.lastAgentPID = pid }
                self?.preparePaste(bundleId: bundleId, pid: pid)
            }
        })
    }

    /// specs/handoff.md R83: only while the clipboard holds a capture, so no other app switch costs anything.
    private func preparePaste(bundleId: String, pid: pid_t) {
        guard preferences.completesPaste, !AgentPaste.isLeftAlone(bundleId: bundleId),
              let capture = lastCapture, capture.clipboardCount == NSPasteboard.general.changeCount else { return }
        Task { await agentReader.prepareFocus(pid: pid) }
    }

    /// The note field, and beside it where Return will paste when that option is on.
    private func showNoteField(anchoredTo frame: CGRect?, around point: CGPoint) {
        overlay.showNoteField(anchoredTo: frame, around: point)
        showPasteTarget()
    }

    /// The app at once; its window title when the agent's own reader answers, if the field is
    /// still open by then.
    private func showPasteTarget() {
        guard preferences.pastesIntoAgent else { return }
        guard let app = lastAgent else {
            overlay.setNoteTarget(HudText.pasteTarget(AgentPaste.label(appName: nil, windowTitle: nil)))
            return
        }
        let name = app.localizedName ?? "Agent"
        overlay.setNoteTarget(HudText.pasteTarget(AgentPaste.label(appName: name, windowTitle: nil)))
        let pid = app.processIdentifier
        Task { @MainActor in
            let title = await agentReader.agentWindowTitle(pid: pid)
            guard phase == .noting else { return }
            overlay.setNoteTarget(HudText.pasteTarget(AgentPaste.label(appName: name, windowTitle: title)))
        }
    }

    /// The last agent while it still runs as the same app; nil after it quits.
    private var lastAgent: NSRunningApplication? {
        guard let pid = lastAgentPID, let app = NSRunningApplication(processIdentifier: pid),
              !app.isTerminated, AgentPaste.isAgent(bundleId: app.bundleIdentifier) else { return nil }
        return app
    }

    /// After the clipboard: wait for the overlay to order out, so no Locant panel is key, then hand the
    /// capture to the agent, the text and then the image (specs/handoff.md R80). It never sends. A newer capture,
    /// or anything else written to the clipboard, cancels it at any step, silently. The toast speaks
    /// only when nothing was pasted.
    private func pasteIntoAgent(near anchor: CGRect, markdown: String, png: Data) async {
        // Made first: commit(note:) calls this right after PasteboardWriter.write, reset(), and the
        // toast, with no other clipboard write between, so the count it notes is Return's.
        let clipboard = HandoffPasteboard()
        try? await Task.sleep(for: .milliseconds(Int(DesignTokens.dismiss * 1000) + 40))
        guard phase == .idle, clipboard.isOwn else { return }
        let handoff = lastAgent.map { Handoff(app: $0, markdown: markdown, png: png) }
        pastesInFlight += 1
        let outcome = await AgentPaster.paste(handoff, clipboard: clipboard, reader: agentReader) { self.phase != .idle }
        pastesInFlight -= 1
        if clipboard.isOwn { lastCapture?.clipboardCount = NSPasteboard.general.changeCount }
        if let text = AgentPaste.toastText(outcome, appName: handoff?.app.localizedName) {
            toast.show(HudText.plain(text), near: anchor)
        }
    }

    /// specs/handoff.md R83: the user's own ⌘V in a message box, while the clipboard still holds the newest
    /// capture. Runs inside the key tap, before the key reaches the app: the clipboard becomes the text
    /// alone (0.1 ms, measured), the key passes untouched and pastes it, and Locant adds the image
    /// after. The key is never swallowed or posted again.
    private func completePasteIfOurs(_ event: KeyEventTap.KeyEvent) {
        let modifiers: NSEvent.ModifierFlags = [.command, .shift, .option, .control]
        guard event.kind == .keyDown, event.flags.intersection(modifiers) == .command,
              let capture = lastCapture, let app = NSWorkspace.shared.frontmostApplication,
              AgentPaste.completesPaste(
                  enabled: preferences.completesPaste, plainCommandV: event.keyCode == AgentPaster.pasteKeyCode(),
                  isRepeat: event.isRepeat, frontmost: app.bundleIdentifier,
                  clipboardCount: NSPasteboard.general.changeCount, captureCount: capture.clipboardCount,
                  idle: phase == .idle, inFlight: pastesInFlight > 0, focus: { AccessibilityReader.focus(pid: app.processIdentifier) }
              ) else { return }
        let clipboard = HandoffPasteboard()
        clipboard.offer(Data(capture.markdown.utf8), as: .string)
        clipboard.arm()
        pastesInFlight += 1
        Task { @MainActor in
            await AgentPaster.addImage(after: clipboard, in: app, markdown: capture.markdown, png: capture.png, reader: agentReader) {
                self.phase != .idle
            }
            pastesInFlight -= 1
            if clipboard.isOwn { lastCapture?.clipboardCount = NSPasteboard.general.changeCount }
        }
    }

    // MARK: Updates (v0.6 R45)

    /// 10 s after launch, then every 24 hours while running; skipped when the last check, on any
    /// launch, is under 24 hours old or the switch is off. Failures are silent.
    private func scheduleUpdateChecks() {
        updateTask?.cancel()
        updateTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: UpdateCheck.launchDelay)
            while !Task.isCancelled {
                guard let self else { return }
                if self.preferences.checksForUpdates, UpdateCheck.isDue(lastCheck: self.preferences.lastUpdateCheck) {
                    await self.checkForUpdates(manual: false)
                }
                try? await Task.sleep(for: .seconds(UpdateCheck.interval))
            }
        }
    }

    /// The daily check, or Settings › General "Update" (`manual`), which ignores the daily
    /// limit and the skipped version and always answers with an alert (R47).
    func checkForUpdates(manual: Bool) async {
        // R177: while an install is under way, a second Install button would do nothing.
        guard installTask == nil, let current = UpdateCheck.currentVersion else { return }
        preferences.lastUpdateCheck = .now
        let latest: GitHubRelease
        do {
            latest = try await UpdateCheck.fetch(current: current)
        } catch {
            if manual { inform("Locant could not reach GitHub.", detail: "Try again later.") }
            return
        }
        guard installTask == nil else { return } // one may have begun during the request
        switch UpdateCheck.outcome(latest: latest, current: current, skipped: manual ? nil : preferences.skippedUpdateVersion) {
        case .available(let release):
            // R48: never over the overlay; the daily check tries again tomorrow instead of waiting.
            guard manual || phase == .idle else { return }
            offerUpdate(release, current: current)
        case .upToDate:
            if manual { inform("Locant \(current) is up to date.") }
        case .skipped:
            break
        }
    }

    /// specs/in-app-update.md R175 (over specs/v0.6.md R48): Install and Relaunch where Locant can replace
    /// itself (R176), the browser download where it can't, with the reason.
    private func offerUpdate(_ release: GitHubRelease, current: AppVersion) {
        let newest = release.version.map(\.description) ?? release.tagName
        let place = InstallPlace.current()
        let alert = NSAlert()
        alert.messageText = "Locant \(newest) is available"
        if place == .ok {
            alert.informativeText = "You have \(current). Locant downloads the new version, checks that it is signed by the same developer, and reopens. Your permissions carry over."
            alert.addButton(withTitle: "Install and Relaunch")
        } else {
            alert.informativeText = "You have \(current). Drag the new copy over the old one in Applications; your permissions carry over.\n\n\(place.reason ?? "")"
            alert.addButton(withTitle: "Download")
        }
        alert.addButton(withTitle: "Later")
        alert.addButton(withTitle: "Skip This Version")
        switch overlay.runAlert(alert) {
        case .alertFirstButtonReturn:
            if place == .ok { install(release, current: current) } else { NSWorkspace.shared.open(release.downloadURL) }
        case .alertThirdButtonReturn: preferences.skippedUpdateVersion = newest
        default: break
        }
    }

    /// R177–R180: download, check, wait for idle, start the swap script, quit. Any failure ends in R181.
    private func install(_ release: GitHubRelease, current: AppVersion) {
        guard installTask == nil else { return }
        let newest = release.version.map(\.description) ?? release.tagName
        guard let offered = release.version, let asset = release.installerAsset(version: offered) else {
            offerBrowserDownload(release, newest: newest, failure: .noInstaller)
            return
        }
        let panel = UpdatePanel()
        panel.show("Downloading Locant \(newest)…") { [weak self] in self?.installTask?.cancel() }
        installTask = Task { @MainActor [weak self] in
            var prepared: PreparedUpdate?
            do {
                let ready = try await UpdateInstaller.prepare(
                    asset: asset, offered: offered, current: current, running: Bundle.main.bundleURL,
                    progress: { panel.setProgress($0) },
                    checking: { panel.setText("Checking Locant \(newest)…") })
                prepared = ready
                panel.close()
                // A Cancel that landed after `prepare` returned still never swaps.
                try Task.checkCancellation()
                guard let self else { throw CancellationError() }
                // R180: an install never cuts a session short. R179: the checks run again after the wait,
                // since the copy sat in a folder the user can write to. A session that began during them is
                // waited for and the copy checked again; from the last check to the quit nothing awaits.
                repeat {
                    await self.waitForIdle()
                    try await Task.detached {
                        try UpdateInstaller.verify(incoming: ready.incoming, running: ready.running, offered: offered, current: current)
                    }.value
                } while self.phase != .idle
                // R181: the next start learns from this file whether the swap happened.
                do { try UpdateInstaller.writePending(PendingUpdate(version: offered.description, downloadURL: release.downloadURL)) }
                catch { self.log.error("Update to \(newest, privacy: .public): pending file not written: \(error.localizedDescription, privacy: .public)") }
                do { try UpdateInstaller.startSwap(ready, oldVersion: current) } catch {
                    UpdateInstaller.removePending()
                    throw error
                }
                NSApp.terminate(nil)
            } catch {
                panel.close()
                if let prepared { UpdateInstaller.discard(work: prepared.work, incoming: prepared.incoming) }
                // R177: Cancel shows nothing else, even when a failure raced it.
                if !(error is CancellationError), !Task.isCancelled, let self {
                    await self.waitForIdle()
                    self.offerBrowserDownload(release, newest: newest, failure: error as? InstallFailure ?? .unpackFailed)
                }
                // Only now: until R181 has shown, the update checks offer nothing.
                self?.installTask = nil
            }
        }
    }

    /// R181: the reason, and the browser download as before.
    private func offerBrowserDownload(_ release: GitHubRelease, newest: String, failure: InstallFailure) {
        log.error("Update to \(newest, privacy: .public) failed: \(String(describing: failure), privacy: .public)")
        offerBrowserDownload(newest: newest, reason: failure.reason, downloadURL: release.downloadURL)
    }

    private func offerBrowserDownload(newest: String, reason: String, downloadURL: URL) {
        let alert = NSAlert()
        alert.messageText = "Locant couldn't install \(newest)"
        alert.informativeText = reason
        alert.addButton(withTitle: "Download in Browser")
        alert.addButton(withTitle: "Cancel")
        if overlay.runAlert(alert) == .alertFirstButtonReturn { NSWorkspace.shared.open(downloadURL) }
    }

    /// R181 "A swap that didn't happen": the last run started the swap script and quit, and this copy
    /// is still older than the version it installed. Read once and deleted; the alert waits for idle.
    private func reportSwapThatDidNotHappen() {
        guard let pending = UpdateInstaller.takePending(), let current = UpdateCheck.currentVersion,
              case .failed(let version, let downloadURL) = UpdateInstaller.pendingOutcome(pending: pending, current: current)
        else { return }
        log.error("Update to \(version, privacy: .public) didn't happen; still \(current.description, privacy: .public)")
        let folder = Bundle.main.bundleURL.deletingLastPathComponent().lastPathComponent
        Task { @MainActor [weak self] in
            guard let self else { return }
            await self.waitForIdle()
            self.offerBrowserDownload(newest: version, reason: "Locant couldn't replace the copy in \(folder), so you still have \(current).",
                                      downloadURL: downloadURL)
        }
    }

    /// Alerts wait for the session to end: `runModal` blocks the main actor, and the overlay's deferred
    /// work with it.
    private func waitForIdle() async {
        while phase != .idle { try? await Task.sleep(for: .milliseconds(200)) }
    }

    private func inform(_ message: String, detail: String = "") {
        let alert = NSAlert()
        alert.messageText = message
        alert.informativeText = detail
        alert.addButton(withTitle: "OK")
        overlay.runAlert(alert)
    }

    // MARK: License (specs/license-in-app.md)

    /// R227: looked at 10 s after launch and then once a day, as updates are.
    private func scheduleLicenseReminders() {
        licenseTask?.cancel()
        licenseTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: UpdateCheck.launchDelay)
            while !Task.isCancelled {
                guard let self else { return }
                await self.remindAboutLicenseIfDue()
                try? await Task.sleep(for: .seconds(UpdateCheck.interval))
            }
        }
    }

    private var licenseReminderIsDue: Bool {
        LicenseTrial.reminderIsDue(use: preferences.licenseUse, start: preferences.trialStarted, lastReminder: preferences.lastLicenseReminder)
    }

    /// R227: never over a capture, a paste in flight, an update being installed, or another alert.
    private func remindAboutLicenseIfDue() async {
        while licenseReminderIsDue, phase != .idle || pastesInFlight > 0 || installTask != nil || NSApp.modalWindow != nil {
            try? await Task.sleep(for: .milliseconds(200))
        }
        guard licenseReminderIsDue else { return }
        preferences.lastLicenseReminder = .now
        overlay.finishDismissing() // R111: the alert must not sit under the closing overlay
        switch LicensePrompt.remind() {
        case .getLicense: NSWorkspace.shared.open(LicenseText.contactURL)
        case .hasLicense: preferences.setLicenseUse(.licensed)
        case .later: break
        }
    }

    /// R228: the answer, changed in Settings. Personal on a managed Mac brings R225's question, once.
    func changeLicenseUse(to use: LicenseUse) {
        preferences.setLicenseUse(use)
        guard use == .personal, preferences.hintCount(LicensePrompt.managedHint) == 0 else { return }
        Task { @MainActor in
            let managed = await Task.detached { ManagedMac.isManaged() }.value
            guard managed, preferences.licenseUse == .personal else { return }
            LicensePrompt.askAboutManagedMac(preferences)
        }
    }

    // MARK: Verify (v0.4, specs/library.md R203–R206)

    /// One capture being looked at again: where it is written, what it is, and, once found, how and in which window.
    private struct Watched: Sendable {
        var sidecar: URL
        var capture: Capture
        /// specs/library.md R206: the element's latest version, which the new picture is compared with (`AutoVerify.looks`).
        var previous: AutoVerify.Version? = nil
        var found: ElementRefinder.Found? = nil
        /// R260: the copy of the app it was found in.
        var pid: pid_t = 0
        /// specs/capture-shapes.md R134: Device Hub's simulated screen in the tree the element was found in, if any.
        var screen: CGRect? = nil
        var window: Geometry.WindowRecord? = nil
        var crop: CGRect = .zero
        var display: CGRect = .zero
    }

    /// specs/library.md R203: the captures of the last day in `folder` that may still be looked for in the app with
    /// `bundleId`. It reads sidecars, so it runs off the main actor (docs/CLAUDE.md).
    nonisolated private static func watchedCaptures(in bundleId: String, folder: URL) -> [Watched] {
        AutoVerify.recentSidecars(among: Lifecycle.entries(in: folder)).compactMap { sidecar in
            guard let capture = try? IterationStore.load(sidecar), AutoVerify.wants(capture, activated: bundleId) else { return nil }
            return Watched(sidecar: sidecar, capture: capture)
        }
    }

    /// specs/library.md R203: the captures in `folder` with `ids` that may be looked for, in the order of `ids`, and where
    /// each is written. It decodes every sidecar, so it runs off the main actor (docs/CLAUDE.md).
    nonisolated private static func resolvedCaptures(_ ids: [String], folder: URL) -> [Watched] {
        let order = Dictionary(ids.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
        return CaptureIndex(folder: folder).entries()
            .filter { order[$0.capture.id] != nil && AutoVerify.wants($0.capture, activated: $0.capture.source.app.bundleId) }
            .sorted { order[$0.capture.id, default: 0] < order[$1.capture.id, default: 0] }
            .map { Watched(sidecar: $0.url, capture: $0.capture) }
    }

    /// specs/library.md R203: one check at a time. It counts as running from the start, so an activation or a resolve that
    /// comes while its sidecars are read waits too; once it ends, the resolves that waited are taken up.
    private func check(_ body: @escaping @MainActor () async -> Void) {
        collecting = true
        Task { @MainActor in
            defer {
                collecting = false
                let waiting = resolvedWhileCollecting
                resolvedWhileCollecting = []
                lookAtResolved(waiting)
            }
            await body()
        }
    }

    /// R52, specs/library.md R203: an app launched or came forward. Every capture of the last day in it is looked for once
    /// its window has had time to draw. Never a toast on failure: the next activation tries again. Locant itself is never
    /// looked at: a capture of a Debug build has the installed app's bundle ID, and its Library coming forward would
    /// picture Locant's own window as the next version.
    private func appCameForward(bundleId: String, pid: pid_t) {
        guard pid != ownPID, preferences.collectsIterations, phase == .idle, !collecting, pastesInFlight == 0 else { return }
        let folder = preferences.captureFolderURL
        check {
            let watched = await Task.detached { Self.watchedCaptures(in: bundleId, folder: folder) }.value
            guard !watched.isEmpty else { return }
            await self.lookAgain(at: watched, pids: [pid])
        }
    }

    /// specs/library.md R203: an agent marked a capture done (`ResolvedSignal`). Its element is looked for in its app, which
    /// need not be in front. One that comes while a check runs waits for it to end: an agent resolving the marks of an
    /// Annotate round one after another had only the first looked at (Dec 21).
    private func captureResolved(id: String) {
        guard preferences.collectsIterations else { return }
        guard !collecting else {
            if !resolvedWhileCollecting.contains(id) { resolvedWhileCollecting.append(id) }
            return
        }
        lookAtResolved([id])
    }

    /// specs/library.md R203: the captures with `ids` that agents marked done, looked for in the first of their apps that
    /// runs, in one walk; those of other apps wait for that check to end.
    private func lookAtResolved(_ ids: [String]) {
        guard !ids.isEmpty, preferences.collectsIterations, phase == .idle, !collecting, pastesInFlight == 0 else { return }
        let folder = preferences.captureFolderURL
        check {
            let found = await Task.detached { Self.resolvedCaptures(ids, folder: folder) }.value
            let ownPID = self.ownPID
            // R252, R260: the copies with a window, front to back, not the first process under the bundle ID.
            let processes = { (bundleId: String) -> [pid_t] in
                let pids = NSRunningApplication.runningApplications(withBundleIdentifier: bundleId).map(\.processIdentifier).filter { $0 != ownPID }
                return AutoVerify.processes(among: pids, windows: WindowList.onScreen())
            }
            let next = AutoVerify.nextResolved(found.map(\.capture), running: { !processes($0).isEmpty })
            guard let bundleId = next.captures.first?.source.app.bundleId else { return }
            let pids = processes(bundleId)
            guard !pids.isEmpty else { return }
            self.resolvedWhileCollecting = next.waiting + self.resolvedWhileCollecting.filter { !next.waiting.contains($0) }
            let ids = Set(next.captures.map(\.id))
            await self.lookAgain(at: found.filter { ids.contains($0.capture.id) }, pids: pids)
        }
    }

    /// Part of a check (`check`): once the app has had time to draw, one look per element, then the versions it saves.
    private func lookAgain(at watched: [Watched], pids: [pid_t]) async {
        try? await Task.sleep(for: AutoVerify.settle)
        guard preferences.collectsIterations, phase == .idle, ScreenCapture.hasPermission() else { return }
        // specs/library.md R203, R206: one look per element, as its newest capture, against its latest version.
        let folder = preferences.captureFolderURL
        let captures = watched.map(\.capture)
        let looks = await Task.detached {
            AutoVerify.looks(at: captures, in: LibraryIndex.load(folder, identical: { _, _ in false }))
        }.value
        let byID = Dictionary(watched.map { ($0.capture.id, $0) }, uniquingKeysWith: { first, _ in first })
        let looked = looks.compactMap { look -> Watched? in
            guard var item = byID[look.captureID] else { return nil }
            item.previous = look.previous
            return item
        }
        guard !looked.isEmpty else { return }
        await collectVersions(of: looked, pids: pids)
    }

    /// specs/library.md R204–R206: find each element again, picture its window, and save an after for each that looks
    /// different from its last version. Whatever fails saves nothing, and the log says what failed. One toast at most.
    /// `pids` are the copies of the app to look in, front to back (R260).
    private func collectVersions(of watched: [Watched], pids: [pid_t]) async {
        var watched = watched
        // R203, R204: one walk of the app's windows per try answers for every capture, until each is found or the tries end.
        let pages = watched.contains { $0.capture.source.url != nil }
        let domRoles = Set(watched.compactMap { item in
            item.capture.element.flatMap { $0.identifier == nil && ElementResolver.nonEmpty($0.dom?.id) != nil ? $0.rawRole : nil }
        })
        var windows: [Geometry.WindowRecord] = []
        for attempt in 0..<ElementRefinder.retries {
            windows = WindowList.onScreen().filter { pids.contains($0.ownerPID) && $0.layer == 0 }
            guard !windows.isEmpty else {
                log.notice("No after: the app has no window on screen")
                return
            }
            let everyCopy = watched.contains { $0.found == nil && AutoVerify.looksInEveryCopy($0.capture) }
            var copies: [AutoVerify.Copy] = []
            for pid in everyCopy ? pids : Array(pids.prefix(1)) {
                let own = windows.filter { $0.ownerPID == pid }.map(\.bounds)
                let region = own.dropFirst().reduce(own.first) { $0?.union($1) }
                let snapshots = if let region { await reader.elements(in: region, pid: pid, pages: pages, domRoles: domRoles) } else { [ElementSnapshot]() }
                copies.append(AutoVerify.Copy(pid: pid, snapshots: snapshots))
            }
            for index in watched.indices where watched[index].found == nil {
                guard let (copy, found) = AutoVerify.find(watched[index].capture, among: copies) else { continue }
                watched[index].found = found
                watched[index].pid = copy.pid
                watched[index].screen = copy.snapshots.first { ElementResolver.resolve($0) == found.element }.flatMap(HitRefiner.simulatedScreen(in:))
            }
            if watched.allSatisfy({ $0.found != nil }) { break }
            if attempt < ElementRefinder.retries - 1 { try? await Task.sleep(for: ElementRefinder.retryInterval) }
        }
        guard phase == .idle else { return }

        // R204: on screen, inside its window, and what the app answers at its center is the element or inside it.
        var ready: [Watched] = []
        for var item in watched {
            let id = item.capture.id
            guard let found = item.found else {
                log.notice("No after for \(id, privacy: .public): no single element with its handle on its page")
                continue
            }
            let frame = found.element.frame.cgRect
            let center = CGPoint(x: frame.midX, y: frame.midY)
            item.display = SelectionOverlay.displayFrameCG(containing: center)
            guard let window = windows.first(where: { $0.ownerPID == item.pid && $0.bounds.contains(center) }) else {
                log.notice("No after for \(id, privacy: .public): its window is not on screen")
                continue
            }
            guard ElementRefinder.isVisible(frame, in: window.bounds, display: item.display) else {
                log.notice("No after for \(id, privacy: .public): outside its window")
                continue
            }
            // R205: ordinary windows in front of it, in front-to-back order, must leave some of it showing.
            let all = WindowList.onScreen()
            let above = all.prefix { $0.windowID != window.windowID }.filter { $0.layer == 0 }.map(\.bounds)
            guard !ElementRefinder.isCovered(window.bounds, by: above) else {
                log.notice("No after for \(id, privacy: .public): its window is covered entirely")
                continue
            }
            guard ElementRefinder.lands(on: found.element, chain: await reader.hitChain(at: center, pid: item.pid)) else {
                log.notice("No after for \(id, privacy: .public): something lies over it")
                continue
            }
            item.window = window
            item.crop = Geometry.cropRect(element: frame, clickPoint: center, window: window.bounds, display: item.display)
            ready.append(item)
        }

        // R204, R205: each window pictured alone, once per try, until two pictures half a second apart agree.
        var saved: [String] = []
        var lastFrame: CGRect?
        for windowID in Set(ready.compactMap { $0.window?.windowID }) {
            let group = ready.filter { $0.window?.windowID == windowID }
            let still = await stillPictures(of: group, in: windowID)
            for item in group {
                guard let taken = still[item.capture.id] else { continue }
                if let version = await saveVersion(item, taken: taken) {
                    saved.append("\(item.capture.id)-after-\(version.index)")
                    lastFrame = version.frame
                }
            }
        }
        guard !saved.isEmpty, let lastFrame else { return }
        library.reload()

        // R203: one toast for the walk, numbered as the Library numbers it (R198.3). specs/first-run.md R143: the first
        // one ever says what happened, and stays long enough to read. Its own hint: anyone who saw 1.x's first after
        // toast, under "iteration", would never be told where the Library is (Dec 21).
        let folder = preferences.captureFolderURL
        let numbered = await Task.detached { () -> [(number: Int, name: String)] in
            let index = LibraryIndex.load(folder)
            return saved.compactMap { id in
                index.elements.lazy.compactMap { element in element.versions.first { $0.id == id }.map { ($0.number, element.name) } }.first
            }
        }.value
        let first = preferences.hintCount(AutoVerify.firstVersionHint) == 0
        guard let text = AutoVerify.walkToast(saved: numbered, first: first) else { return }
        if first { preferences.markHintShown(AutoVerify.firstVersionHint) }
        toast.show(HudText.plain(text), near: lastFrame, life: first ? DesignTokens.hintLife : DesignTokens.toastLife)
    }

    /// R204, R205: the crop of each of `group`, cut from pictures of the window alone, once two half a second apart agree
    /// over its element. Up to `AutoVerify.stillTries` more pictures; a page still loading or moving gets nothing.
    private func stillPictures(of group: [Watched], in windowID: CGWindowID) async -> [String: CroppedImage] {
        var still: [String: CroppedImage] = [:]
        var last: [String: CroppedImage] = [:]
        for attempt in 0...AutoVerify.stillTries {
            if attempt > 0 { try? await Task.sleep(for: AutoVerify.stillInterval) }
            let shot: (image: CGImage, frame: CGRect, scale: CGFloat)
            do { shot = try await ScreenCapture.windowImage(windowID) } catch {
                log.notice("No after: its window could not be pictured: \(CaptureError.capturing(error).reason, privacy: .public)")
                return still
            }
            for item in group where still[item.capture.id] == nil {
                guard let element = item.found?.element.frame.cgRect,
                      let now = try? ScreenCapture.crop(item.crop, from: shot.image, display: shot.frame, scale: shot.scale) else { continue }
                if let before = last[item.capture.id] {
                    let moved = await Task.detached { () -> Bool in
                        guard let a = ImageDiff.image(fromPNG: before.png), let b = ImageDiff.image(fromPNG: now.png) else { return true }
                        return ImageDiff.elementDiffers(.init(image: a, crop: before.crop, element: element), .init(image: b, crop: now.crop, element: element))
                    }.value
                    if !moved { still[item.capture.id] = now }
                }
                last[item.capture.id] = now
            }
            if still.count == group.count { break }
        }
        for item in group where still[item.capture.id] == nil {
            log.notice("No after for \(item.capture.id, privacy: .public): it kept changing")
        }
        return still
    }

    /// R31–R34, specs/library.md R206: save `taken` as an after of `item` when its element looks different from the last
    /// version, with the git facts, how the element was found, and what the picture covers. The after number and its
    /// frame, or nil when nothing was saved.
    private func saveVersion(_ item: Watched, taken: CroppedImage) async -> (index: Int, frame: CGRect)? {
        guard let found = item.found, let window = item.window else { return nil }
        let capture = item.capture
        do {
            // R134: on Device Hub's screen the capture committed the element as drawn, inside the padded frame found here.
            // That frame is tightened the same way, from this crop, and the after-image is cut around it from the same
            // pixels, so the two images show one outline (`AutoVerify.afterFrame`).
            let (screen, bounds, display) = (item.screen, window.bounds, item.display)
            let (frame, image) = await Task.detached { () -> (CGRect, CroppedImage) in
                let refound = found.element.frame.cgRect
                let tight = AutoVerify.afterFrame(of: capture, found: refound, screen: screen) { taken.grid()?.edgeBounds(inside: $0) }
                let around = Geometry.cropRect(element: tight, clickPoint: CGPoint(x: tight.midX, y: tight.midY), window: bounds, display: display)
                guard tight != refound, let cut = taken.cut(to: around) else { return (refound, taken) }
                return (tight, cut)
            }.value
            // R206: compared over the element's frame with the element's latest version found by a handle, else its
            // capture, whichever capture saved it. A capture written before crops were recorded is compared whole.
            let previous = item.previous ?? AutoVerify.previousVersion(of: capture)
            let png = image.png
            let changed = await Task.detached { () -> Bool in
                guard let data = try? Data(contentsOf: URL(filePath: previous.path)),
                      let old = ImageDiff.image(fromPNG: data), let new = ImageDiff.image(fromPNG: png) else { return true }
                guard let crop = previous.crop, let element = previous.frame else { return ImageDiff.differs(old, new) }
                return ImageDiff.elementDiffers(.init(image: old, crop: crop.cgRect, element: element.cgRect),
                                                .init(image: new, crop: image.crop, element: frame))
            }.value
            guard changed else { return nil }
            let index = (try IterationStore.load(item.sidecar)).iterations.count + 1
            let afterURL = try IterationStore.nextAfterImageURL(for: item.sidecar)
            try png.write(to: afterURL, options: .atomic)
            FileStore.setFinderTags(FileStore.tags(for: capture) + ["after"], on: afterURL)
            let root = capture.source.projectRoot
            let before = capture.source.gitCommit
            let change: GitChange = await Task.detached {
                root.map { GitFacts.changes(at: $0, since: before) } ?? GitChange(before: before, after: nil, diffStat: nil, files: [])
            }.value
            let iteration = Iteration(
                capturedAt: FileStore.isoTimestamp(date: Date()),
                imagePath: afterURL.path(percentEncoded: false),
                gitBefore: change.before, gitAfter: change.after, diffStat: change.diffStat, files: change.files,
                frame: Frame(frame), match: found.match, crop: Frame(image.crop)
            )
            _ = try IterationStore.append(iteration, to: item.sidecar)
            return (index, frame)
        } catch {
            // Silent (R52): the element was found but the write failed; try on the next activation.
            // specs/first-run.md R144: the reason still goes to the log, and not to Diagnostics.
            log.notice("Recapture failed: \(CaptureError.capturing(error).reason, privacy: .public)")
            return nil
        }
    }

    /// specs/library.md R198: the menu's Library item, and opening Locant while it runs.
    func showLibrary() {
        library.show()
    }

    /// R25: the magnifier session. Click copies the pixel in the chosen format; Esc cancels.
    func beginColorPick() {
        guard phase == .idle, colorSession == nil, NSApp.modalWindow == nil, !annotate.isActive else { return }
        guard ScreenCapture.hasPermission() else {
            fail(.noScreenRecordingPermission, nearRect: nil, during: "Color")
            return
        }
        phase = .writing
        let session = ColorPickerSession(space: preferences.colorSpace, format: preferences.colorFormat)
        session.onPick = { [weak self] color in
            guard let self else { return }
            let text = ColorPicker.format(color, as: self.preferences.colorFormat)
            PasteboardWriter.write(string: text)
            recentColors = Array(([color] + recentColors).prefix(10))
            endColorPick()
            let cursor = Geometry.cgPoint(fromAppKit: NSEvent.mouseLocation, primaryHeight: SelectionOverlay.currentPrimaryHeight())
            toast.show(HudText.copied(identifier: text), near: CGRect(origin: cursor, size: .zero))
            feedback?.play(.landed)
        }
        session.onCancel = { [weak self] in self?.endColorPick() }
        colorSession = session
        session.start()
        showHintIfNeeded(key: "color", text: "↩ copies · arrows nudge")
    }

    private func endColorPick() {
        toast.hide()
        colorSession?.stop()
        colorSession = nil
        phase = .idle
    }

    /// R22: Snap and Text open the same overlay in their mode.
    func beginAction(_ requested: Action) {
        // R111: no session opens over an alert; the hotkey tap still fires during runModal. specs/annotate.md R210: nor
        // over a round of marks.
        guard phase == .idle, NSApp.modalWindow == nil, !annotate.isActive else { return }
        action = requested
        overlay.mode = requested.overlayMode
        overlay.adjustsRegion = preferences.adjustSelection
        guard AccessibilityReader.isTrusted(prompt: false) else {
            fail(.noAccessibilityPermission, nearRect: nil)
            return
        }
        phase = .hovering
        let started = ContinuousClock.now
        let permitted = ScreenCapture.hasPermission()
        let freezing = startFreeze(permitted: permitted)
        recordingSession += 1
        let session = recordingSession
        let pointer = Geometry.cgPoint(fromAppKit: NSEvent.mouseLocation, primaryHeight: SelectionOverlay.currentPrimaryHeight())
        Task {
            guard let collected = await ContextCollector.collect(reader: reader) else {
                reset()
                return
            }
            guard phase == .hovering else { return }
            context = collected
            // specs/source-hints.md R169: an Electron app builds its tree only when asked, and takes seconds.
            await reader.warm(pid: collected.frontPID)
            windows = WindowList.onScreen()
            if permitted {
                // R174: what the app shows now, read while it still shows it. Only a frozen screen keeps
                // showing what the app has dropped, so without the capture there is nothing to answer for.
                await reader.record(session: session, around: pointer, candidates: windowCandidates(at: pointer),
                                    fallbackPID: collected.frontPID, until: started + Self.recordingLimit)
                guard phase == .hovering else { return }
            }
            let frozen = await freezing.value
            guard phase == .hovering, self.freezing == freezing else { return } // the session ended meanwhile
            isFrozen = frozen != nil
            overlay.show(frozen: frozen)
            sampler.start()
            textReader.start()
            showHintIfNeeded(key: Self.hintKey(for: requested), text: Self.hintText(for: requested))
        }
    }

    /// R174: the tree near the pointer is read until this long after the session began, about when the
    /// freeze arrives, so the overlay rarely waits for it.
    private static let recordingLimit: Duration = .milliseconds(150)

    /// R174: the recorded element at `point` that the app has dropped since the session began, while the
    /// overlay still shows it.
    private func recordedSnapshot(at point: CGPoint) async -> ElementSnapshot? {
        guard isFrozen else { return nil }
        return await reader.recordedSnapshot(at: point, candidates: windowCandidates(at: point))
    }

    /// R119: how long a session waits for the freeze before the overlay opens over the live screen.
    private static let freezeLimit: Duration = .seconds(1)

    /// specs/frozen-screen.md R119: every display is captured before anything of Locant's is on
    /// screen. The overlay takes the mouse from the app under the cursor the moment it comes up,
    /// and that app then drops whatever it showed on hover; a menu closes once the overlay is key.
    /// So the session's first act is the capture, and the overlay waits for it.
    private func startFreeze(permitted: Bool) -> Task<FrozenScreen?, Never> {
        let limit = Self.freezeLimit
        let freezing = Task.detached { permitted ? await ScreenCapture.freeze(within: limit) : nil }
        self.freezing = freezing
        return freezing
    }

    /// R120: a crop cut from the frozen screen when it holds the crop's display, else taken live.
    private func startCrop(_ rect: CGRect) -> Task<CroppedImage, any Error> {
        let freezing = freezing
        return Task.detached {
            if let frozen = await freezing?.value, let image = try frozen.crop(rect) { return image }
            return try await ScreenCapture.crop(rect)
        }
    }

    /// R121: over a window the frozen screen shows but that has closed since (a standard menu
    /// closes as the overlay takes key focus), the selection is that window as a whole. What is
    /// behind it now is not what the user sees there.
    private func vanishedSelection(at point: CGPoint) -> (levels: [ResolvedElement?], snapshot: ElementSnapshot)? {
        guard isFrozen,
              let gone = Geometry.vanishedWindow(at: point, windows: windows, excludingPID: ownPID, isOnScreen: WindowList.isOnScreen)
        else { return nil }
        let appName = NSRunningApplication(processIdentifier: gone.ownerPID)?.localizedName
        let snapshot = ElementSnapshot(element: AttributeSet(role: "AXWindow", frame: Frame(gone.bounds)), ancestors: [], window: gone)
        return (HitRefiner.addingWindow([], window: gone.bounds, appName: appName), snapshot)
    }

    // MARK: Hints (v0.5 R40)

    private static let hintShowings = 3

    /// R43: the one-page guide, once, after the permission alerts. Waits for the ball's fade-in.
    private func showHelpOnFirstLaunch() {
        guard preferences.hintCount("help") == 0 else { return }
        preferences.markHintShown("help")
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1))
            self.showHelp()
        }
    }

    /// specs/whats-new.md R234: once after an update, a second after launch, never over work. The test host's settings are
    /// the installed Locant's, so it leaves them alone.
    private func showWhatsNewAfterUpdate() {
        guard !AppDelegate.isTestHost, let current = UpdateCheck.currentVersion else { return }
        let ranBefore = preferences.hintCount("help") > 0
        let unseen = { [preferences] in
            WhatsNew.unseen(WhatsNew.pages(for: preferences), lastRun: preferences.lastRunVersion, current: current, ranBefore: ranBefore)
        }
        guard !unseen().isEmpty else { return preferences.markRun(current) }
        Task { @MainActor in
            repeat {
                try? await Task.sleep(for: .seconds(1))
            } while phase != .idle || annotate.isActive || pastesInFlight > 0 || installTask != nil || NSApp.modalWindow != nil
            open(unseen())
            preferences.markRun(current)
        }
    }

    /// R236, Settings › General "What's New": the newest page this version has, whatever has been shown.
    func showWhatsNew() {
        guard let current = UpdateCheck.currentVersion,
              let page = WhatsNew.newest(WhatsNew.pages(for: preferences), current: current) else { return }
        open([page])
    }

    /// The window goes first, as in `tryPoint`: Locant never appears in its own captures.
    private func open(_ pages: [WhatsNew.Page]) {
        whatsNew.show(pages) { [weak self] action in
            guard let self else { return }
            self.whatsNew.close()
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(250))
                switch action {
                case .annotate: self.toggleAnnotate()
                case .library: self.showLibrary()
                }
            }
        }
    }

    /// v0.8.1 R61: turning Sounds on plays `landed` once, as Sound settings plays an alert, and
    /// without its tap: each switch previews its own channel and no other.
    func previewSound() {
        feedback?.play(.landed, tapping: false)
    }

    /// v0.8.1 R61: turning Haptic feedback on plays one tap, the other half of the same idea.
    func previewTap() {
        feedback?.tap(.generic)
    }

    /// Settings › General "Locant Help": the same page, any time.
    func showHelp() {
        help.show(state: self)
    }

    /// "Try it now" on the help page: the page goes away and Point opens over whatever is on screen,
    /// so the first capture happens in seconds. The help window is closed first because Locant never
    /// appears in its own captures.
    func tryPoint() {
        help.close()
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(250))
            self.beginAction(.point)
        }
    }

    /// Once per install, after the first Point capture lands on the clipboard and while no agent is
    /// connected: the payload can be fetched instead of pasted. Waits for the Copied toast to go.
    private func showAgentHintIfNeeded() {
        guard preferences.hintCount("agents") == 0 else { return }
        preferences.markHintShown("agents")
        guard Agent.allCases.allSatisfy({ AgentConnector.status($0) == .notConnected }) else { return }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(DesignTokens.toastLife + 0.4))
            guard phase == .idle else { return }
            toast.show(HudText.plain("Your agent can fetch this itself · Settings › Agents"), atBottomOf: NSEvent.mouseLocation, life: DesignTokens.hintLife)
        }
    }

    /// v0.8 R58: once per install, the first time Shift is held over the Point overlay.
    private func showShiftHintIfNeeded() {
        guard phase == .hovering, action == .point, preferences.hintCount("shift") == 0 else { return }
        preferences.markHintShown("shift")
        toast.show(HudText.plain("⇧ click adds another element · from any app"), atBottomOf: NSEvent.mouseLocation, life: DesignTokens.hintLife)
    }

    /// specs/web-source.md R154: a capture of a local page in a browser that is not set up says so,
    /// twice per browser at most, after the capture's own toast has had its time.
    private func showWebSourceHintIfNeeded(for browser: WebBrowser) async {
        let key = "webSource." + browser.name
        guard preferences.hintCount(key) < Self.webSourceHintShowings else { return }
        try? await Task.sleep(for: .seconds(DesignTokens.toastLife))
        guard phase == .idle else { return }
        preferences.markHintShown(key)
        toast.show(HudText.plain(Self.webSourceHint), atBottomOf: NSEvent.mouseLocation, life: DesignTokens.hintLife)
    }

    static let webSourceHintShowings = 2
    static let webSourceHint = "Locant can name the component and source line here · Settings › Captures › Web pages"

    /// One line for Diagnostics: what the page gave, or why it gave nothing.
    static func webSourceResult(_ outcome: WebSourceLocator.Outcome?, browser: WebBrowser) -> String {
        switch outcome {
        case .found(let info):
            let lines = [info.source, info.renderedAt].compactMap { $0 }.count
            return "\(info.name ?? "a component") · \(lines) source line\(lines == 1 ? "" : "s")"
        case .failed(let failure): return failure.reason(for: browser)
        case nil: return "no answer in time"
        }
    }

    /// The first three opens of a mode: the gestures, at the bottom of the display under the cursor.
    private func showHintIfNeeded(key: String, text: String) {
        guard preferences.hintCount(key) < Self.hintShowings else { return }
        preferences.markHintShown(key)
        toast.show(HudText.plain(text), atBottomOf: NSEvent.mouseLocation, life: DesignTokens.hintLife)
    }

    private static func hintKey(for action: Action) -> String {
        switch action {
        case .point: "overlay.point"
        case .snap: "overlay.snap"
        case .text: "overlay.text"
        }
    }

    private static func hintText(for action: Action) -> String {
        switch action {
        case .point: "↩ picks · drag for a frame · ⌥ for the parent"
        case .snap: "↩ takes the window · drag for a frame · ⌥ for an element · ⌘ clipboard only"
        case .text: "↩ takes the text · drag for a frame · ⌥ up a level"
        }
    }

    private func hover(_ point: CGPoint) {
        guard phase == .hovering else { return }
        pendingHover = point
        guard hoverTask == nil else { return }
        hoverTask = Task { await drainHover() }
    }

    /// One in-flight lookup at a time, latest point wins, at most ~30 Hz.
    /// R2 hover precision: the reader already refines container hits toward a real control; here the
    /// last small element sticks while the cursor stays near it, so gaps do not flip to the big group.
    private func drainHover() async {
        defer { hoverTask = nil }
        while phase == .hovering, !Task.isCancelled, let point = pendingHover {
            pendingHover = nil
            // R174 before R121: an element recorded inside a window that closed is a better answer than the window.
            let recorded = await recordedSnapshot(at: point)
            guard phase == .hovering, !Task.isCancelled else { return }
            let closed = recorded == nil ? vanishedSelection(at: point) : nil
            let fresh: ElementSnapshot?
            var freshLevels: [ResolvedElement?]
            if let closed {
                fresh = closed.snapshot
                freshLevels = closed.levels
            } else {
                if let recorded {
                    fresh = recorded
                } else {
                    fresh = await reader.snapshot(at: point, candidates: windowCandidates(at: point), fallbackPID: context?.frontPID ?? 0)
                }
                guard phase == .hovering, !Task.isCancelled else { return }
                freshLevels = await shapeLevels(for: fresh, at: point)
                guard phase == .hovering, !Task.isCancelled else { return }
            }
            if action == .snap, closed == nil {
                // v0.9 R77: the same ladder as Point, ending in the window under the cursor, which
                // comes from the window list and needs no accessibility. On a device in Xcode 27's
                // Device Hub, ending in the device's screen.
                let window = Geometry.windowOwner(at: point, windows: windows, excludingPID: ownPID)
                let owner = window.flatMap { NSRunningApplication(processIdentifier: $0.ownerPID) }
                if owner?.bundleIdentifier == ModeInference.deviceHubBundleId, let screen = fresh.flatMap(HitRefiner.simulatedScreen(in:)) {
                    freshLevels = HitRefiner.endingInScreen(freshLevels, screen: screen, appName: owner?.localizedName)
                } else {
                    freshLevels = HitRefiner.addingWindow(freshLevels, window: window?.bounds, appName: owner?.localizedName)
                }
            }
            let freshElement = freshLevels.first ?? nil
            let freshIsVague = freshElement.map { ElementResolver.containerRoles.contains($0.role) } ?? true
            if freshIsVague, HitRefiner.sticks(lastHoverElement, to: point) {
                // Crossing padding: keep the small element and its Option level.
            } else {
                if startsAtWindow && snapAtWindow {
                    // v0.9 R77: Snap opens on the window and stays there as the cursor moves, and as
                    // the ladder grows or shrinks under it (specs/capture-shapes.md R126: a landing screen
                    // sample adds shapes between the first rung and the window).
                    levelIndex = max(0, freshLevels.count - 1)
                } else {
                    // Once Option has left the window, the element level persists as in Point, on the same rung
                    // wherever the new ladder puts it. On Device Hub's screen, the same element outlined tighter
                    // (R134), the same line read again, or lines landing or going while ⌥ is up a level (R135),
                    // keep the level chosen before.
                    levelIndex = HitRefiner.nextLevel(levelIndex, from: levels, in: lastHoverSnapshot, to: freshLevels, in: fresh)
                }
                lastHoverSnapshot = fresh
                levels = freshLevels
                lastHoverElement = freshElement
            }
            lastHoverPoint = point
            renderHover()
            try? await Task.sleep(for: .milliseconds(33))
        }
    }

    /// specs/capture-shapes.md R125: the ladder at `point`, with the shapes under the pointer once the screen
    /// sample of their area has landed (R126), and on Device Hub's screen the line of text under the pointer
    /// (R135). Until then, today's ladder; with no answer at the point, nothing.
    private func shapeLevels(for snapshot: ElementSnapshot?, at point: CGPoint) async -> [ResolvedElement?] {
        guard let snapshot else { return [] }
        let bound = shapeBound(at: point, in: snapshot)
        sampler.want(bound)
        guard let grid = sampler.image(for: bound) else { return HitRefiner.selectionLevels(for: snapshot, at: point) }
        let started = ContinuousClock.now
        // specs/claude-simulator.md R272: Point alone starts at the lines and the small things in a simulator's picture,
        // for the reasons R135 gives below.
        let lines = action == .point ? textReader.screenLines(for: snapshot, in: grid) : nil
        let (levels, kept) = await ShapeLookup.levels(for: snapshot, at: point, in: grid, bound: bound, memo: shapeMemo,
                                                      holding: lastHoverElement, lines: lines)
        if phase == .hovering { shapeMemo = kept } // a session that ended during the lookup keeps no memo
        #if DEBUG
        NSLog("Locant shapes: %.2f ms", (ContinuousClock.now - started) / .milliseconds(1))
        #endif
        // R135: in Point, the line under the pointer goes ahead of the ladder, which keeps the answer and what
        // follows. Not in Text, which would read one line instead of the card, nor in Snap, whose first ⌥
        // from the window would land on a line.
        guard action == .point else { return levels }
        return textReader.addingLine(for: snapshot, at: point, in: grid, ahead: levels)
    }

    /// R127's bound: the simulated screen in Device Hub, or a simulator's picture (specs/claude-simulator.md R271), else
    /// the window under the point, else its display.
    private func shapeBound(at point: CGPoint, in snapshot: ElementSnapshot) -> CGRect {
        HitRefiner.simulatedScreen(in: snapshot) ?? snapshot.streamedScreen?.cgRect
            ?? Geometry.windowOwner(at: point, windows: windows, excludingPID: ownPID)?.bounds
            ?? SelectionOverlay.displayFrameCG(containing: point)
    }

    /// R126, R135: a new screen sample, or the lines read from it, landed; the spot under the pointer is read
    /// again with it.
    private func rehover() {
        guard phase == .hovering, lastHoverSnapshot != nil else { return }
        hover(pendingHover ?? lastHoverPoint) // a newer point queued during a lookup stays the newer one
    }

    /// The hovered selection at the current Option level.
    private func selectedElement() -> ResolvedElement? {
        levels.indices.contains(levelIndex) ? levels[levelIndex] : lastHoverElement
    }

    /// v0.8.1 R59: never a tap on a click, including one the trackpad is still holding down: a
    /// hover lookup that started before the press must not tap after it.
    private func tapOutline(_ pattern: NSHapticFeedbackManager.FeedbackPattern) {
        guard NSEvent.pressedMouseButtons & 1 == 0 else { return }
        feedback?.tap(pattern)
    }

    /// v0.8.1 R59: a drawn outline that moved taps `.alignment`. Option's `step` taps `.levelChange`
    /// instead, and the move it causes is not also a tap.
    private func renderHover(step: Bool = false) {
        let element = selectedElement()
        var readout = Readout.describing(element)
        if action == .snap, let element, element.role == "window", element.identifier == nil {
            // R77: the window rung reads as it did when Snap hovered windows: `window · Safari`.
            readout = Readout(role: "window", identifier: nil, suffix: element.label, isFallback: false)
        }
        if levelIndex > 0, !(startsAtWindow && snapAtWindow) {
            readout.suffix = [readout.suffix, "↑\(levelIndex)"].compactMap { $0 }.joined(separator: " · ")
        }
        guard overlay.setHighlight(element?.frame.cgRect, readout: readout, around: lastHoverPoint) else { return }
        let moved = outlineMoves.moved(to: element?.frame.cgRect)
        if step {
            tapOutline(.levelChange)
        } else if moved {
            tapOutline(.alignment)
        }
    }

    /// v0.9 R77: Snap opens on the ladder's top rung, the window, since that is what a
    /// screenshot usually is; Option jumps to the element and walks up from there.
    private var startsAtWindow: Bool { action == .snap }
    /// R77: whether Snap is still on the top rung. True until Option leaves it, true again
    /// when Option comes back around; the cursor's moves keep whichever it is.
    private var snapAtWindow = true

    /// Option while hovering: cluster, parent, grandparent, … then back to the element.
    private func optionPressed() {
        guard phase == .hovering, levels.count > 1 else { return }
        levelIndex = (levelIndex + 1) % levels.count
        if startsAtWindow { snapAtWindow = levelIndex == levels.count - 1 }
        renderHover(step: true)
    }

    /// R3: the on-screen windows under the point, front to back, in every layer. The reader asks
    /// their owners in turn; the app frontmost at hotkey time is the fallback when none contains it.
    private func windowCandidates(at point: CGPoint) -> [Geometry.WindowRecord] {
        Geometry.windowCandidates(at: point, windows: windows, excludingPID: ownPID)
    }

    private func provider(at point: CGPoint) -> AppElementProvider {
        AppElementProvider(reader: reader, candidates: windowCandidates(at: point), fallbackPID: context?.frontPID ?? 0)
    }

    /// R5: the source is the app that owns what was clicked. A normal window keeps the hotkey-time
    /// context when it is the same app, and otherwise names the app's focused window. Anything else
    /// (a desktop icon, a widget, a status item, a Dock item) is described afresh, with the window the
    /// element itself sits in, if any: a widget says "Month", a desktop icon says none, rather than
    /// whichever Finder window happens to be focused.
    private func recollectContextIfNeeded(window: Geometry.WindowRecord?, snapshot: ElementSnapshot?) async {
        guard let context else { return }
        let pid = window?.ownerPID ?? context.frontPID
        let isNormalWindow = (window?.layer ?? 0) == 0
        guard !isNormalWindow || pid != context.frontPID else { return }
        let title: ContextCollector.WindowTitle = isNormalWindow ? .focused : .known(snapshot.flatMap(Self.windowTitle(in:)))
        if let clicked = await ContextCollector.collect(reader: reader, pid: pid, windowTitle: title), phase == .resolving {
            self.context = clicked
        }
    }

    private static func windowTitle(in snapshot: ElementSnapshot) -> String? {
        ([snapshot.element] + snapshot.ancestors)
            .first { ElementResolver.mapRole($0.role ?? "", subrole: $0.subrole) == "window" }
            .flatMap { ElementResolver.nonEmpty($0.title) }
    }

    /// What a click at `point` means: the hovered selection at its Option level when the click is on or
    /// near it, else a fresh read with the lazy-tree retry. specs/capture-shapes.md R134: on Device Hub's
    /// screen, near the frame of the element hover outlined tighter counts too (`HitRefiner.clickIsOnHover`).
    private func resolveClicked(at point: CGPoint) async -> (element: ResolvedElement?, snapshot: ElementSnapshot?) {
        let hoverIsCurrent = !levels.isEmpty && HitRefiner.clickIsOnHover(point, shown: lastHoverElement, snapshot: lastHoverSnapshot)
        if hoverIsCurrent, let shown = selectedElement() {
            return (shown, lastHoverSnapshot)
        } else if levelIndex > 0, let shown = selectedElement() {
            return (shown, lastHoverSnapshot) // an Option level chosen on purpose
        }
        if let recorded = await recordedSnapshot(at: point) { // specs/frozen-screen.md R174
            return (HitRefiner.selectionLevels(for: recorded, at: point).first ?? nil, recorded)
        }
        if let closed = vanishedSelection(at: point) { // specs/frozen-screen.md R121
            return (closed.levels.first ?? nil, closed.snapshot)
        }
        let snapshot = await ElementResolver.snapshotWithRetry(at: point, using: provider(at: point))
        let element = snapshot.map { HitRefiner.selectionLevels(for: $0, at: point).first ?? nil } ?? nil
        // specs/source-hints.md R169: a click that beat a lazy tree waits for it, up to the warm-up, sooner
        // than record "no element" for an app that is about to have some.
        if Self.isUnbuilt(element), let pid = Geometry.windowOwner(at: point, windows: windows, excludingPID: ownPID)?.ownerPID {
            while await reader.isWarming(pid: pid) {
                try? await Task.sleep(for: .milliseconds(150))
                guard let again = await ElementResolver.snapshotWithRetry(at: point, using: provider(at: point), retries: 0),
                      let built = HitRefiner.selectionLevels(for: again, at: point).first ?? nil, !Self.isUnbuilt(built) else { continue }
                return (built, again)
            }
        }
        return (element, snapshot)
    }

    /// R169: what a lazy tree answers before it is built: nothing, or the one native container around the page.
    nonisolated static func isUnbuilt(_ element: ResolvedElement?) -> Bool {
        guard let element else { return true }
        return element.dom == nil && ElementResolver.containerRoles.contains(element.role)
    }

    /// v0.8 R58: an element as one of a set, with the app and window that own it.
    private func describeTarget(_ element: ResolvedElement, snapshot: ElementSnapshot?, window: Geometry.WindowRecord?) async -> CaptureTarget {
        let pid = window?.ownerPID ?? context?.frontPID ?? 0
        let isNormalWindow = (window?.layer ?? 0) == 0
        let title: ContextCollector.WindowTitle = isNormalWindow ? .focused : .known(snapshot.flatMap(Self.windowTitle(in:)))
        let source = await ContextCollector.collect(reader: reader, pid: pid, windowTitle: title)?.source ?? context?.source
        return CaptureTarget(element: element, app: source?.app ?? AppInfo(bundleId: "unknown", name: "unknown"), window: source?.window, url: snapshot?.url)
    }

    /// R129: a shape Point commits lists every element the drawn-frame walk finds inside it; the members
    /// known at hover stay when it finds none.
    private func withWalkedMembers(_ element: ResolvedElement?, pid: pid_t) async -> ResolvedElement? {
        guard var shape = element, shape.rawRole == ElementResolver.shapeRawRole, pid > 0 else { return element }
        let rect = shape.frame.cgRect
        let found = RegionResolver.elements(in: rect, among: await reader.elements(in: rect, pid: pid))
        if !found.isEmpty {
            shape.members = found.map { ElementMember(role: $0.role, label: $0.label, identifier: $0.identifier) }
        }
        return shape
    }

    /// v0.8 R58: Shift-click adds the element under the cursor to the set, or removes it again. The
    /// overlay stays open; the first element's app becomes the capture's source.
    private func pin(at point: CGPoint) {
        guard phase == .hovering, action == .point else { return }
        Task {
            let (element, snapshot) = await resolveClicked(at: point)
            guard phase == .hovering, let element else { return }
            let window = snapshot?.window ?? Geometry.windowOwner(at: point, windows: windows, excludingPID: ownPID)
            if let index = pinned.firstIndex(where: { $0.element.frame == element.frame }) {
                pinned.remove(at: index)
            } else {
                let walked = await withWalkedMembers(element, pid: window?.ownerPID ?? context?.frontPID ?? 0) ?? element
                guard phase == .hovering else { return }
                let target = await describeTarget(walked, snapshot: snapshot, window: window)
                guard phase == .hovering else { return }
                if pinned.isEmpty, let context {
                    let pid = window?.ownerPID ?? context.frontPID
                    var first = await ContextCollector.collect(reader: reader, pid: pid, windowTitle: .focused) ?? context
                    first.source.url = snapshot?.url
                    guard phase == .hovering else { return }
                    if pinned.isEmpty { pinnedContext = first } // another Shift-click may have landed first
                }
                // A second Shift-click on the same element while the reads above ran toggles it, as one
                // after them would, instead of adding it twice.
                if let index = pinned.firstIndex(where: { $0.element.frame == element.frame }) {
                    pinned.remove(at: index)
                } else {
                    pinned.append(target)
                }
            }
            guard phase == .hovering else { return }
            overlay.setPinned(pinned.map { $0.element.frame.cgRect })
        }
    }

    /// v0.8 R58: Return with a set in progress confirms the set as it stands, without adding
    /// whatever happens to be under the cursor. Returns false when there is no set, so Return
    /// keeps its plain meaning, a click at the cursor.
    private func confirmSetIfAny() -> Bool {
        guard phase == .hovering, action == .point, !pinned.isEmpty, context != nil else { return false }
        toast.hide()
        let last = pinned[pinned.count - 1].element.frame.cgRect
        let point = CGPoint(x: last.midX, y: last.midY)
        phase = .resolving
        pendingHover = nil
        clickPoint = point
        guard ScreenCapture.hasPermission() else {
            fail(.noScreenRecordingPermission, nearRect: last)
            return true
        }
        Task { await finishSet(clicked: nil, snapshot: nil, window: nil, point: point) }
        return true
    }

    private func click(_ point: CGPoint, shift: Bool) {
        guard phase == .hovering, context != nil else { return }
        toast.hide()
        feedback?.clicked() // v0.8.1 R59: the trackpad just clicked; nothing taps for 80 ms
        if shift, action == .point {
            pin(at: point)
            return
        }
        switch action {
        case .point:
            break
        case .snap:
            // v0.9 R77: the outline at its level, exactly, when the click is on or near it or a level
            // was chosen on purpose; else the window under the point, else the display.
            let hovered = selectedElement()
            let hoverIsCurrent = HitRefiner.clickIsOnHover(point, shown: hovered, snapshot: lastHoverSnapshot) // R134
            let chosenOnPurpose = levelIndex > 0 && !snapAtWindow
            let rect = (hoverIsCurrent || chosenOnPurpose ? hovered?.frame.cgRect : nil)
                ?? Geometry.windowOwner(at: point, windows: windows, excludingPID: ownPID)?.bounds
                ?? SelectionOverlay.displayFrameCG(containing: point)
            runOneShot(on: rect, at: point)
            return
        case .text:
            let rect = selectedElement()?.frame.cgRect.insetBy(dx: -HitRefiner.tolerance, dy: -HitRefiner.tolerance)
                ?? SelectionOverlay.fallbackRect(around: point)
            runOneShot(on: rect, at: point)
            return
        }
        phase = .resolving
        pendingHover = nil
        clickPoint = point
        guard ScreenCapture.hasPermission() else {
            fail(.noScreenRecordingPermission, nearRect: SelectionOverlay.fallbackRect(around: point))
            return
        }
        Task {
            // What the user saw is what they clicked: keep the hovered selection (and its Option
            // depth) when the click is on or near it; otherwise resolve fresh with the lazy-tree retry.
            let (clicked, snapshot) = await resolveClicked(at: point)
            guard phase == .resolving else { return }
            // The window that answered the hit test, else the normal window under the point.
            let window = snapshot?.window ?? Geometry.windowOwner(at: point, windows: windows, excludingPID: ownPID)
            if !pinned.isEmpty {
                await finishSet(clicked: clicked, snapshot: snapshot, window: window, point: point)
                return
            }
            // R110: the crop starts at the click, before the reads below. Its rectangle comes from the
            // element's frame and window, which the members walk does not change.
            let display = SelectionOverlay.displayFrameCG(containing: point)
            let rect = Geometry.cropRect(element: clicked?.frame.cgRect, clickPoint: point, window: window?.bounds, display: display)
            let crop = startCrop(rect)
            cropTask = crop
            watchForStuckCapture()

            // The crop doubles as this session's token: a task from a session that ended stops here.
            let element = await withWalkedMembers(clicked, pid: window?.ownerPID ?? context?.frontPID ?? 0)
            guard phase == .resolving, cropTask == crop else { return }
            let around = snapshot.flatMap { $0.siblings ?? $0.children } ?? []
            // specs/source-hints.md R167: where the element stands among the siblings that look like it.
            lockedElement = element.map { locked in
                var placed = locked
                placed.row = SourceHints.rowPosition(of: locked.frame, rawRole: locked.rawRole, among: snapshot?.siblings ?? [])
                return placed
            }
            lockedNeighborLabels = element.map { SourceHints.neighborLabels(of: $0.frame, among: around) } ?? []
            if element == nil, let snapshot = lastHoverSnapshot {
                // v0.2 R15: what sits around a point that has no element.
                let neighborhood = snapshot.children ?? snapshot.siblings ?? []
                lockedNearby = RegionResolver.nearby(point: point, among: neighborhood).map(\.element)
            }

            await recollectContextIfNeeded(window: window, snapshot: snapshot)
            guard phase == .resolving, cropTask == crop else { return }
            // v0.8: the page address of a web node; the localhost rule in mode inference reads it.
            if let url = snapshot?.url { context?.source.url = url }
            // specs/web-source.md R146, R151: ask a local page for the component and source lines while the note is typed.
            // R174: not for an element the page has dropped; the page would answer for what is there now.
            componentTask = CaptureMaker.askPage(about: element, snapshot: snapshot, bundleId: context?.source.app.bundleId,
                                                 point: point, pid: window?.ownerPID)

            overlay.setHighlight(element?.frame.cgRect, readout: .describing(element), around: point)
            showNoteField(anchoredTo: element?.frame.cgRect, around: point)
            startReadingSource()
            phase = .noting
        }
    }

    /// specs/source-hints.md R163: once an element is locked, a fix capture's project folder is read in the
    /// background, so Enter only has to search what is already in memory. A localhost page has no project
    /// folder of its own; its dev server's folder stands in (R166).
    private func startReadingSource() {
        guard let context else { return }
        let signals = ModeClassifier.signals(for: context, myApps: preferences.myApps, userTeamIDs: userTeamIDs)
        corpusTask = CaptureMaker.readSource(signals: signals, url: context.source.url)
    }

    /// v0.8 R58: the final click on a set. The clicked element joins it unless it is already in;
    /// the first element's app is the source; one crop of the union when it fits, else one each.
    private func finishSet(clicked: ResolvedElement?, snapshot: ElementSnapshot?, window: Geometry.WindowRecord?, point: CGPoint) async {
        var targets = pinned
        let joining = clicked.flatMap { clicked in targets.contains { $0.element.frame == clicked.frame } ? nil : clicked }
        let frames = targets.map { $0.element.frame.cgRect } + (joining.map { [$0.frame.cgRect] } ?? [])
        guard phase == .resolving, let first = frames.first else { return }

        // R110: the crops start first. Their rectangles are the frames, which describing the clicked
        // element and walking a shape's members do not change.
        let display = SelectionOverlay.displayFrameCG(containing: CGPoint(x: first.midX, y: first.midY))
        let rects = Geometry.cropRects(for: frames, display: display, displayFor: SelectionOverlay.displayFrameCG(containing:))
        let crop = startCrop(rects[0])
        cropTask = crop
        extraCropTasks = rects.dropFirst().map { startCrop($0) }
        watchForStuckCapture()

        if let joining {
            // R129: a clicked shape lists what the walk finds inside it.
            let walked = await withWalkedMembers(joining, pid: window?.ownerPID ?? context?.frontPID ?? 0) ?? joining
            guard phase == .resolving, cropTask == crop else { return }
            targets.append(await describeTarget(walked, snapshot: snapshot, window: window))
        }
        guard phase == .resolving, cropTask == crop else { return }
        if let pinnedContext { context = pinnedContext }
        let last = targets.last!.element
        lockedElement = targets[0].element
        lockedTargets = targets.count > 1 ? targets : nil

        overlay.setPinned(frames)
        overlay.setHighlight(last.frame.cgRect, readout: .describing(last), around: point)
        showNoteField(anchoredTo: last.frame.cgRect, around: point)
        startReadingSource()
        phase = .noting
    }

    /// v0.2 R11–R13: a drawn frame. Everything at least half inside becomes `elements`, the best of
    /// it the primary `element`, and the frame itself is the crop.
    private func region(_ rect: CGRect, start: CGPoint) {
        guard phase == .hovering, let context else { return }
        toast.hide()
        // A drawn frame replaces a set in progress.
        pinned = []
        pinnedContext = nil
        overlay.setPinned([])
        if action != .point {
            runOneShot(on: rect, at: start)
            return
        }
        phase = .resolving
        pendingHover = nil
        clickPoint = CGPoint(x: rect.midX, y: rect.midY)
        guard ScreenCapture.hasPermission() else {
            fail(.noScreenRecordingPermission, nearRect: rect)
            return
        }
        // R110: the crop is the drawn frame itself, so it starts now, before the walk and its lazy-tree
        // retry. It doubles as this session's token below.
        let display = SelectionOverlay.displayFrameCG(containing: clickPoint)
        let area = Geometry.cropRect(element: rect, clickPoint: clickPoint, window: nil, display: display, padding: 0)
        let crop = startCrop(area)
        cropTask = crop
        watchForStuckCapture()
        Task {
            // The frame belongs to whoever answers at its first corner: a normal window, or the
            // desktop, a widget, or the menu bar behind an empty stretch of Dock or menu bar backdrop.
            // specs/frozen-screen.md R121: or a window that has closed since, which keeps no elements.
            // R174: what the frame holds of the recording, where the app has dropped it since.
            let past: (snapshots: [ElementSnapshot], covers: [CGRect]) = isFrozen ? await reader.recordedElements(in: rect) : ([], [])
            let recorded = await recordedSnapshot(at: start)
            let closed = recorded == nil ? vanishedSelection(at: start) : nil
            let hit = if let recorded { recorded } else if let closed { closed.snapshot } else {
                await reader.snapshot(at: start, candidates: windowCandidates(at: start), fallbackPID: context.frontPID)
            }
            guard phase == .resolving, cropTask == crop else { return }
            let window = hit?.window ?? Geometry.windowOwner(at: start, windows: windows, excludingPID: ownPID)
            let pid = window?.ownerPID ?? context.frontPID
            var snapshots = closed == nil ? await reader.elements(in: rect, pid: pid, window: window?.bounds) : []
            var retry = 0
            while snapshots.isEmpty, past.snapshots.isEmpty, closed == nil, retry < 2 { // lazy tree
                retry += 1
                try? await Task.sleep(for: .milliseconds(100))
                snapshots = await reader.elements(in: rect, pid: pid, window: window?.bounds)
            }
            snapshots = TreeRecording.merged(live: snapshots, recorded: past.snapshots, under: past.covers)
            guard phase == .resolving, cropTask == crop else { return }
            await recollectContextIfNeeded(window: window, snapshot: hit)
            guard phase == .resolving, cropTask == crop else { return }
            // A frame drawn on a web page names the page too, as a click on one of its nodes does (v0.8).
            if let url = hit?.url ?? snapshots.lazy.compactMap(\.url).first { self.context?.source.url = url }
            let elements = RegionResolver.elements(in: rect, among: snapshots)
            lockedElement = RegionResolver.primary(among: snapshots, in: rect)
            lockedElements = elements

            overlay.showMarks(elements.map { $0.frame.cgRect })
            showNoteField(anchoredTo: rect, around: clickPoint)
            startReadingSource()
            phase = .noting
        }
    }

    // MARK: One-shot actions (R23, R24, R26)

    /// Snap, Text: the pixels are read, the overlay closes, and the result goes to the
    /// clipboard (and to disk for images unless ⌘ was held, v0.9 R78). Failures leave the clipboard untouched.
    private func runOneShot(on rect: CGRect, at point: CGPoint) {
        guard let context else { return }
        let which = action
        let clipboardOnly = NSEvent.modifierFlags.contains(.command) || clipboardOnlyPreset
        clipboardOnlyPreset = false
        let appName = Geometry.windowOwner(at: point, windows: windows, excludingPID: ownPID)
            .flatMap { NSRunningApplication(processIdentifier: $0.ownerPID)?.localizedName } ?? context.source.app.name
        let display = SelectionOverlay.displayFrameCG(containing: point)
        let crop = Geometry.cropRect(element: rect, clickPoint: point, window: nil, display: display, padding: 0)
        let store = FileStore(directory: preferences.captureFolderURL, organization: preferences.organization)
        guard ScreenCapture.hasPermission() else {
            fail(.noScreenRecordingPermission, nearRect: rect)
            return
        }
        phase = .writing
        Task {
            do {
                // v0.9 R76: the pixels are read while the overlay still covers the app, as Point does.
                // Dismissing first handed the cursor back to the app, and a hover state (a lit button,
                // a tooltip) was gone before the capture. The overlay is excluded from the capture.
                let image = try await startCrop(crop).value
                overlay.dismiss()
                let id = FileStore.makeID(date: Date())
                switch which {
                case .snap:
                    if !clipboardOnly {
                        try store.writeImage(png: image.png, fileName: Screenshot.fileName(appName: appName, id: id), appName: appName, tag: "snap")
                    }
                    PasteboardWriter.write(png: image.png)
                    let size = "\(MarkdownBuilder.number(image.widthPt))×\(MarkdownBuilder.number(image.heightPt))"
                    finishOneShot(HudText.plain(clipboardOnly ? "Snapped · \(size) · clipboard only" : "Snapped · \(size)"), near: crop, sound: .landed)
                case .text:
                    let lines = try await OCR.text(inPNG: image.png)
                    guard !lines.isEmpty else {
                        finishOneShot(HudText.plain("No text found"), near: crop, sound: .missed)
                        return
                    }
                    PasteboardWriter.write(string: lines.joined(separator: "\n"))
                    finishOneShot(HudText.plain("Copied · \(lines.count) \(lines.count == 1 ? "line" : "lines")"), near: crop, sound: .landed)
                case .point:
                    reset()
                }
            } catch {
                fail(.capturing(error), nearRect: crop, clipboardOnly: clipboardOnly)
            }
        }
    }

    private func finishOneShot(_ text: NSAttributedString, near rect: CGRect, sound: Feedback.Sound) {
        reset()
        toast.show(text, near: rect)
        feedback?.play(sound) // v0.8.1 R60
    }

    /// R6/R7/R8: only Enter writes. Files first, clipboard last.
    private func commit(note: String) {
        guard phase == .noting, let context, let cropTask else { return }
        phase = .writing
        let locked = LockedCapture(
            context: context, crop: cropTask, element: lockedElement, component: componentTask,
            elements: lockedElements, nearby: lockedNearby, neighborLabels: lockedNeighborLabels, corpus: corpusTask,
            targets: lockedTargets, extraCrops: extraCropTasks
        )
        let element = lockedElement
        let targets = lockedTargets
        let anchor = (targets?.last?.element ?? element)?.frame.cgRect ?? SelectionOverlay.fallbackRect(around: clickPoint)
        let signals = ModeClassifier.signals(for: context, myApps: preferences.myApps, userTeamIDs: userTeamIDs)
        let store = FileStore(directory: preferences.captureFolderURL, organization: preferences.organization)
        Task {
            do {
                let now = Date()
                let made = try await CaptureMaker.make(locked, note: note, id: FileStore.makeID(date: now), createdAt: now,
                                                       signals: signals, store: store)
                var webSetup: WebBrowser?
                if let web = made.web {
                    if case .failed(let failure) = web.outcome, failure.needsSetup { webSetup = web.browser }
                    lastWebSource = Diagnostics.WebSource(browser: web.browser.name, result: Self.webSourceResult(web.outcome, browser: web.browser), at: Date())
                }
                let written = made.capture
                let markdown = MarkdownBuilder.build(written)
                PasteboardWriter.write(markdown: markdown, png: made.png)
                lastCapture = (markdown, made.png, NSPasteboard.general.changeCount)
                reset()
                library.reload()
                if let count = targets?.count {
                    toast.show(HudText.plain("Copied · \(count) elements"), near: anchor)
                } else {
                    toast.show(HudText.copied(identifier: element?.identifier), near: anchor)
                }
                feedback?.play(.landed)
                // v0.8.1 R63: with the option on, the hint about fetching over MCP stays unspent.
                if preferences.pastesIntoAgent {
                    await pasteIntoAgent(near: anchor, markdown: markdown, png: made.png)
                } else {
                    showAgentHintIfNeeded()
                }
                if let webSetup { await showWebSourceHintIfNeeded(for: webSetup) }
            } catch {
                fail(.capturing(error), nearRect: anchor)
            }
        }
    }

    /// Esc at any point: nothing on disk, clipboard untouched.
    func cancel() {
        guard phase != .idle else { return }
        toast.hide()
        cropTask?.cancel()
        extraCropTasks.forEach { $0.cancel() }
        reset()
    }

    private func reset() {
        phase = .idle
        action = .point
        clipboardOnlyPreset = false
        overlay.mode = .point
        hoverTask?.cancel()
        hoverTask = nil
        pendingHover = nil
        cropTask = nil
        extraCropTasks = []
        pinned = []
        pinnedContext = nil
        lockedTargets = nil
        lockedElement = nil
        componentTask = nil
        corpusTask?.cancel()
        corpusTask = nil
        lockedElements = nil
        lockedNearby = nil
        lockedNeighborLabels = []
        lastHoverSnapshot = nil
        lastHoverElement = nil
        levels = []
        levelIndex = 0
        snapAtWindow = true
        outlineMoves = OutlineMoves()
        context = nil
        windows = []
        freezing = nil // R119: the images go with the session
        isFrozen = false
        let session = recordingSession
        Task { await reader.forgetRecording(session: session) } // R174: and so does the tree
        overlay.dismiss()
    }

    // MARK: Failure (R9)

    /// R110: Point's crops run at the click. A stuck capture service stops
    /// the session then, while the click is still being read or before the note is typed, instead of at
    /// Enter. Other failures still wait for Enter (R9); a session that ended or moved on is left alone.
    private func watchForStuckCapture() {
        let tasks = [cropTask].compactMap { $0 } + extraCropTasks
        guard let first = tasks.first else { return }
        let anchor = SelectionOverlay.fallbackRect(around: clickPoint)
        Task {
            for task in tasks {
                guard case .failure(let error) = await task.result,
                      case .captureServiceStuck = CaptureError.capturing(error) else { continue }
                // The crops start before the members walk, the drawn frame's walk, and the set's reads
                // (R110), so a stuck failure can land while those still run.
                guard phase == .resolving || phase == .noting, cropTask == first else { return }
                fail(.captureServiceStuck, nearRect: anchor)
                return
            }
        }
    }

    /// `what` names the failure for the log when it is not the session's action (Color's).
    private func fail(_ error: CaptureError, nearRect anchor: CGRect?, clipboardOnly: Bool = false, during what: String? = nil) {
        // R113: what to begin again after a restart, read before reset clears it.
        let failedAction = action
        let sourcePID = context?.frontPID
        // specs/first-run.md R144: why it failed goes to the log and to Diagnostics; the toast stays short.
        let failure = Diagnostics.Failure(what: what ?? failedAction.title, reason: error.reason, at: Date())
        log.error("\(failure.what, privacy: .public) failed: \(failure.reason, privacy: .public)")
        lastFailure = failure
        reset()
        let rect = anchor ?? Self.mainScreenCenterCG()
        if case .captureServiceStuck = error {
            feedback?.play(.missed) // v0.8.1 R60
            offerCaptureRestart(retrying: failedAction, clipboardOnly: clipboardOnly, sourcePID: sourcePID, near: rect)
            return
        }
        toast.show(HudText.plain(error.message), near: rect)
        feedback?.play(.missed) // v0.8.1 R60
        switch error {
        case .noAccessibilityPermission: openSettingsOnce(pane: "Privacy_Accessibility")
        case .noScreenRecordingPermission: openSettingsOnce(pane: "Privacy_ScreenCapture")
        case .noElementUnderCursor, .captureFailed, .captureServiceStuck: break
        }
    }

    /// R111–R113: the alert, the restart, and the same action again once displays are back.
    private func offerCaptureRestart(retrying failed: Action, clipboardOnly: Bool, sourcePID: pid_t?, near rect: CGRect) {
        if restartingCapture {
            toast.show(HudText.plain("Restarting screen capture…"), near: rect, life: 15)
            return
        }
        let alert = NSAlert()
        alert.messageText = "macOS screen capture stopped responding"
        alert.informativeText = "Locant can restart it. Any screen recording or sharing in progress will stop."
        alert.addButton(withTitle: "Restart Screen Capture")
        alert.addButton(withTitle: "Not Now")
        alert.buttons[1].keyEquivalent = "\u{1b}" // Esc chooses Not Now
        // R111: the alert must not sit under the closing overlay; runAlert orders it out first (R251)
        guard overlay.runAlert(alert) == .alertFirstButtonReturn else { return }
        // Outlives the 3 s re-check (R112); taken down as soon as the re-check ends.
        toast.show(HudText.plain("Restarting screen capture…"), near: rect, life: 15)
        restartingCapture = true
        Task {
            let outcome = await CaptureRecovery.restart()
            restartingCapture = false
            toast.hide()
            guard outcome == .recovered else {
                // A session started during the wait cannot succeed while there are no displays.
                if colorSession != nil { endColorPick() } else if phase != .idle { cancel() }
                overlay.finishDismissing()
                inform("Screen capture still isn't responding", detail: "Restart your Mac to fix it.")
                return
            }
            // A capture started during the wait wins; leave it alone.
            guard phase == .idle else { return }
            await returnFocus(to: sourcePID)
            guard phase == .idle else { return }
            toast.show(HudText.plain("Screen capture restarted"), near: rect)
            clipboardOnlyPreset = clipboardOnly
            beginAction(failed)
        }
    }

    /// R113: `ContextCollector.collect` takes the frontmost app as the source, which after the alert
    /// is Locant. Hand focus back to the app the capture began over and wait up to a second for it.
    private func returnFocus(to pid: pid_t?) async {
        guard let pid, pid != ownPID, let app = NSRunningApplication(processIdentifier: pid) else { return }
        _ = app.activate(options: [])
        var waited = 0
        while NSWorkspace.shared.frontmostApplication?.processIdentifier != pid, waited < 20 {
            try? await Task.sleep(for: .milliseconds(50))
            waited += 1
        }
    }

    private func openSettingsOnce(pane: String) {
        guard !openedSettingsPanes.contains(pane) else { return }
        openedSettingsPanes.insert(pane)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") {
            NSWorkspace.shared.open(url)
        }
    }

    private static func mainScreenCenterCG() -> CGRect {
        let frame = NSScreen.main?.frame ?? .zero
        let center = Geometry.cgPoint(fromAppKit: CGPoint(x: frame.midX, y: frame.midY), primaryHeight: SelectionOverlay.currentPrimaryHeight())
        return CGRect(x: center.x, y: center.y, width: 0, height: 0)
    }

    // MARK: Diagnostics (v0.9 R70)

    /// The block Settings › General › Diagnostics puts on the clipboard. Gathers the values;
    /// `Diagnostics.render` makes the text.
    func diagnosticsText() -> String {
        let info = Bundle.main.infoDictionary ?? [:]
        let home = FileManager.default.homeDirectoryForCurrentUser.path(percentEncoded: false)
        let folder = preferences.captureFolderURL
        var count: Int?
        if let names = try? FileManager.default.subpathsOfDirectory(atPath: folder.path(percentEncoded: false)) {
            count = names.filter { $0.hasSuffix(".json") && !$0.split(separator: "/").contains { $0.hasPrefix(".") } }.count
        }
        let values = Diagnostics.Values(
            version: info["CFBundleShortVersionString"] as? String,
            build: info["CFBundleVersion"] as? String,
            macOS: ProcessInfo.processInfo.operatingSystemVersionString,
            architecture: Self.architecture,
            translated: Self.isTranslated,
            displays: NSScreen.screens.map {
                Diagnostics.Display(width: Int($0.frame.width), height: Int($0.frame.height), scale: Int($0.backingScaleFactor))
            },
            accessibility: AccessibilityReader.isTrusted(prompt: false),
            screenRecording: ScreenCapture.hasPermission(),
            appPath: Bundle.main.bundleURL.path(percentEncoded: false),
            pointHotkey: preferences.hotkey.symbol,
            actionHotkeys: Preferences.hotkeyActions.map {
                Diagnostics.ActionHotkey(action: $0, hotkey: preferences.actionHotkeys[$0]?.symbol)
            },
            ballEnabled: preferences.ballEnabled,
            ballAutoHide: preferences.ballAutoHide,
            trackpadTaps: preferences.trackpadTaps,
            sounds: preferences.sounds,
            pastesIntoAgent: preferences.pastesIntoAgent,
            collectsIterations: preferences.collectsIterations,
            retentionDays: preferences.retentionDays,
            captureFolder: folder.path(percentEncoded: false),
            homeDirectory: home,
            organization: preferences.organization.title,
            captureCount: count,
            agents: Agent.allCases.map {
                Diagnostics.AgentLine(name: $0.title, connected: AgentConnector.status($0) != .notConnected)
            },
            checksForUpdates: preferences.checksForUpdates,
            lastUpdateCheck: preferences.lastUpdateCheck,
            lastFailure: lastFailure,
            lastWebSource: lastWebSource
        )
        return Diagnostics.render(values)
    }

    private static var architecture: String {
        #if arch(arm64)
        "arm64"
        #else
        "x86_64"
        #endif
    }

    /// Whether this process runs under Rosetta, which only an Intel build on Apple silicon does.
    private static var isTranslated: Bool {
        var value: Int32 = 0
        var size = MemoryLayout<Int32>.size
        guard sysctlbyname("sysctl.proc_translated", &value, &size, nil, 0) == 0 else { return false }
        return value == 1
    }

    // MARK: Menu actions

    func openCaptureFolder() {
        let folder = preferences.captureFolderURL
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        NSWorkspace.shared.open(folder)
    }
}
