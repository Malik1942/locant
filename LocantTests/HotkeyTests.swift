import AppKit
import XCTest
@testable import Locant

/// The monitor's pure event handling (no tap, no monitors are started) and the conflict check.
@MainActor
final class HotkeyTests: XCTestCase {
    private func monitor(_ bindings: [HotkeyMonitor.Binding]) -> HotkeyMonitor {
        HotkeyMonitor(bindings: bindings)
    }

    // MARK: Double-tap

    func testDoubleTapFiresInsideTheWindow() {
        var fired = 0
        let m = monitor([.init(.doubleTap(.control)) { fired += 1 }])
        m.handleFlags([.control], keyCode: 59, timestamp: 1.00)
        m.handleFlags([], keyCode: 59, timestamp: 1.05)
        m.handleFlags([.control], keyCode: 59, timestamp: 1.20)
        XCTAssertEqual(fired, 1)
        m.handleFlags([], keyCode: 59, timestamp: 1.25)
        m.handleFlags([.control], keyCode: 59, timestamp: 1.30)
        XCTAssertEqual(fired, 1, "the third press starts a new pair")
    }

    func testDoubleTapTooSlowOrWrongModifierDoesNotFire() {
        var fired = 0
        let m = monitor([.init(.doubleTap(.control)) { fired += 1 }])
        m.handleFlags([.control], keyCode: 59, timestamp: 1.0)
        m.handleFlags([], keyCode: 59, timestamp: 1.1)
        m.handleFlags([.control], keyCode: 59, timestamp: 1.0 + HotkeyMonitor.window + 0.01)
        XCTAssertEqual(fired, 0)
        m.handleFlags([], keyCode: 59, timestamp: 2.0)
        m.handleFlags([.option], keyCode: 58, timestamp: 2.1)
        m.handleFlags([], keyCode: 58, timestamp: 2.2)
        m.handleFlags([.option], keyCode: 58, timestamp: 2.3)
        XCTAssertEqual(fired, 0, "double-tap Option is not bound")
    }

    func testKeyBetweenTapsEndsThePair() {
        var fired = 0
        let m = monitor([.init(.doubleTap(.control)) { fired += 1 }])
        // ⌃A then ⌃E in a terminal: two Control presses inside the window, a key between them.
        m.handleFlags([.control], keyCode: 59, timestamp: 1.00)
        XCTAssertFalse(m.handleKey([.control], keyCode: 0), "⌃A is nobody's chord")
        m.handleFlags([], keyCode: 59, timestamp: 1.10)
        m.handleFlags([.control], keyCode: 59, timestamp: 1.20)
        XCTAssertEqual(fired, 0, "the first press was a shortcut's modifier, not a tap")
        XCTAssertFalse(m.handleKey([.control], keyCode: 14))
        m.handleFlags([], keyCode: 59, timestamp: 1.25)
        // Two bare presses after the shortcuts still fire.
        m.handleFlags([.control], keyCode: 59, timestamp: 1.30)
        m.handleFlags([], keyCode: 59, timestamp: 1.35)
        m.handleFlags([.control], keyCode: 59, timestamp: 1.45)
        XCTAssertEqual(fired, 1)
    }

    func testDoubleTapWithAnotherModifierHeldIsAChord() {
        var fired = 0
        let m = monitor([.init(.doubleTap(.control)) { fired += 1 }])
        m.handleFlags([.command], keyCode: 55, timestamp: 1.0)
        m.handleFlags([.command, .control], keyCode: 59, timestamp: 1.1)
        m.handleFlags([.command], keyCode: 59, timestamp: 1.2)
        m.handleFlags([.command, .control], keyCode: 59, timestamp: 1.3)
        XCTAssertEqual(fired, 0)
    }

    func testRightCommandTellsTheKeysApart() {
        var any = 0, right = 0
        let m = monitor([.init(.doubleTap(.command)) { any += 1 }, .init(.doubleTap(.rightCommand)) { right += 1 }])
        m.handleFlags([.command], keyCode: 55, timestamp: 1.0)
        m.handleFlags([], keyCode: 55, timestamp: 1.1)
        m.handleFlags([.command], keyCode: 55, timestamp: 1.2)
        XCTAssertEqual(any, 1)
        XCTAssertEqual(right, 0, "left Command is not the right key")
        m.handleFlags([], keyCode: 54, timestamp: 2.0)
        m.handleFlags([.command], keyCode: 54, timestamp: 2.1)
        m.handleFlags([], keyCode: 54, timestamp: 2.2)
        m.handleFlags([.command], keyCode: 54, timestamp: 2.3)
        XCTAssertEqual(any, 2)
        XCTAssertEqual(right, 1)
    }

    // MARK: Chord

