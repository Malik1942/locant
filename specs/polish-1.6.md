# Locant: 1.6.0's smaller changes (the update panel, the update button, a browser's closed door, What's New, alerts, reading captures)

**Status:** Ships in 1.6.0 (Dec 30, 2026). Spec written Dec 21, 2026. Malik found all three on the day 1.5.0 shipped and chose the wording and the layout the same
day, from text mockups. They ship with the Library in 1.6.0. R256 was added Dec 23, 2026, after timing the Library's open on Dec 22;
Malik approved it the same day.

**Scope of this spec:** the update panel's margins (R239), the update button's name (R240), the row of a browser whose door is closed
(R241), the words elsewhere (R242), 1.6.0's What's New page (R243), alerts over a closing overlay (R251), and reading the capture
folder in order (R256).

**Out of scope:** what the update check does; any other Settings row; Dia's row, whose door is a launch flag; a button that opens the
browser's menu for the user; keeping the capture folder between reads (R53 still reads it on every call).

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

**R243. 1.6.0's What's New page.** A page in the form of `specs/whats-new.md` R233, newest first, so someone updating from 1.4.1
sees 1.6.0's page above 1.5.0's. Malik approved the words Dec 21, 2026.

| Symbol | Title | Line | Key |
|---|---|---|---|
| `square.stack` | Library | Every version of what you point at, by day. In the menu bar, where Before & after was. | |
| `hand.point.up.left` | Point again, get a version | Point at the same element after a change, and it joins the earlier ones. | |

The default button is **Open Library** (Return): it closes the window, then opens the Library as the menu does. `square.stack` is
Help's symbol for the Library, and `hand.point.up.left` Point's (R237).

**R251. No alert over a closing overlay.** Every alert Locant's app state shows runs through the overlay: it orders out at once the
panels it is still fading (`finishDismissing`, `specs/capture-recovery.md` R111), activates Locant, and runs the alert. Before, the
update offer (`specs/in-app-update.md` R175), the browser download after an install that failed (R181), and the plain notices (up to
date, GitHub out of reach, screen capture still not responding) ran without it. One that opened within the 140 ms fade after a session
ended blocked the deferred orderOut, as the Oct 21 alert did: the invisible panels, above every window and the Dock, took every click
until the alert was answered. Found by reading the code on Dec 21, 2026, after Malik reported clicks that did nothing; the logs showed
that report was not Locant (every click reached Claude's window), and no one has met this one in use. The license reminder (R227)
already ordered the panels out before `LicensePrompt`'s own alert and still does. Numbered after the site's R244–R250.

**R256. The capture folder is read in order without a formatter per comparison.** `CaptureIndex` (`specs/v0.7.1.md` R53) gives
the captures newest first: `createdAt`, ties broken by id. It read each date inside the sort's comparison with a new
`ISO8601DateFormatter`, two for every comparison: about 3,350 formatters for Malik's 141 sidecars, 0.25 s of every read, and it
grows faster than the folder does. Every MCP read goes through it (`latest_capture`, `get_capture`, and `resolve_capture` once,
`list_captures` twice), and so do the Library's index and the captures R203 looks for. Each date is now read once, with one
formatter, before the sort. The order is the same, and nothing else about R53 changes: the folder is still read on every call.
Found Dec 22, 2026, while timing the Library's open (`specs/library.md` R257): reading the sidecars took 0.26 s, 0.255 s of it
the formatters; with each date read once, the same order took 5 ms. After the fix, reading the 141 sidecars took 0.016 s (0.09 s
the first time, before the files were in memory), and the Library's whole index 0.07–0.10 s, from 0.32–0.39 s. Numbered after
`specs/library.md` R255.

## 2. Verification

- Test: the panel's bar runs from 20 pt to 340 pt and Cancel ends at 340 pt, in a 360-pt panel (R239). It fails before the fix.
- Test: a menu door's instruction is "In <name>, turn on <path>" (R241).
- Test: 1.6.0's page has the two rows, their symbols, no keys, and Open Library; it comes before 1.5.0's (R243).
- By hand, from a temporary test that renders the real views, in light and dark: the panel while checking, and the Web pages row of a
  closed door beside one that is ready.
- Test: the app state runs no alert of its own; each goes through the overlay (R251). It reads the source, since showing a real
  overlay and alert in a test would cover the screen of whoever runs it. It fails before the fix, with the four alerts it finds.
- Test: the captures come newest first, ties broken by id, and each one's date is read once (R256). It fails before the fix, with
  6,172 reads for 200 captures.
- The full suite passes.
