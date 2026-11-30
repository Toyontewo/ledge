import LedgeCore
import SwiftUI

struct TaskRow: View {
    @Environment(\.ledgeTheme) private var theme
    let item: TaskItem
    var now: Date = Date()
    var showDay = true

    @Environment(ReminderStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @Environment(PomodoroController.self) private var pomodoro
    @Environment(PopoverRouter.self) private var router
    @ViewState private var hovering = false

    private var isOverdue: Bool { !item.isCompleted && item.bucket(now: now) == .overdue }
    private var focusing: Bool { pomodoro.isFocusing(on: item.id) }

    var body: some View {
        HStack(alignment: .top, spacing: 11) {
            CheckCircle(isOn: item.isCompleted, tint: item.list.color.color) {
                if !item.isCompleted && settings.playSounds { NSSound(named: "Pop")?.play() }
                if !item.isCompleted && focusing { pomodoro.stop() }
                withAnimation(.snappy) { store.setCompleted(item.id, !item.isCompleted) }
            }
            .padding(.top, 1)

            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    if item.isHighPriority && !item.isCompleted {
                        Text("!")
                            .font(.system(size: 13.5, weight: .heavy))
                            .foregroundStyle(Theme.overdue)
                    }
                    Text(item.title)
                        .font(.system(size: 13.5, weight: .regular))
                        .lineLimit(2)
                        .strikethrough(item.isCompleted, color: .secondary)
                        .foregroundStyle(item.isCompleted ? .secondary : .primary)
                }
                metadata
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            trailing
        }
        .padding(.leading, 9)
        .padding(.trailing, 8)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: Theme.hoverRadius, style: .continuous)
                .fill(hovering ? theme.rowHover : .clear)
        )
        .contentShape(RoundedRectangle(cornerRadius: Theme.hoverRadius))
        .onHover { h in withAnimation(.easeOut(duration: 0.12)) { hovering = h } }
        .onTapGesture(count: 2) { router.editingTaskID = item.id }
        .contextMenu { TaskActions(item: item) }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var trailing: some View {
        HStack(spacing: 4) {
            if !item.isCompleted && focusing {
                TimerPill(text: pomodoro.countdown,
                          systemImage: pomodoro.state.isRunning ? "pause.fill" : "play.fill",
                          prominent: true) { pomodoro.toggle() }
            } else if !item.isCompleted && hovering {
                Button {
                    pomodoro.startFocus(taskID: item.id, title: item.title)
                } label: {
                    Image(systemName: "play.fill")
                        .font(.system(size: 9, weight: .bold))
                        .frame(width: 22, height: 22)
                        .background(Circle().fill(Color.primary.opacity(0.07)))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(theme.accent)
                .help("Focus on this for \(settings.pomodoro.focusMinutes) min")
                .transition(.opacity.combined(with: .scale(scale: 0.8)))
            }
            Menu {
                TaskActions(item: item)
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 12, weight: .semibold))
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .tint(.secondary)
            .opacity(hovering ? 1 : 0)
        }
        .padding(.top, -1)
    }

    @ViewBuilder private var metadata: some View {
        let f = DueFormatter()
        HStack(spacing: 9) {
            if item.isCompleted, let done = item.completionDate {
                Text("Done \(f.timeLabel(done))")
            } else if let due = item.due {
                let text = showDay
                    ? f.describe(due, hasTime: item.hasTime, now: now)
                    : (item.hasTime ? f.timeLabel(due) : "All day")
                HStack(spacing: 3) {
                    Image(systemName: isOverdue ? "exclamationmark.circle" : (item.hasTime ? "clock" : "calendar"))
                        .font(.system(size: 9.5, weight: .semibold))
                    Text(text)
                    if item.recurrence != nil {
                        Image(systemName: "repeat").font(.system(size: 9, weight: .semibold))
                    }
                }
                .foregroundStyle(isOverdue ? Theme.overdue : .secondary)
            }
            Text(item.list.title)
            if let notes = item.notes, !notes.isEmpty {
                Image(systemName: "text.alignleft").font(.system(size: 9, weight: .semibold))
            }
        }
        .font(.system(size: 11.5))
        .foregroundStyle(.secondary)
        .lineLimit(1)
    }
}

/// Shared between the ⋯ menu and right-click.
struct TaskActions: View {
    let item: TaskItem
    @Environment(ReminderStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @Environment(PomodoroController.self) private var pomodoro
    @Environment(PopoverRouter.self) private var router

    var body: some View {
        if !item.isCompleted {
            Button("Start focus", systemImage: "play.fill") {
                pomodoro.startFocus(taskID: item.id, title: item.title)
            }
            if settings.nowTaskID == item.id {
                Button("Unpin from Now", systemImage: "pin.slash") { settings.nowTaskID = nil }
            } else {
                Button("Pin as Now", systemImage: "pin") { settings.nowTaskID = item.id }
            }
            Divider()
            Menu("Snooze") {
                ForEach(SnoozeOption.all(now: Date()), id: \.title) { option in
                    Button(option.title) { store.reschedule(item.id, to: option.date, hasTime: option.hasTime) }
                }
                if item.due != nil {
                    Divider()
                    Button("Remove date") { store.reschedule(item.id, to: nil, hasTime: false) }
                }
            }
            Menu("Move to") {
                ForEach(store.lists) { list in
                    Button(list.title) { store.move(item.id, toList: list.id) }
                        .disabled(list.id == item.list.id)
                }
            }
            Button(item.isHighPriority ? "Remove priority" : "Mark as priority") {
                store.togglePriority(item.id)
            }
        } else {
            Button("Mark as not done", systemImage: "arrow.uturn.backward") {
                store.setCompleted(item.id, false)
            }
        }
        Button("Edit…", systemImage: "pencil") { router.editingTaskID = item.id }
        Divider()
        Button("Delete", systemImage: "trash", role: .destructive) {
            if settings.nowTaskID == item.id { settings.nowTaskID = nil }
            store.delete(item.id)
        }
    }
}

struct SnoozeOption {
    let title: String
    let date: Date
    let hasTime: Bool

    static func all(now: Date, calendar: Calendar = .current) -> [SnoozeOption] {
        let today = calendar.startOfDay(for: now)
        func at(_ hour: Int, daysFromNow: Int = 0) -> Date {
            let day = calendar.date(byAdding: .day, value: daysFromNow, to: today)!
            return calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day)!
        }
        var options: [SnoozeOption] = []
        let inThreeHours = calendar.date(byAdding: .hour, value: 3, to: now)!
        if calendar.isDate(inThreeHours, inSameDayAs: now) {
            let rounded = calendar.date(bySetting: .minute, value: 0, of: inThreeHours) ?? inThreeHours
            options.append(SnoozeOption(title: "Later today", date: rounded, hasTime: true))
        }
        if now < at(18) { options.append(SnoozeOption(title: "This evening", date: at(19), hasTime: true)) }
        options.append(SnoozeOption(title: "Tomorrow", date: calendar.date(byAdding: .day, value: 1, to: today)!, hasTime: false))
        options.append(SnoozeOption(title: "Tomorrow morning", date: at(9, daysFromNow: 1), hasTime: true))
        let weekday = calendar.component(.weekday, from: today)
        let toMonday = (2 - weekday + 7) % 7 == 0 ? 7 : (2 - weekday + 7) % 7
        options.append(SnoozeOption(title: "Next week", date: calendar.date(byAdding: .day, value: toMonday, to: today)!, hasTime: false))
        return options
    }
}
