# Locant: the Library

**Status:** Ships in 1.6.0 (Dec 30, 2026). Spec written Dec 17, 2026, for Malik's review. Decided with Malik on Dec 16 and 17: a
library divided by element, where each element opens to its versions and when each was made; its purpose is comparing
versions and keeping a record for a portfolio, not checking an agent's work; the date rail with dots and the info column
on the right; and that Locant may now carry a brand of its own.
**Proposed here, for this review:** the name Library; numbers instead of A and B; the four brand parts of R196; a fixed
blue instead of the system accent; the Dock icon while the window is open (R199); opening Locant opens the Library (R198);
and the kill criterion in section 0.
**Decided Dec 20, 2026:** Malik keeps this approach and wants the whole Library built, as a way to trace history. Step 1
of section 8 ships first as 1.5.1; steps 2 to 4 are 1.6.0. No gate between them. The Dec 19 review's corrections that
step 1 needs are in R203, R205, and R206 below. Its other points, in section 10, Malik decided the same day as proposed;
they are written into R188, R192, R195, R196, R199, R201, and R203.
**Scope of this spec:** the Library window, which replaces Before & After (R188–R194); its look and the new brand rule
(R195–R197); where it opens from and its place in Settings (R198–R200); which captures are one element (R201, R202); when
a version is saved and what is never saved (R203–R206); what is kept (R207, R208); the words that change (R209).
**Out of scope:** a grid view, a zoom between days and months, themes or a canvas, AI summaries, merging or splitting
elements by hand, versions of drawn frames, clusters, read text, and Shift sets (each stays its own element with one
version), a view of an Annotate round (each mark is an element like any other), reference captures, Snap, Text, and Color images in the Library, sync, sharing links, any change to the
Markdown payload, and any change to the overlay, the ball, the app icon, or the site.
**Read first:** `specs/v0.4.md` (R31–R35), `specs/v0.6.md` (R52), `specs/first-run.md` (R143, R144),
`specs/settings-cleanup.md` (R91–R98), `specs/capture-shapes.md` (R134), `specs/source-hints.md` (R157–R172),
`specs/annotate.md` (R210–R223, which removed Cut and changed the menu and the MCP texts), `specs/license-in-app.md`,
`docs/brand.md`.

**What it overrides:**

| Before | Now |
|---|---|
| PRD 6.0, 6.1 rule 1, and `docs/brand.md`: "Borrow, don't brand" everywhere in the app | R195: Point borrows, the Library is ours |
| PRD: "No timeline, no gallery"; v0.4 out of scope and R35's single panel | R188–R194 |
| v0.4 R31: the nearest same-role element within 200 pt stands in | R204: nothing stands in |
| v0.4 R32 and v0.6 R52: the after is cut from the display | R205: it is cut from the app's own window |
| v0.6 R52: only the newest capture is watched, only when the app comes forward | R203 |
| v0.8 R58: a Shift set gets an after of its shared picture | R203: a set is not watched; it was one picture of several elements |
| v0.3 R28: an unresolved capture goes to the Trash after the retention time | R207: not when its element has two versions |
| v0.5 R44, R97: "Show before & after" in the menu | R198: "Library", in the same place |
| R94: the rows of Settings › Captures | R200 |

## 0. Why

Read on Dec 16, 2026 from Malik's own capture folder, 65 captures of apps Malik builds since Sep 15:

- **The window cannot be navigated.** It opens the newest capture that has an after; nothing picks another element.
- **Most afters are wrong.** 10 captures ever got one. 3 of the 10 were usable, 1 partly, 6 not: the nearest element stood
  in for the real one, or another window lay on top. One capture collected 27 afters, 3 of them real changes.
- **Most captures never get one.** 33 of 65 were replaced by a newer capture within 10 minutes, and only the newest is
  watched.
- **Pointing again is already a version.** One capture shows the exact change the capture six minutes earlier asked for.

**What to expect, plainly.** By R201 those 65 captures are 59 elements, and 3 of them have more than one capture. On the
first day the Library is mostly elements with one version. R203 is what fills it, and whether it does is not yet known.

