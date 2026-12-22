import XCTest
@testable import Locant

final class AgentPasteTests: XCTestCase {
    // 1: exact bundle ids; a shared word is not enough. Grok Bot joined in specs/handoff.md R83.
    func testTheAgentAppsByExactBundleId() {
        XCTAssertTrue(AgentPaste.isAgent(bundleId: "com.anthropic.claudefordesktop"))
        XCTAssertTrue(AgentPaste.isAgent(bundleId: "com.todesktop.230313mzl4w4u92"))
        XCTAssertTrue(AgentPaste.isAgent(bundleId: "com.openai.codex"))
        XCTAssertTrue(AgentPaste.isAgent(bundleId: "com.anysphere.sand"))
        XCTAssertTrue(AgentPaste.isAgent(bundleId: "com.google.antigravity"))
        for other in [
            "com.openai.chat", "com.steipete.codexbar", "com.anthropic.claude-code",
            "com.anthropic.claude-code-url-handler", "com.anthropic.claudefordesktop.helper",
            "com.openai.codex.helper", "com.apple.Terminal",
        ] {
            XCTAssertFalse(AgentPaste.isAgent(bundleId: other), other)
        }
        XCTAssertFalse(AgentPaste.isAgent(bundleId: nil))
    }

    // 2: the label names the app at once and the window when it is known.
    func testLabelNamesTheAppThenTheWindow() {
        XCTAssertEqual(AgentPaste.label(appName: nil, windowTitle: "x"), .init(lead: "→ no agent yet", title: nil))
        XCTAssertEqual(AgentPaste.label(appName: "Cursor", windowTitle: nil), .init(lead: "→ Cursor", title: nil))
        XCTAssertEqual(AgentPaste.label(appName: "Cursor", windowTitle: "   "), .init(lead: "→ Cursor", title: nil))
        XCTAssertEqual(AgentPaste.label(appName: "ChatGPT", windowTitle: " Deixis — v0.9 "), .init(lead: "→ ChatGPT", title: "Deixis — v0.9"))
    }

    // 3: the toast speaks only when nothing was pasted.
    func testToastExplainsOnlyAMissedPaste() {
        XCTAssertNil(AgentPaste.toastText(.pasted, appName: "Cursor"))
        XCTAssertNil(AgentPaste.toastText(.superseded, appName: "Cursor"))
        XCTAssertEqual(AgentPaste.toastText(.noAgent, appName: nil), "Copied · no agent yet")
        XCTAssertEqual(AgentPaste.toastText(.didNotComeForward, appName: "Cursor"), "Copied · Cursor didn't come forward")
        XCTAssertEqual(AgentPaste.toastText(.didNotComeForward, appName: nil), "Copied · the agent didn't come forward")
        XCTAssertEqual(AgentPaste.toastText(.noPermission, appName: "Cursor"), "Copied · pasting needs Accessibility")
        XCTAssertEqual(AgentPaste.toastText(.notTaken, appName: "Cursor"), "Copied · Cursor didn't take the paste")
        XCTAssertEqual(AgentPaste.toastText(.notTaken, appName: nil), "Copied · the agent didn't take the paste")
        XCTAssertEqual(AgentPaste.toastText(.noMessageBox, appName: "Cursor"), "Copied · no message box in Cursor")
    }

    // 4: Locant's own posted keys are known by their marker, and nothing else is.
    func testOwnEventsAreKnownByTheirMarker() {
        XCTAssertTrue(AgentPaste.isOwnEvent(userData: AgentPaste.eventMarker))
        XCTAssertFalse(AgentPaste.isOwnEvent(userData: 0))
        XCTAssertFalse(AgentPaste.isOwnEvent(userData: AgentPaste.eventMarker + 1))
    }

    // 5: R80, the text first, then the image.
    func testTheTextGoesFirst() {
        XCTAssertEqual(AgentPaste.steps, [.text, .image])
    }