    func testChordFiresOnlyItsBindingAndIsSwallowed() {
        var snap = 0, text = 0
        let m = monitor([
            .init(Preferences.defaultActionHotkey("snap")!) { snap += 1 },
            .init(Preferences.defaultActionHotkey("text")!) { text += 1 },
        ])
        XCTAssertTrue(m.handleKey([.control, .option], keyCode: 19))
        XCTAssertEqual(snap, 1)
        XCTAssertEqual(text, 0)
        XCTAssertFalse(m.handleKey([.control, .option, .shift], keyCode: 19), "extra modifier is a different chord")
        XCTAssertFalse(m.handleKey([.option], keyCode: 19), "⌥2 alone types ™ and is left alone")
        XCTAssertFalse(m.handleKey([.control, .option], keyCode: 18), "⌃⌥1 is not bound here")
        XCTAssertEqual(snap, 1)
    }

    func testHeldChordFiresOnceButStaysSwallowed() {
        var fired = 0
        let m = monitor([.init(Preferences.defaultActionHotkey("color")!) { fired += 1 }])
        XCTAssertTrue(m.handleKey([.control, .option], keyCode: 21))
        XCTAssertTrue(m.handleKey([.control, .option], keyCode: 21, isRepeat: true))
        XCTAssertTrue(m.handleKey([.control, .option], keyCode: 21, isRepeat: true))
        XCTAssertEqual(fired, 1)
    }

    func testTapEventRoutesByKind() {
        var fired = 0
        let m = monitor([.init(Preferences.defaultActionHotkey("annotate")!) { fired += 1 }])
        let down = KeyEventTap.KeyEvent(kind: .keyDown, keyCode: 18, flags: [.control, .option], isRepeat: false, timestamp: 1)
        XCTAssertTrue(m.handle(down))
        let flags = KeyEventTap.KeyEvent(kind: .flagsChanged, keyCode: 59, flags: [.control], isRepeat: false, timestamp: 1)
        XCTAssertFalse(m.handle(flags), "a modifier press is never swallowed")
        XCTAssertEqual(fired, 1)
    }

    func testCapsLockAndFnAreIgnoredInChords() {
        XCTAssertEqual(KeyModifiers([.control, .option, .capsLock, .function]), [.control, .option])
    }

    // MARK: Conflicts

    func testCarbonModifiersConvert() {
        XCTAssertEqual(KeyModifiers(carbon: 256), [.command])
        XCTAssertEqual(KeyModifiers(carbon: 768), [.command, .shift])
        XCTAssertEqual(KeyModifiers(carbon: 6144), [.control, .option])
        XCTAssertEqual(KeyModifiers(carbon: 4864), [.control, .shift, .command])
        XCTAssertEqual(KeyModifiers(carbon: 0), [])
    }

    func testSystemShortcutMatchIsExact() {
        let screenshot = SystemShortcut(keyCode: 21, modifiers: [.command, .shift]) // ⇧⌘4
        let list = [screenshot, SystemShortcut(keyCode: 49, modifiers: [.command])]
        XCTAssertTrue(HotkeyConflicts.matchesSystem(keyCode: 21, modifiers: [.command, .shift], in: list))
        XCTAssertFalse(HotkeyConflicts.matchesSystem(keyCode: 21, modifiers: [.control, .option], in: list), "⌃⌥4 is not ⇧⌘4")
        XCTAssertFalse(HotkeyConflicts.matchesSystem(keyCode: 21, modifiers: [.command, .shift, .control], in: list))
    }

    func testDefaultsAreNotSystemShortcutsOnThisMac() {
        let system = HotkeyConflicts.systemShortcuts()
        XCTAssertFalse(system.isEmpty, "macOS reports its shortcut list")
        for action in Preferences.hotkeyActions {
            guard let key = Preferences.defaultActionHotkey(action) else { continue }
            guard case .chord(let code, let modifiers, _) = key else { return XCTFail() }
            XCTAssertFalse(HotkeyConflicts.matchesSystem(keyCode: code, modifiers: modifiers, in: system), "\(action) default clashes with macOS")
        }
    }

    func testCheckReportsLocantClashFirst() {
        let p = Preferences(defaults: isolatedDefaults())
        let snap = Preferences.defaultActionHotkey("snap")!
        XCTAssertEqual(HotkeyConflicts.check(snap, for: "text", in: p).first, .locant(action: "snap"))
        XCTAssertEqual(HotkeyConflicts.check(snap, for: "snap", in: p), [])
        XCTAssertEqual(HotkeyConflicts.check(.doubleTap(.control), for: "point", in: p).first, .locant(action: "capture"))
        XCTAssertEqual(HotkeyConflict.locant(action: "snap").message, "Already used for Snap.")
        XCTAssertEqual(HotkeyConflict.locant(action: "capture").message, "Already used for Point.")
        XCTAssertEqual(HotkeyConflict.system.message, "Also a macOS shortcut; Locant takes it first.")
    }

    // MARK: Recorder (R93)

    private func press(_ keyCode: UInt16, _ modifiers: KeyModifiers = [], _ characters: String? = nil, canClear: Bool = true) -> HotkeyRecorder.Press {
        HotkeyRecorder.press(keyCode: keyCode, modifiers: modifiers, characters: characters, canClear: canClear)
    }

    func testRecorderEscCancels() {
        XCTAssertEqual(press(53), .cancel)
        XCTAssertEqual(press(53, [.command]), .cancel)
    }