**Proposed kill criterion (Malik's to set; no gate depends on it since Dec 20):** on Jan 31, 2027, if Malik's own Library has fewer than 10 elements with three or
more correct versions, or nothing from it has been used in a portfolio piece, the Library stays a window and does not
become what Locant is about.

## 1. The window

**R188. One window, two pages.** "Library" replaces `BeforeAfterWindow`: standard, resizable, 1200×760 pt at first,
at least 760×480, remembering its frame. It opens on the list; an element opens in the same window. It reads the
sidecars each time it opens and whenever Locant writes one while it is open. There is no second database: an element
and its versions are computed from the sidecars, which stay the only record. The top bar of both pages ends with a
Settings button (`gearshape`), which opens Settings (asked for Dec 17).

**R189. The list.**
- **The rail:** a hairline with a dot per day, newest first; left of it, the date and "9 elements". Today and Yesterday
  are written as words, other days as "Dec 11", with the year when it is not this one. What day it is gets read again each time
  the Library opens and when a new day begins. Until Dec 28 it was not: opened again the next day with nothing new in it, the
  list still said Today of the day before.
- **An element with versions** is one row on the day of its latest version: its latest note, and under it its name, its page
  or app, and its source line in the mono face (R262); below, its versions from first to latest, left to right. Each version
  is its picture, its number, and its time, with the date when it is from another day, and with the year when it is not
  this one. Times follow the Mac's 12 or 24-hour setting; the words stay English. A row longer than the window scrolls sideways and opens
  at its latest version.
- **Elements with one version** of the same day share one line of small pictures after the rows, ending "8 with one
  version". On a day with no rows the rail has said that count, and the line ends with nothing until one is pointed at. The line wraps. While the pointer is on one of them, its note stands in place of the count (R262).
- **Clicking** a version opens the element with that version picked; clicking the name picks the latest.
- **Coming back** from an element, the list is where it was, its rows too: it stays under the element page, unseen, and takes no
  click or key there. Built anew each time, it opened at the top: 1155 pt of scrolling lost for each element looked at (Dec 28).
  When you paged on from there, the list follows, by as little as shows the element seen last; while that one is in view, the
  list stays (Dec 28, Malik: he had to look for it).

**R261. A small picture has the capture's own proportions.** Every small picture was drawn on a tile of one size, so most
stood in a frame of empty ground (Malik, Dec 27, on drawings of both). This replaces the tile that enlarged the element
until it was whole. In the list and in the strip (`LibraryIndex.tileSize`, `LibraryIndex.tile`):
- **The height** is the line's: 88 pt in a row, 54 in the strip, 42 for elements with one version. **The width** follows the
  capture, and the picture fills it. The proportions come from the recorded crop, so nothing moves when a picture arrives.
- **The limits:** no narrower than 0.6 of the height; no wider than 2.75 times the height, where a wider capture is lower
  instead, down to 0.4 of the height. Past those the picture is cut, at the part farthest from the element. Of the 86
  versions in Malik's folder on Dec 27, 76 show whole.
- **The corners** are cut on the picture: 8 pt in a row, about 5 on a small one, 3 at least, so a low picture does not look
  like a button. A faint 0.5 pt line inside the edge ends a white picture on the light ground and a black one on the dark. The
  stage's pictures have the same line since Dec 28: on the light ground 55 of Malik's 86 ran into it on three sides or more.
- **The cost, accepted:** the element is smaller in its picture than it was, and wide pictures wrap sooner.
- What sticks out of a tile does not answer the pointer.

**R262. Your notes in the list.** The note is what you said about the element, and it showed only on the element's page.
- **A row** leads with its latest note, in the ink color: one line, its line breaks read as spaces, cut at the end of the
  row. Under it, small and in the secondary color, stand the name, the page, and the source line. Both lines are one button.
  With no note, or when the note is also the name (R190), the name leads and the page and the source line follow it on the
  same line. This replaces the note under the name (Malik, Dec 27): most names come from the page's own code, and the
  loudest words in the list should be yours.
- **The line of elements with one version** shows the note of the one under the pointer where "8 with one version" stands, and
  its name when it has no note. It stays until the pointer is on another or leaves the line, so it does not flicker in the
  gaps between pictures. Of Malik's 79 elements on Dec 27, 75 had one version, and 72 of those had a note.
  In a search a line with one picture shows them at once. Of 65 results of 15 words from his notes, 54 were a picture and no word
  (Dec 28).
- **The place does not move.** The count or note takes what is left of the last line of pictures, and a line of its own below
  them when less than 240 pt is left. Its width never depends on its text, and its height is the note's whichever stands
  there, so nothing shifts under the pointer.

**R190. Names.** The element's label, else its text, else its identifier, else the first line of its note, else its
role. Never more than one line.

**R191. Finding.** A project filter, "All" and then the projects by latest version, with those past the fourth in a
menu. A project is the folder's name (R202). A page's port with no known project goes in the menu too, last, unless no
project has a name. The menu says "More", or the project chosen in it, which then has the same capsule as any chosen one and a
check in the menu. The
filter starts where the list's pictures do, 160 pt from the window's edge. Search (⌘F) matches names, notes, pages, projects, and source files,
and each of its words may stand in any of them; until Dec 28 they were one phrase in one place, and a project with a word of a
note found nothing. What does not match leaves, and a day with nothing left leaves with it. With words in it the field ends with a clear button: Esc clears it
only while it has the focus, and a search stays while an element is open. With no captures there is neither filter nor search.

**R192. The element page.**
- **Top:** Library (back), Export, and Settings (R188).
- **The stage** compares two versions. The picked one is on the right. The one before it is on the left until another
  is chosen. The first has none before it: it is compared with the second and stays on the left, so ← from the second moves
  the blue and no picture. Each has its number and its date above it. Both are drawn at one scale with the elements' top left corners
  level, so a change in size shows as one. They are as large as fits, but no larger than sharp: one pixel of the screen for each of
  their own, and never smaller for that than the element was on screen. Until Dec 28 they went up to twice their points, and 49 of
  the 75 elements with one version were drawn past their pixels, 28 of them at twice. The cost, accepted: a small element is
  small, and ⌘+ enlarges it. Zoomed in, the pictures stop at the stage's margins, 44 pt left and right, and in Side by side one
  scroll moves both, so they always show the same place. The zoom is the open element's: another one opens at its own size.
  No scroll bar lies on them: with a mouse it is always there, and covered 16 pt of each.
  A zoom keeps the middle of what shows where it is, and a pinch what is under the fingers, as far as the picture goes; so do
  another way to compare and another window size (`LibraryIndex.Fit`). Until Dec 28 it grew from the top left: after four ⌘+ the
  middle of 31 of the 75 single pictures was out of sight. A pinch is heard on the two sides as well: they are buttons, and those
  kept it from the stage.
  The pictures are read, off the main thread, before they are needed: the ones → and ← bring, then those of D and A
  (`LibraryIndex.ahead`). The others are let go. Until the next ones are there the stage keeps what it drew last, for up to 0.3 s.
  Paging Malik's elements it was empty after 9 steps of 24, for 19 to 60 ms, and with → held a third of the time; now after none
  of them, and the element's own picture is there 97% of the time. Paging through all 79 left 557 MB in memory, now 247 (Dec 28).
  Side by side, Slide, and Flip are today's three modes. Side by side comes first; after that the page opens in the mode used last, also after Locant quits. In
  Slide each picture shows on its own side of the line, whichever is the narrower. The pictures stay in the middle of the stage,
  also under two headings that are wider than they are. The line is white, 1 pt, with a soft
  shade on both sides, and goes out toward the ends, the same in both appearances: on a picture of any gray some part of it
  has WCAG's 3 to 1 for a control. A grip in its middle, 5 by 40 pt, says it can be moved. A press anywhere on the pictures
  sends the line there on the corners' spring (R196.1); a drag moves it by as much as the pointer, also while it is on its
  way; and the grip grows to 7 by 48 pt while the pointer is within 14 pt of the line or holds it. With Reduce Motion the
  line is there at once. Another element opens with the line in the middle, as it opens at its own size: until Dec 28 it stayed, and
  at 93% it left 15 pt of the next element's second version. With
  one version the stage shows it alone and the modes are hidden.
- **The strip** holds every version, as in the list, each with its date and time: no day stands beside it here. A click brings one to the selected side, ⌥-click to the
  compared one's.
- **The side you click** is the one that changes, Malik's rule of Dec 28. ⌥-click was the one way to choose the version compared
  with, and nothing said so: he saw the gray corners and could not move them. Now a click on the left picture gives it ← and →,
  the strip, and ⌫; a click on the right one gives them back. The blue one is selected when an element opens. The selected side
  has the corners it has in the strip, in the same color, and its date in the ink. When it becomes the selected one,
  the strip's corners in that color swell by 4 pt and come back in the time the stage's corners take to cross over, asked for
  the same day: it says which of the two in the strip the arrows move. Not a shake, which macOS keeps for a refusal, not when
  the arrows move a frame, and not with Reduce Motion.
  In Slide a press on the pictures moves the
  line, so the click is on the number and date above them. There the corners stand around what shows of the selected side, from the
  line to its picture's edge, and move with the line. Malik picked it from three drawn, Dec 28: around both pictures only the color
  would say which side, and around the number and date they are far from what changes. When the line has covered that side whole,
  they stand around the line. Flip shows the selected side, so what you see is what changes. The
  gray one passes over the blue one, stops at the first and the last, and never leaves the element: the comparison set up is not
  lost to one press too many. Color says which is which and the place follows it: with the first version picked, the blue one is
  on the left. With two versions there is no third to bring in, so nothing is marked and all is as before.
  What a click would select shows under the pointer: the same corners at 45%, in the color the click gives, around the side that is
  not selected (in Slide, while the pointer is on its number and date) and around a version in the strip that is on neither side.
  Before, neither answered the pointer, and only a tooltip said that a side can be clicked; whole, they would look selected (Malik,
  Dec 28).
  Zoomed in, a picture that is scrolled out whole has no corners.
  The Library reads its folder again when Locant saves something, when Library is chosen in the menu, and after ⌫. Both versions and
  the selected side stay: a version is its picture, and its number changes when an earlier one goes. When the blue one goes, the
  next one takes its place, or the last; when the gray one goes, it is the one before the blue again. Until Dec 28 the gray one and
  the side were forgotten each time, and after ⌫ on the gray one the blue was on another picture.
- **The arrows** go one by one, asked for Dec 28: → picks the next version, and past the last one opens the next element at its
  first; ← goes the same way back, so one undoes the other. A and D go straight to the element before and after, at its latest
  version, as a click on it does. Until Dec 28 ← and → stopped at the versions, so they did nothing on the 75 of 79 elements with
  one, and ↑ and ↓ went to the other elements, which read the wrong way.
- **The info column,** 288 pt. Its first line, level with the top row, says which element of the list this is, "Element 2 of
  79", counted among those the filter and the search leave, with ‹ and › to the one before and after it there; A and D do the
  same, also when the column is hidden, and stand in their tooltips. With one element the line is empty. Until Dec 27 ‹ and › stood
  beside Library, where they read as back and forward through the window's pages, or as paging the versions (Malik). Below it: the name, on two
  lines at most, whole while the pointer rests on it (15 of 79 are longer, up to 295 characters), "6 versions", First, Latest, where
  it is from as in the list's row (Page, Simulator, or App), Source (a click opens the file where it is; one that opening would run, such as an app, an executable, or a script, is shown in Finder instead;
  one that is gone is no link and says "File not found": 3 of Malik's 16 were gone, and until Dec 28 a click on them did nothing), and,
  when the version recorded one, its code change ("3 files, +12 −4"); web captures record none today. Below, the notes, newest
  first, each with the number of the version it was written on. The column hides when the window is narrower than 960 pt.
  The labels have one width, the widest one's, so the values start in one place. Until Dec 28 it was the width of the ones an
  element has, and the values moved at 30 of the 78 steps through Malik's elements, by up to 27 pt.
- **With one version** the page says each thing once. The date stands above the picture and nowhere else: no "1 version", First,
  Latest, or strip, no number over the picture, which numbered nothing, and no number or date beside a note made with it. Where it is
  from shows here too: the list says that only of elements with versions. When the name is the note's first line (R190), only the
  note shows. The picture on the stage then drags out and has the context menu of R193, as a version in the strip does. Of
  Malik's 79 elements on Dec 27, 75 had one version, and the same time stood on their pages five times.

**R193. Taking it out.**
- **Export** saves a PNG of either this comparison or all versions in a row, with numbers and dates, on the window's
  ground, at twice the size, or less for a row that would be over 16,384 pixels long, the most SwiftUI draws: until Dec 28 six
  versions 1,400 pt wide could not be saved. Over an element narrower than its number and date, the column is as wide as those. It carries no Locant name or mark, and no notes: it goes into someone's own work.
  The button says "Export" with no ellipsis: it opens a menu. Its two items, which ask where to save, have one (Malik,
  Dec 27: the ellipsis read as a word cut off). With one version, or two, both items are the same picture: there is no menu, and
  Export asks where to save at once. One version alone has its date over it and no number, as on its page. The picked version's
  number is blue and the others are gray. Until Dec 28 the blue one was the last, also with the first version picked.
  The file has the element's name, cut between words when it is longer than 60 characters, and the versions' numbers, "Save button
  3-4". When it cannot be saved, or a version's picture is gone, an alert says why. Until Dec 28 the name was whole: 20 of Malik's 79
  were longer, macOS refused the longest, 299 characters with ".png", and nothing said so.
- A version dragged out of the window is its PNG file.
- A version's context menu: Copy Image, Show in Finder, Move to Trash. ⌫ is Move to Trash for the selected version, with undo. An after
  goes alone, and its entry, found by its picture's file and not its place, leaves the sidecar; a second ⌫ before the
  window reads it again takes nothing. Undo brings its picture back under the next free name when an after saved since
  took its own, and its entry names that picture. A capture goes with its sidecar, its note, and the afters saved from it, and
  when it has afters the Library shows, an alert says how many first; old afters (R208) go too, uncounted. Either goes with the captures whose notes joined it (R203.1), each as a
  capture goes: left behind, the first of them came back as the version just taken. The numbers close up.

**R194. Empty.** The two corners around an empty space, "Point, don't describe.", one line, "Elements you point at in apps
you build appear here, with every version Locant saves.", and a Point button. A search with no result is the line "No
matches". When a project is chosen and the others have some, the line is "No matches in oryne", and a button under it, "Show 3 in
All", goes there with the same search. Until Dec 28 it did not say where it had looked.

## 2. The look

**R195. Point borrows, the Library is ours.** This replaces "Borrow, don't brand" in PRD 6.1 and `docs/brand.md`:

> What Locant draws over other people's apps (the overlay, its label, the note field, toasts, the menu, Settings) borrows
> from macOS, because it sits on someone else's work. The Library is Locant's own room, and it carries the brand.

PRD 6.0's "never 'I opened an app'" is then about Point. 6.1's second and third rules stand for Point. Annotate's marks on
screen are Point's and borrow; its sheet (`specs/annotate.md` R217) is a picture Locant makes, like the Library, and already
numbers its marks in Locant Blue.

**R196. The brand is four things Locant already has.**
1. **The corners.** The app icon's two selection corners, top left and bottom right, mark the version under the pointer,
   the picked version, and the empty page. Nothing else gets an outline. On an element's page, where some are selected, the ones
   under the pointer are pale (R192). 20 pt arms, 2.5 pt stroke, 6 pt outside the
   picture. The bend is the icon's square one, eased a little on both sides: radius 4.5 pt outside, 2 pt inside (Malik,
   Dec 17; an arc that follows the picture's corner was tried and rejected). They move between versions with
   `motion.hover`, so looking through the Library feels like pointing.
2. **The numbers.** A locant is the number that says which position. Versions are numbered from 1, and a hairline joins
   each number to the next. Numbers replace "before" and "after", and A and B. They are the size of the page title on the
   stage and stand beside each note, so "go back to 4" means one thing.
3. **Locant Blue means the one you point at.** One blue for the corners and the numbers: `#0060DF` in light, the end of the
   icon's light gradient that Annotate's sheet already uses, and `#1F86F0` in dark, the light end of the icon's dark gradient
   (Malik, Dec 20). They read at 5.16:1 on the light ground and 5.62:1 on the surface, and at 5.73:1 on the dark ground and
   4.64:1 on the dark surface. `#0A84FF`, used nowhere in the app, is not added. It is fixed, not the system accent. The
   compared version is the secondary color. Nothing else in the window is blue. One rule gives a version's number its color
   wherever it stands on its page: over the picture, in the strip, and beside a note.
4. **The ball's glass.** Controls float on the ball's material: `NSGlassEffectView` on macOS 26, `.hudWindow` on macOS 15.
   The two that hold a choice, the project filter and the ways to compare, stand on a track of their own instead, with the
   choice raised on it (Malik, Dec 27): as glass they were 1.03 to 1 on the light ground, and read as loose words. The choice
   has the weight of the others, so the words stand still when it changes (Dec 28).
   Every control of the top row is 34 pt high, as the track is; the glass ones were 32 (Malik, Dec 27).
   A click counts on the whole glass of a button, and of the search field. Until Dec 28 it counted on the words alone of two
   buttons, Library on an element's page, 42 by 16 pt of its 74 by 34, and Point in an empty Library, and in the search field on
   the 16 pt its words are high.

**R197. The rest stays quiet, because the pictures are the content.**
- Ground, surface, ink, secondary, and hairline are the site's values in `docs/brand.md`, light and dark.
- The system face, in four sizes. 22 pt at the site's 600 weight and `-0.022em` for the page title and the stage numbers; 15 pt,
  the same way, for the element's name on its page; 13 pt for what you read, medium where it leads (a row's first line, days,
  version numbers); 11 pt in the secondary color for the rest (names under a note, pages, counts, dates, and times). It was
  34, 22, 17, 15, 14, and 13, mostly semibold: too large, and not Locant's quiet (Malik, Dec 27). SF Mono 11 for source lines
  only; tabular figures.
