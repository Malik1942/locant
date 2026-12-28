import CoreGraphics
import Foundation
import Observation

/// v0.3 R18: the user's few settings, backed by UserDefaults. Owned by `AppState`; there is no
/// second shared object. A fresh install works with every default.
enum HotkeyModifier: String, CaseIterable, Codable, Sendable {
    case control, option, shift, command, rightCommand

    var title: String {
        switch self {
        case .control: "Double-tap Control"
        case .option: "Double-tap Option"
        case .shift: "Double-tap Shift"
        case .command: "Double-tap Command"
        case .rightCommand: "Double-tap Right Command"
        }
    }

    /// For the menu bar item title.
    var symbol: String {
        switch self {
        case .control: "⌃⌃"
        case .option: "⌥⌥"
        case .shift: "⇧⇧"
        case .command: "⌘⌘"
        case .rightCommand: "right ⌘⌘"
        }
    }

    var glyph: String {
        switch self {
        case .control: "⌃"
        case .option: "⌥"
        case .shift: "⇧"
        case .command: "⌘"
        case .rightCommand: "right ⌘"
        }
    }
}

/// v0.3 R21: how captures are organized on disk. Finder tags are always written; this only adds
/// subfolders for people who think in folders.
enum CaptureOrganization: String, CaseIterable, Codable, Sendable {
    case none, byApp, byProject, byMonth

    var title: String {
        switch self {
        case .none: "One folder"
        case .byApp: "By app"
        case .byProject: "By project"
        case .byMonth: "By month"
        }
    }
}

/// Modifier keys of a chord, AppKit-free so the store stays pure.
struct KeyModifiers: OptionSet, Codable, Sendable, Hashable {
    let rawValue: UInt8
    static let control = KeyModifiers(rawValue: 1)
    static let option = KeyModifiers(rawValue: 2)
    static let shift = KeyModifiers(rawValue: 4)
    static let command = KeyModifiers(rawValue: 8)

    /// In the order macOS prints them: ⌃ ⌥ ⇧ ⌘.
    var symbols: String {
        var s = ""
        if contains(.control) { s += "⌃" }
        if contains(.option) { s += "⌥" }
        if contains(.shift) { s += "⇧" }
        if contains(.command) { s += "⌘" }
        return s
    }
}

/// v0.3: the capture hotkey, recorded by the user. Either a double-tap of one modifier (the v0.1
/// convention) or a key pressed with modifiers.
enum Hotkey: Codable, Equatable, Sendable {
    case doubleTap(HotkeyModifier)
    case chord(keyCode: UInt16, modifiers: KeyModifiers, key: String)

    static let `default` = Hotkey.doubleTap(.control)

    /// "Double-tap ⌃", "⌘⇧D", "F5".
    var title: String {
        switch self {
        case .doubleTap(let modifier): "Double-tap \(modifier.glyph)"
        case .chord(_, let modifiers, let key): modifiers.symbols + key
        }
    }

    /// Short form for the menu bar item: "⌃⌃", "⌘⇧D".
    var symbol: String {
        switch self {
        case .doubleTap(let modifier): modifier.symbol
        case .chord(_, let modifiers, let key): modifiers.symbols + key
        }
    }

    /// As a sentence says it: "Double-tap Control", "Press ⇧⌘D".
    var spoken: String {
        switch self {
        case .doubleTap(let modifier): modifier.title
        case .chord: "Press \(symbol)"
        }
    }

    /// The hotkey as a menu key equivalent, its character in lowercase. A double-tap is its modifier with that modifier's
    /// own sign: the menu draws "⌃⌃" where it draws "⌃⌥1", and no key types a "⌃", so it only shows. The right ⌘, which
    /// would read as either one, and a key without a single character (a function key) have none.
    var keyEquivalent: (character: Character, modifiers: KeyModifiers)? {
        switch self {
        case .doubleTap(.control): ("⌃", .control)
        case .doubleTap(.option): ("⌥", .option)
        case .doubleTap(.shift): ("⇧", .shift)
        case .doubleTap(.command): ("⌘", .command)
        case .doubleTap(.rightCommand): nil
        case .chord(_, let modifiers, let key): key.count == 1 ? key.lowercased().first.map { ($0, modifiers) } : nil
        }
    }