    // 7: R82, a code editor is Monaco's input or sits within four levels of a monaco-editor.
    func testCodeEditorIsMonacos() {
        XCTAssertTrue(AgentPaste.isCodeEditor(classes: ["native-edit-context"], ancestorClasses: []))
        XCTAssertTrue(AgentPaste.isCodeEditor(classes: ["inputarea", "monaco-mouse-cursor-text"], ancestorClasses: []))
        XCTAssertTrue(AgentPaste.isCodeEditor(classes: [], ancestorClasses: [["overflow-guard"], ["monaco-editor", "no-user-select"]]))
        XCTAssertFalse(AgentPaste.isCodeEditor(classes: [], ancestorClasses: [["a"], ["b"], ["c"], ["d"], ["monaco-editor"]]))
        XCTAssertFalse(AgentPaste.isCodeEditor(
            classes: ["tiptap", "ProseMirror", "ui-prompt-input-editor__input"],
            ancestorClasses: [["ui-prompt-input-editor__content"], ["ui-prompt-input-editor"], ["monaco-workbench"]]
        ))
        XCTAssertFalse(AgentPaste.isCodeEditor(classes: ["inputarea"], ancestorClasses: []))
        XCTAssertFalse(AgentPaste.isCodeEditor(classes: [], ancestorClasses: []))
    }

    // 8: R82, focus already in a message box stays; otherwise the lowest box that is not code.
    func testMessageBoxIsTheFocusedOneOrTheLowest() {
        let box = AgentPaste.EditableArea(isFocused: false, isCodeEditor: false, bottom: 900)
        let lowerBox = AgentPaste.EditableArea(isFocused: false, isCodeEditor: false, bottom: 1040)
        let code = AgentPaste.EditableArea(isFocused: true, isCodeEditor: true, bottom: 1200)
        var focusedBox = box
        focusedBox.isFocused = true
        XCTAssertEqual(AgentPaste.messageBox(in: [lowerBox, focusedBox]), .focused)
        XCTAssertEqual(AgentPaste.messageBox(in: [code, box]), .focus(1))
        XCTAssertEqual(AgentPaste.messageBox(in: [box, code, lowerBox]), .focus(2))
        XCTAssertEqual(AgentPaste.messageBox(in: [code]), .onlyCodeEditor)
        XCTAssertEqual(AgentPaste.messageBox(in: []), .unknown)
    }

    // 9: R82, when focus could not be moved and code holds it, a ⌘V would land in code.
    func testNoPasteWhenCodeKeepsTheFocus() {
        let code = AgentPaste.EditableArea(isFocused: true, isCodeEditor: true, bottom: 1200)
        let box = AgentPaste.EditableArea(isFocused: false, isCodeEditor: false, bottom: 900)
        XCTAssertTrue(AgentPaste.canPaste(focusTook: true, areas: [code, box]))
        XCTAssertFalse(AgentPaste.canPaste(focusTook: false, areas: [code, box]))
        XCTAssertTrue(AgentPaste.canPaste(focusTook: false, areas: [box]))
    }

    /// R83: a focused element as read on this Mac on Dec 16, 2026; the default is a tiptap message box.
    private func focus(
        role: String = "AXTextArea", isSettable: Bool = true, width: Double = 600, height: Double = 40,
        classes: [String] = ["tiptap", "ProseMirror"], ancestorClasses: [[String]] = []
    ) -> AgentPaste.Focus {
        .init(role: role, isSettable: isSettable, width: width, height: height, classes: classes, ancestorClasses: ancestorClasses)
    }

    // 10: R83, only a plain ⌘V with the capture still on the clipboard, while idle.
    func testOnlyAPasteOfTheCaptureIsCompleted() {
        func completes(
            enabled: Bool = true, plainCommandV: Bool = true, isRepeat: Bool = false, frontmost: String? = "com.meta.endo",
            clipboard: Int = 7, capture: Int? = 7, idle: Bool = true, inFlight: Bool = false
        ) -> (completes: Bool, askedForFocus: Bool) {
            var asked = false
            let result = AgentPaste.completesPaste(
                enabled: enabled, plainCommandV: plainCommandV, isRepeat: isRepeat, frontmost: frontmost,
                clipboardCount: clipboard, captureCount: capture, idle: idle, inFlight: inFlight
            ) {
                asked = true
                return focus()
            }
            return (result, asked)
        }
        XCTAssertTrue(completes().completes)
        // The focus is asked for last: an ordinary ⌘V never waits for another app's answer.
        for refused in [
            completes(frontmost: nil), completes(enabled: false), completes(plainCommandV: false), // ⌘⇧V, or another key
            completes(isRepeat: true), completes(clipboard: 8), // something else was copied since
            completes(capture: nil), completes(idle: false), completes(inFlight: true),
        ] {
            XCTAssertFalse(refused.completes)
            XCTAssertFalse(refused.askedForFocus)
        }
    }

