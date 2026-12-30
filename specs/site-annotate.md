# Locant site: 1.5.0 and Annotate

**Status:** Written and built Dec 21, 2026, after 1.5.0 shipped (branch `am/site-annotate`, previewed locally, not pushed). `specs/annotate.md` R222 left the site (its ring, the Cut card, the demo) to
a separate change that goes out with the release. Malik asked the same day for a ribbon about 1.5.0 that jumps to an Annotate
section, the section after Try it, drawn in CSS like See what changed.
**Scope:** `site/index.html` and one new picture, `site/assets/glyph-annotate.png`. No other page names Cut or the old ⌃⌥1.
**Numbering:** R239 to R243 are taken on the unpushed `am/library` branch (`specs/polish-1.6.md`), so this spec starts at R244.
**Out of scope:** an Annotate round inside the Try it demo; the Library (1.6.0); the Settings screenshots (R230, retaken at 1.6.0).

## 1. Requirements

**R244. The ribbon.** The strip at the top of the page, in the Product Hunt strip's style (`.ph`), shown to everyone:

> New in 1.5.0: Annotate. Mark many things, then copy them all. **See how ›**

- The whole strip is one link to `#annotate`, and the page scrolls there as every in-page link does.
- It is in the HTML, not added by script, so it never pushes the page down after it paints.
- The Product Hunt strip and its script stay as they are: its dates are over, so it never shows.
- At 1.6.0 the ribbon names that version's news instead.

**R245. The Annotate section,** `id="annotate"`, right after Try it (`#how`) and before Works where you work (`#agents`). Malik
chose after: Try it teaches pointing at one thing, and Annotate is pointing at many. Laid out as See what changed: the picture
on one side, the words on the other (`.split`), the heading first on a phone.

- **Heading:** Annotate.
- **Lede:** Mark many things as you scroll and switch apps, then copy them all at once.
- **How, three short lines:**
  - ⌃⌥1 starts it, or hold the ball and slide left.
  - Click to mark and type a note. Double-click to use the page.
  - ⌘Return copies every mark: each element with its note, and one sheet of numbered pictures.

**R246. The picture.** Drawn in CSS with the page's tokens, light and dark, as `.ba` is; `role="img"` with a label that says what
it shows. Not a screenshot and not a recording.
- A window with a title bar and a simple page in it: a heading, a picture, two buttons side by side, and a list.
- Three marks, each the overlay's outline (2 px of the accent, 6 px corners) with its badge at its top left: the number in mono
  and the note after it, on the HUD material, as `specs/annotate.md` R215 draws them:
  `1 make the title bigger`, `2 these two should line up` (around both buttons), `3 remove this row`.
- The bar at the bottom center, as R216 draws it while marking: the accent dot, "3 marks", **Copy ⌘↩** filled, **Clear**.
- It moves once, as R249 says; at rest it is this picture.

**R247. The ring and the tools say Annotate.**
- **Try it:** the ring's left segment is Annotate, with the app's symbol (`plus.bubble`, drawn like the other three:
  `glyph-annotate.png`, 130 px, black on clear, 88 pt regular, which matches the existing glyphs within 1 px). Releasing over it
  closes the ring, and the line above the demo says "Annotate marks many things, then copies them all." with a **See how** link
  to `#annotate`. The demo does not run a round.
- **Each segment's hotkey under its name,** as the app's ring has stood since Dec 19 (8e5dc47): symbol, name, and hotkey one
  under the other, centered on the segment's point, the hotkey smaller and quieter (⌃⌥1 Annotate, ⌃⌥2 Snap, ⌃⌥3 Text, ⌃⌥4
  Color, the shipped keys). Checked against the real `RingView` rendered off screen. The ball's look has not changed in the app
  since the site copied it (Oct 14 and 15); only its first-launch behavior did.
- **Four more tools:** the Cut card becomes Annotate: its glyph, "Annotate", "Mark many things, then copy them all." The ring
  holds four tools, so the heading stays.
- `glyph-cut.png` and Cut's code in the demo go.

**R248. What stays.** See what changed describes Before & after, which 1.5.0 still has; it changes with the Library in 1.6.0. (Changed Dec 29, 2026: `specs/site-library.md`.)
The nav keeps its three links: the ribbon is the way to the new section.

**R249. The picture plays a round once.** Added Dec 21, 2026: Malik asked for motion, not more pixels, since "many" is the point,
and chose the hero film's rule (`video.demo`): play once, rest on the finished state, play again on hover or a tap.
- **When:** the first time half of the picture is on screen, after its rise-in. Never again by itself.
- **What, in about 3 s, in the order a real round goes (`specs/annotate.md` R216):** the page with no marks and the bar's empty
  state (the accent dot, "Click to mark, double-click to open", ✕); then mark 1 lands, its outline settling and its badge after it,
  and the bar becomes "1 mark ⌃ · Copy ⌘↩ · Clear"; then mark 2 ("2 marks"), then mark 3 ("3 marks"). It stops there, on the
  picture of R246.
- **Again:** the pointer entering the picture, or a tap on it, plays it from the start, unless it is playing.
- **Before the first play** it is drawn empty (no marks, the bar's empty state), so it rises in empty and never shows the finished
  picture only to clear it.
- **Not at all:** with reduce motion on, or without script, it is R246's picture from the start.
- No cursor is drawn; the marks landing are the clicks.
- The frame is drawn on its own layer (`::before`), so only the frame settles and the page it frames never moves; at rest it
  is pixel for pixel the frame of R246.
- Also fixed: the bar's styles apply only to its own pieces, so ⌘↩ sits 7 px after Copy as in the app (`AnnotateBar.shortcut`,
  the ⌘ symbol's gap of 7), not 10 px of padding away. The count says "1 mark", "2 marks" as `AnnotateBar.many` does.

**R250. Less small print, and easier to read.** Added Dec 21, 2026, from Malik's capture: the fine line under the three lines ("Also in
1.5.0: pastes keep the note…, Point is ⌃⌃…, All changes ›") is gone everywhere; a visitor does not need it. On a phone (720 px
and narrower) the section reads in this order: the heading and its one line, the picture, then the three lines, 14 px apart. Before,
all the words came first and the picture after them.
- **The steps have room,** on every width: 28 px below the line above them (10 px before), 16 px between steps (8 px before, about
  a wrapped line's own leading, so they ran together), and no lone word on a last line (`text-wrap: pretty`). What you press or
  click starts each step in semibold: ⌃⌥1, Click, Double-click, ⌘Return. The words do not change.
- **Also gone:** under Works where you work, "In Chrome, Edge, Brave, and Dia, a local React page also gives its component and
  source line." (Malik, Dec 21). The compare and questions pages still say it.

## 2. Verification

- Desktop and phone widths, light and dark: the ribbon, the section, the picture, and the Four more tools row.
- The ribbon and See how land on the section with its heading visible under the top of the window.
- In Try it: hold the ball, release left: the ring shows Annotate, and the line and its link appear. Snap, Text, and Color work
  as before; a click still points.
- No console errors. Nothing else on the page moved (diff of the rest of the file).
- R249: it plays once on entry and rests on R246's picture; hover and a tap replay it; reduce motion shows the picture only.
- A Vercel preview before merging; merging publishes, so it waits for Malik.
