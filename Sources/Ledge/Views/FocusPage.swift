import LedgeCore
import SwiftUI

struct FocusPage: View {
    @Environment(\.ledgeTheme) private var theme
    @Environment(PomodoroController.self) private var pomodoro
    @Environment(AppSettings.self) private var settings
    @Environment(ReminderStore.self) private var store
    @ViewState private var showLengths = false

    var body: some View {
        @Bindable var settings = settings
        let state = pomodoro.state
        let candidates = store.today(now: Date()) + store.anytime()

        VStack(spacing: 14) {
            ZStack {
                Circle()
                    .stroke(Color.primary.opacity(0.08), lineWidth: 9)
                Circle()
                    .trim(from: 0, to: state.isActive ? pomodoro.progress : 0)
                    .stroke(state.phase.isBreak ? Color.green : theme.accent,
                            style: StrokeStyle(lineWidth: 9, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 0.9), value: pomodoro.progress)
                VStack(spacing: 4) {
                    Text(state.phase.label.uppercased())
                        .font(.system(size: 10.5, weight: .semibold))
                        .tracking(0.8)
                        .foregroundStyle(.secondary)
                    Text(pomodoro.countdown)
                        .font(.system(size: 40, weight: .semibold, design: .rounded).monospacedDigit())
                        .contentTransition(.numericText(countsDown: true))
                    Text(sessionDots(state))
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 170, height: 170)
            .padding(.top, 6)

            Menu {
                Button("No task") { pomodoro.startFocusTarget(nil) }
                Divider()
                ForEach(candidates) { item in
                    Button(item.title) { pomodoro.startFocusTarget(item) }
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "scope").font(.system(size: 11))
                    Text(pomodoro.taskTitle ?? "Pick a task to focus on")
                        .font(.system(size: 12, weight: .medium))
                        .lineLimit(1)
                }
            }
            .menuStyle(.borderlessButton)
            .fixedSize()

            HStack(spacing: 10) {
                Button { pomodoro.stop() } label: {
                    Image(systemName: "arrow.counterclockwise").frame(width: 30, height: 30)
                }
                .help("Reset")
                .disabled(!state.isActive && state.completedInCycle == 0)

                Button {
                    if state.isActive { pomodoro.toggle() } else { pomodoro.start() }
                } label: {
                    Label(state.isRunning ? "Pause" : (state.isActive ? "Resume" : "Start"),
                          systemImage: state.isRunning ? "pause.fill" : "play.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .frame(width: 110, height: 30)
                }
                .ledgeButtonStyle(theme, prominent: true)
                .tint(theme.accent)
                .keyboardShortcut(.space, modifiers: [])

                Button { pomodoro.skip() } label: {
                    Image(systemName: "forward.end.fill").frame(width: 30, height: 30)
                }
                .help("Skip to next phase")
            }
            .ledgeButtonStyle(theme)
            .controlSize(.regular)

            HStack(spacing: 14) {
                Stat(value: "\(pomodoro.sessionsToday)", label: "sessions today")
                Stat(value: "\(pomodoro.minutesToday)", label: "focus minutes")
            }

            VStack(alignment: .leading, spacing: 8) {
                Button {
                    withAnimation(.snappy) { showLengths.toggle() }
                } label: {
                    HStack {
                        Text("Timer lengths").font(.system(size: 12, weight: .medium))
                        Spacer()
                        Text("\(settings.pomodoro.focusMinutes) / \(settings.pomodoro.shortBreakMinutes) / \(settings.pomodoro.longBreakMinutes) min")
                            .font(.system(size: 11).monospacedDigit())
                            .foregroundStyle(.secondary)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.secondary)
                            .rotationEffect(.degrees(showLengths ? 90 : 0))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if showLengths {
                    PomodoroLengthControls(settings: $settings.pomodoro)
                }
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 11).fill(theme.rowFill))
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 14)
    }

    private func sessionDots(_ state: PomodoroState) -> String {
        let n = max(1, settings.pomodoro.sessionsBeforeLongBreak)
        let done = min(state.completedInCycle, n)
        return String(repeating: "●", count: done) + String(repeating: "○", count: n - done)
    }
}

private struct Stat: View {
    @Environment(\.ledgeTheme) private var theme
    let value: String
    let label: String
    var body: some View {
        VStack(spacing: 1) {
            Text(value).font(.system(size: 17, weight: .semibold, design: .rounded).monospacedDigit())
            Text(label).font(.system(size: 10.5)).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 11).fill(theme.rowFill))
    }
}

struct PomodoroLengthControls: View {
    @Binding var settings: PomodoroSettings

    var body: some View {
        VStack(spacing: 6) {
            MinuteStepper(title: "Focus", value: $settings.focusMinutes, range: 5...120, step: 5)
            MinuteStepper(title: "Short break", value: $settings.shortBreakMinutes, range: 1...30, step: 1)
            MinuteStepper(title: "Long break", value: $settings.longBreakMinutes, range: 5...60, step: 5)
            HStack {
                Text("Long break every").font(.system(size: 12))
                Spacer()
                Stepper("\(settings.sessionsBeforeLongBreak) sessions",
                        value: $settings.sessionsBeforeLongBreak, in: 2...8)
                    .font(.system(size: 12).monospacedDigit())
            }
            Toggle("Start breaks automatically", isOn: $settings.autoStartBreaks)
                .font(.system(size: 12))
            Toggle("Start next focus automatically", isOn: $settings.autoStartFocus)
                .font(.system(size: 12))
        }
        .toggleStyle(.switch)
        .controlSize(.mini)
    }
}

struct MinuteStepper: View {
    let title: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    let step: Int

    var body: some View {
        HStack {
            Text(title).font(.system(size: 12))
            Spacer()
            Stepper("\(value) min", value: $value, in: range, step: step)
                .font(.system(size: 12).monospacedDigit())
        }
    }
}

extension PomodoroController {
    /// Point the timer at a different task without resetting it.
    func startFocusTarget(_ item: TaskItem?) {
        setTarget(id: item?.id, title: item?.title)
    }
}