    /// specs/first-run.md R142: Point's keys in the order every place names them, the capture hotkey
    /// and then Point's action hotkey when the user recorded one (⌃⌃ alone by default, specs/annotate.md R221).
    static func pointKeys(capture: Hotkey, action: Hotkey?) -> [Hotkey] {
        guard let action, action != capture else { return [capture] }
        return [capture, action]
    }

    /// R142: keys as a line names them, "⌃⌃ or ⌃⌥1".
    static func names(_ keys: [Hotkey]) -> String {
        keys.map(\.symbol).joined(separator: " or ")
    }

    /// R142: Point's menu item. The first key that can be a key equivalent is shown as one, grey and
    /// right-aligned; the others stay in the title: "Point (⌃⌥1)" beside ⌃⌃.
    static func pointMenuItem(_ keys: [Hotkey]) -> (title: String, keyEquivalent: Hotkey?) {
        let equivalent = keys.first { $0.keyEquivalent != nil }
        let others = keys.filter { $0 != equivalent }
        return (others.isEmpty ? "Point" : "Point (\(names(others)))", equivalent)
    }
}

@Observable
@MainActor
final class Preferences {
    enum Key {
        static let hotkey = "hotkey"
        static let hotkeyModifier = "hotkeyModifier" // v0.3 early builds; migrated on read
        static let captureFolder = "captureFolder"
        static let ballEnabled = "ballEnabled"
        static let ballPosition = "ballPosition"
        static let ballAutoHide = "ballAutoHide"
        static let myApps = "myApps"
        static let organization = "organization"
        static let colorFormat = "colorFormat"
        static let colorSpace = "colorSpace"
        static let retentionDays = "retentionDays"
        static let adjustSelection = "adjustSelection"
        static let actionHotkeys = "actionHotkeys" // v0.3 early builds: only what the user recorded; migrated on read
        static let actionHotkeySettings = "actionHotkeySettings"
        static let hintCounts = "hintCounts" // v0.5 R40
        static let collectsIterations = "collectsIterations" // v0.6 R52
        static let checksForUpdates = "checksForUpdates" // v0.6 R46
        static let lastUpdateCheck = "lastUpdateCheck"
        static let skippedUpdateVersion = "skippedUpdateVersion"
        static let pastesIntoAgent = "pastesIntoAgent" // v0.8.1 R63
        static let completesPaste = "completesPaste" // specs/handoff.md R83
        static let trackpadTaps = "trackpadTaps" // v0.8.1 R61
        static let sounds = "sounds" // v0.8.1 R61
        static let licenseUse = "licenseUse" // specs/license-in-app.md R229
        static let trialStarted = "trialStarted"
        static let lastLicenseReminder = "lastLicenseReminder"
        static let lastRunVersion = "lastRunVersion" // specs/whats-new.md R235
    }

    /// The actions that can carry a hotkey (R29), in menu order. specs/annotate.md R220: Cut is gone.
    static let hotkeyActions = ["point", "annotate", "snap", "text", "color"]

    /// R29: ⌃⌥ and the action's digit. Types nothing on any keyboard layout, macOS assigns nothing
    /// there, and neither do Xcode, Figma, or the window managers. specs/annotate.md R221: ⌃⌥1 is Annotate's, and
    /// Point has ⌃⌃ alone. Nil for Point and for an unknown action.
    static func defaultActionHotkey(_ action: String) -> Hotkey? {
        let digits = ["annotate": 1, "snap": 2, "text": 3, "color": 4]
        let digitKeyCodes: [UInt16] = [18, 19, 20, 21] // ANSI 1 2 3 4
        guard let digit = digits[action] else { return nil }
        return .chord(keyCode: digitKeyCodes[digit - 1], modifiers: [.control, .option], key: String(digit))
    }

    static var defaultActionHotkeys: [String: Hotkey] {
        Dictionary(uniqueKeysWithValues: hotkeyActions.compactMap { action in defaultActionHotkey(action).map { (action, $0) } })
    }

    static let retentionChoices = [7, 30, 90, 0]

    static var defaultCaptureFolder: String { ModeInference.directoryPath(FileStore.defaultDirectory) }