    func testRecorderDeleteAloneClearsWhenTheHotkeyMayBeEmpty() {
        XCTAssertEqual(press(51), .clear, "⌫")
        XCTAssertEqual(press(117), .clear, "⌦")
    }

    func testRecorderDeleteAloneNeedsAModifierWhenTheHotkeyMustStay() {
        XCTAssertEqual(press(51, canClear: false), .needsModifier)
        XCTAssertEqual(press(117, canClear: false), .needsModifier)
    }

    func testRecorderDeleteWithModifiersIsAChord() {
        XCTAssertEqual(press(51, [.control, .option]), .record(.chord(keyCode: 51, modifiers: [.control, .option], key: "⌫")))
    }

    func testRecorderBareKeyNeedsAModifierAndAFunctionKeyDoesNot() {
        XCTAssertEqual(press(0, [], "a"), .needsModifier)
        XCTAssertEqual(press(96), .record(.chord(keyCode: 96, modifiers: [], key: "F5")))
    }

    func testRecorderChordTakesTheKeyInCapitals() {
        XCTAssertEqual(press(2, [.command, .shift], "d"), .record(.chord(keyCode: 2, modifiers: [.command, .shift], key: "D")))
    }

    func testRecorderKeyWithNoNameIsIgnored() {
        XCTAssertEqual(press(0, [.command], ""), .ignore)
    }

    // MARK: Point's keys (specs/first-run.md R142)

    private let controlTwice = Hotkey.doubleTap(.control)
    private let pointChord = Hotkey.chord(keyCode: 18, modifiers: [.control, .option], key: "1")
    private let commandShiftD = Hotkey.chord(keyCode: 2, modifiers: [.command, .shift], key: "D")

    func testPointKeysAreTheCaptureHotkeyThenPointsOwn() {
        XCTAssertNil(Preferences.defaultActionHotkey("point"), "specs/annotate.md R221: ⌃⌥1 is Annotate's now")
        XCTAssertEqual(Preferences.defaultActionHotkey("annotate"), pointChord)
        XCTAssertEqual(Hotkey.pointKeys(capture: controlTwice, action: pointChord), [controlTwice, pointChord])
        XCTAssertEqual(Hotkey.pointKeys(capture: controlTwice, action: nil), [controlTwice], "a cleared action drops out")
        XCTAssertEqual(Hotkey.names([controlTwice, pointChord]), "⌃⌃ or ⌃⌥1")
    }

    /// R142: a double-tap is drawn where every other key is, at the right of the menu, not in Point's title.
    func testADoubleTapIsAKeyEquivalentToo() {
        let item = Hotkey.pointMenuItem([controlTwice])
        XCTAssertEqual(item.title, "Point")
        XCTAssertEqual(item.keyEquivalent, controlTwice)
        for (modifier, symbol, flags) in [(HotkeyModifier.control, Character("⌃"), KeyModifiers.control), (.option, "⌥", .option), (.shift, "⇧", .shift), (.command, "⌘", .command)] {
            let equivalent = Hotkey.doubleTap(modifier).keyEquivalent
            XCTAssertEqual(equivalent?.character, symbol)
            XCTAssertEqual(equivalent?.modifiers, flags)
        }
    }

    func testRightCommandStaysInTheTitle() {
        let item = Hotkey.pointMenuItem([.doubleTap(.rightCommand)])
        XCTAssertEqual(item.title, "Point (right ⌘⌘)", "⌘⌘ at the right would name the left key too")
        XCTAssertNil(item.keyEquivalent)
    }

    func testOfTwoKeysTheCaptureHotkeyIsTheKeyEquivalent() {
        let both = Hotkey.pointMenuItem([controlTwice, pointChord])
        XCTAssertEqual(both.title, "Point (⌃⌥1)")
        XCTAssertEqual(both.keyEquivalent, controlTwice)
        let chords = Hotkey.pointMenuItem([commandShiftD, pointChord])
        XCTAssertEqual(chords.title, "Point (⌃⌥1)")
        XCTAssertEqual(chords.keyEquivalent, commandShiftD)
        XCTAssertEqual(Hotkey.pointMenuItem([commandShiftD]).title, "Point", "a chord alone needs no title")
    }

    func testAFunctionKeyStaysInTheTitle() {
        let f5 = Hotkey.chord(keyCode: 96, modifiers: [], key: "F5")
        XCTAssertNil(f5.keyEquivalent)
        let item = Hotkey.pointMenuItem([f5, pointChord])
        XCTAssertEqual(item.title, "Point (F5)")
        XCTAssertEqual(item.keyEquivalent, pointChord)
    }

    func testAKeyEquivalentIsTheCharacterInLowercaseWithTheModifiers() {
        XCTAssertEqual(commandShiftD.keyEquivalent?.character, "d")
        XCTAssertEqual(commandShiftD.keyEquivalent?.modifiers, [.command, .shift])
    }

    func testSpokenSaysTheHotkeyInWords() {
        XCTAssertEqual(controlTwice.spoken, "Double-tap Control")
        XCTAssertEqual(commandShiftD.spoken, "Press ⇧⌘D")
    }
}
