# Menu bar task manager: build plan

Status: Phase 1 and the core of Phase 2 built (30-11-2026). See README for usage.

## Goal

A macOS menu bar app for capturing, scheduling and finishing tasks, plus a Pomodoro timer, with as few clicks as possible. Built for an ADHD workflow: capture in two seconds, check off in one click, see "what now" without opening a window.

References:
- Stint (menu bar habit tracker, macOS 14+): menu bar as the main surface, right-click to check off, timed goals that auto-complete, streaks, monthly calendar, rest days.
- Things 3: global Quick Entry hotkey, Today / Upcoming / Someday buckets, natural-language dates.
- Apple Reminders: due date + time, alerts, repeats, lists.

## Core decision: where tasks live

**Recommended: Apple Reminders as the backend (EventKit).**
- Tasks sync to iPhone, iPad and Watch through iCloud for free. Capture on the phone, check off on the Mac.
- Siri ("remind me to...") lands in the app automatically.
- No paid Apple Developer account needed. No server, no accounts.
- Limits: Reminders has no fields for Pomodoro data or estimates, so those live in a small local store keyed by reminder ID.

Alternative: standalone local database. Full control over fields, but no phone sync unless we pay for iCloud entitlements ($99/yr Apple Developer Program).

## Stack

- Swift 6 + SwiftUI, `MenuBarExtra` with a window-style popover.
- AppKit `NSPanel` for the floating Quick Entry window.
- EventKit (Reminders), UserNotifications (alerts, Pomodoro end), Carbon hotkey API for the global shortcut (no third-party packages).
- Local JSON or SQLite for Pomodoro sessions and settings.
- Target macOS 15+ (runs on your macOS 27).
- Built as a Swift package plus a script that assembles and ad-hoc signs the `.app`. Works with the Command Line Tools already installed. Without Xcode, SwiftUI `@State` and Swift Testing macros are unavailable; see AGENTS.md for the workarounds.

## Features by phase

### Phase 1: MVP (usable daily). Built
- Menu bar icon showing today's remaining count (or nothing, configurable).
- Popover: Today list (overdue + due today), one-click checkbox, hover for edit / snooze / delete.
- Inline add field at the top of the popover, focused on open.
- Natural-language parsing: "call mom tomorrow 3pm", "pay rent fri", "gym every mon".
- Due date + time picker, notification at due time.
- Sections: Today, Upcoming (7 days), No date, Completed today (with undo).
- Global hotkey (e.g. ⌥Space) opens Quick Entry from anywhere.
- Launch at login.

### Phase 2: Focus / Pomodoro. Built, except per-task session counts
- Start a Pomodoro on any task (right-click or play button).
- Live countdown in the menu bar ("🍅 18:42 Write proposal").
- Configurable work / short break / long break lengths, auto-start toggle.
- End-of-session sound + notification; option to mark task done.
- Daily focus totals and per-task session count.

### Phase 3: Plan the day
- "Plan my day" view: drag tasks into Today, rough time estimate per task, total vs. hours available.
- Timeline of today with calendar events (EventKit calendars, read-only).
- Snooze presets: later today, tonight, tomorrow, next week.
- Gentle nudges: overdue reminder once in the morning, end-of-day "what slipped" review.

### Phase 4: Consistency (Stint-style)
- Habits / recurring tasks with daily and weekly streaks.
- Monthly calendar heatmap, rest days that don't break streaks.
- CSV export.

### Later / maybe
- Widgets (needs Xcode), Shortcuts actions, keyboard-only navigation everywhere, themes.

## ADHD-specific choices
- One surface: everything reachable from the menu bar, no main window required.
- "Now" row: pin one task at the top so the next action is always visible.
- Low friction over completeness: title is the only required field.
- Completion feedback (small animation + sound, toggleable).
- No guilt UI: overdue items roll into Today instead of a red wall.

## Repo layout (planned)

```
Package.swift
Sources/App/            # SwiftUI views, menu bar, quick entry
Sources/Core/           # models, parsing, EventKit store, pomodoro engine
Tests/CoreTests/        # date parsing, pomodoro state machine
scripts/build-app.sh    # build, bundle Info.plist, ad-hoc sign, copy to ~/Applications
assets/
```

## Decisions (30-11-2026)
- Storage: Apple Reminders via EventKit.
- References: Stint and Things 3. Stint screenshots are a base, not a spec.
- Hotkey: ⌥Space default, rebindable in Settings.
- Pomodoro: 25 / 5 / 15, long break every 4, all editable in Settings.
- Local checkout: `~/Documents/Workspace/Apps/<AppName>`.
- Name: **Ledge** (bundle id `xyz.toyontewo.ledge`). Other shortlisted names: Tack, Daybook, Morrow.

## Design notes from the Stint screenshots
Keep:
- Translucent popover anchored to the menu bar icon, segmented control at the top (Today / History becomes Today / Upcoming / Focus).
- Rows: drag handle, colored SF Symbol, title, one line of metadata, round checkbox on the right, ⋯ menu.
- Inline timer pill on a row ("▶ 30:00") and the live countdown in the menu bar.
- Week grid of colored check squares for history, monthly calendar per item, a compact add form with icon + color + weekday chips.
- Section headers in small caps, "1/4" progress counter top-left.

Change for a to-do app:
- Due time and list name in the metadata line instead of streak text; overdue shown in amber, not red.
- Add field always at the top of Today, focused when the popover opens.
- Completed tasks collapse into a "Done today" section with undo.
- Habits get their own section once Phase 4 lands.
