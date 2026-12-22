# Locant: three fixes for 1.6.0 (the update panel, the update button, a browser's closed door)

**Status:** Spec written Dec 21, 2026. Malik found all three on the day 1.5.0 shipped and chose the wording and the layout the same
day, from text mockups. They ship with the Library in 1.6.0.

**Scope of this spec:** the update panel's margins (R239), the update button's name (R240), the row of a browser whose door is closed
(R241), and the words elsewhere (R242).

**Out of scope:** what the update check does; any other Settings row; Dia's row, whose door is a launch flag; a button that opens the
browser's menu for the user.

Read `docs/CLAUDE.md`, `specs/in-app-update.md` (R177), `specs/settings-cleanup.md` (R96, item 4 of section 1), `specs/web-source.md`
(R155), and `specs/whats-new.md` (R236). Numbered from R239; `specs/whats-new.md` uses R238.

This spec replaces the words "Check Now" in `specs/in-app-update.md` R177, `specs/settings-cleanup.md` section 1 item 4, and
`specs/whats-new.md` R236, and the door-closed sentence of `specs/web-source.md` R155 for Chrome, Edge, and Brave.

## 1. Requirements

**R239. The update panel keeps its margins.** The panel of R177 ("Downloading Locant 1.6.0…", "Checking Locant 1.6.0…") is 360 pt wide.
The text and the bar run from 20 pt to 340 pt; Cancel ends at 340 pt. Nothing touches either edge.
- Found Dec 21, 2026, during the first real update (1.4.1 to 1.5.0): the text and the bar started at 40 pt and the bar and Cancel ran
  to 360 pt. Cause, reproduced off screen on macOS 26.6.2: a vertical `NSStackView` with `.trailing` alignment ignores its right edge
  inset (20 or 40 gave the same frames), so its fixed 320-pt rows were pushed against the right edge. The panel pins each view with its
  own constraints instead of a stack.

**R240. The update button is "Update".** Settings › General, the Version row reads: Version 1.6.0, **What's New**, **Update**. It does what
Check Now did: asks for the newest version at once, ignoring the daily schedule, and offers it, or says this copy is the newest.
"Check for Updates" is the usual name and was too long for the row; "Check Now" did not say what it checked.

**R241. A browser whose door is closed.** Settings › Captures › Web pages, for a browser whose door is a menu item (Chrome, Edge, Brave),
when its Apple Events JavaScript is off:
- Under the browser's name, a footnote in secondary text: "In Google Chrome, turn on View › Developer › Allow JavaScript from Apple
  Events", with each browser's own name. It wraps; it is never cut.
- On the trailing side, only "Off" in secondary text. No orange mark: the switch is optional, and not having it on is not a problem
  (R96's rule for agents).
- The tooltip stays: the footnote's sentence, then ", so Locant can read the component and source line of what you point at on a local
  page."
- Denied keeps its orange mark and Grant…; Dia keeps Reopen Dia.

**R242. Words elsewhere.** README's Updates row and `docs/rc-checklist.md` step 14 say Update; comments that name Check Now say Update.

## 2. Verification

- Test: the panel's bar runs from 20 pt to 340 pt and Cancel ends at 340 pt, in a 360-pt panel (R239). It fails before the fix.
- Test: a menu door's instruction is "In <name>, turn on <path>" (R241).
- By hand, from a temporary test that renders the real views, in light and dark: the panel while checking, and the Web pages row of a
  closed door beside one that is ready.
- The full suite passes.