- No logo, gradient, illustration, or custom font in the window, and no tint behind a picture: it would change how the
  picture's own colors look.
- With Reduce Motion the corners appear without moving. With Increase Contrast hairlines use the ink color. VoiceOver reads
  a version as "Malik Zhang, version 5 of 6, December 11, 02:11". It also says which project, which way to compare, and which
  version in the strip is selected, and that the gray one is compared. The menu of projects is one button to it, not an arrow more.

New tokens sit in `LibraryTokens`, apart from `DesignTokens`, whose rule ("Nothing here is a value of our own") stands.

## 3. Where it opens from

**R198. Three ways in, and nothing new on screen.**
1. **The menu bar menu:** "Library", where "Show before & after" is. One in, one out; the menu keeps its length (R97).
2. **Opening Locant while it runs,** from Spotlight or Applications (`applicationShouldHandleReopen`, which no code
   answers today). Starting Locant opens no window, as today.
3. **The toast:** the first saved version says "Saved version 2 of Malik Zhang · Library in the menu bar" for `hintLife`,
   once, under its own hint, so someone who saw 1.x's first after toast sees it too;
   later ones "Version 3 · Malik Zhang" for `toastLife`.

No hotkey (Malik's call of Oct 1: too many already), and no fifth action on the ring.

**R199. A window you can switch to.** While the Library is open, Locant has a Dock icon and a place in ⌘Tab; when it
closes, both go. Help and Settings do not change this. While it is open the app menu's Settings… and ⌘, open Settings. The
menu bar is Locant's then, and true for the Library: Hide Window (⌘H) puts away the window in front, Close (⌘W) closes it, Help
opens Locant's own page, Edit has Find (⌘F), and View has Zoom In, Zoom Out, and Actual Size (⌘+, ⌘−, ⌘0), each on when it does
something. Until Dec 28 it read Hide Settings, ⌘W did nothing before a menu was opened (macOS adds Close only then), Help looked
for a help file that Locant does not have, and nothing in the app said that the stage can be zoomed. The
Library never appears in a capture (the existing filter). Switching the activation policy has rough edges (the menu bar may
need the app activated again; Help or Settings may come forward as the Library closes), so it is tried in a scratch build
before step 3, and what is found is written here.

Found Dec 20, 2026, on macOS 26 with a Release build and a small test app, both started as accessory apps and opened by a
reopen event, with no mouse or keyboard: the Dock icon appears and goes as specified, and the window opens 0.33 s after
the request with 75 elements. The menu bar is the rough edge: after the change Locant is active and its window key, but
the menu bar keeps the menus of the app that was in front. Activating Locant right away, or 0.1 s later, does not change
that; activating the Dock first and Locant 0.1 s later does, so the window does that, only when the policy changes. On
close, the policy goes back to accessory and the app that was in front gets its menus back; nothing else came forward.
Closing with Help or Settings open was not tried.

**R254. In front from the menu.** Chosen from the menu bar, the Library opens in front of the app that was in front, with
Locant's menus in the menu bar, the first time after launch and every time after. Fixed in 1.6.0 before release.

Found Dec 22, 2026, with Malik's clicks on a Release build of R253: twice the window came up behind Claude, and the Dock,
not Locant, was the active app 0.3 s and 1 s after the click; the window took a click to come forward. R199's Dock step was
tried only with a reopen event, which makes Locant active before the window opens. A click in the menu does not: Locant is
not active, and activating the Dock hands the Dock the activation the click gave Locant, so macOS 26 can refuse Locant's
own request 0.1 s later. So the Dock step is taken only when Locant is already active as the policy changes (a reopen, a
click in Help or Settings), where it moves the menus. When Locant is not active, it is activated right after the change:
becoming the active app then is a change of the active app, which is what moves the menu bar.

**R255. Light to hover.** The hosting view measures nothing of the SwiftUI content for the window's size. The minimum is
two fixed constraints: 760 by 480 below the title bar row, 760 by 546 for the whole window, as before. Fixed in 1.6.0 before
release.

Found Dec 22, 2026, after Malik felt the list lag. `sample` at 2 ms on a Release build, with the same scripted open, scroll
and hover on a copy of his captures: while hovering, the main thread was busy 29–31% of the time, and about half of that was
`NSHostingView` measuring the whole list, the header's choice of how many projects fit included, to set the window's
minimum and maximum size. It does that on every layout, so on every frame of the hover spring. With the hosting view's
`sizingOptions` empty, hovering took 5% and scrolling 18–19% (from 25–31%), and the window after opening and after scrolling
was the same to the byte. With no sizing options the hosting view also sets the window's `contentMinSize` to zero once the
window shows, so the window could be dragged down to 302 by 202; the two constraints keep the old minimum, checked by
dragging the right and bottom edges on the screen.

**R257. The first screen's pictures arrive together.** The small pictures of the list and the strip (`LibraryPictures`) decode
off the main thread, up to four at a time. A picture asked for again while it decodes is decoded once, and a decoded one is
kept with its size, so asking for it again opens no file. Four fill the first screen together and bound the memory of large
pictures decoding at once: a 10-MP capture takes 40 MB while it decodes. Fixed in 1.6.0 before release.

Found Dec 22, 2026: half a second after the window showed, one of R255's runs had blank pictures and another had them filled.
Every run filled within 5 s; the difference was timing. Timed in the test host with an invisible window on a copy of Malik's
captures, from the window ordering front: the list appeared at 0.43–0.48 s, 0.25 s of it the sort of `specs/polish-1.6.md`
R256. Then an actor decoded the pictures one at a time, about 8 ms each, in the order SwiftUI started the tiles, which is not
the list's (Today's, at the top, came last in one run): the last of the first screen's 31 arrived at 0.81–0.97 s. With R256
and R257, the list appeared at 0.16–0.18 s and the last picture at 0.39–0.43 s (three runs each). Today's still came last, as
SwiftUI asks for it last, but inside those 0.4 s.

