<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="site/assets/icon-dark.png">
    <img src="site/assets/icon-light.png" width="96" alt="">
  </picture>
</p>

<h1 align="center">Locant</h1>

<p align="center">
  <b>Point, don't describe.</b><br>
  Point at one element in a Mac app, an iPhone app in the iOS Simulator, or a web page, and say what should change.<br>
  Claude Code, Cursor, or Codex gets that element by name, with its image, your note, and often its source line.<br>
  Free for individuals, macOS 15+, Apple silicon and Intel. MCP server built in.
</p>

<p align="center">
  <a href="https://github.com/Malik1942/locant/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/Malik1942/locant?label=release&color=0A84FF"></a>
  <img alt="macOS 15+" src="https://img.shields.io/badge/macOS-15%2B-black?logo=apple">
  <a href="https://github.com/Malik1942/locant/releases"><img alt="Downloads" src="https://img.shields.io/github/downloads/Malik1942/locant/total?color=0A84FF"></a>
  <a href="LICENSE"><img alt="PolyForm Noncommercial" src="https://img.shields.io/badge/license-PolyForm_Noncommercial-blue"></a>
</p>

<p align="center">
  <a href="https://locant.malikzhang.com"><img src="site/assets/hero.gif" width="720" alt="The film, recorded: in the iPhone Simulator, Locant outlines the three Try asking rows of an app's Ask screen and the note reads These read like a list. Make them tappable pills. The capture is pasted into Cursor with its path, text in the image, and note; the agent changes AskView.swift and the rows come back as pills. Then on a website, Locant outlines the words drift away in the headline, a note is typed, and the agent's change makes them glow."></a>
  <br><sub>Point at an iPhone app and a website, say what's wrong, paste into the agent. Real takes; only the agent's wait is sped up.</sub>
</p>

<p align="center">
  <a href="https://locant.malikzhang.com">Website</a> ·
  <a href="https://github.com/Malik1942/locant/releases/latest/download/Locant.dmg">Download</a> ·
  <a href="#install">Homebrew</a> ·
  <a href="https://locant.malikzhang.com/compare/">Compared with React Grab</a> ·
  <a href="https://www.producthunt.com/posts/locant">Product Hunt</a>
</p>

## Why

A screenshot tells a coding agent roughly where something is. It then guesses which view drew it, and
the first guess is often wrong.

Every native Mac app already carries the answer in its accessibility tree: a role, a label, and often
the exact identifier the source code uses. Locant reads it. Press a hotkey, click one element in any
app, type what should change, press Enter. The clipboard now holds a Markdown payload with the
element's role, label, accessibility identifier, frame, and ancestry, plus a cropped PNG, so the agent
can grep for the right file on the first try.

Window-level tools give your agent the window. Locant gives it the element.

**Measured against a screenshot of the same element**, on Claude Code, graded blind. The agent had two
copies of the code and only one was on screen:

| | Locant | Screenshot |
|---|---|---|
| Runs that edited the wrong copy | **0 of 20** | 14 of 20 |
| Time to the right file (median) | **39 s** | 80 s |
| Cost per run | **$0.55** | $1.13 |

