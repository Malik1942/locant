# Locant: point at what is inside Claude's simulator

**Status:** Ships in 1.6.0 (Dec 30, 2026). Spec written Dec 27, 2026, after Malik pointed at an iPhone simulator in Claude's desktop app. The smallest thing he could land on was a whole card, with several buttons and lines of text in it.

**The cause, measured the same day.** Claude shows a simulator as a picture streamed into its own page. The accessibility tree ends at that picture: three empty groups with the phone's frame, one of them titled "iPhone 17 Pro touch surface. Type to send keystrokes", and no element of the app in it. Locant knew two simulators, Simulator.app and Device Hub, and both publish the app's elements. In Claude it met an ordinary empty group and fell back to shapes (`specs/capture-shapes.md` R124–R127). A shape is a fill with an edge around it, at least 12 pt wide and tall. So the smallest answer was a card, or a button from its padding only; a line of text gave the card it sits on, and an icon thinner than 12 pt gave the whole phone. Reading lines of text out of a merged element (R135 there) runs only in Device Hub.

The logic did not change between 1.4.1 and 1.5.0. The simulator's place did.

**Scope of this spec:** recognizing Claude's simulator, what hover and ⌥ land on inside it, the text read there, and how that reads in the payload.

**Out of scope:**
- Accessibility labels, identifiers, and roles from inside the picture. Public API does not reach them: the simulated app's process refuses the Accessibility API (-25204). The private API that does is ruled out by `docs/CLAUDE.md` section 4.
- `source.simulator`, fix mode, and the Project line for a simulator in Claude.
- Android emulators in the same pane, and other pictures of a screen (iPhone Mirroring, canvases).
- Shapes anywhere else. R124–R135 stand as they are.

Read `CLAUDE.md`; `specs/capture-shapes.md` R124–R127 and R135; `Locant/Resolve/ElementResolver.swift` (`HitRefiner`); `Locant/Resolve/ShapeFinder.swift`; `Locant/Capture/TextLineReader.swift`; and `shapeLevels` in `Locant/App/AppState.swift` and `Locant/Annotate/AnnotateSession.swift`.

## 1. Requirements

**R270. Recognizing it.** The hit is on a simulator's picture when all of these hold:
- It is a group of a web page with no children, at least 100 pt wide and tall.
- It, or a child of the same parent with the same frame within 1 pt, has subrole `AXWebApplication`.
- That node's title or description contains the name of a simulator that is booted now.

The three groups of Claude's picture overlap, and which one a hit test answers with is up to Chromium, so any of them will do. The name is the test because the rest of the title is translated. No app is named in the rule. Claude's own title is not proof enough alone: a stopped simulator's name is not booted, and another web page's canvas names none. `ElementSnapshot.streamedScreen` carries the picture's frame. If Claude ever publishes what is inside, the group has children, the rule stands down, and those elements answer.

The picture is not a tree still to be built, so the retry for empty groups (R3) takes it at once.

**R271. Where shapes are looked for.** Inside the picture, not in Claude's window (R127's bound). This holds in every action. The sample is then of the phone alone, at full scale.

**R272. What the pointer lands on,** in Point and Annotate:
1. The line of text within 2 pt (R276).
2. Else the smaller of two rectangles: the shape under the pointer (R127, with R274), and the smallest drawing whose bounds, grown by 2 pt, hold the pointer (R273). The shape, when both are the same rectangle within 2 pt.
3. **A button is one thing.** The shape right around 1 or 2 takes its place when the pointer is on its words or its icon:
   - It holds one line of text, and its shorter side is at most 5 times that line's height. The pointer is on that line, or on an icon ahead of it with nothing else on the shape. What comes after the words (a chevron, a microphone, a cross) is often a control of its own, and ⌥ goes outward, so from the button it could not be reached: it stays on its own.
   - Or it holds no line, and what is drawn on it is no longer than its shorter side, which is at most 5 times as long. A capsule of three icons is not one button; each icon stays on its own.
   - A shape in 2 that already has something on it is a button or a card itself, and stays.
4. Nothing of these, a blank background: today's ladder, which starts at the phone.

Snap and Text keep the ladder of shapes, as they do in Device Hub (R135): Text would read one line instead of the card, and Snap's first ⌥ from the window would land on a line.

A click that comes before hover has caught up with the pointer (more than 12 pt from the outline, 4 in Annotate) takes the phone. Such a click takes no shape anywhere today, and this does not change that.

**R273. A drawing** is what is drawn in one piece: edge samples (R127) joined where 3 pt or less apart, which holds an icon's strokes together. Its rectangle is their bounds. Left out are those under 6 pt on the longer side or 3 pt on the shorter (specks and dividers), those that span two opposite sides of the picture within 1 pt, and those of 60% of its area or more. Worked out once per sample. The strokes of a line of text are drawings too, a word or two each. Those at least half under the boxes of the lines (R276) are left out, or the pointer would land on half a line just past its box.