**R263. Light to scroll.** Each picture watches only whether the pointer is on itself (`ListPointer`), and the words at the
end of a line of singles lie over a space of a fixed size. So when a scroll moves the pictures under a resting pointer, two
pictures and one line of words are drawn again, and the list is not laid out. Fixed in 1.6.0 before release.

Found Dec 27, 2026, after Malik said that scrolling was still very slow in his daily build. R255 had looked at the pointer and
the scroll one at a time. Together, one value for the whole list said where the pointer was, so each picture that passed under
it made SwiftUI build every picture again: 2,703 for 54 changes, down and up his 142 captures. One frame in ten took 48 to
65 ms, where the display asks for one each 8.3 ms. The words were the second cause: a new note measured its line, and
with it the list. Timed on a Release build from the display's own frames, with the window behind the others and the pointer
resting on the pictures, turned on one at a time:

| | Frames a second |
|---|---|
| Before | 30 to 37 |
| Each picture watches itself | 55 to 60 |
| And the words lay out nothing | 91 to 92 |
| No pointer on the list, for comparison | 98 to 108 |

Leaving out the corners' spring or their shared geometry did not help. SwiftUI itself asks for the hover again as the list
scrolls, so the pointer need not move. The frames still over 16.7 ms, about 1 in 100 with no pointer on the list, are new rows
being built. The Mac was busy with other work during
all of this (load 5 to 200), which slowed both sides; the pairs were run in turn.