The setup, the tasks, and the results are in [the report](docs/video/11-measurement-worktrees.md).
[One night of captures](https://locant.malikzhang.com/oryne/) shows what a real redesign by pointing
looks like, before and after.

## FAQ

### Why does Claude Code keep editing the wrong button?

It is guessing. From a description or a screenshot, an agent searches for code that looks like what you
mean, and two buttons with the same label, or two copies of a view, look alike. Point at the button with
Locant and the agent gets that button's identifier, its place in the view tree, often its source line,
and, when Locant finds it, the folder the app was built from. The table above measures one such case: two
copies of the code, one on screen.

### How do I show Claude Code, Cursor, or Codex which UI element to change?

Press Control twice, click the element, type what should change, and press Return. Then paste into any
agent, or let Claude Code, Cursor, or Codex [fetch it over MCP](#or-let-the-agent-fetch-it).

### Is there something like Agentation for native Mac apps?

Locant is like Agentation, but for native Mac apps: SwiftUI, AppKit, Electron, and iPhone apps in the iOS
Simulator. It reads web pages too. [Locant, React Grab, and Agentation compared](https://locant.malikzhang.com/compare/).

### Is there a skill for my agent?

Yes. With Locant installed, `npx skills add Malik1942/locant` adds a skill that reads your latest capture
when you say "fix what I just pointed at".

## Install

```bash
brew install --cask Malik1942/locant/locant
```

1. Or [download Locant.dmg](https://github.com/Malik1942/locant/releases/latest/download/Locant.dmg) and
   drag Locant to Applications. Signed with a Developer ID and notarized, so it opens like any other app.
   Later versions install from inside the app, and the permissions carry over.
2. Launch it. There is no Dock icon; look for the pointing hand in the menu bar.
3. Allow the two permissions it asks for, in this order:
   - **Accessibility** reads what is under your cursor and listens for the hotkey. Without it nothing works.
   - **Screen Recording** captures the pixels of the element. macOS applies the grant only after Locant
     reopens, and offers Quit & Reopen when you turn it on; take it before the first capture.

   There is no third prompt. Nothing leaves the machine: no telemetry, no accounts. The one request Locant
   makes is a daily check for a newer release on GitHub. When you click Install and Relaunch, it downloads
   that release from GitHub. Turn the check off in Settings › General.
4. A one-page guide opens: every action, its hotkey, and the gestures on the overlay. Close it; reopen it
   any time from Settings › General. The first three times each action opens, a line at the bottom of the
   screen names its gestures, then fades by itself.

## Use

Three seconds, start to paste.

1. **⌃⌃** (double-tap Control within 350 ms), or click the ball. The screen freezes under the overlay.
   Hover to see the highlight and the label `role · identifier`. The label tells you before you click
   whether the element has a declared identifier, only a label, or no accessibility tree at all.
2. **Click** the element, or press **Return** while it is highlighted. Drag instead to capture a frame
   with everything inside it. **Option** steps to the parent, and again for the next level. Hold
   **Shift** and click to add more elements, from any app; the note then covers all of them.
3. **Type** what should change, press **Enter**. The payload is on the clipboard. **Esc** at any point
   cancels; nothing is written and the clipboard is untouched.

<p align="center">
  <img src="site/assets/overlay-note.jpg" width="720" alt="The equals key outlined in blue on the overlay, with a note field below reading make this key bigger, a Return button and an × at its right.">
</p>

**Many things at once: Annotate.** Press **⌃⌥1**, or hold the ball and release left. The screen stays
live. Click an element and type a note; it gets a number, and the next click starts the next mark. Scroll,
change pages, or switch apps in between: **Open**, above the note field, or a double-click uses the page
instead of marking it. **Esc** steps away and keeps the marks; **⌃⌥1** or **Continue** comes back.
**⌘Return** copies every note and one image with the numbers on it. Each mark is also saved as its own
capture.

**Every version: the Library.** Choose **Library** in the menu bar, or open Locant from Spotlight while it
runs. Each element you point at in an app you build is one row, with your latest note and every version of
it in order: a version is saved when you point at it again, and when your agent marks the capture done or
your app comes forward, if the element looks different. Click a version to compare two side by side, with a
slider, or by flipping; **⌥-click** another to compare with it. **Export** saves the comparison or every
version as one PNG. While the Library is open, Locant has a Dock icon.

Paste into your agent. Each capture also lands in `~/Pictures/Locant/` as a PNG and a JSON sidecar that
validates against [`schema/capture.schema.json`](schema/capture.schema.json).

```
## Locant capture (fix)
Image: /Users/you/Pictures/Locant/locant-simulator-20260913-153012-k7q2.png
App: Simulator (com.example.myapp) · Window: iPhone 17 Pro
Captured: 2026-09-13 15:30 · Image region: 450×130 pt @2x (element + 40 pt)
Project: /Users/you/Developer/MyApp

### Target element
button · id=captureButton
Frame: x=43 y=894 w=370 h=50
Path: application > window > group > group > button#captureButton

### Note
make this rounded, match the other pills
```

The image path comes first because terminal agents receive only the text on paste; the path lets them
open the PNG themselves.

## Or let the agent fetch it

Locant is its own MCP server. The app binary started with `--mcp` speaks MCP over stdio and reads the
sidecars in the capture folder; nothing to install, nothing runs until an agent starts it. Four tools:
`latest_capture`, `list_captures`, `get_capture`, `resolve_capture`. Every result is text with the image
path first; an image block is added only when the agent asks for it (`include_image`); there is never
`structuredContent`, so Codex sees the text too. When the newest capture is a mark of an Annotate round,
`latest_capture` returns the whole round, each mark with its capture id, and `list_captures` names the round
and the mark's place in it.

Connect from **Settings › Agents**: one row each for Claude Code, Cursor, and Codex, with Connect and
Disconnect. Each writes one server named `locant` into that agent's own user-level configuration. Or by
hand:

```bash
# Claude Code
claude mcp add --scope user locant -- /Applications/Locant.app/Contents/MacOS/Locant --mcp
# Codex
codex mcp add locant -- /Applications/Locant.app/Contents/MacOS/Locant --mcp
```

Cursor, in `~/.cursor/mcp.json` or a project's `.cursor/mcp.json`; Cursor asks once whether to enable
it, and the agent CLI needs `cursor-agent mcp enable locant`:

```json
{ "mcpServers": { "locant": { "command": "/Applications/Locant.app/Contents/MacOS/Locant", "args": ["--mcp"] } } }
```

Then say "fix what I just pointed at". The agent calls `latest_capture`, greps for the identifier,
edits, and may call `resolve_capture`, after which Locant keeps that capture past the retention period.
The server reads the folder chosen in Settings › Captures; `--folder <path>` names another.

### In Grok Bot

Grok Bot starts MCP servers on the bot's own cloud computer, where Locant isn't, and a pasted capture
reaches it as the image alone. It can run commands on your Mac, though, and the Locant skill in
[`plugins/locant`](plugins/locant) uses that: it starts `Locant --mcp` once on your Mac, reads the latest
capture, and opens its image. Set it up once:

- One bot: tell it "Save the skill at
  https://raw.githubusercontent.com/Malik1942/locant/main/plugins/locant/skills/locant/SKILL.md as a
  private skill named locant, word for word."
- Every bot: install the Locant plugin from Grok Bot's Marketplace once it is listed. In Cursor, add it
  now from Customize › From GitHub Repository with https://github.com/Malik1942/locant.

Then point, and say "fix what I just pointed at". The first time, Grok Bot asks to run commands on your
Mac.

## What it does

**Point**, the primary action

- **Element, identifier, path.** The accessibility identifier is what the agent greps for. The path
  says where in the tree the element sits.
- **Web pages and Electron apps too.** A web node carries its DOM id and class list
  (`button "Checkout" · #checkout-button · .btn.btn-primary`), the path shows each ancestor's id or
  first class, and the page URL is recorded; a `localhost` page counts as yours.
- **The component and its source line, on a local React page.** In Chrome, Edge, Brave, or Dia, a
  capture of a page your dev server serves also names the component that drew the element, its props,
  and two places in your code: `Source: …/src/Library.tsx:150:7` for the element's own JSX and
  `Rendered at: …/src/Library.tsx:93:24` for where the component is used. Each browser has to be allowed
  once, in Settings › Captures › Web pages.
- **Where it is in your code.** In a fix capture Locant reads your project folder while you type the
  note and looks the element up itself, so the agent starts at a file and a line:
  `In source: Oryne/Features/Library/LibraryView.swift:543 (the only file in the project with the string "Recent")`.
  When several files match, the one that also holds other text from the capture is named first; when
  the text is data, the line points at the fixed text beside it. A translated label is found through its
  key in your `.xcstrings` or `.strings`. On a local page the browser cannot be asked about (an Electron
  app you are building, or a browser Locant cannot ask), the DOM id and classes are looked up the same way; a list
  of utility classes (Tailwind) is found where the whole list is written on one line, and a text node is
  looked up by the element that holds it. A `Position: 3 of 12 alike on screen` line says where a row
  sits among the rows like it.
- **A ladder when there is no element.** Identifier, then label, then a drawn frame with every element
  inside it listed, then recognized text and the nearest labeled neighbors, then the image alone. The
  payload says which rung it reached.
- **Fix or reference is inferred.** Anything in the iOS Simulator, anything built on this Mac, and
  anything signed with your own Team ID counts as yours; the payload carries a `Project:` line. My Apps
  in Settings is only for what inference misses.
- **Files in Pictures, tagged in Finder** with Locant, the app, fix or reference, and the project.
  Optionally sorted into subfolders by app, project, or month.

**Four more actions**, on the same gesture. Hold the ball for half a second and release on one, or use
the hotkey.

- **Annotate** (⌃⌥1): many elements, each with its own note and number, copied together (above).
- **Snap** (⌃⌥2): the window under the cursor, or a dragged region, as a PNG. Option picks the
  element under the cursor instead, and again its parent, up to the window. Hold ⌘ at the click to
  keep it off disk.
- **Text** (⌃⌥3): the text in an element or a region, recognized, to the clipboard. Nothing on disk.
- **Color** (⌃⌥4): a magnifier follows the cursor; arrows nudge by a pixel, click copies the value.
  Hex, rgb(), hsl(), or SwiftUI Color, in sRGB or Display P3.

**And**

- **The Library.** Every element you point at in an app you build, with every version Locant saved:
  when you point at it again, and after the agent's edit, found again only by its identifier, DOM id, or
  label, and pictured from its own window. On by default; Settings › Captures › Save a version when your
  app changes turns the second kind off.
- **The floating ball**, a glass disc at the edge of the screen that stays out of the way until you
  reach for it. Turn it off in Settings; the hotkey works either way.
- **Retention.** Single captures older than 30 days go to the Trash; elements with two or more versions
  stay. Change the period, or keep everything.
- **Hotkeys you record**, a key with modifiers or a double-tap of one modifier, for Point and each action.
- **A daily update check**, and nothing else on the network beyond your own Mac: for the source line of
  a local web page, Locant reads that page's source maps from the dev server it came from.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="site/assets/settings-dark.png">
    <img src="site/assets/settings-light.png" width="592" alt="The Locant Settings window, General tab: the floating ball, sounds and haptic feedback, updates, the license, and Locant Help.">
  </picture>
  <br><sub>Settings (⌘,): General, Hotkeys, Captures, My Apps, Agents. Every default works on first launch.</sub>
</p>

<details>
<summary><b>Full feature reference</b></summary>

| | What it does |
|---|---|
| **Overlay** | The screen freezes under a dimmed frame. Hover picks the smallest real control near the cursor and sticks to it across padding; a whole-window group appears only in blank areas. The label reads `role · identifier`, or the label, or a symbol name, so you know what the agent will get before you click. Return takes the highlighted element; Esc cancels everywhere. |
| **Drawn frames** | Drag on the overlay to capture a frame and every element inside it (`### Elements in frame`). When nothing has an identifier, the text in the image is recognized and listed, and the nearest labeled elements are named (`### Text in image`, `### Nearby`). A dragged region for Snap or Text waits with handles until Return (**Adjust selection**, on by default). |
| **Desktop and menu bar** | Targets too. Desktop icons resolve through Finder, widgets through Notification Center, menu titles through the app that owns the menu bar, status items through Control Center or the app that placed them (`menuExtra · id=com.apple.menuextra.wifi`), Dock items through the Dock. A normal window in front of any of these wins. |
| **Mode inference** | Fix mode for your own code, reference mode for everything else. Signals: the iOS Simulator, a build found through DerivedData, a folder with an Xcode project or `Package.swift`, a bundle signed with your Team ID. When a project folder is found the payload carries `Project:`. My Apps overrides. |
| **Payload** | One pasteboard item carrying both the PNG and the Markdown. The Markdown is derived from the JSON sidecar, never the other way around; the schema is the only contract with the outside. A failed capture never touches the clipboard. |
| **Library** | Captures of one element in an app you build join as its versions, computed from the sidecars each time: by identifier, then source line, then DOM id, then label, on the same page, never across a conflict. Pointing at it again is a version (an identical picture joins the last one instead). After `resolve_capture`, and each time the app comes forward within a day, Locant finds the element again by its identifier, DOM id, or label only, pictures it from its own window (a window covered entirely, minimized, or on another Space is skipped), and saves a version when it looks different, with the git facts (commit at capture time versus HEAD, or the working tree). **Library** in the menu bar lists elements by day; an element's page compares two versions side by side, with a slider, or by flipping. **Export** writes a PNG of the comparison or of every version, with numbers and dates and no notes. Drag a version out for its PNG; ⌫ moves it to the Trash, with undo. Switch: Settings › Captures › Save a version when your app changes. |
| **Lifecycle** | Images older than the retention period (7, 30, 90 days, or forever) move to the Trash on launch and daily, with their sidecars. Every capture of an element with two or more versions stays, captures an agent marked `resolved` in the sidecar stay, and so do pinned ones (extended attribute `app.locant.pinned`). Actions that make text or a value keep nothing. |
| **The ball** | A 48 pt glass disc. Rests translucent, tucks into the nearest edge after two seconds without use (left, right, or the bottom beside the Dock; on a first launch, not until you have found it), wakes where it rests as the cursor approaches, starts Point on click. Hold half a second for the ring: Snap ↑, Text →, Color ↓, Annotate ←; release at center cancels. Drag it anywhere, or flick it at an edge and it tucks where it was heading. |
| **Hotkeys** | Point is ⌃⌃ (double-tap Control). Annotate, Snap, Text, and Color are ⌃⌥1 through ⌃⌥4, their place in the menu. Re-record or clear any of them in Settings › Hotkeys, which refuses a clash inside Locant and warns when a chord is also a macOS shortcut. A matched chord is swallowed before the frontmost app sees it. |
| **Feedback** | A light trackpad tap when the outline moves to a new element, when the ring opens and between its segments, and when a capture lands; a short, quiet note when a capture reaches the clipboard and a lower one when nothing did, fired with a tap of its own. The sounds follow the system's switch for interface sounds. Settings › General has a switch for each. |
| **Updates** | Once a day, 10 s after launch, Locant asks the GitHub releases API for the newest version and offers Install and Relaunch, Later, or Skip This Version. The request carries the version number and nothing else. Settings › General has the switch and Update. The first time a new version opens after an update, What's New says what moved, once; Settings › General opens it again. Install and Relaunch downloads the versioned dmg, checks that it is signed by the same Developer ID and notarized, moves the old copy to the Trash, puts the new one in its place, and reopens. Copies up to 1.3.1 update through the browser one last time. Where Locant can't replace itself (a disk image, Downloads, or a folder you can't write to), the alert says why and offers Download. |
| **Diagnostics** | Settings › General › Diagnostics puts one block on the clipboard for an issue: version, macOS, chip, displays, the two grants, hotkeys, settings, and the last failure's reason. Your user name is replaced by `~`; nothing from any capture; nothing is sent. |
| **Nothing to notice** | No Dock icon, except while the Library is open. Idle memory under 30 MB. Locant never appears in its own captures. |

</details>

## Works where you work

- **Agents:** Claude, Claude Code, Cursor, Codex, ChatGPT, Gemini, Muse, Grok Bot, Antigravity, and anything else
  that takes a paste.
- **Browsers:** Chrome, Safari, Edge, Firefox, Brave, Dia. In Chrome, Edge, Brave, and Dia a local
  React page also gives its component and source line.
- **Apps:** the iOS Simulator, Mac apps in SwiftUI and AppKit, and Electron.

The payload is plain Markdown, so most agents take it on paste; Claude Code, Cursor, and Codex can also
fetch it over MCP.

<details>
<summary><b>What each agent did, and when it was tested</b></summary>

| Agent | Over MCP | On paste | Tested |
|---|---|---|---|
| Claude Code 2.1.272 | Works: `latest_capture` answered "what did I just point at" with the element, app, and image path | Markdown text; reads the PNG from the `Image:` path | Sep 15, 2026 |
| Cursor (agent CLI 2026.09) | Works, after `cursor-agent mcp enable locant`; the IDE prompts once instead | Markdown text; reads the path | Sep 15, 2026 |
| Codex CLI 0.147.0 | Works: same answer; `view_image` opens the path, image blocks are never sent unasked | Markdown text | Sep 15, 2026 |
| Claude 19.28495.1, the app | | The Markdown and the image, in Chat and in Code: your ⌘V pastes the text, Locant adds the image | Dec 16, 2026 |
| claude.ai in Dia 1.62.1 | | The Markdown and the image, the same way | Dec 16, 2026 |
| Cursor 3.23.12, the app | | The Markdown and the image: your ⌘V pastes the text, Locant adds the image | Oct 1, 2026 |
| ChatGPT 26.1212, the app, in Codex | | The Markdown and the image, the same way | Dec 16, 2026 |
| Gemini 1.156.8, the Mac app | | The Markdown and the image, the same way | Dec 16, 2026 |
| Muse 17.2 | | The Markdown and the image, the same way | Dec 16, 2026 |
| Grok Bot 1.9.0 | Fails (tested Oct 1, on 0.63.0): stdio connectors start on the bot's own cloud computer (`spawn … ENOENT`); the [Locant skill](#in-grok-bot) reads the capture on the Mac instead | The Markdown and the image, the same way | Dec 16, 2026 |
| Antigravity 2.41.1 | Not connected | The Markdown and the image, the same way; it keeps both from an ordinary paste too | Dec 16, 2026 |
| Gemini CLI | The snippet from Settings › Agents; untested | Markdown text; untested | |

Statuses say "untested" until someone tests them. A report of what your agent did with a payload, or
over MCP, is a welcome issue.

</details>

Ran it on a Mac that is not mine? The [tester form](https://github.com/Malik1942/locant/issues/new?template=tester.yml)
takes two minutes, and [`docs/rc-checklist.md`](docs/rc-checklist.md) lists what to try. Reports from a
Mac on macOS 15, an Intel Mac, a non-English system, or a second display are the ones still missing.

## Known limitations

SwiftUI, AppKit, and the iOS Simulator work best. Figma, games, and custom-drawn interfaces expose little
of their structure; there the agent gets the image and your note, and the payload says so.

<details>
<summary><b>The full list</b>: Electron, the Simulator, web pages, source lines, menus, hover</summary>

- Element quality follows the target app. SwiftUI, AppKit, and the iOS Simulator work well. Electron
  and Chromium apps (Claude, VS Code, Slack, Chrome) build their tree only when asked; Locant asks when
  you start a capture, and the tree takes from half a second to a few seconds to arrive (2 s for a React
  page in Electron 45). A click that beats it waits for it, up to 4 s, instead of recording nothing. Figma,
  games, and custom-drawn UIs expose little; Locant then records `element: null`, says so in the
  payload, and still gives the agent the image and your note.
- Hover picks the smallest control and sticks to it. Press Option to step to the parent.
- iOS Simulator: which app it is showing is inferred from the most recently launched simulated process.
  With two apps in one device, the newer one is assumed. The tree is built lazily; Locant retries for up
  to 600 ms before giving up. Xcode 27 shows simulators in Device Hub, which also shows physical devices:
  only a booted simulator there counts as the Simulator, and the app is the one on that device.
- A simulator in Claude's desktop app is a picture there, and names none of your app's elements. Locant reads
  its text line by line and finds the buttons, icons, and cards by their edges, so you can point at each. The
  capture has the words and the frame, no identifier, and is in reference mode. For your identifiers, point at
  the same screen in Simulator or Device Hub. Android emulators in that pane are not recognized.
- Web pages and Electron apps: the DOM id and class list come through, and the page URL; a `localhost`
  page is fix mode. Tested in Chromium browsers and Electron; Safari exposes the same attributes but
  has not been exercised.
- The component and source lines of a web element need a React development build on a local page
  (`localhost`, `127.0.0.1`, `*.local`), read in Chrome, Edge, Brave, or Dia: Vite, and Next.js with
  Turbopack or webpack. Chrome, Edge, and Brave need View › Developer › Allow JavaScript from Apple
  Events; Dia has no such switch and must be opened from Settings › Captures › Web pages each time it
  starts. Safari and Arc are not supported yet, Firefox and Claude's own Browser pane offer no way to
  ask, and an element a server component rendered gets the component's name without a line.
- The `In source` line is a lead, not proof. It finds strings written in the code: a label built at
  run time or read from your data is not found, and the line then says so or names the fixed text beside
  it. A button drawn with an SF Symbol reports the symbol's name where an identifier would be; Locant
  marks it and still looks it up. The folder is read for at most 0.8 s (8,000 source files); past that
  there is no line. `Position` counts what is on screen at that moment, so a list that sorts or scrolls
  moves it.
- A menu or a window that opened from the menu bar is captured as it was when Point opened, even when
  it closes at the click. A standard menu (an app's File menu, most status menus) closes as the overlay
  opens, so it is taken as one window, without its items.
- What an app shows only on hover (a hover menu, a card, a row's buttons) stays on the frozen screen,
  and you can point at what it holds: Locant reads the elements near the pointer before the overlay
  opens. Not when the menu is more than about 600 pt from the pointer, in the first capture over
  Chrome or an Electron app after it starts, or when a page hides its menu with opacity alone; there
  the outline is of what is behind. A web element that has left the page gets no source line.
- Snap opens on a normal window, or on the device's screen in Xcode 27's Device Hub; on the
  desktop, the menu bar, or the Dock they open on the largest element there is.

</details>

## Under the hood

Locant's event tap matches its hotkeys and passes every other key through untouched; nothing is
logged. One key it also watches: when you press ⌘V in a message box while the clipboard still holds a
capture, your keystroke pastes the text and Locant posts one paste of its own for the image, because
most agents keep only half of a capture pasted whole. To tell a message box from a terminal, a code
editor, or a canvas, it reads the kind, size, and class names of the element that has the caret, never
its text, and only while the clipboard holds a capture.
`defaults write com.malikzhang.deixis completesPaste -bool NO` turns that off. It never talks to the network except the release check and the update you install, and, for a local page's source lines, your own dev server, and stores nothing but its settings
and the captures you make.

<details>
<summary><b>How it works</b>: the hit test, the ladder, versions</summary>

```
Locant/
  Resolve/
    AccessibilityReader.swift  owns every AXUIElement on a background actor; nothing AX-typed leaves it
    ElementResolver.swift      raw attributes of one node → ResolvedElement, pure, fixture-tested
    RegionResolver.swift       what is inside a drawn frame, which of it is primary, what is near a point
    ModeInference.swift        is this the user's own code? Simulator, DerivedData, Xcode project, Team ID
  Capture/
    HotkeyMonitor.swift        double-taps and chords; one event tap serves every binding
    ContextCollector.swift     what the user was looking at when the hotkey fired
    SelectionOverlay.swift     the frozen frame, drawn from system constants
    ScreenCapture.swift        the cropped PNG, own windows excluded from every ScreenCaptureKit call
    TextRecognizer.swift       Vision, used only when the payload would otherwise be vague
    Magnifier.swift            Color: 15×15 native pixels at 10x, following the cursor
  Payload/
    MarkdownBuilder.swift      Capture → Markdown, pure, derived from the JSON and never the reverse
    PasteboardWriter.swift     one item with PNG and text, written only after the files exist
  Verify/
    AutoVerify.swift           when a relaunch of your app is a chance to capture the element again
    ElementRefinder.swift      the element again: its identifier, DOM id, or label on its page, nothing nearby
    ImageDiff.swift            does the element look different? channel tolerance, changed fraction
    GitFacts.swift             commit at capture vs HEAD or working tree, through /usr/bin/git, read-only
  Library/
    LibraryIndex.swift         elements and their versions, computed from the sidecars, which stay the only record
    LibraryWindow.swift        the window, its Dock icon while open, Move to Trash and undo
    LibraryView.swift          the list: days, elements, versions
    ElementPage.swift          one element: two versions compared, the strip, the info column
    LibraryExport.swift        the PNG of a comparison or of every version
  Store/
    FileStore.swift            PNG and sidecar, nothing written until both exist
    Lifecycle.swift            the retention sweep; versions, pinned and resolved captures stay
    Preferences.swift          UserDefaults; a fresh install works with every default
  Annotate/                    rounds of marks: the session, the bar, the tracker, the numbered image
  Launcher/                    the ball, its spring, and the ring
  Modules/                     Snap, Text, Color
```

**The hit test.** Accessibility calls run on a background actor and reads are cached for 400 ms, so
hover stays smooth even in the Simulator, where each read costs about 2 ms. The overlay asks for the
smallest real control near the cursor and keeps it across padding, so a button stays a button as you
cross its margin. Electron apps build their tree on first contact; the first hover sharpens after the
tree arrives.

**The ladder.** Every capture reaches for the best reference it can and says which rung it got:
an element with a declared identifier, an element with only a label, a drawn frame with its contents
listed, recognized text plus the nearest labeled neighbors, and finally the image alone with a line
telling the developer how to make the view addressable next time. The agent always gets something
to grep, or an honest `null`.

**The data contract.** The JSON sidecar is the source of truth and validates against
`schema/capture.schema.json`; the clipboard Markdown is derived from it. Field names are platform
neutral (`role`, `label`, `identifier`, `frame`, `path`), never AX-prefixed, so another platform could
write the same shape.

**Versions.** A Point capture in fix mode arms a watch for that app. When the agent marks it done, or the
app launches or comes forward within a day, Locant finds the element again by its identifier, DOM id, or
label, pictures it from its own window, and compares pixels with a tolerance that ignores a blinking caret
or an antialiasing wobble. Only a real change records git facts and appends an iteration to the sidecar;
an after is the element itself or nothing. The Library reads the sidecars each time it opens and joins
captures of one element by identifier, source line, DOM id, or label. Locant never commits, never
installs hooks, and never writes to your repository.

```bash
xcodebuild -project Locant.xcodeproj -scheme Locant test    # the tests over the pure functions; CI runs the same line
```

</details>

<details>
<summary><b>Scripting</b>: every setting is a <code>defaults</code> key</summary>

Settings live in `UserDefaults` under `com.malikzhang.deixis` (the bundle identifier kept its
pre-rename value on purpose, so permissions and settings survive updates). Locant reads them at
launch, so relaunch after writing.

```bash
defaults write com.malikzhang.deixis retentionDays -int 30            # 7, 30, 90, or 0 for forever
defaults write com.malikzhang.deixis collectsIterations -bool YES
defaults write com.malikzhang.deixis checksForUpdates -bool YES
defaults write com.malikzhang.deixis ballEnabled -bool YES
defaults write com.malikzhang.deixis ballAutoHide -bool YES
defaults write com.malikzhang.deixis adjustSelection -bool YES
defaults write com.malikzhang.deixis organization -string none        # none, byApp, byProject, byMonth
defaults write com.malikzhang.deixis colorFormat -string hex          # hex, rgb, hsl, swiftUI
defaults write com.malikzhang.deixis colorSpace -string sRGB          # sRGB, displayP3
defaults write com.malikzhang.deixis captureFolder -string ~/Pictures/Locant
```

Every capture is also a file: the JSON sidecar next to each PNG in the capture folder is the same
data the clipboard carries, so a script or an MCP server can read captures without the app.

</details>

<details>
<summary><b>Build from source</b></summary>

Needs Xcode 26 and macOS 15 or later. No third-party packages.

```bash
git clone https://github.com/Malik1942/locant.git
cd locant
xcodebuild -project Locant.xcodeproj -scheme Locant -configuration Release build
```

The project signs with the developer's Apple Development identity. On another machine, set your own
team in Signing & Capabilities, or sign ad hoc on the command line with
`CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual`. Ad hoc signatures change on every build, so macOS asks
for Accessibility and Screen Recording again after each rebuild; any real identity, including the free
Apple Development one that comes with an Apple ID, avoids that.

Releases are built by `scripts/release.sh` (Developer ID, hardened runtime, notarized, stapled) and
published as a GitHub release asset by `scripts/publish.sh`.

</details>

<details>
<summary><b>Troubleshooting</b></summary>

| Symptom | Fix |
|---|---|
| A permission switch is on but Locant still cannot capture, or the hotkey is dead after an update | macOS ties each grant to the app's signature, so a differently signed copy looks like a different app. In System Settings › Privacy & Security, remove Locant from Accessibility and Screen Recording and add `/Applications/Locant.app` again, or run `tccutil reset Accessibility com.malikzhang.deixis` and `tccutil reset ScreenCapture com.malikzhang.deixis`. |
| The first hover over VS Code, Slack, Chrome, or Claude is slow | Electron builds its accessibility tree when first asked, which takes up to a few seconds. Locant asks as the capture starts, and a click made before the tree arrives waits for it. Later hovers are instant. |
| The payload says `element: null` | The app exposes no accessibility tree there (Figma, games, canvases). If the view is yours, give it `.accessibilityElement()` and `.accessibilityIdentifier("…")`; Locant points at it next time. |
| A capture says "Capture failed" | Settings › General › Diagnostics › Copy: its Last failure line names what failed and why. Every failure is also in the system log, with no file names: `log show --last 1h --predicate 'subsystem == "com.malikzhang.deixis"'`. Paste either into an issue. |
| A hotkey also fires a macOS shortcut | Settings › Hotkeys shows the clash. Re-record the hotkey; the defaults (⌃⌃, ⌃⌥1 to 4) are chosen because nothing else uses them. |
| No pointing hand in the menu bar | On a notched MacBook the icon hides under the notch when the bar is full. The hotkey and the ball still work. |
| The Simulator element is missed right after launch | The simulated app's tree is built lazily. Locant retries for 600 ms; hover again. |
| Rebuilt from source and asked for permissions again | Ad hoc signing. Use a real identity; see Build from source. |

</details>

<details>
<summary><b>Uninstall</b></summary>

Locant leaves nothing running and nothing in Login Items. To remove it completely:

1. If Settings › Agents shows an agent as connected, click Disconnect; that removes the `locant`
   server from `~/.claude.json`, `~/.cursor/mcp.json`, or `~/.codex/config.toml`. (Or delete that one
   entry by hand later.)
2. Quit Locant from the menu bar and move `/Applications/Locant.app` to the Trash. With Homebrew:
   `brew uninstall --zap locant`, which also removes the settings.
3. Optional. The two privacy grants, the settings, and the captures:

```bash
tccutil reset Accessibility com.malikzhang.deixis
tccutil reset ScreenCapture com.malikzhang.deixis
defaults delete com.malikzhang.deixis
rm -r ~/Pictures/Locant        # your captures; keep them if you want them
```

The bundle identifier is `com.malikzhang.deixis`, the app's name before Sep 14, 2026, kept so that
permissions survive updates.

</details>

<details>
<summary><b>Prior art</b></summary>

Locant started in September 2026. Related, and worth your time:

- **Loupe** (open source since February 2026): point at a button, label, or menu in a running Mac app, leave
  a note, and your agent reads it. The closest to Locant for Mac apps.
- **Aki** (October 2026): point at anything on your Mac and send it to the right agent session, from a
  sidebar that also shows your sessions and limits.
- **Codex Appshots** and **Claude Desktop quick entry**: a whole window to one specific agent. Locant
  captures the element under the cursor and its crop, and puts it on the clipboard for any agent.
- **EYHN/appshots**: the open-source take on the same window-level idea.
- **Agentation**, **Stagewise**, **Cursor Design Mode**: click an element and get its CSS selector or
  DOM node. The same job, for web apps only.
- **Peekaboo**: the agent reads the accessibility tree itself over MCP. Locant is the human's half of
  that: the person chooses the element, the agent gets a reference.

Locant is not a screen recorder, GIF tool, or scrolling-capture tool; CleanShot X and a dozen
open-source alternatives own that.

</details>

<details>
<summary><b>The name</b></summary>

"Locant" is a term from chemical nomenclature. In a compound name such as 2-methylbutane, the "2" is
the locant: the number that tells you exactly which position on the carbon chain the methyl group is
attached to. Without it, the name describes a family of possible molecules. With it, one molecule,
unambiguously.

That is the job of this tool. A screenshot tells an agent roughly where something is. Locant tells it
exactly which element, with a reference the agent can grep for. Pronounced LOH-kant, two syllables.

Locant was called Deixis until Sep 14, 2026; tags up to v0.6.1 carry the old name.

</details>

## Contributing

Issues and PRs are welcome. The most useful bug report is the JSON sidecar of the capture
that went wrong, plus the name of the app you pointed at.

Questions, ideas, or something you built with it go in
[Discussions](https://github.com/Malik1942/locant/discussions); no bug needed.

## License

**Free for individuals.** Personal, noncommercial use is free under the
[PolyForm Noncommercial License](LICENSE), which also covers charities, schools, public research, and
government. One person building their own products, paid ones included, is free under an
[added permission](LICENSE-INDIVIDUALS.md).

**For work at a company or for a client:** try it free for 31 days under the
[PolyForm Free Trial License](LICENSE-TRIAL.md). After that you need a commercial license;
[write to me](https://www.malikzhang.com/#contact).

Locant asks which applies to you the first time it opens. The answer stays on your Mac, and
Settings › General changes it.

The source is here to read, build, and change on those terms, which makes it source-available, not
open source. Versions up to 1.4.1, and code published here before the license changed, stay under the
[MIT License](https://github.com/Malik1942/locant/blob/v1.4.1/LICENSE).
