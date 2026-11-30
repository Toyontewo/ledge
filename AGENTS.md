# Ledge: agent notes

- Builds with the Command Line Tools only; there is no Xcode on this machine. Keep it that way unless the owner says otherwise.
- SwiftUI's `@State` is a macro in the macOS 27 SDK and its plugin ships only with Xcode. Use `@ViewState` (typealias in `Views/Components.swift`) everywhere. `@Observable`, `@Environment`, `@FocusState`, `@Binding`, `@Bindable` work as normal. Avoid `#Preview`, `@Entry`, `@Animatable`.
- Swift Testing macros are unavailable too. Tests are plain functions run by `swift run LedgeChecks`; register new ones in `Sources/LedgeChecks/main.swift`.
- Verify UI changes with `.build/debug/Ledge --render-previews <dir>` and look at the PNGs. Liquid Glass is drawn by the window server and doesn't show in these snapshots, so previews render with glass off. `--show-panel --dump <file>` opens the real panel and writes its frame, background view tree and last close reason.
- The app uses an AppKit lifecycle (`Entry.main`, `AppDelegate`), not SwiftUI scenes. The menu bar item and dropdown are `PanelController` (NSStatusItem + borderless NSPanel), so the background (glass, opacity) is fully ours. Settings is `SettingsWindowController`.
- Design rules (keep them): one accent colour from settings; containers use `Theme.groupRadius` (14) via `ledgeGroup`, anything pressable or typeable is a capsule or circle, hover highlights inside groups use 10. Task rows sit in a `TaskGroup` with inset hairlines, checkbox on the left in the list colour. Section titles are sentence case, no uppercase tracking. No middle-dot chains. Motion only for feedback or state change.
- Settings is toolbar tabs (`SettingsPane`); keep each pane short enough to fit a laptop screen.
- Theme colours come from `@Environment(\.ledgeTheme)`; don't hard-code the accent. Glass goes on controls only (`ledgeGlass`, `ledgeButtonStyle`), never on task rows.
- Tasks are Apple Reminders via EventKit. Don't add a separate task database. Local-only data (focus log, settings) lives in UserDefaults.
- No third-party packages without asking the owner.
- Run `swift run LedgeChecks` and `swift build` before calling anything done.
