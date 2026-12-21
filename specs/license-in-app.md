# Locant: the app asks how you use it

**Status:** Spec written Dec 17, 2026, and approved by Malik the same day.

Locant's next version leaves MIT for PolyForm Noncommercial: free for individuals, with a 31-day trial for work at a company or for a
client (branch `am/noncommercial-license`). Someone who downloads the dmg never sees that: the app does not mention a license anywhere.
Locant also collects nothing, so nobody would know. This spec makes the app ask once, count the trial, and remind. It stops nobody. Its goal is that a company cannot say it
did not know, and that one willing to pay finds where.

Decided in conversation the same day: ask in the app, and notice a Mac that an organization manages. License keys wait for the first
company that asks for a license. Usage reporting and closing the source were turned down.

**Scope of this spec:** the question at launch (R224), a managed Mac (R225), the trial (R226), the reminder (R227), the Settings rows
(R228), what stays on the Mac (R229), and the words elsewhere (R230).

**Out of scope:** license keys, payment, and the commercial license itself; blocking or slowing any feature; a server; a warning before
the trial ends; noticing that a Mac becomes managed later.

Read `docs/CLAUDE.md`, `specs/first-run.md`, `specs/settings-cleanup.md` (R91, R92), `specs/capture-recovery.md` (R111), and the License
section of the README on `am/noncommercial-license`. Numbered from R224; `specs/annotate.md` ends at R223.

This spec changes two earlier requirements. A first launch opens with the question, before the two permission sentences of the PRD's
"Permissions (v0.1)", which stay as they are. `specs/settings-cleanup.md` R92's fourth group gains two rows (R228).

**It ships in the same release as the new license, never before it.** The question would be false under MIT.

## 0. Who is free

Malik decided on Dec 17, 2026: one person building their own products is free, also when they sell them. PolyForm Noncommercial alone
does not say so. Its Personal Uses section frees a person's project only "without any anticipated commercial application". So the license
branch adds a separate permission, `LICENSE-INDIVIDUALS.md`, beside the unmodified PolyForm text.

| Who | Answer in the app |
|---|---|
| One person, on their own projects and products, paid ones included | Personal |
| A company whose only owner and only worker is that person | Personal |
| Schools, charities, public research groups, government | Personal |
| An employee, for the employer | Work |
| A freelancer, for a client | Work |
| A company of two or more | Work |

## 1. Requirements

**R224. One question, once.** At launch, while no answer is stored, an alert asks before anything else starts. It comes before the
permission sentences, because the Screen Recording grant quits and reopens Locant and would cut off a later question.

> **How will you use Locant?**
> Choose Personal for your own projects, including products you sell on your own, or if you are at a school, a charity, a public
> research group, or in government.
>
> Choose Work for an employer, a client, or a company of two or more. It is free for 31 days, then needs a commercial license.
>
> By continuing you agree to the license.
>
> **Personal** · **Work** · **Read License**

- Neither answer is the default button, so Return does not choose one by reflex.
- **Read License** opens the terms (R228) in the browser and leaves the alert open.
- There is no way to skip it. If Locant quits with the alert open, the next launch asks again.
- **An updated install** gets the same alert with one paragraph first: "Locant's license changed with this version. Versions up to 1.4.1
  stay MIT." An install counts as updated when the help page was shown before (`hintCount("help") > 0`), read before this launch shows it.
- `Locant --mcp` and the test host never ask.

**R225. A managed Mac is asked once more.** After Personal, at launch or in Settings, Locant checks on the Mac whether an organization
manages it: `/usr/bin/profiles status -type enrollment`, with no administrator rights and a limit of 2 s. If the line `MDM enrollment:`
begins with `Yes`, a second alert asks:

> **An organization manages this Mac**
> If you use Locant for that organization's work, choose Work. Schools, charities, public research groups, and government stay on
> Personal.
>
> **Personal** · **Work**

Again neither is the default. It shows once per install (hint key `managedMac`), and the answer stands. Any other output, an error, or
no reply in time shows nothing. It is a question and never a verdict: a university's Mac is managed too, and many small companies manage
nothing.

**R226. The trial.** Choosing Work starts the trial on that calendar day and stores the date. That day is day 1 and day 31 is the last,
which is the Free Trial license's "less than 32 consecutive calendar days". A trial that starts Dec 17 runs through Jan 16 and has ended
on Jan 17.
- The start date is written once. Switching to Personal and back never starts a second trial.
- Days are counted in the Mac's calendar and time zone. A clock set to before the start counts as day 1.
- Nothing changes in the app during the trial or after it. No feature stops, slows, or marks its output.

**R227. The reminder.** Once the trial has ended and the answer is still Work, an alert says so 10 s after launch, and again every 7 days
for as long as that is true:

> **Your 31-day trial has ended**
> Using Locant for work now needs a commercial license. If you no longer use it for work, choose Personal in Settings › General.
>
> **Get a License** · **Later** · **I Have a License**