**R200. Settings › Captures.** No new tab. The first group gets the header "Library", as "Web pages" has one:
1. **Save to**, **Organize**: as today.
2. **Save a version when your app changes** (was "Recapture when your app changes", in the second group). Same preference,
   `collectsIterations`. On hover: "Locant saves the element again when your agent marks it done or your app comes forward,
   if it looks different."
3. **Keep single captures** (was "Keep captures"): the same choices. On hover: "Elements with two or more versions are
   always kept."

**Adjust selection before capturing** is then a group of its own. The rest of the tab stays.

## 4. Which captures are one element

**R201. The rule.** Fix captures are read oldest first. Each joins the element with the strongest match, or starts a new
one. Strongest first:

| Handle | Two captures match when |
|---|---|
| Identifier | same app (the app inside the Simulator, not the Simulator) and page, same identifier |
| Source line | same file and line, from `component.source`, or from a hint of kind `only` with one place and one line; and one label contains the other, or one has none |
| DOM id | same project and page, same id; a text takes its parent's, and then one text contains the other |
| Label | same app or project, same page, same role, same label or text |

Each mark of an Annotate round is a capture and is read like any other.

- A style, markup, or string file (`.css`, `.scss`, `.sass`, `.less`, `.html`, `.json`, `.strings`, `.xcstrings`, `.md`) is not a source line: on
  Malik's captures `global.css:130` joined three different elements.
