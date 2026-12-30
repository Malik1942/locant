# Locant: Annotate

**Status:** Ships in 1.5.0 (Dec 21, 2026); Malik approved Annotate as built on Dec 20. Spec written Dec 17, 2026; Revision 2 approved by Malik the same day. Dec 18: being built on the local branch
`am/annotate` (not pushed). Committed: the composed-text fix (9ec816b), the sheet (R217), the round's rules, the tracker's
rules, the round's text and `round` key (R218, R219), Point's save shared with marks, and the round in the app from the menu
bar (e99f6c1), 598 tests passing. Dec 18, 2:15 to 2:32: run by driven input in the scratch build on a test page in Chrome; marks, notes on numbers, reopening a note, the double-click, Open, Esc and ⌃⌥1, the list, Clear and Undo, and Copy from the key and the bar all worked, and the sidecars carry the round. The sheet is not yet pasted into agents (section 5, step 1): the tool refused Edit › Paste. Later on Dec 18: the hover label moves off a mark's number (c8b1eb3, R213), a web button's words are the button in Point and Annotate (95acda0, R231), and step 4 is in (Cut removed, ⌃⌥1 and the ring's left segment start Annotate, Point keeps ⌃⌃; README, PRD, brand, RC checklist, CHANGELOG), 609 tests passing. Then: Annotate's hover has Point's shapes and text lines from a live sample (56548d2, R213), and R219's MCP part is in with the manifest, the skill, README, and CHANGELOG (613 tests passing; the built server returned the Dec 18 run's two marks as one round). Not yet run by hand since the morning run: the hover label, the button's words, ⌃⌥1 and the ring from Settings' keys, shapes in a SwiftUI app. Dec 19: a hand test in the Debug build showed the hover outline 1.3 to 3 s behind the pointer. Found: for every element hovered on a plain page, the shape lookup filled 60% of the window (1,987,921 samples of a 2200×1506 Chrome capture) before it knew the page behind the element was the background: 36 to 40 ms a step at Release speed, 1.1 to 1.2 s at Debug speed, in Point as well. Fixed in `ShapeFinder.grow` (87c49c0, 5c1566f): the fill takes a row at a time, after looking up and down a few columns, and knows a background that crosses the window either way from its first rows: 0.07 to 0.16 ms a step at Release speed and 5 to 9 ms at Debug speed on the same capture, with the same answers at 5,796 points of it, at 5,796 of it turned a quarter turn, and on 400 random screens (616 tests passing). A background that neither a row nor a column crosses, such as a page beside a sidebar and under a toolbar, still fills 60%, now in 9 ms at Release speed and about 300 ms at Debug speed. Run in the app the same day, Release and Debug, with posted moves and the screen read frame by frame: a hover step is about 10 ms in Release (shapes about 1 ms), and the outline starts 30 to 44 ms after a move reaches Annotate (Point: 27 to 42 ms), 80 ms in Debug. Found there: about three moves in ten never reached `hover()`, because macOS sends them to Locant's own click-through panel and a global monitor is told only of other apps' events; a lone lost move left the outline behind until the next sample, up to a second. Fixed in 77c4d95: moves come by the event tap that already takes clicks and keys, and are always passed on. After it, 497 of 500 posted moves reach `hover()` (353 before) and 20 of 20 lone jumps have the outline on the target within 130 ms (14 of 20 before); 618 tests. Not tried with a hand on a mouse. Decided with Malik the same day: a mode that
marks many things one by one, on the live screen, across scrolling and pages; ⌃⌥1 starts it; it takes Cut's place on the
ball's ring, and Cut leaves Locant; ⌘↩ finishes and copies everything.
**Revision 1:** Dec 17, 2026, after Malik read the first draft: no pausing. Pressing ⌃⌥1 to use the page and again to mark was a
step nobody should have to learn. A click marks; **Open**, outside the note field, or a double-click, uses the page (R223).
Malik's reservation, kept here: it still feels somewhat limited. Look at it again once it can be used.
**Revision 2:** Dec 17, 2026, after Malik tried the prototype and found five problems, all fixed in prototype v2: the hover
outline lagged and blinked (R213); a second outline flashed at a click (R213); one outline ran past the screen (R213, R215);
the note field's hint stayed under composed pinyin (R214, a bug in Point too, fixed in the app); and old marks stayed after Esc
with no way to see their notes or remove them all (R215, R216). Malik agreed that Esc keeps the marks and Clear removes them.
**Proposed here, for this review:** where Open sits (R223); the bar, its list, Clear, and Undo (R216); the note on the number
(R215); one sheet of numbered pictures on the clipboard (R217); the keys that move (R221); and the kill criterion in section 0.
**Scope of this spec:** the mode and its keys (R210 to R212), marking and using the page (R213 to R215, R223), the bar (R216), what is copied (R217,
R218), what is saved and what MCP returns (R219), Cut leaving (R220), the hotkeys (R221), and the words (R222).
**Out of scope:** arrows, shapes, or drawing on a picture (the PRD's "Not an annotation editor" stands; the note and the element are
the annotation); Shift sets inside a round; opening an old round again; sharing a round with another person; sending anything
in an agent; any change to what Point does after it opens; the Library's view of a round (`specs/library.md`).
**Read first:** `specs/frozen-screen.md` (R119 to R123), `specs/handoff.md` (R80 to R83), `specs/first-run.md` (R142),
`specs/settings-cleanup.md` (R93, R97, R98), `specs/v0.3-actions.md` (R26, R27, R29).

**What it overrides:**

| Before | Now |
|---|---|
| v0.3 R26, PRD P1.8: Cut | R220: removed |
| v0.3 R27, PRD P1.11: the ring's left segment is Cut | R212: Annotate |
| v0.3 R29: ⌃⌥1 to ⌃⌥5 are Point, Snap, Text, Color, Cut | R221: ⌃⌥1 to ⌃⌥4 are Annotate, Snap, Text, Color |
| first-run R142: Point's keys are ⌃⌃ and ⌃⌥1 | R221: ⌃⌃ |
| settings-cleanup R93, R97, R98: the rows and menu items | R221, R212, R222 |
| v0.7.1 R54: `latest_capture` returns one capture | R219: the whole round when the newest capture is in one |

## 0. Why

- **Point is one thing at a time.** Each mark needs the hotkey, the click, the note, and a paste. Of Malik's 65 captures of
  apps Malik builds (Sep 15 to Dec 11), 56 fell in sittings of two or more, up to 10 in one (some are tests).
- **Point cannot leave the screen it froze.** A frozen picture has no scrolling and no next page, so a review of a page
  longer than the window, or of two pages, is several sessions.
- **The marker and the maker can be two people.** A mentor, a peer, or a PM marks; the person who builds pastes the round
  into their own agent.

**Measured on Dec 17, on this Mac:**

| Question | Result |
|---|---|
| Can a click be taken while the page stays live? | Yes. Under a click-through panel with an event tap, a click made a mark and the link did not open; with the tap letting it by, the link opened; the wheel scrolled the page either way. One small test page made for this (WebKit) |
| Can a double-click use the page while a click marks? | Yes, on the same page and a native button. The second click, let by as a plain click, opened the link once, selected no text, put the caret in a field, and pressed the button once |
| Does a mark stay on its element while scrolling? | Yes in SwiftUI scroll views, AppKit tables, Chrome, and Device Hub. A SwiftUI `List` drops rows far off screen; they are found again by text |
| After another page, Back, or a reload in Chrome? | The elements are gone. Found again by text in 5 to 33 ms |
| Cost of one position read | About 0.05 ms in a Mac app, 2.7 ms in Device Hub |
| Does the hover outline keep up? (prototype v2) | Median 17 ms between draws (v1: 42 ms). Blank 0 to 1% of a sweep in Claude, Grok Bot, and Finder (v1: up to 26%) |
| A second outline at a click? (prototype v2) | 12 clicks each in Claude, Grok Bot, and Finder: none before a mark (v1: 10 to 35). One in Finder came after a click that found nothing |
| An element taller than its window? (prototype v2) | A link 2057 pt tall in a 412 pt window: v1 drew all of it, v2 the 291 pt inside the window |

Not measured: a double-click in Chrome, Electron, and Device Hub; Safari, Electron apps, Figma, pages with many elements of one name. They are in section 6.

**Proposed kill criterion (Malik's to set):** four weeks after the release with Annotate, if Malik's own folder has fewer than
5 rounds of three or more marks made on real work, Annotate goes and ⌃⌥1 is Point's again.

## 1. The mode

**R210. A round.** A round is the marks made between starting Annotate and finishing it. The screen is live, never frozen and never
dimmed. A click marks what is under it. Scrolling, right clicks, and every key not named in R211 go to the app, so ⌘R, ⌘[, and
Page Down work as usual.

There is one round at a time. It lives until it is finished or closed, across apps, pages, windows, displays, and Spaces.

**Leaving and coming back.** Esc leaves: every click and key goes to the app, as if Locant were not there, and the marks, their
numbers, and the bar stay. ⌃⌥1 or **Continue** on the bar comes back. Nobody is told to do this; it is for what a double-click
cannot do (R223). Leaving never removes a mark, so a stray Esc loses nothing. Removing them is Clear on the bar (R216).

**R211. The keys.**

| Key | While marking | While a note is open |
|---|---|---|
| ↩ | goes to the app | save the mark, keep marking |
| ⌘↩ | finish and copy | save the mark, finish and copy |
| Esc | leave; with no marks, end the round | close the note: a new mark is dropped, an old one keeps its text |
| ⌃⌥1 | leave, as Esc | save the mark when it has text, then leave |
| ⌥ | the outline steps to the parent, as in Point | types as usual |

- After leaving, only ⌃⌥1 is Locant's. ⌘↩ goes to the app, since it sends in many apps, and Locant never sends.
- ⌃⌥1 stands for whatever key Annotate has (R221).
- With an input method composing, ⌘↩ and ⌃⌥1 keep what is typed so far. ↩ and Esc belong to the input method first, as today.
- Starting Point, Snap, Text, or Color while marking leaves the round first. The round stays.
- Considered and dropped, for using the page: a pause key (a step to learn), holding Space (works, but one more key), ⇧ click (adds
  to the set in Point), ⌘ click (a new tab in browsers). For starting: a double-click on the ball (the first click already opens
  Point).

**R212. Where it starts.** The same three places as any action:
1. **⌃⌥1.**
2. **The ring:** hold the ball, release left, where Cut was. Symbol `plus.bubble`, title "Annotate". (Dec 19: `text.bubble`
   looked like Text's `text.viewfinder`, and "Annotate  ⌃⌥1" on one line ran past the rim, so on the ring every hotkey now
   stands under its name.) A click on the ball is still
   Point.
3. **The menu bar menu:** "Annotate" right under "Point". One in, one out: the menu keeps its length.

While a round is open, all three do what ⌃⌥1 does. If Accessibility or Screen Recording is missing, Annotate
fails as Point does (R9), before any round starts.

## 2. Marking

**R213. A click is a mark.** Hovering outlines the element with Point's outline, label, ⌥ steps, shapes, and text lines, and it must
feel no slower than Point's:
- **It keeps up.** A new read starts as soon as the last one is drawn, with no fixed wait between them (the prototype waited 10 ms).
- **It does not blink.** Over a gap between two elements, the outline stays where it is for 150 ms, then glides to the next one with
  `motion.hover`. Only when nothing is found for 150 ms does it go.
- **It stays in the window.** An outline, the hover's or a mark's, is drawn only inside the element's window. An element taller or
  wider than its window, such as a link around a whole page, shows the part inside, and the label, the number, and the note field are
  placed against that part.
- **It holds still at a click.** From the click until the mark shows, no other outline is drawn, even if the mouse moves.
- **Its label leaves the numbers clear.** Where the label's usual side would cover a mark's number and the other side would not,
  it goes on the other side (Dec 18 run: "button · #count" covered "2 shorter text" below it). Where both would, the usual side.

Then, in this order:
1. **The picture.** It is taken at the click, before the note field opens, with Point's crop and padding and without Locant's own
   windows. What the app shows on hover is in it, since the app still has the mouse.
2. **The check.** The element's frame is read again once the picture is in. If it moved, the picture is taken again, up to two
   more times. If it still moves, there is no mark, and the toast says "Still moving. Click when it stops." A wrong picture is
   worse than none.
3. **The note field** opens on it (R214).

- **A drag** marks a drawn frame, with the elements in it (R11 to R13).
- **A click on an element that already has a mark** opens that mark. One element, one note.
- **A click elsewhere while a note is open** saves it when it has text and starts the next mark. When it has none, the mark
  moves to the new element: the first click was a slip.
- Clicks on Locant's own windows (the bar, its list, the note field, the ball, Settings) are never marks.
- The menu bar and the Dock are marked like anything else. A double-click uses them too.

**R231. The words of a button are the button, in Point too.** In the Dec 18 run, a click on Save in Chrome marked the text node
inside `button#save` (30 × 18), so the outline hugged the word and looked like a miss, though the text named the button
(`Inside: button · #save`, R171). Point did the same since 1.0: both take the deepest element under the pointer. Decided by Malik
the same day, for both modes: a web text node (`AXStaticText` with no DOM id or class of its own) whose parent is a button or a
link, and which lies inside it (within 1 pt), is not a rung. The ladder starts at the button or link, with its own id and
classes, and goes up from there as it does from any element; the text's siblings, read for the row and the cluster (R128,
R132), are not the button's, so those rungs are not offered from it.
- Only the direct parent, and only a button or a link. Text in a card or a paragraph (`group#intro` in the run) stays a rung,
  since the text may be what the note is about.
- A text node with an id or class of its own stays, and so does any text in a native app: this rule is for web pages and
  Electron renderers.
- Under ⌥ nothing goes below the button: the word alone is not a step.

**R223. Open: using the page.** Two ways, and the visible one teaches the other.

1. **Open**, a button that shows with the note field when what was clicked can be pressed: a link, a button, a tab, a menu item, a
   checkbox, a text field, or anything else whose accessibility element, or the one around it, offers the press action. Plain text
   and pictures do not show it.
2. **A double-click** anywhere: two clicks within the system's double-click time and 5 pt. The second click reaches the app as one
   plain click, so a link opens once and no word is selected.

Both close the note field and drop the mark just made if nothing was typed. With text, Open saves the mark first. On a mark that
exists, both leave the mark as it is.

**Where Open sits.** Outside the note field, on the element's own side:

```
 [1] [Open ↗]                          the number and Open, on the element
 ┌───────────┐
 │   About   │                         the outline
 └───────────┘
 [ What should change?        ✕  ↩ ]   the note
```

- Open acts on the element and the field is for the note, so each has its own side. Open is in the number's row, `space.s` after
  it. When the field flips above an element near the bottom of the screen, the row goes below the element.
- It is a `label.bg` pill, like the number: "Open" in `label.sans`, `arrow.up.right` in the secondary color. ↩ stays the only blue
  control, because writing the note is what people came for.
- On hover: "Open (Double-click)". It comes and goes with the field, with `motion.reveal`, so a quick double-click barely shows it.
- VoiceOver: "Open, button", after the note field.
- Rejected on Dec 17: inside the field (Malik). Drawn at real sizes and rejected: under the field (far from the element, and it
  stacks three rows), and beside the field (no room at the right edge of a window, so it would change sides).

**What it cannot do:** drag a slider, reorder by dragging, hold, or a real double-click (a file in Finder). For those, leave with Esc
and come back with ⌃⌥1.

**R214. The note field** is Point's, with the same keys (⇧↩ for a new line). Two differences:
- It never shows Paste into your agent's target; that belongs to the end of the round.
- On a mark that exists, it opens with the note, the text selected, and **Remove** in the number's row, after Open. Remove moves
  the mark's files to the Trash and the numbers after it close up.

A mark may have an empty note, as in Point.

**Composed text.** The hint "What should change?" leaves with the first letter an input method composes, not once a word is chosen,
and the field grows with the letters being composed. AppKit says nothing of the text changing while it is composed, so the hint sat
under the pinyin. This is Point's field, so the fix is Point's too: `NoteTextView` in `SelectionOverlay.swift`, with three tests in
`NoteFieldTests.swift`. Committed as 9ec816b; it can ship in 1.5.0 on its own.

**R215. The numbers.** Each mark shows the numbered badge and outline a Shift set has today (`setPinned`), with its note after the
number, so a look at the page says what each mark asks:

```
 [2  these two should line up]
```

- The note is one line of up to 32 characters (31 and "…" past that), in `label.sans` after the number in `label.mono`.
- When that wider badge would cover another mark or its number, it shows the number only. The list has the note either way (R216).
- The mark whose note is open shows only its number, since the field shows the text. A mark with no note shows only its number.

They let clicks through and follow the element:
- **While it moves, nothing is shown.** The numbers hide at the first scroll event or changed frame, and return when two reads 200
  ms apart agree. Chrome updates positions about every 155 ms while it scrolls, so a number drawn during a scroll would trail.
- **Off screen is hidden.** So is a frame clamped to the edge of the scroll area (a height or width of 0 or 1), an element wholly
  outside its window, and an element whose window is closed, minimized, or behind another window at that spot.
- **The size it was marked at.** When no element under the click has the outlined frame (Point outlined a group drawn as one shape),
  the element under the click is held for tracking, and the outline moves with it and keeps the size it was marked at. It never
  takes the held element's size.
- **Another page is hidden.** A mark belongs to the page it was made on: the URL in a browser, the window elsewhere. When that page
  is back, the element is found again by accessibility identifier, DOM id, or exact text with the same role.
  Chrome keeps the page you left alive for Back, and its elements go on answering with their old URL and frames. Such a page is in
  no window (its `AXWindow` is missing), and that, not the URL alone, decides whether it shows (prototype, Dec 17, 2026).
- **No guessing.** With no match, or more than one, the mark has no number on screen. Nothing nearby stands in (as R204).

Only the number on screen can be lost. The picture, the note, and the element were saved when the mark was made (R219), and the
bar counts every mark.

**R216. The bar.** One small pill on the HUD material (`label.bg`, as the toast), bottom center of the display where the round
started, `space.l` above the Dock. What it holds follows the round:

| Round | Left to right |
|---|---|
| No marks yet | dot · "Click to mark, double-click to open" · ✕ |
| Marking | dot · "3 marks ⌃" · **Copy ⌘↩** · **Clear** |
| Away, after Esc | "3 marks ⌃" · **Continue** · **Copy** · **Clear** |
| Just cleared | "Cleared 3 marks" · **Undo** |

- The dot is in the accent color and says marking is on. It goes while away.
- ⌘↩ is inside Copy, after the word, in the secondary color, and hidden while away, because it would not work then.
- Each action is a capsule 23 pt tall, 4 pt inside the bar and 2 pt from the next, so a click anywhere on it counts, with a wash
  under the pointer. Copy is filled. Symbols (the chevron, ⌘↩, ✕) stand on the words' cap-height midline. The dot sits at the
  center of the bar's rounded end. (Dec 19, after Malik tried it: only the words took a click, Copy was 34 × 15 pt in a 31 pt
  bar and a click beside it dragged the bar; ⌘↩ stood alone between Copy and Clear and read as Undo; the gaps were 6 to 14 pt
  and the chevron sat on the baseline.)
- Tooltips: "Show every mark", "Copy all (⌘Return)", "Remove every mark", "Mark again (⌃⌥1)", "Bring the marks back", "Close".
- ✕ shows only when there are no marks and no Undo, and ends the round. With marks, a round ends by Copy or by Clear, so it never
  ends with marks left where nobody can see them. (Dec 20: beside Undo, ✕ came under the pointer where Clear had been, as the bar
  narrows around its middle, so a second click ended the round and sent the marks to the Trash with no Undo.)
- An action takes a single click: the second click of a double-click does nothing, because the bar changes under the pointer
  after a click (Dec 20: after Undo, Copy stood where Undo was, so a double-click on Undo copied and ended the round).

It can be dragged anywhere, since it may cover something to be marked, and it starts at the bottom center again next time. It
never takes key focus and never appears in a picture.

**The list.** The count, with its chevron, opens a list `space.m` above the bar, and closes it. One row per mark, in order: the
number in `label.mono`, the picture at 48 × 32, the note (or "No note" in the tertiary color), and under it the app and window, with
"Not on screen · " first when its number is hidden (R215). Six rows show; more scroll.
- **A row** opens that mark's note on its element, and comes back from away. When the mark is not on screen, Locant brings its app
  forward, asks the element to scroll into view (`AXScrollToVisible`), and waits up to 1.5 s. If it still is not shown, the toast
  says "That mark is on another page: Portfolio", with the window's title, and nothing else happens. Locant never goes to a page by
  itself.
- **✕ on a row** removes that mark, as Remove does (R214). Removing the last one is Clear.

**Clear** removes every mark from the screen and the list and closes an open note without saving it. "Cleared 3 marks · Undo" stays
for 6 s, and Undo brings the marks back with their numbers and notes. No alert: Undo is the safety. When the 6 s are over:
- the marks' files go to the Trash, as with Remove. Quitting before then keeps them.
- while marking, the bar goes back to "Click to mark". While away, the round ends.

**The hint** (R40, three times), when a round starts: "Click to mark · Double-click to open · ⌘↩ copies all". The first showing on a
Mac where Point's own hint has been shown before, so ⌃⌥1 may be a habit, says first: "⌃⌥1 is Annotate now. Point is ⌃⌃."

## 3. What comes out

**R217. Finish.** ⌘↩ or Copy writes one clipboard item with two halves, as Return does in Point (R8):
- **The text** of every mark (R218).
- **The sheet:** one PNG with every mark's picture, each with its number at its top left, outside the picture, in order, on the light
  ground of `docs/brand.md` (`#F5F5F7`). Pictures keep their captured size; past a limit all shrink together. The limit comes from step 1
  in section 5. The sheet is only on the clipboard: each mark's own picture is a file, and the text names it.

One image is what the hand-off knows (R80 to R83). So a round lands whole in a message box on the user's ⌘V exactly as a capture
does, and Paste into your agent works with it, with no change there. Locant never sends.

- **One mark** copies exactly what Point would have copied: its own text and its own picture, no sheet.
- The toast says "Copied · 5 marks". The sound is `landed`.
- If the sheet cannot be made, the text is still copied and the toast says "Copied the text only". If writing fails, the round stays open.

**R218. The text.**

```
## Locant annotations (3 marks, fix)
App: Dia (company.thebrowser.dia) · Window: Portfolio
URL: http://localhost:5173/
Captured: 2026-12-17 16:20

### 1
Note: make this a bit bigger
Image: /Users/…/Pictures/Locant/locant-dia-20261217-162011-k3f9.png
link "About" · #nav-about
In source: src/Nav.tsx:24
Frame: …
Path: …

### 2
URL: http://localhost:5173/work
Note: these two should line up
…
```

- The note comes first in each mark. Here the list of requests is the point.
- App, Window, URL, and the Project line with its advice are in the heading block for the first mark. A later mark repeats only
  what differs from the mark before it.
- The element lines are Point's (`elementLines`), including "In source", frames with their elements, and text read from the picture
  when nothing has an identifier.
- The mode is in the heading when every mark has the same one, else in each mark's: "### 2 (reference)".

**R219. Files and MCP.** Each mark is an ordinary capture: its own PNG and sidecar, written when the note is saved, so quitting or
a crash loses at most the open note. One new optional key in the schema, which stays version 1:

```json
"round": { "id": "20261217-162011-k3f9", "order": 3 }
```

- `id` is the first mark's capture id and stays the same if that mark is removed. `order` only grows. The number people see is the
  mark's place among those left.
- `createdAt` is the time of the click.
- A round of one mark keeps the key. Older versions of Locant ignore it.
- **`latest_capture`:** when the newest capture is in a round, the result is R218's text for the whole round, each mark with its
  capture id, finished or not. `include_image` returns each mark's picture. The sidecar block is left out, since `get_capture` has it.
- **`get_capture`** returns one mark, as today. **`list_captures`** adds "round 20261217-162011-k3f9, mark 2 of 5" to the line.
  **`resolve_capture`** takes one id, as today: the marks of a round are done one at a time.
- The server's instructions and these descriptions say "one or several" where they say one.
- Retention, pins, organization, and Finder tags apply to each mark as to any capture. Recapture keeps watching the newest capture,
  so today it would watch the last mark only; `specs/library.md` R203 is what changes that.

**R253. A mark has its page.** A mark's capture gets its page's address from the element clicked, as Point's does: the window's
accessibility gives no address, so `ContextCollector` leaves it empty, and Point fills it from the element's page (v0.8). The mode
rule for local pages reads it (a mark on `localhost` is fix), R218's text shows it, R166's dev-server fallback needs it, and
`specs/library.md` R203 looks only at fix captures. Fixed in 1.6.0. In 1.5.0 every mark was written without it: on a local page a
mark was a reference capture, with no URL line and never a version. Found Dec 21, 2026, in the real-screen walk of the Library:
three marks on a page served from 127.0.0.1 came out reference, with no address, beside a Point capture of the same page that was
fix with its address. Malik's own six marks of Dec 19, in Claude, have none; his 66 Point captures there all have one.

**R258. A changed note changes the note.** With R253 a mark on a local page can get versions, and be marked done by an agent, while
its round is still there to come back to. Changing its note (R214) wrote the capture over its sidecar as it was when the mark was
first saved: the versions left the Library, their pictures stayed in the folder with nothing pointing to them, and the capture was
open again. The note alone now goes into the sidecar as it is on disk. A sidecar that has gone to the Trash since is not written
again. Remove and Clear take the mark's versions to the Trash with its other files. Found Dec 27, 2026, by reading the code.

**R259. A mark has its place in its row.** Point records where an element stands among the siblings that look like it
(`specs/source-hints.md` R167); a mark did not. Its text had no Position line, a look again could not choose among alike rows
(`specs/library.md` R204), and two unnamed rows drawn by one source line joined as one element (R201). A mark now takes its place
the way Point does, with the same limit: only siblings under one parent count, so a button inside each row, the only one in its
row, has no place, in a mark or in Point. Found Dec 27, 2026, by reading the code.

## 4. Cut leaves, and the keys move

**R220. Cut is removed,** not hidden: the action, its ring segment, menu item, hotkey, hint, Help row, overlay mode, and
`Modules/Cutout.swift`. Nothing else uses them. `locant-cut-*` files already in the folder stay under the same retention.

Why: in the 30 days to Dec 17, Malik's folder has 300 Snap files and no Cut file. That is one Mac, and a clipboard-only Cut leaves no
file. Whether others use it is not known, since Locant has no telemetry, so the release notes say it plainly and first.

**R221. The hotkeys.**

| Action | Default |
|---|---|
| Point | ⌃⌃ |
| Annotate | ⌃⌥1 |
| Snap | ⌃⌥2 |
| Text | ⌃⌥3 |
| Color | ⌃⌥4 |

- **Point's second key** has no default now. Someone who recorded their own keeps it. Settings shows the second recorder on Point's
  row only when such a key exists, so the row says one thing for everyone else. Every place that names Point's keys (R142) follows
  by itself, since they all read the same list.
- **A key the user recorded wins.** If ⌃⌥1 is already theirs for another action, Annotate starts with no key, and Settings › Hotkeys
  shows "None" with the clash line under the row.
- **A stored Cut key** is ignored and its setting left alone. ⌃⌥5 goes to the app in front.

**R222. Words elsewhere.**
- **Settings › Hotkeys:** Point, Annotate, Snap, Text, Color.
- **Help:** a row after Point's: Annotate, "Mark many things, then copy them all." Cut's row goes; "⌃⌃ or ⌃⌥1" becomes "⌃⌃".
- **README:** Use step 1, the actions list, the Hotkeys and ball rows, Troubleshooting ("⌃⌥1 to 4"), the file map, and a short
  Annotate section. `docs/PRD.md`: P1.8, P1.11, and the amendments list. `docs/brand.md`: the glyph row. `docs/rc-checklist.md`.
  `packaging/mcp/manifest.json` and `plugins/locant/skills/locant/SKILL.md`: rounds.
- **CHANGELOG:** Annotate; Cut removed; ⌃⌥1 moved.
- **The site** (its ring, the Cut card, the demo) is a separate change that goes out with the release, not before it.

## 5. Files and order of work

- **New:** `Locant/Annotate/AnnotateSession.swift` (the round, clicks, and leaving), `MarkTracker.swift` (R215),
  `AnnotateBar.swift` (R216: the bar, its list, Clear, and Undo), `MarkSheet.swift` (R217), and tests for all four.
- **Changed:** `AppState.swift`, `SelectionOverlay.swift` (a click-through panel with Point's drawing; `NoteTextView` is already there), `BallPressTap.swift` (its tap,
  made usable by both), `HotkeyMonitor.swift` (⌘↩ and Esc during a round), `Ring.swift`, `Preferences.swift`, `LocantApp.swift`,
  `SettingsView.swift`, `HelpView.swift`, `MarkdownBuilder.swift`, `Capture.swift`, `schema/capture.schema.json`, `MCPServer.swift`,
  `CaptureIndex.swift`, and R222's documents.
- **Removed:** `Modules/Cutout.swift`.

`commit(note:)` in `AppState` builds a capture from the fields of the one open session. That part becomes a function that takes
values, so Point and a mark build captures the same way and a new mark can start while the last is still being written.

No new dependency, permission, target, or network call.

Each step is a green build and its own commit or two:
0. **The composed-text fix** (R214), built and tested on Dec 17: its own commit, whatever happens to the rest.
1. **The sheet, tried first:** a hand-made sheet of 3, 6, and 12 pictures pasted into the agents of `specs/handoff.md`, nothing sent
   without Malik, then one question each about a number. This sets R217's limit. If agents misread the sheet, stop and tell Malik.
   Dec 18 stand-in, before the agents: a model read the 12-picture sheet at 768, 1024, and full width and answered 8 questions about
   numbers and notes correctly at every width. The paste into each agent is still to do, when the Mac is free.
2. **Rounds without polish:** R210 to R214, R223, R217 to R219. Open and the double-click are tried first in Chrome, an Electron app, and
   Device Hub; where Open cannot press the element, it clicks the point that was marked.
3. **Numbers and the bar:** R215, R216, with the list, Clear, and Undo.
4. **Cut and the keys:** R220 to R222.

## 6. Tests and verification

**Unit tests:** every cell of R211's table; numbers after a removal; R213's three click rules and its hover rules on recorded reads (the 150 ms hold, nothing drawn while a click settles, clipping to
the window); R223's double-click (time, distance, with and without text) and which elements show Open; R215's rules on recorded frames (moving,
clamped, gone, two matches, the marked size); R215's note on the number (32 characters, covering another mark); R216's bar in each of
its four states, Clear and Undo before and after 6 s, a row's ✕ on the last mark, and files going to the Trash only after 6 s; R218's text for one app, two pages, two apps, and mixed modes; one mark equals Point's payload byte for
byte; old sidecars and `round` decode; `latest_capture` on a round, on a single capture, and on a round with a mark removed; R221 for a
fresh Mac, a recorded Point key, a recorded ⌃⌥1, and a stored Cut key.
R253: a mark's context takes its page's address from the clicked element, keeps the window's when the element has none, and a mark
on a local page is then fix.
R258: a changed note keeps the versions and the resolved flag the sidecar has gained, brings back no sidecar that is gone, and a
removed mark's files include its versions. R259: a mark on the third of three alike rows says so, and one alone has no place.

**On the Mac, by hand.** Tell Malik before a run that takes the mouse.
1. **A page longer than the window, and a second page,** in Chrome and Dia: five marks, scroll, follow a link with Open, mark again, follow one with a double-click, go back with ⌘[, finish. The numbers return to the right elements and the payload is in order.
2. **The same** in Safari, an Electron app, Figma, a SwiftUI app, and the Simulator in Device Hub. Whatever does not track is written
   down here, not hidden.
3. **Repeated names:** a list with ten equal buttons. No number on a wrong one.
4. **The picture** at a click during a scroll, an animation, and an open hover menu.
5. **The hand-off:** ⌘V of a round in every agent of `specs/handoff.md`, nothing sent, every draft cleared.
6. **Keys:** ⌘↩ after leaving, in a chat app, reaches the app (in an empty box). A password field, where macOS hides keys from Locant:
   the bar still finishes the round.
7. **Chinese input** in the note field: the hint leaves with the first composed letter, ↩ confirms the word, ⌘↩ finishes.
8. **Hover against Point:** the same sweep over Claude, Grok Bot, and Finder in both. Time between draws and time with no outline are no
   worse than Point's, and no outline shows between a click and its mark.
9. **The list:** a mark scrolled out of view comes back from its row; a mark on another page gives the toast and moves nothing.
10. **Cost:** an open round with ten marks, idle, under 1% of a core.
11. **Looks:** light, dark, Reduce Motion, Increase Contrast, two displays, full screen, VoiceOver on the bar.
