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
        let ringColor = state.phase.isBreak ? Color.green : theme.accent

        VStack(spacing: 16) {
            if let checkIn = pomodoro.checkIn {
                CheckInCard(checkIn: checkIn)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
            ZStack {
                Circle()
                    .stroke(Color.primary.opacity(0.07), lineWidth: 12)
                Circle()
                    .trim(from: 0, to: state.isActive ? max(0.002, pomodoro.progress) : 0)
                    .stroke(
                        AngularGradient(colors: [ringColor.opacity(0.55), ringColor],
                                        center: .center, startAngle: .degrees(0), endAngle: .degrees(360 * max(0.01, pomodoro.progress))),
                        style: StrokeStyle(lineWidth: 12, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 0.95), value: pomodoro.progress)
                VStack(spacing: 6) {
                    Label(state.phase.label, systemImage: state.phase.isBreak ? "cup.and.saucer.fill" : "brain.head.profile")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(ringColor)
                    Text(pomodoro.countdown)
                        .font(.system(size: 46, weight: .semibold, design: .rounded).monospacedDigit())
                        .contentTransition(.numericText(countsDown: true))
                        .animation(.snappy, value: pomodoro.countdown)
                    SessionSegments(done: state.completedInCycle,
                                    total: settings.pomodoro.sessionsBeforeLongBreak,
                                    tint: theme.accent)
                }
            }
            .frame(width: 196, height: 196)
            .padding(.top, 8)

            Menu {
                Button("No task") { pomodoro.startFocusTarget(nil) }
                Divider()
                ForEach(candidates) { item in
                    Button(item.title) { pomodoro.startFocusTarget(item) }
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "scope").font(.system(size: 11, weight: .semibold))
                    Text(pomodoro.taskTitle ?? "Choose a task")
                        .font(.system(size: 12.5, weight: .medium))
                        .lineLimit(1)
                    Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .ledgeGlass(theme, in: Capsule(), fallback: Color.primary.opacity(0.06))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .tint(.primary)

            HStack(spacing: 18) {
                CircleButton(systemImage: "arrow.counterclockwise", size: 38, help: "Reset") { pomodoro.stop() }
                    .disabled(!state.isActive && state.completedInCycle == 0)
                    .opacity(!state.isActive && state.completedInCycle == 0 ? 0.4 : 1)
                CircleButton(systemImage: state.isRunning ? "pause.fill" : "play.fill", size: 58, prominent: true,
                             help: state.isRunning ? "Pause" : "Start") {
                    if state.isActive { pomodoro.toggle() } else { pomodoro.start() }
                }
                .keyboardShortcut(.space, modifiers: [])
                CircleButton(systemImage: "forward.end.fill", size: 38, help: "Skip to next phase") { pomodoro.skip() }
            }

            Text(statsLine)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 10) {
                Button {
                    withAnimation(.snappy) { showLengths.toggle() }
                } label: {
                    HStack {
                        Label("Timer lengths", systemImage: "slider.horizontal.3")
                            .font(.system(size: 12.5, weight: .medium))
                        Spacer()
                        Text("\(settings.pomodoro.focusMinutes) / \(settings.pomodoro.shortBreakMinutes) / \(settings.pomodoro.longBreakMinutes) min")
                            .font(.system(size: 11.5).monospacedDigit())
                            .foregroundStyle(.secondary)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(.tertiary)
                            .rotationEffect(.degrees(showLengths ? 90 : 0))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if showLengths {
                    PomodoroLengthControls(settings: $settings.pomodoro)
                        .transition(.opacity)
                }
            }
            .padding(12)
            .ledgeGroup(theme)
        }
        .padding(.horizontal, Theme.gutter)
        .padding(.bottom, Theme.gutter)
        .animation(.snappy, value: pomodoro.checkIn)
    }

    private var statsLine: String {
        let s = pomodoro.sessionsToday
        if s == 0 { return "No sessions yet today" }
        return "\(s) session\(s == 1 ? "" : "s") today, \(pomodoro.minutesToday) min focused"
    }
}

/// Asks what's next right after a session ends. Mirrors the notification's buttons,
/// so it works even when macOS notifications are off.
struct CheckInCard: View {
    @Environment(\.ledgeTheme) private var theme
    @Environment(PomodoroController.self) private var pomodoro
    @Environment(AppSettings.self) private var settings
    let checkIn: CheckIn

    var body: some View {
        let p = settings.pomodoro
        let next = pomodoro.state.phase
        let breakText = "\(Int(p.duration(of: next) / 60)) min \(next == .longBreak ? "long break" : "break")"

        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: checkIn.kind == .focusDone ? "checkmark.circle.fill" : "cup.and.saucer.fill")
                    .font(.system(size: 18))
                    .foregroundStyle(checkIn.kind == .focusDone ? theme.accent : .green)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 13.5, weight: .semibold))
                    Text(question(breakText: breakText))
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Button { pomodoro.checkIn = nil } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9.5, weight: .bold))
                        .frame(width: 20, height: 20)
                        .background(Circle().fill(Color.primary.opacity(0.07)))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("Dismiss")
            }
            HStack(spacing: 6) {
                buttons
            }
        }
        .padding(12)
        .ledgeGroup(theme)
    }

    private var title: String {
        switch checkIn.kind {
        case .focusDone: checkIn.taskTitle.map { "Focus done: \($0)" } ?? "Focus done"
        case .breakDone: "Break's over"
        }
    }

    private func question(breakText: String) -> String {
        let s = settings.pomodoro
        switch (checkIn.kind, checkIn.nextStarted) {
        case (.focusDone, true): return "\(checkIn.minutes) min logged. Your \(breakText) has started. Keep going instead?"
        case (.focusDone, false): return "\(checkIn.minutes) min logged. Take a \(breakText), or keep going?"
        case (.breakDone, true): return "Next focus session started."
        case (.breakDone, false):
            return "Ready for session \(pomodoro.state.completedInCycle + 1) of \(s.sessionsBeforeLongBreak)?"
        }
    }

    @ViewBuilder private var buttons: some View {
        switch (checkIn.kind, checkIn.nextStarted) {
        case (.focusDone, true):
            CapsuleButton(title: "Take break", prominent: true) { pomodoro.checkIn = nil }
            CapsuleButton(title: "Keep going") { pomodoro.keepGoing() }
            if checkIn.taskID != nil {
                CapsuleButton(title: "Mark done") { pomodoro.completeTask() }
            }
        case (.focusDone, false):
            CapsuleButton(title: "Start break", prominent: true) { pomodoro.start() }
            CapsuleButton(title: "Keep going") { pomodoro.keepGoing() }
            if checkIn.taskID != nil {
                CapsuleButton(title: "Mark done") { pomodoro.completeTask() }
            }
        case (.breakDone, true):
            CapsuleButton(title: "Got it", prominent: true) { pomodoro.checkIn = nil }
            CapsuleButton(title: "Stop for now") { pomodoro.stop() }
        case (.breakDone, false):
            CapsuleButton(title: "Start focus", prominent: true) { pomodoro.start() }
            CapsuleButton(title: "Stop for now") { pomodoro.stop() }
        }
    }
}

/// Session progress toward the long break, as short capsules.
struct SessionSegments: View {
    let done: Int
    let total: Int
    let tint: Color

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<max(1, total), id: \.self) { i in
                Capsule()
                    .fill(i < done ? tint : Color.primary.opacity(0.13))
                    .frame(width: 14, height: 4)
            }
        }
        .animation(.spring(duration: 0.4), value: done)
        .accessibilityLabel("\(done) of \(total) sessions before the long break")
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