    @ObservationIgnored private let defaults: UserDefaults
    /// Called after the hotkey changes so the monitor can restart.
    @ObservationIgnored var onHotkeyChange: (() -> Void)?
    /// Called after the ball toggle changes so it can show or hide at once.
    @ObservationIgnored var onBallEnabledChange: (() -> Void)?
    /// Called after the auto-hide toggle changes so the ball tucks in or comes out at once.
    @ObservationIgnored var onBallAutoHideChange: (() -> Void)?
    /// Called after any per-action hotkey changes so the monitors can restart.
    @ObservationIgnored var onActionHotkeysChange: (() -> Void)?

    var hotkey: Hotkey {
        didSet {
            if let data = try? JSONEncoder().encode(hotkey) { defaults.set(data, forKey: Key.hotkey) }
            if hotkey != oldValue { onHotkeyChange?() }
        }
    }

    var captureFolder: String {
        didSet { defaults.set(captureFolder, forKey: Key.captureFolder) }
    }

    var ballEnabled: Bool {
        didSet {
            defaults.set(ballEnabled, forKey: Key.ballEnabled)
            if ballEnabled != oldValue { onBallEnabledChange?() }
        }
    }

    /// Idle, the ball tucks into the nearest screen edge, part of it showing.
    var ballAutoHide: Bool {
        didSet {
            defaults.set(ballAutoHide, forKey: Key.ballAutoHide)
            if ballAutoHide != oldValue { onBallAutoHideChange?() }
        }
    }

    /// AppKit screen points; nil until the user moves the ball.
    var ballPosition: CGPoint? {
        didSet {
            if let ballPosition {
                defaults.set([ballPosition.x, ballPosition.y], forKey: Key.ballPosition)
            } else {
                defaults.removeObject(forKey: Key.ballPosition)
            }
        }
    }

    var myApps: [String] {
        didSet { defaults.set(myApps, forKey: Key.myApps) }
    }

    var organization: CaptureOrganization {
        didSet { defaults.set(organization.rawValue, forKey: Key.organization) }
    }

    var colorFormat: ColorFormat {
        didSet { defaults.set(colorFormat.rawValue, forKey: Key.colorFormat) }
    }

    var colorSpace: ColorSpaceChoice {
        didSet { defaults.set(colorSpace.rawValue, forKey: Key.colorSpace) }
    }

    /// Days before images go to the Trash; 0 keeps everything.
    var retentionDays: Int {
        didSet { defaults.set(retentionDays, forKey: Key.retentionDays) }
    }

    /// A dragged region for Snap, Text, or Cut waits with handles until Return.
    var adjustSelection: Bool {
        didSet { defaults.set(adjustSelection, forKey: Key.adjustSelection) }
    }

    /// What the user changed about an action's hotkey: recorded another, or cleared it (`hotkey` nil).
    struct ActionHotkeySetting: Codable, Equatable, Sendable {
        var hotkey: Hotkey?
    }

    /// R29: only departures from the defaults are stored, so a cleared action stays cleared and
    /// an untouched one follows any future default.
    private var actionHotkeySettings: [String: ActionHotkeySetting] {
        didSet {
            if let data = try? JSONEncoder().encode(actionHotkeySettings) { defaults.set(data, forKey: Key.actionHotkeySettings) }
            if actionHotkeySettings != oldValue { onActionHotkeysChange?() }
        }
    }

    /// The assigned hotkey of each action in `hotkeyActions` by name; a cleared action is absent. specs/annotate.md
    /// R221: a default some other key the user recorded already holds is absent too, and a stored Cut key is ignored.
    var actionHotkeys: [String: Hotkey] {
        var result: [String: Hotkey] = [:]
        for action in Self.hotkeyActions {
            if let setting = actionHotkeySettings[action] {
                result[action] = setting.hotkey
            } else if defaultTaken(for: action) == nil {
                result[action] = Self.defaultActionHotkey(action)
            }
        }
        return result
    }

    /// R221: who holds `action`'s default key when the user recorded it elsewhere: "capture" for the capture hotkey,
    /// else the action's name. Nil when the default is free, when `action` has none, or when its own key was recorded.
    func defaultTaken(for action: String) -> String? {
        guard actionHotkeySettings[action] == nil, let key = Self.defaultActionHotkey(action) else { return nil }
        if hotkey == key { return "capture" }
        return Self.hotkeyActions.first { $0 != action && actionHotkeySettings[$0]?.hotkey == key }
    }