    // 11: R83, any app whose caret is in a message box; an agent without asking, since a tree still
    // being built must not cost it the text; never a terminal or a native code editor.
    func testWhereAPasteIsCompleted() {
        func completes(_ bundleId: String, focus: AgentPaste.Focus?) -> Bool {
            AgentPaste.completesPaste(
                enabled: true, plainCommandV: true, isRepeat: false, frontmost: bundleId,
                clipboardCount: 7, captureCount: 7, idle: true, inFlight: false
            ) { focus }
        }
        for app in ["com.google.GeminiMacOS", "com.meta.endo", "com.openai.chat", "com.google.Chrome", "com.apple.Notes", "com.example.next-agent"] {
            XCTAssertTrue(completes(app, focus: focus()), app)
            XCTAssertFalse(completes(app, focus: nil), app) // unread: the app's own paste
            XCTAssertFalse(completes(app, focus: focus(role: "AXGroup")), app)
        }
        for agent in AgentPaste.bundleIds {
            XCTAssertTrue(completes(agent, focus: nil), agent)
        }
        for other in [
            "com.apple.Terminal", "com.googlecode.iterm2", "com.mitchellh.ghostty", "com.cmuxterm.app", "dev.warp.Warp-Stable",
            "net.kovidgoyal.kitty", "org.alacritty", "com.github.wez.wezterm", "com.apple.dt.Xcode", "com.jetbrains.intellij",
        ] {
            XCTAssertFalse(completes(other, focus: focus(classes: [])), other)
        }
    }

    // 12: R83, what counts as a message box. The sizes and roles are the ones read on Dec 16, 2026.
    func testAMessageBoxIsAVisibleTextArea() {
        XCTAssertTrue(AgentPaste.isMessageBox(focus()))
        XCTAssertTrue(AgentPaste.isMessageBox(focus(width: 841, height: 38, classes: ["ql-editor", "ql-blank"]))) // Slack
        XCTAssertTrue(AgentPaste.isMessageBox(focus(width: 491, height: 592, classes: []))) // Notes
        XCTAssertTrue(AgentPaste.isMessageBox(focus(role: "AXWebArea", width: 543, height: 465, classes: []))) // Mail, a new message
        XCTAssertFalse(AgentPaste.isMessageBox(focus(role: "AXWebArea", isSettable: false, width: 963, height: 184, classes: []))) // Mail, reading
        XCTAssertFalse(AgentPaste.isMessageBox(focus(role: "AXTextField")))
        XCTAssertFalse(AgentPaste.isMessageBox(focus(role: "AXComboBox", width: 776, height: 21, classes: ["input__dViuc"]))) // Slack, To:
        XCTAssertFalse(AgentPaste.isMessageBox(focus(role: "AXGroup", width: 1, height: 1, classes: ["focus-target"]))) // Figma's canvas
        XCTAssertFalse(AgentPaste.isMessageBox(focus(width: 1, height: 1, classes: []))) // a canvas's hidden text area
        XCTAssertFalse(AgentPaste.isMessageBox(focus(classes: ["xterm-helper-textarea"])))
        XCTAssertFalse(AgentPaste.isMessageBox(focus(classes: ["inputarea", "monaco-mouse-cursor-text"])))
        XCTAssertFalse(AgentPaste.isMessageBox(focus(classes: [], ancestorClasses: [["monaco-editor"]])))
        XCTAssertFalse(AgentPaste.isMessageBox(focus(classes: ["cm-content", "cm-lineWrapping"])))
    }
}
