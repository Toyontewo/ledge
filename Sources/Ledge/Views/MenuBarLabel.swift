import LedgeCore
import SwiftUI

/// What sits in the menu bar: the Ledge mark plus a count, the next task, or a live timer.
struct MenuBarLabel: View {
    @Environment(ReminderStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @Environment(PomodoroController.self) private var pomodoro

    var body: some View {
        if pomodoro.state.isActive {
            HStack(spacing: 4) {
                Image(systemName: pomodoro.state.phase.isBreak ? "cup.and.saucer.fill"
                      : (pomodoro.state.isRunning ? "timer" : "pause.circle"))
                Text(pomodoro.countdown).monospacedDigit()
            }
        } else {
            let now = Date()
            HStack(spacing: 4) {
                Image(nsImage: LedgeGlyph.image)
                switch settings.menuBarStyle {
                case .iconOnly:
                    EmptyView()
                case .count:
                    let n = store.remainingTodayCount(now: now)
                    if n > 0 { Text("\(n)").monospacedDigit() }
                case .nextTask:
                    if let next = nextTask(now: now) {
                        Text(next.count > 24 ? String(next.prefix(23)) + "…" : next)
                    }
                }
            }
        }
    }

    private func nextTask(now: Date) -> String? {
        if let id = settings.nowTaskID, let pinned = store.open.first(where: { $0.id == id }) {
            return pinned.title
        }
        return store.today(now: now).first?.title
    }
}