- An element that is one of a row (R167) matches by source line only when the labels are equal, since every item of a
  list shares its line.
- Only a text takes its parent's id, and every text under that parent shares it, so two texts match by it only when one
  contains the other. On Dec 21 two buttons with no id or class inside one `#toolbar` were one element.
- Two captures with different identifiers, DOM ids, or source files never match by anything weaker. Different lines of one
  file may: an edit above moves the line.
- A page is the URL's path. Port, query (a route's too), and a plain fragment are ignored; a fragment that begins `#/` or `#!` counts.
- A path in a worktree (`.claude/worktrees/<name>/`, `.worktrees/<name>/`, or a folder whose `.git` is a file) is read as
  the same path in its repository.

Checked on Dec 17 against the 65 captures: 34 have a handle, 59 elements, three with several captures (4, 3, and 2), and no
wrong join. Splitting one element in two is the accepted cost; joining two is not.

**R202. The project of a web page.** `source.projectRoot` is empty in all 48 web captures. The folder the dev server runs in
is already found for hints (R166); it is now written as `source.devServerRoot`, a new optional key in the schema. The
payload does not change. For older captures: the repository of the source hint's file, else that of the capture nearest in
time from the same host and port (most projects share 5173 or 3000), else the host and port.

## 5. When a version is saved

A version is a picture of the element that differs from the version before it. A capture is one; so is each `iteration`.

**R203. Three moments.**
1. **Pointing at it again.** The new capture is a version. If its picture is identical to the last version's over the
   element's frame, its note joins that version instead. `ImageDiff`'s thresholds are not used here: they let a caret
   pass, and also a small icon changed inside a card.
2. **The agent marks it done.** `resolve_capture` runs in another process, so after it rewrites the sidecar it posts a
   distributed notification, `com.malikzhang.deixis.resolved`, whose object is the capture's id and nothing more: any
   process can read one. It is posted for immediate delivery and observed with `.deliverImmediately`, since AppKit holds
   distributed notifications for an app that is not active. Locant waits `settle`, then looks for the element. The app
   need not be in front. A native or Simulator app is usually still rebuilding then; the third moment catches it. A capture
   marked done while a check runs waits for it to end, and those of one app are then looked for in one walk: an agent
   resolving the marks of an Annotate round one after another had only the first looked at (review of Dec 21).
3. **The app comes forward,** as today, for every capture less than 24 hours old in that app and not only the newest. One
   walk of the app's windows per try answers for all of them, and each window is pictured once per try.

The second and third happen only while "Save a version when your app changes" is on (R200). Drawn frames, clusters, read
text, and Shift sets are not looked for. One walk shows at most one toast, however many versions it saved. The captures
of one element (R201) are looked for once, as the newest of them, and its after goes into that capture's sidecar: pointed at
twice, one change was saved twice (review of Dec 21).

**R252. Which copy of the app.** A capture keeps the app's bundle ID, not the process it ran in, and one Mac can run several
processes under one bundle ID: headless Chrome started by a test runner, an agent's browser tool, or Puppeteer registers as
Chrome too. When an agent marks a capture done (R203.2), its element is looked for in the process of that bundle ID that owns
the frontmost ordinary window on screen, layer 0, in the window server's front-to-back order. With none on screen, the first
process, as before, so the log still says the app has no window on screen. Locant's own process is never one. When the app
comes forward (R203.3) the process is the one that came forward, as it always was. Found Dec 21, 2026, in the real-screen walk:
seven headless Chrome processes of other tools, none with a window, were registered under Chrome's bundle ID; Locant took the
first, logged "No after: the app has no window on screen", and saved nothing for a local page in the Chrome window in front.
Numbered after `specs/polish-1.6.md` R251.

**R260. A page is looked for in every copy of the browser.** R252 looked only in the copy in front, so an agent's own visible
Chrome, opened over yours to check its work, hid yours, and marking the capture done saved nothing. A capture with a page address
is now looked for in every copy that has an ordinary window on screen, front to back, on each try; the first copy with the element
on that page is the one pictured. The address keeps it safe: another copy counts only when it shows the same host, port, and path.
R205 still holds: a window the agent's covers entirely gets no picture then, and gets one when it next comes forward (R203.3).
A capture with no address, an app's, is still looked for only in the copy in front. The installed copy behind a Debug build still
has the element as it was, and would be saved as the newest version (R204). When the app comes forward (R203.3) only the copy that
came forward is looked in, as before. Found Dec 27, 2026, by reading the code. Numbered after `specs/annotate.md` R259.

