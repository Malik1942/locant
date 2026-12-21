# Locant: What's New, once after an update

**Status:** Spec written Dec 21, 2026. Malik approved the design the same day, from a mockup, and asked for it in 1.5.0.

1.5.0 gives ⌃⌥1, Point's second key until now, to Annotate, and Cut is gone from the ring. Someone who updates finds that out by pressing
the wrong key: the update alert of 1.4.1 is already installed on their Mac and carries no notes, and the CHANGELOG is on GitHub. Locant
says it once, in a small window, the first time the new version opens.

**Scope of this spec:** the window (R232), what 1.5.0's page says (R233), when it shows (R234), what is stored (R235), how to open it
again (R236), the icons and their alignment (R237), and the words elsewhere (R238).

**Out of scope:** notes in the update alert; pictures, video, or steps to click through; anything fetched (the page is in the app); a hint
at the first ⌃⌥1, which would come at the best moment but says nothing about Cut or pasting.

Read `docs/CLAUDE.md`, `specs/first-run.md` (R142, R143), `specs/license-in-app.md` (R224), `specs/settings-cleanup.md` (R91, R98), and
`specs/annotate.md` (R212, R220, R221). Numbered from R232; `specs/annotate.md` uses R231.

This spec replaces one line of `specs/v0.6.md`, whose out-of-scope list names "a changelog window", the first line of
`specs/settings-cleanup.md` R98, Help's top card (R237), and the Help line of `specs/first-run.md` R143, its Before & after row
(R237).

## 1. Requirements

**R232. The window.** A standard window in the idiom of Locant Help: grouped rows, system type, no art, and nothing from the brand
(`docs/brand.md`: only the Library carries it). Title "What's New", as wide as Help (560 pt), as tall as its rows, not resizable.
- One group per version, headed "Locant 1.5.0".
- Each row is Help's row: a symbol, a title, one line under it, and a key on the trailing edge when there is one.
- Under the rows: **All changes** on the leading side, which opens `CHANGELOG.md` at the running version's tag in the browser; **Done**
  (Esc) and **Try Annotate** (Return) on the trailing side. Try Annotate closes the window, then starts Annotate as its key does.
- `Locant --mcp` and the test host never show it.

**R233. 1.5.0's page.**

| Symbol | Title | Line | Key |
|---|---|---|---|
| `plus.bubble` | Annotate | Mark many things as you scroll and switch apps, then copy them all. | ⌃⌥1 |
| `hand.point.up.left` | Point moved | ⌃⌥1 used to open it. Double-tap Control, or click the ball. | ⌃⌃ |
| `person.and.background.dotted` | Cut is gone | Annotate has its place on the ring. The images you saved are kept as before. | |
| `photo.on.rectangle` | Pastes keep the note and the image | In any agent's message box, not only Cursor, Codex, and Grok Bot. | |

- **The keys are the user's own**, read when the window opens, as Help reads them. Point's line says its first key in words
  (`Hotkey.spoken`), and its key column names all of Point's keys (R142).
- **Annotate without a key** (R221: ⌃⌥1 was already theirs for another action) shows no key, and its line gains a second sentence,
  "Hold the ball and release left to start it."
- **Point's row shows only where it is true:** when the user never recorded or cleared Point's second key, and ⌃⌥1 is not theirs for
  another action. Everyone else keeps the keys they had.
- The license is not on the page. R224's question has just said it.

**R234. When it shows.** Once, one second after launch, which is after R224's question and the permission sentences, since both are modal.
- **Only after an update.** A fresh install gets Help and never this page. Help and this page never open in the same launch.
- **A skipped version is not lost:** the window shows the page of every version newer than the last one that ran, up to the running one,
  newest first. A version without a page adds nothing, and when none has one, nothing opens.
- **Never over work:** it waits while a capture, a round of Annotate, a paste, an update being installed, or an alert is under way.
- Going back to an older version shows nothing, and coming forward again shows nothing twice.

**R235. What is stored.** One key, `lastRunVersion`, the newest version whose news this Mac has been shown or had none to show.
- 1.4.1 and earlier never wrote it. Where it is missing, `hintCount("help") > 0` means an older version ran here (R224 decides the same
  way), and every page counts as new. Otherwise the install is fresh.
- It is written when the window opens, or at launch when there is nothing to open, so quitting in the first second loses nothing.
- Nothing leaves the Mac, and Diagnostics does not mention it.

**R236. Opening it again.** Settings › General, the Version row: **What's New** before Check Now. It opens the newest page the running
version has, whatever has been shown. No line goes under the row (R91).

**R237. The icons.** Every symbol on the page is one Locant already uses for the same thing: Annotate's from the ring, Point's from the
menu bar and the ball, Cut's from 1.4.1's ring, and Settings › Captures' for a capture. Same size, weight, and secondary color as Help's.
- **In the middle of the row:** a symbol's center is the row's center, beside the title and the line under it, and so is the key or
  button on the trailing edge (Malik, Dec 21, 2026; a first build that day put both on the title's line). The line under the title
  starts where the title starts.
- The row is one component for Help and this page, so both have it.
- **Help's top card goes:** "Point at anything." and its sentence did nothing and said what the site says; the title bar already reads
  Locant Help, and the page starts at Point (Malik, Dec 21, 2026). Its height is measured again.
- **Help's Before & after row says where to look:** "After the agent's edit, Locant captures the element again. Compare the two.",
  with **Show** trailing, which closes Help and does what the menu's Show before & after does (with none yet, its toast says so). The
  name stays, as the menu and the window are named, until `specs/library.md` R209 makes the row Library (Malik, Dec 21, 2026).

**R238. Words elsewhere.**
- **CHANGELOG** 1.5.0: one bullet. **README**, Updates row: one sentence. **`docs/rc-checklist.md`** step 14: opens it from Settings.
- A release that adds, moves, or removes something a user reaches for adds its page to `Locant/Store/WhatsNew.swift`; a release of fixes
  adds none. The file says so where the pages are listed.
- The site's Settings screenshots are already due for a retake (R230) and get this button with it.

## 2. Files

| File | Change |
|---|---|
| `Locant/Store/WhatsNew.swift` (new) | The pure part: the pages, which are unseen, the changelog's address |
| `Locant/App/WhatsNewView.swift` (new) | The page and its window |
| `Locant/Store/Preferences.swift` | `lastRunVersion`; whether ⌃⌥1 was Point's |
| `Locant/App/AppState.swift` | R234 in `start()`, before Help's hint is counted; `showWhatsNew()`; `tryAnnotate()` |
| `Locant/App/HelpView.swift` | Its row serves both pages, with R237's alignment |
| `Locant/App/SettingsView.swift` | R236 |
| CHANGELOG, README, `docs/rc-checklist.md` | R238 |

No new dependency, permission, target, or network call. No change to captures, sidecars, or the MCP server.

## 3. Tests and verification

Unit tests, no window: which pages are unseen (fresh, from before 1.5.0, one version back, several back, the same version, a downgrade, a
version without a page); the rows for default keys, for a recorded Point key, for a cleared one, and for ⌃⌥1 given to another action; the
changelog's address; the stored key.

By hand, on a Release build started with `-lastRunVersion 1.4.1`: the page opens once after the question; Esc, Done, All changes, and Try
Annotate; Settings › General › What's New; light and dark. Then `defaults` put back as they were.