    /// specs/whats-new.md R233: ⌃⌥1 was Point's second key until 1.5.0 gave it to Annotate. False when the user had
    /// recorded or cleared that key, or given ⌃⌥1 to something else.
    var pointLostItsDefaultKey: Bool {
        guard actionHotkeySettings["point"] == nil, let key = Self.defaultActionHotkey("annotate"), hotkey != key else { return false }
        return !Self.hotkeyActions.contains { $0 != "annotate" && actionHotkeySettings[$0]?.hotkey == key }
    }

    /// Record `hotkey` for `action`, or clear it with nil. Recording the default forgets the departure.
    func setActionHotkey(_ hotkey: Hotkey?, for action: String) {
        if hotkey == Self.defaultActionHotkey(action) {
            actionHotkeySettings[action] = nil
        } else {
            actionHotkeySettings[action] = ActionHotkeySetting(hotkey: hotkey)
        }
    }

    /// The action already bound to `hotkey`, if any: "capture" for the capture hotkey, else the
    /// action's name. `excluding` is the action being recorded, which may keep its own hotkey.
    func action(using hotkey: Hotkey, excluding: String? = nil) -> String? {
        if excluding != "capture", self.hotkey == hotkey { return "capture" }
        return Self.hotkeyActions.first { $0 != excluding && actionHotkeys[$0] == hotkey }
    }

    /// v0.5 R40: how many times each hint has been shown, by key. The cap is the caller's.
    private var hintCounts: [String: Int] {
        didSet { defaults.set(hintCounts, forKey: Key.hintCounts) }
    }

    func hintCount(_ key: String) -> Int { hintCounts[key] ?? 0 }

    func markHintShown(_ key: String) { hintCounts[key] = hintCount(key) + 1 }

    /// v0.6 R52: after a Point capture in one of the user's apps, capture the element again each
    /// time that app launches or comes forward within a day, when it looks different.
    var collectsIterations: Bool {
        didSet { defaults.set(collectsIterations, forKey: Key.collectsIterations) }
    }

    /// v0.6 R46: the daily release check (R45). Off means Locant opens no socket at all.
    var checksForUpdates: Bool {
        didSet { defaults.set(checksForUpdates, forKey: Key.checksForUpdates) }
    }

    /// v0.8.1 R63: after Return, bring the agent app used last forward and paste the capture there.
    var pastesIntoAgent: Bool {
        didSet { defaults.set(pastesIntoAgent, forKey: Key.pastesIntoAgent) }
    }

    /// specs/handoff.md R83: after the user's ⌘V of a capture in a listed agent, Locant adds the image. No
    /// switch in Settings; a `defaults` key.
    var completesPaste: Bool {
        didSet { defaults.set(completesPaste, forKey: Key.completesPaste) }
    }

    /// v0.8.1 R61: a tap under the finger as the outline moves, the ring opens, the segments pass.
    var trackpadTaps: Bool {
        didSet { defaults.set(trackpadTaps, forKey: Key.trackpadTaps) }
    }

    /// v0.8.1 R61: `landed` when a capture reaches the clipboard, `missed` when nothing did.
    var sounds: Bool {
        didSet { defaults.set(sounds, forKey: Key.sounds) }
    }

    /// When the last check ran, whatever it found; nil until the first.
    var lastUpdateCheck: Date? {
        didSet {
            if let lastUpdateCheck {
                defaults.set(lastUpdateCheck, forKey: Key.lastUpdateCheck)
            } else {
                defaults.removeObject(forKey: Key.lastUpdateCheck)
            }
        }
    }

    /// The version the user chose "Skip This Version" for; the next one asks again.
    var skippedUpdateVersion: String? {
        didSet {
            if let skippedUpdateVersion {
                defaults.set(skippedUpdateVersion, forKey: Key.skippedUpdateVersion)
            } else {
                defaults.removeObject(forKey: Key.skippedUpdateVersion)
            }
        }
    }

    /// specs/license-in-app.md R224: the answer; nil until there is one, and every launch asks until then.
    private(set) var licenseUse: LicenseUse? {
        didSet { defaults.set(licenseUse?.rawValue, forKey: Key.licenseUse) }
    }

    /// R226: when the trial for work began. Written once, so leaving Work and coming back starts no second trial.
    private(set) var trialStarted: Date? {
        didSet { defaults.set(trialStarted, forKey: Key.trialStarted) }
    }