**R204. Never a wrong picture.** An after is saved only when all of these hold; otherwise nothing is saved, and the log says
which failed:
- The app and the page are the capture's (R201's page, and the same host and port).
- Exactly one element has the capture's identifier; without one, its DOM id; without either, its role and label. When
  several do, the one with the capture's place in its row (R167). Nothing nearby stands in. The DOM id is read only for
  elements of the capture's role, and only when the capture has one: the walk does not read it today.
- Its frame is inside its window's visible area, and a hit test at its center, asked of the app, lands on it or inside it:
  a menu, a sheet, or a dimmed page over it fails.
- Two pictures half a second apart are the same. Up to six tries, then nothing: the page is still loading or moving.

**R205. The window, not the screen.** The picture comes from the app's own window
(`SCContentFilter(desktopIndependentWindow:)`), cropped as the capture was, so a window on top cannot get in. Tried Dec 17
on this Mac with two test windows, one covering the other: the covered one came out alone, in 0.16 s, where today's way
gave the one on top. A minimized window is skipped, and so is a window on another Space: nothing tells a stale picture of
it from a fresh one, and a wrong picture is worse than none. R134's tightening runs on this picture. Point's own captures do
not change. A window that ordinary windows in front of it cover entirely is skipped too. Tried Dec 20 on this Mac: a Chrome
window covered entirely showed nothing of a change its page made while covered, in its picture or in its accessibility tree
(whether Chrome stopped drawing or paused the page was not told apart); with a 40 pt strip of it showing, its picture had the
change, though the button itself lay under the window in front. A Calculator window covered entirely came out as itself.
Locant never looks in itself and never pictures its own window: a filter of one window cannot exclude ours, and a Debug
build shares the installed app's bundle ID, so its captures would otherwise take the installed Library as a version.

**R206. Different.** `ImageDiff`'s thresholds stand, over the element's frame without the padding. Frames whose sizes differ by
at most 2 px are compared over what they share, and two scales at the lower one. A text and the link around it have
different frames, so pointing at one and then the other can save a version with no change; ⌫ removes it.

A new picture is compared with the element's latest version that has a `match` (R208), else with its latest capture, whichever capture saved it.

Each new iteration records how it was found, `match`, one of `identifier`, `dom`, or `label`, and the rectangle its picture
covers, `crop`, in global points, so the element's frame can be cut out of it later. Both are optional in the schema.

## 6. What is kept

**R207. Versions stay.** The sweep (R28) leaves every capture of an element with two or more versions. The rest is as today:
pinned and resolved captures stay, others go to the Trash after the chosen time.

**R208. Old afters.** An iteration without `match` came from the old rule, and most are wrong, so the Library does not show
it. Its file and its sidecar entry stay as they are. Malik's three real ones are given a `match` by hand, with Malik's yes,
as part of verification.

**R209. Words.** The menu (R198), Settings (R200), and the toast (R198). Help's "Before & after" row becomes "Library": "Every
version of what you point at.", with **Open** trailing. README's Use, Settings, and file sections; CHANGELOG under
Unreleased; `docs/brand.md`'s rule (R195) and its tokens; PRD 6.0, 6.1, 6.3, and the two "no gallery" lines, each with a note
pointing here. The MCP tools' texts do not change further (R219 changed them).

## 7. Files

- **New:** `Locant/Library/ElementIdentity.swift` (R201, R202), `LibraryIndex.swift` (elements and versions from sidecars),
  `LibraryWindow.swift` (the window, R199), `LibraryView.swift` (R189–R191, R194), `ElementPage.swift` and `Slide.swift` (R192),
  `LibraryTokens.swift` (R196, R197), `LibraryExport.swift` (R193), and a test file for the first two and the last;
  `LibraryWindowTests.swift` for R254, R255, and R257.
- **Changed:** `ElementRefinder.swift`, `AutoVerify.swift`, `ImageDiff.swift`, `ScreenCapture.swift` (R203–R206),
  `IterationStore.swift`, `Capture.swift`, `schema/capture.schema.json` (`match`, `devServerRoot`), `Lifecycle.swift` (R207),
  `MCPServer.swift` (R203), `AppState.swift`, `LocantApp.swift`, `SettingsView.swift`, `HelpView.swift`, and R209's documents.
- **Removed:** `BeforeAfterView.swift`; its comparison canvas moves into `ElementPage.swift`.

No new dependency, permission, target, or network call.

## 8. Order of work

Each step is a green build and its own commit or two. A step that overruns takes its time from the next one's polish.

1. **Right pictures:** R203–R206 and the schema keys. Useful even if nothing else ships. **This is 1.5.1.** R203's first
   moment needs R201, so it comes with step 2; until then the Before & After window shows the new afters.
2. **Elements:** R201, R202, R207, R208. Steps 2 to 4 are 1.6.0.
3. **The window:** R188–R192, R194, R198–R200, with the look of R195–R197 from the start.
4. **Export and words:** R193, R209.

## 9. Tests and verification

**Unit tests:**
- `ElementIdentity`: each row of R201's table, each exclusion under it, worktree paths, pages, and the order of strength; two
  elements with one label and different identifiers stay two.
- `LibraryIndex`: numbering, a capture that looks the same adding its note, an old iteration left out, the day of a row,
  names (R190), what a search finds (R191), projects (R202), and what each kind of Move to Trash takes (R193).
- `ElementRefinder`: no match, one, several, several with a row, a different page; and that nothing nearby is returned.
- `ImageDiff`: the 2 px rule and two scales. `Lifecycle`: R207. The schema: old sidecars and the new keys decode.
- `LibraryExport`: size, also of a row too long for twice the size, and that no note text is drawn.
- `LibraryIndex.tileSize` and `LibraryIndex.tile`: the capture's proportions within the limits, never stretched, no ground beside
  the picture, and the element in sight where the picture is cut; `LibraryTokens.radius`: less on a lower picture (R261).
