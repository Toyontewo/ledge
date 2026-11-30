# Ledge: agent notes

- Builds with the Command Line Tools only; there is no Xcode on this machine. Keep it that way unless the owner says otherwise.
- SwiftUI's `@State` is a macro in the macOS 27 SDK and its plugin ships only with Xcode. Use `@ViewState` (typealias in `Views/Components.swift`) everywhere. `@Observable`, `@Environment`, `@FocusState`, `@Binding`, `@Bindable` work as normal. Avoid `#Preview`, `@Entry`, `@Animatable`.
- Swift Testing macros are unavailable too. Tests are plain functions run by `swift run LedgeChecks`; register new ones in `Sources/LedgeChecks/main.swift`.
- Verify UI changes with `.build/debug/Ledge --render-previews <dir>` and look at the PNGs.
- Tasks are Apple Reminders via EventKit. Don't add a separate task database. Local-only data (focus log, settings) lives in UserDefaults.
- No third-party packages without asking the owner.
- Run `swift run LedgeChecks` and `swift build` before calling anything done.