**R274. A shape there has an outline.** On each of its four sides, seen from outside, at least 80% of what the fill stopped at is an edge. A fill also stops where the color has drifted 24 levels from where it began. In a gradient or a photo that made bands and patches with no meaning, and there are many of those in an iPhone app. Measured on ten pictures, six of them simulator screens: a control or a card has at most 14% without an edge on its worst side, a band of an app icon's gradient 54% or more. Patches in a blurred photo lie anywhere between the two, so a few of those still pass.

**R275. ⌥** goes from there to the smallest drawing that holds it (a slider, from its knob; a card with a gradient, which has no shape), then to the shapes around it (R127), then to the phone and Claude's own containers as today. Each holds the one before, and two within 2 pt are one. A line read again keeps the level chosen before, as in Device Hub.

**R276. The text.** `TextLineReader` reads the whole picture once per change of its pixels, with Vision's accurate reading, detecting the language among Simplified Chinese and English. The fast reading, used for a card in Device Hub, misreads words here ("Vour" for "Your" at each of three sizes, "ses5ion" for "session" at the smallest). Accurate takes 75 to 190 ms for a phone and 155 to 350 ms for an iPad, about 410 ms the first time, in the background; hover goes on without lines until they land.
- Icons come back as characters: "つ" for a key, "→", "③". A line with kana or Hangul (which no reading is calibrated for, R135), or with fewer than two letters or digits, is dropped on its own. The others stand.
- An icon right before the words can be read into the line ("e, " ahead of a button's words). Nothing here tells the two apart, so the label carries it.
- One line is enough to have the spot read again when it lands, since no element behind it already says the same.

**R277. The payload.** Nothing new in the schema.
- A line is `staticText`, `rawRole` `LocantText`, its label the text as read.
- Anything else is `cluster`, `rawRole` `LocantShape`. Its members are the lines at least half inside it, as `staticText`.
- `path` has the one step: the element itself. The groups above it are Claude's page, and name nothing in the app.
- The Markdown of a line with nothing before it in `path` does not send the agent to the element around it. A shape with no members says so by leaving out the count and the Members line, which used to read "0 elements" and nothing.

## 2. Files

- New: `Locant/Resolve/StreamedScreen.swift` (R270, R272, R273, R275), `LocantTests/StreamedScreenTests.swift`.
- Changed:
  - `ElementResolver.swift`: `ElementSnapshot.streamedScreen`, `isEmptyGroup`, `isOnSimulatedScreen`, `textRung` with no answer.
  - `ShapeFinder.swift`: the outline (R274), drawings kept with the sample, `ShapeLookup.levels` with lines.
  - `AccessibilityReader.swift`: sets `streamedScreen`; the booted simulators, kept for 5 s.
  - `TextLineReader.swift`: the reading of a whole picture (R276).
  - `AppState.swift`, `AnnotateSession.swift`: the bound, and the lines handed to the ladder.
  - `MarkdownBuilder.swift` and the descriptions in `schema/capture.schema.json` (R277).
  - `README.md` (known limits).
- `CHANGELOG.md` waits for the release: the Library branch adds an Unreleased section at the same place. Its line: "**Point at what is inside a simulator in Claude.** Claude's desktop app shows a simulator as a picture, so Locant could only outline a whole card there. It now lands on the line of text, the icon, or the button under the pointer, and ⌥ goes out to the card. The capture has the words and the frame, and no identifier."

## 3. Tests

- `StreamedScreenTests`, on drawn pictures: recognition from each of the three groups, and each condition missing; the retry; drawings; every case of R272 and R275; members and path.
- `ShapeFinderTests`: a band of a gradient has no outline, a card has one, and neither changes what is found elsewhere.
- `TextLineReaderTests`: the whole-picture reading drops one line, not all; one line is an update.
- `MarkdownBuilderTests`: the wordings of R277.
- The existing tests pass.
- Against the simulator's own elements, read with a private API in a throwaway probe that stays out of the repo. Of 25 points spread over each element, the share that land on it at once, and at any ⌥ level. To land is to outline it (the two frames overlap by 45% or more of their union), or for a text one of its lines:

  | Screen, 629 pt tall | Elements | Before, at once / with ⌥ | Now, at once / with ⌥ |
  |---|---|---|---|
  | The iPhone app in the report, its cards and controls | 17 | 23% / 24% | 92% / 96% |
  | The same app's first screen, a form | 8 | 48% / 48% | 95% / 95% |
  | An iPad app with the keyboard up | 68 | 87% / 87% | 90% / 90% |

  At 0.75 and 1.39 times that size the shares are the same within one point. A point takes under 1 ms at the 95th percentile and at most 8, off the main actor, and the drawings of a sample 1 to 6 ms.
- Against a page of the same structure in Electron, read with the shipped `AccessibilityReader` through real Accessibility: the picture is recognized from the groups, and a paragraph, a button, a surface that names no simulator, and the page around it are not. The walk that lists a committed shape's members (R129) finds nothing in the picture, so the lines stay its members.
- By hand in the app, still open on Dec 27, 2026: hover and ⌥ over a simulator in Claude's pane.