- `LibraryModel.mode`: kept across models, and Side by side for a mode this version does not have (R192). `LibraryTokens.track`
  and `chosen`: they stand out from the ground and from each other in both appearances (R196).
- `LibraryText.note` and `LibraryText.singles(_:pointed:)`: one line, not the name again, and the name when there is no note;
  `Flow`: the last item's width does not depend on its text, and it moves to its own line under 240 pt (R262).
- `LibraryText.heading`: the note leads with the name under it; with no note, or a note that is the name, the name leads alone.
  `SinglesText`: as tall with a count as with a note, in English and in Chinese (R262).
- `AutoVerify.processes(among:windows:)`: of several processes with one bundle ID, those with a window on screen, front to back;
  windows of other layers and other apps do not count; with none on screen, the first (R252).
- `AutoVerify.find`: a page is found in the copy behind when the one in front shows another page, and in the front one when both
  show it; an app is never looked for behind the copy in front (R260).
- `LibraryWindow.activation(regular:active:)`: a regular Locant is activated; an accessory Locant that is active takes the
  Dock step; one that is not active, as after a click in the menu, is activated at once (R254).
- `LibraryRoot`: Today, Yesterday, and the years follow the day, in a Library left open and in one opened again (R189); the list is where it was after an element, and after paging it shows the one seen last (R189); ← and → through
  versions and elements and back, A and D by element, also with Caps Lock, and ↑ and ↓ not taken (R192); zoomed in Side by side, one scroll inside the margins. `LibraryModel.open`:
  the zoom is back at 1 (R189, R192). `LibraryIndex.stageScale`: never past a picture's own pixels, on screens of one and two pixels
  to a point. `Element.pageTitle`, `Pick.showsAll`, and an export of one version without a number (R192, R193).
- `LibraryIndex.part(of:side:line:)`: a picture as far as Slide's line or its own edge, and the line when none of it shows. In the
  window, the corners stand there, also at the ends, and are at the line all the way of a press (R192). `SelectionCorners`: no wider
  than what they are around (R196).
- Under the pointer, the corners a click gives: pale and in its color, on both sides, zoomed in, on Slide's numbers and dates, and in
  the strip; whole in the list. They stay through a zoom, and go with another way to compare and another element. A picture
  scrolled out whole has none (R192, R196).
- `Pick.select`: the selected side moves and the other stays, by the arrows and by the strip; the compared one passes over the
  picked one and stops at the ends; of two versions the picked one moves, also with the other shown in Flip. In the window, a
  click on a side selects it, also zoomed in (R192).
- `LibraryWindow.makeWindow`: the hosting view measures nothing for the window's size, and two constraints on its safe area
  hold `LibraryTokens.windowMinimum` (R255).
- `LibraryIndex.place(of:)`: the number, the count, and the ones beside it among those the list shows, and none for an element it
  does not show (R192).
- `ListPointer`: the pointer coming onto a picture tells that one and the one left behind, and no other. `SinglesNote`: a new
  note lays out nothing around it (R263).
- `LibraryPictures`: up to four pictures decode at once and no more; a picture asked for twice at once decodes once, and a kept
  one is not decoded again; the decode keeps the file's full size and makes the picture at most 720 pixels long (R257).

**On the Mac, by hand.** Tell Malik before a run that takes the mouse.
1. **Malik's folder, read only:** 59 elements plus what is new since Dec 17, and the three joins of R201.
2. **An agent's change:** point at an element of a local page, have the agent change it and call `resolve_capture` with the
   browser behind another window. One correct version appears, with nothing of the window on top.
   Once more with headless Chrome running beside it (`--headless=new`, its own profile): the version still appears (R252).
3. **Nothing saved** for each failure of R204: the element deleted, another page open, a menu over it, an animation running,
   the window minimized.
4. **The Simulator:** the same as 2 on an iOS app, with R134's tight frame.
5. **The window** beside the approved pictures, light and dark, at 1200×760 and 760×480, on macOS 26 and in the macOS 15
   fallback, with a pink system accent (the blue stays), Reduce Motion, Increase Contrast, and VoiceOver.
6. **Open and close:** the three ways in, the Dock icon coming and going, and Point over the open Library.
   From the menu bar with a real click, right after launch and once more, with another app in front: the Library is in
   front at once, with Locant's menus (R254).
7. **200 captures:** the list opens in under half a second with its pictures (R256, R257), scrolls without a hitch, also with the pointer resting on the pictures (R263), and keeps
   up with the pointer along a row of versions (R255). Dragged by its right and bottom edges, the window stops at 760 by 546 (R255).

## 10. Decided Dec 20, 2026

The Dec 19 review's points that step 1 did not need. Malik took each proposal as written:

1. **A round in the Library:** a mark is an element like any other, and there is no view of a round (out of scope, R201).
2. **Pointing again at something that looks the same:** it joins the last version only when identical (R203.1).
3. **Settings from the Library:** a Settings button in the top bar, and the app menu's Settings… and ⌘, (R188, R192, R199).
4. **The blue:** `#0060DF` and, from the icon, `#1F86F0` in dark (R196). R195 says where Annotate stands.
5. **The kill criterion:** section 0's stays a proposal for Malik to set or drop.
6. **R199's Dock icon:** tried in a scratch build before step 3.

## 11. Decided Dec 27, 2026

From a critique of the list on Malik's own captures. R261 and R262 were taken. Resting the corners on the latest version when
nothing is pointed at was not: blue means the one you point at (R196.3).

Later that day, on the first build with both: the type was too large and not the brand he likes. Two quieter versions were
drawn from the code on his own captures, the same sizes in both. He took the one where the note leads (R197, R262).

The same day, on drawings of the list and the element page: the small pictures in their own proportions (R261), and the
track under the controls that hold a choice without symbols beside its words (R196.4). The mode is kept (R192).
