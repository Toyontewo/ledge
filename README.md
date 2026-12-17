<img src="assets/icon.svg" width="64" height="64" alt="Ledge icon">

# Ledge

A menu bar task manager for macOS, backed by Apple Reminders. Capture in two seconds, tick off in one click, run a focus timer on whatever you're doing. No main window, no account.

## Install

Needs macOS 15+ and the Xcode Command Line Tools (`xcode-select --install`). Full Xcode is not required.

```sh
scripts/build-app.sh --install   # builds, copies to ~/Applications/Ledge.app, launches
```

To share it, `scripts/make-dmg.sh` builds `build/Ledge-<version>.dmg`, a universal (Apple silicon + Intel) disk image with the drag-to-Applications layout. It's ad-hoc signed, not notarized, so the first open needs System Settings → Privacy & Security → Open Anyway. The download page is toyontewo.xyz/apps/ledge.

On first open, click **Connect Reminders**. To start at login: Settings → General → Open at login.

## Using it

| Action | How |
| --- | --- |
| Open the list | Click the ✓ in the menu bar |
| Quick actions (add, start or pause timer, settings) | Right-click the ✓ |
| Add a task from anywhere | **⌥Space**, type, Return (change in Settings) |
| Complete | Click the circle |
| Edit | Double-click a row, or ⋯ → Edit |
| Snooze, move, pin, prioritise | Right-click a row, or ⋯ |
| Focus on a task | Hover a row → ▶ 25:00 |
| Hide tasks with no date | Click **Anytime**. It starts closed, and stays that way until you open it |

Typing understands dates, times and repeats:

```
call mom tomorrow 3pm        pay rent fri            gym every mon 7am
dentist tmr at 9:30          standup today at 3      meds daily 8pm
take out trash tonight       follow up in 3 days     check oven in 20 min
tax 5th january              send invoice ! tomorrow (! = priority)
```

Dates also work in German, French, Spanish, Portuguese, Italian and Dutch (`morgen um 15 Uhr`, `vendredi prochain à 15h`, `mañana a las 3`). Ledge turns on the languages the Mac uses; change them in Settings → General → Read dates in.

Tasks live in Reminders, so they sync to iPhone, iPad and Watch, and Siri can add them. Timed tasks get a Reminders alert, which fires even when Ledge is closed.

**Appearance:** Settings → Appearance (Settings has tabs: General, Appearance, Focus, Sounds, Shortcut). Choose Liquid Glass, Clear Glass, Frosted or Solid, set background opacity (0% fully see-through, 100% solid), toggle glass on buttons and fields, pick an accent colour, and force light or dark. The panel stays open beside Settings while you adjust. Task rows never get glass, so text stays readable.

**Sounds:** Settings → Sounds. Pick a sound (or None) for completing a task, the end of a focus session and the end of a break, from the macOS alert sounds plus anything in `~/Library/Sounds`. Volume and an on/off switch are there too.

**Focus timer:** 25 / 5 / 15 minutes with a long break every 4 sessions by default. Change it in the Focus tab under *Timer lengths* or in Settings. While a timer runs, the menu bar shows the countdown.

## Development

```sh
swift build                                 # debug build
swift run LedgeChecks                       # core test suite (parser, timer, formatting)
.build/debug/Ledge --render-previews out/   # PNG screenshots of every screen with sample data (glass off)
open build/Ledge.app --args --show-panel --dump /tmp/panel.txt   # opens the real panel and writes its layout
scripts/build-app.sh                        # release .app in build/
```

Layout:

```
Sources/LedgeCore/     parser, due-date logic, Pomodoro state machine (pure Swift, no UI)
Sources/Ledge/Model/   ReminderStore (EventKit), settings, Pomodoro controller
Sources/Ledge/Views/   SwiftUI popover pages, editor, quick entry, settings
Sources/Ledge/System/  global hotkey, quick-entry panel, menu bar glyph, login item
Sources/LedgeChecks/   dependency-free test runner
scripts/               build-app.sh, make-icon.swift
```

See [PLAN.md](PLAN.md) for the roadmap.
