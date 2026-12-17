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
            // Reading `store.clock` makes this redraw the moment a task becomes due.
            let now = max(store.clock, Date())
            let dueNow = store.dueNowCount(now: now)
            HStack(spacing: 4) {
                Image(nsImage: LedgeGlyph.image)
                switch settings.menuBarStyle {
                case .iconOnly:
                    EmptyView()
                case .count:
                    // Only tasks whose time has come; a 9am task appears at 9:00, not before.
                    if dueNow > 0 {
                        // Badge, like a notification count: white on red reads on any menu bar.
                        Text("\(dueNow)")
                            .font(.system(size: 11, weight: .bold).monospacedDigit())
                            .foregroundStyle(.white)
                            .padding(.horizontal, dueNow > 9 ? 5 : 0)
                            .frame(minWidth: 16, minHeight: 16)
                            .background(Capsule().fill(Color(nsColor: .systemRed)))
                            .accessibilityLabel("\(dueNow) due")
                    }
                case .nextTask:
                    if let next = nextTask(now: now) {
                        HStack(spacing: 3) {
                            if dueNow > 0 { OverdueDot() }
                            Text(next.count > 24 ? String(next.prefix(23)) + "…" : next)
                        }
                    }
                }
            }
        }
    }

    private struct OverdueDot: View {
        var body: some View {
            Circle().fill(Theme.overdue).frame(width: 5, height: 5)
        }
    }

    private func nextTask(now: Date) -> String? {
        if let id = settings.nowTaskID, let pinned = store.open.first(where: { $0.id == id }) {
            return pinned.title
        }
        return store.today(now: now).first?.title
    }
}