    /// R227: when the trial's end was last said.
    var lastLicenseReminder: Date? {
        didSet { defaults.set(lastLicenseReminder, forKey: Key.lastLicenseReminder) }
    }

    /// specs/whats-new.md R235: the newest version whose news this Mac was shown or had none to show; nil before 1.5.0.
    private(set) var lastRunVersion: AppVersion? {
        didSet { defaults.set(lastRunVersion?.description, forKey: Key.lastRunVersion) }
    }

    /// Going back to an older version keeps the newer one, so updating again repeats nothing.
    func markRun(_ version: AppVersion) {
        if lastRunVersion.map({ $0 < version }) ?? true { lastRunVersion = version }
    }

    /// Stores the answer. The first Work starts the trial.
    func setLicenseUse(_ use: LicenseUse, now: Date = .now) {
        licenseUse = use
        if use == .work, trialStarted == nil { trialStarted = now }
    }

    var captureFolderURL: URL { URL(filePath: captureFolder, directoryHint: .isDirectory) }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Key.hotkey), let stored = try? JSONDecoder().decode(Hotkey.self, from: data) {
            hotkey = stored
        } else if let legacy = defaults.string(forKey: Key.hotkeyModifier).flatMap(HotkeyModifier.init(rawValue:)) {
            hotkey = .doubleTap(legacy)
        } else {
            hotkey = .default
        }
        captureFolder = defaults.string(forKey: Key.captureFolder) ?? Self.defaultCaptureFolder
        ballEnabled = defaults.object(forKey: Key.ballEnabled) as? Bool ?? true
        ballAutoHide = defaults.object(forKey: Key.ballAutoHide) as? Bool ?? true
        if let pair = defaults.array(forKey: Key.ballPosition) as? [Double], pair.count == 2 {
            ballPosition = CGPoint(x: pair[0], y: pair[1])
        } else {
            ballPosition = nil
        }
        myApps = defaults.stringArray(forKey: Key.myApps) ?? []
        organization = defaults.string(forKey: Key.organization).flatMap(CaptureOrganization.init(rawValue:)) ?? .none
        colorFormat = defaults.string(forKey: Key.colorFormat).flatMap(ColorFormat.init(rawValue:)) ?? .hex
        colorSpace = defaults.string(forKey: Key.colorSpace).flatMap(ColorSpaceChoice.init(rawValue:)) ?? .sRGB
        retentionDays = defaults.object(forKey: Key.retentionDays) as? Int ?? 30
        adjustSelection = defaults.object(forKey: Key.adjustSelection) as? Bool ?? true
        hintCounts = defaults.dictionary(forKey: Key.hintCounts) as? [String: Int] ?? [:]
        collectsIterations = defaults.object(forKey: Key.collectsIterations) as? Bool ?? true
        checksForUpdates = defaults.object(forKey: Key.checksForUpdates) as? Bool ?? true
        pastesIntoAgent = defaults.object(forKey: Key.pastesIntoAgent) as? Bool ?? false
        completesPaste = defaults.object(forKey: Key.completesPaste) as? Bool ?? true
        trackpadTaps = defaults.object(forKey: Key.trackpadTaps) as? Bool ?? true
        sounds = defaults.object(forKey: Key.sounds) as? Bool ?? true
        lastUpdateCheck = defaults.object(forKey: Key.lastUpdateCheck) as? Date
        skippedUpdateVersion = defaults.string(forKey: Key.skippedUpdateVersion)
        licenseUse = defaults.string(forKey: Key.licenseUse).flatMap(LicenseUse.init(rawValue:))
        trialStarted = defaults.object(forKey: Key.trialStarted) as? Date
        lastLicenseReminder = defaults.object(forKey: Key.lastLicenseReminder) as? Date
        lastRunVersion = defaults.string(forKey: Key.lastRunVersion).flatMap(AppVersion.init)
        if let data = defaults.data(forKey: Key.actionHotkeySettings), let stored = try? JSONDecoder().decode([String: ActionHotkeySetting].self, from: data) {
            actionHotkeySettings = stored
        } else if let data = defaults.data(forKey: Key.actionHotkeys), let legacy = try? JSONDecoder().decode([String: Hotkey].self, from: data) {
            actionHotkeySettings = legacy.mapValues { ActionHotkeySetting(hotkey: $0) }
        } else {
            actionHotkeySettings = [:]
        }
    }
}