- **Get a License** opens `https://www.malikzhang.com/#contact`. The address is one constant, so a page with a price can replace it.
- **I Have a License** stores that answer and ends the reminders. Locant takes your word for it.
- It never opens over a capture, a paste in flight, an update being installed, or another alert. It waits until Locant is idle (`waitForIdle`, R111).
- While Locant runs, it checks once a day, as the update check does.

**R228. Settings › General.** The group with the version gains two rows after it:
1. **License**, a pop-up like Organize's: "Personal", "Work, trial until Jan 16" (after it ends, "Work, trial ended Jan 16"), "Work,
   licensed". Before a trial has started, the second reads "Work, 31-day trial". While the trial counts or has ended, **Get a License**
   shows before the pop-up.
2. **License terms** with **Show**, which opens the README's License section at the running version's tag:
   `https://github.com/Malik1942/locant/blob/v<version>/README.md#license`.

No line goes under either row (R91).

**R229. Nothing leaves the Mac.** The answer, the trial's first day, and the last reminder's date are three keys in Locant's own settings
(`licenseUse`, `trialStarted`, `lastLicenseReminder`). What `profiles` printed is read and dropped; only the fact that the second question
was shown is kept. Diagnostics says nothing about any of it, since people paste that block into public issues. Locant opens no connection:
the links open in your browser, on your click.

**R230. Words elsewhere.**
- **README:** the License section gains "Locant asks which applies to you the first time it opens. The answer stays on your Mac."
- **SECURITY.md:** "What Locant touches" gains one item: the question, the `profiles` check and when it runs, and that neither leaves the
  Mac. "What it never does" stays true as it is.
- **CHANGELOG**, and the release notes, open with the license change and then this question. People updating from 1.4.1 see neither
  before they install, because the update alert of 1.4.1 carries no release notes.
- **`docs/rc-checklist.md`:** step 2 begins with the question.
- The site's Settings screenshots are retaken in a follow-up.

## 2. Files

| File | Change |
|---|---|
| `Locant/Store/LicenseUse.swift` (new) | The pure part: the answer, the trial's days, when a reminder is due, reading the `profiles` output, the links, every sentence above |
| `Locant/App/LicensePrompt.swift` (new) | The three alerts, and running `profiles` |
| `Locant/Store/Preferences.swift` | The three keys |
| `Locant/App/LocantApp.swift` | R224 before `requestPermissionsIfNeeded()` |
| `Locant/App/AppState.swift` | R227's daily check, beside `scheduleUpdateChecks` |
| `Locant/App/SettingsView.swift` | R228 |
| README, SECURITY, CHANGELOG, `docs/rc-checklist.md` | R230 |

No new dependency, permission, target, or network call. No change to captures, sidecars, or the MCP server.

## 3. Tests and verification

**Unit tests** (`LicenseUseTests`, and the keys in `PreferencesTests`):
- **The trial:** day 1 on the start date; Dec 17 still counts on Jan 16 and has ended on Jan 17; a start at 11:59 pm; a daylight saving
  change inside it; a clock set back. Work, Personal, Work keeps the first start date.
- **The reminder:** due only for Work with an ended trial; not again within 7 days; never for Personal or licensed.
- **`profiles`:** `No`, `Yes`, `Yes (User Approved)`, empty output, and output without that line. The server's address never appears in
  what the function returns.
- **Words:** the updated install's extra paragraph, and the pop-up's titles before, during, and after a trial.

**On the Mac, by hand,** with `com.malikzhang.deixis` exported first and restored afterwards:
1. A fresh install: the question, then the permission sentences, then Help. Return alone chooses nothing. Read License opens the browser
   and the alert stays.
2. An update from 1.4.1 with its settings in place: the extra paragraph shows, and no hotkey or ball reacts until it is answered.
3. Work, then `trialStarted` set 40 days back: the reminder comes 10 s after launch, waits for an open capture to finish, and does not
   come back on the next launch.
4. Each Settings state at 480 pt, light and dark, with no row on two lines.
5. VoiceOver reads each alert, and Tab and Space can answer it.
6. `-licenseUse personal` as a launch argument skips the question without storing an answer, for automated runs.

**Not verifiable here:** this Mac is not managed (`MDM enrollment: No`). The `Yes (User Approved)` wording comes from the strings inside
`/usr/bin/profiles` and from [output an administrator posted](https://community.jamf.com/t5/jamf-pro/macos-10-13-2-and-quot-user-approved-mdm-enrollment-quot/m-p/200591/highlight/true).
One run on a company's Mac has to confirm R225 before anyone relies on it. If the wording differs, nothing is shown and nothing breaks.

## 4. Before the first company writes

Get a License leads to a contact page today. Whoever clicks it will ask what it costs, whether it is per person or per company, and for
something to sign. None of the three exists yet. They do not block this spec, but they are the next thing missing after it ships.
