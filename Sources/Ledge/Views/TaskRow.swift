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
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 2)
                .fill(item.list.color.color)
                .frame(width: 3, height: 26)
                .opacity(item.isCompleted ? 0.4 : 1)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    if item.isHighPriority && !item.isCompleted {
                        Image(systemName: "exclamationmark")
                            .font(.system(size: 10, weight: .heavy))
                            .foregroundStyle(Theme.overdue)
                    }
                    Text(item.title)
                        .font(.system(size: 13.5, weight: .medium))
                        .lineLimit(2)
                        .strikethrough(item.isCompleted, color: .secondary)
                        .foregroundStyle(item.isCompleted ? .secondary : .primary)
                }
                metadata
            }

            Spacer(minLength: 4)

            if !item.isCompleted {
                if focusing {
                    TimerPill(text: pomodoro.countdown,
                              systemImage: pomodoro.state.isRunning ? "pause.fill" : "play.fill",
                              prominent: true) { pomodoro.toggle() }
                } else if hovering {
                    TimerPill(text: formatCountdown(settings.pomodoro.duration(of: .focus)),
                              systemImage: "play.fill") {
                        pomodoro.startFocus(taskID: item.id, title: item.title)
                    }
                    .transition(.opacity)
                }
            }

            CheckCircle(isOn: item.isCompleted, tint: item.list.color.color) {
                if !item.isCompleted && settings.playSounds { NSSound(named: "Pop")?.play() }
                if !item.isCompleted && focusing { pomodoro.stop() }
                withAnimation(.snappy) { store.setCompleted(item.id, !item.isCompleted) }
            }

            Menu {
                TaskActions(item: item)
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 16, height: 20)
                    .contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .tint(.secondary)
            .opacity(hovering ? 1 : 0.45)
        }
        .padding(.leading, 8)
        .padding(.trailing, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(hovering ? theme.rowHover : theme.rowFill)
        )
        .contentShape(RoundedRectangle(cornerRadius: 11))
        .onHover { h in withAnimation(.easeOut(duration: 0.12)) { hovering = h } }
        .onTapGesture(count: 2) { router.editingTaskID = item.id }
        .contextMenu { TaskActions(item: item) }
    }

    @ViewBuilder private var metadata: some View {
        let parts = metadataParts
        if !parts.isEmpty {
            HStack(spacing: 4) {
                ForEach(Array(parts.enumerated()), id: \.offset) { index, part in
                    if index > 0 { Text("·").foregroundStyle(.tertiary) }
                    if !part.text.isEmpty {
                        Text(part.text).foregroundStyle(part.tint ?? .secondary)
                    }
                    if let icon = part.icon {
                        Image(systemName: icon).font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .font(.system(size: 11))
            .lineLimit(1)
        }
    }

    private struct Part { var icon: String?; var text: String; var tint: Color? }

    private var metadataParts: [Part] {
        var parts: [Part] = []
        let formatter = DueFormatter()
        if item.isCompleted, let done = item.completionDate {
            parts.append(Part(text: "Done \(formatter.timeLabel(done))"))
        } else if let due = item.due {
            let text: String
            if showDay {
                text = formatter.describe(due, hasTime: item.hasTime, now: now)
            } else {
                text = item.hasTime ? formatter.timeLabel(due) : "All day"
            }
            parts.append(Part(icon: item.recurrence != nil ? "repeat" : nil, text: text,
                              tint: isOverdue ? Theme.overdue : nil))
        }
        let hasNotes = !(item.notes ?? "").isEmpty
        parts.append(Part(icon: hasNotes ? "note.text" : nil, text: item.list.title))
        return parts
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
