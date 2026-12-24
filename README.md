<p align="center"><img src="docs/images/icon.png" width="128" height="128" alt="Yonder's icon"></p>

# Yonder

A break reminder for your eyes. Every 20 minutes, Yonder covers the
screen for 15 seconds and asks you to look at something far away; then
your screen comes back, with a soft chime if you turn it on. That's the
heart of the 20-20-20 rule, and all Yonder does. A small alternative to
LookAway, written in Swift and AppKit with no dependencies.

![Yonder's break: a countdown ring and "Look away" over a blurred screen](docs/images/break.jpg)

## Install

Yonder needs macOS 14 or later on a Mac with Apple Silicon.

### With Homebrew (easiest)

```sh
brew install --cask chris-reusch/tap/yonder
```

Then open Yonder from Applications; it lives in the menu bar. Homebrew
downloads the latest release from this repository and clears macOS's
"downloaded from the internet" flag, so you can skip the next section.

### Or download it yourself

1. Download `Yonder-<version>.zip` from the
   [latest release](https://github.com/chris-reusch/yonder/releases/latest)
   and double-click it to unzip.
2. Drag `Yonder.app` into your Applications folder.
3. Open it. The first time, macOS stops it with a warning (see why below):
   - **macOS 15 or later:** click **Done** in the warning. Open **System
     Settings › Privacy & Security**, scroll down to the message about
     Yonder, click **Open Anyway**, and confirm with your password or Touch
     ID.
   - **macOS 14:** right-click (or Control-click) Yonder in Applications,
     choose **Open**, then click **Open** again.
   - Or in Terminal, before opening it:
     `xattr -dr com.apple.quarantine /Applications/Yonder.app`

You only do this once.

### Why macOS asks

macOS opens a downloaded app without asking only if Apple has *notarized*
it: an automated malware scan that Apple runs only for members of its paid
Apple Developer Program ($99 a year). Yonder is a free project that
doesn't pay for that, so its releases are signed but not notarized, and
that's all the warning means. Everything Yonder runs is built from the
source code in this repository, which you can read, or build yourself (see
*Build from source*) instead of downloading.

### Permissions

None. Yonder doesn't ask for Accessibility, Screen Recording or
notifications. The blur behind a break is drawn by macOS itself; Yonder
never sees what's on your screen.

## Privacy

Yonder doesn't collect or send anything. There's no telemetry, no
analytics and no crash reporting, and it never connects to the internet:
it contains no networking code at all. It doesn't log what you do. The
only things it stores are your choices in Settings and that Open at Login
has been set up, in `~/Library/Preferences/app.yonder.breaks.plist`.

## What it does

- **A 15-second break every 20 minutes of screen time.** Every display
  gets a cover: your screen, blurred and dimmed, with a countdown ring,
  "Look away", and Skip. When the 15 seconds are up, the cover fades
  away, without a sound unless you turn on the chime in Settings.
  **Skip** (or **Esc**) ends a break early, always without one.
- **Your app keeps its place.** A break doesn't switch apps or windows.
  While it's up, the keyboard is held, so typing pauses with your eyes;
  afterwards it goes back to the window you were in.
- **Only screen time counts.** Time away rests your eyes, so the count
  starts over after five minutes without the keyboard or mouse, while the
  screen is locked or the displays are off, and after the Mac sleeps.
  Reading without touching anything still counts, up to those five
  minutes.
- **Settings** (in the menu, or ⌘, while it's open) sets the timings:
  how often a break comes (1 to 240 minutes, 20 at first), how long it
  lasts (5 to 300 seconds, 15 at first), and how long without the
  keyboard or mouse counts as away (1 to 120 minutes, 5 at first). It
  also has the chime for when a break ends, off at first. Changes apply
  at once; a new pace starts the count over. Restore Defaults goes back
  to 20 minutes, 15 seconds, 5 minutes and no chime.
- **The menu-bar eye** shows how long until the next break, and has Take
  a Break Now, Pause for an Hour (the eye closes until then, or until
  Resume Breaks), Settings, Open at Login and Quit. The first launch from
  /Applications turns Open at Login on; after that, the menu item decides.

## Why it's light

- **One check every five seconds**, with a second of slack so macOS can
  run it alongside other work. Each check reads how long the keyboard and
  mouse have been idle and whether the screen is locked, two cheap system
  calls; nothing runs in between. No accessibility hooks, event taps or
  screen capture.
- **The covers exist only during a break.** The ring is a Core Animation
  layer that runs down by itself; the number updates five times a second,
  for those 15 seconds.
- About 12 MB of memory and a 170 KB binary.

## Build from source

```sh
scripts/bundle.sh          # builds build/Yonder.app
open build/Yonder.app
swift test                 # the schedule, the timings and Settings
```

Needs Swift 5.10 or later (Xcode or the Command Line Tools; the tests need
Xcode's XCTest). The script signs the app with the first Apple Development
identity in your keychain, or ad hoc if there is none;
`YONDER_SIGN_IDENTITY` picks another (see the script).

## How it works

| file | what |
|---|---|
| `Schedule.swift` | When the next break is due: screen time since the last break or time away, and pauses. Bookkeeping only, tested in `Tests/` |
| `BreakController.swift` | Checks the schedule every 5 s; time away (idle input, a locked screen, sleeping displays, wake from sleep) starts the count over |
| `BreakOverlay.swift` | The covers: non-activating panels above everything, on every display and Space; the countdown, Skip and Esc |
| `Timings.swift` | What's chosen in Settings, read from the defaults: the timings, kept within their ranges, and the chime |
| `SettingsWindow.swift` | The Settings window: number fields, steppers and a checkbox bound to the defaults |
| `AppDelegate.swift` | The menu-bar eye and its menu, Open at Login |

### Testing without waiting 20 minutes

Debug builds (and only those) read a few switches, in seconds, that win
over Settings: `YONDER_DEV_EVERY` (time between breaks),
`YONDER_DEV_BREAK` (a break's length) and `YONDER_DEV_AWAY` (idle time
that counts as away). `YONDER_DEV_BEHIND` puts the covers (and Settings)
under every window, silent and without the keyboard;
`YONDER_DEV_SAMPLE` draws the covers over a made-up backdrop instead of
your screen; `YONDER_DEV_SETTINGS` opens Settings at launch.

```sh
scripts/break-test.sh             # a 4 s break every 3 s, with and without the chime
scripts/break-test.sh break.png   # ... and a picture of a cover
```

The screen must be unlocked, with the displays on: otherwise Yonder
counts you as away and no break comes.

## Not yet

- Pausing by itself during calls, videos and screen sharing.
- A choice of sounds for the chime.
- A warning a few seconds before a break, with a way to put it off.

## License

MIT. See [LICENSE](LICENSE).
