import LedgeCore
import SwiftUI

struct AddTaskField: View {
    @Environment(\.ledgeTheme) private var theme
    @Environment(ReminderStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @ViewState private var text = ""
    @ViewState private var listID: String?
    @FocusState private var focused: Bool

    private var parsed: ParsedTask { TaskParser().parse(text) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: "plus")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(theme.accent)
                TextField("", text: $text, prompt: Text("Add a task, e.g. pay rent fri 9am"))
                    .textFieldStyle(.plain)
                    .font(.system(size: 13.5))
                    .focused($focused)
                    .onSubmit(add)
                ListMenu(listID: $listID)
                    .opacity(text.isEmpty ? 0.6 : 1)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 9)
            .ledgeGlass(theme, in: RoundedRectangle(cornerRadius: 12, style: .continuous),
                        fallback: Color.primary.opacity(0.03))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(focused ? theme.accent.opacity(0.6) : Color.primary.opacity(theme.useGlass ? 0 : 0.1),
                                  lineWidth: 1)
            )
            if !text.isEmpty && parsed.hasSchedule || parsed.isHighPriority {
                ParsePreview(parsed: parsed).padding(.leading, 4)
            }
        }
        .onAppear {
            listID = settings.defaultListID
            focused = true
        }
        .onReceive(NotificationCenter.default.publisher(for: .ledgePanelShown)) { _ in
            focused = true
        }
    }

    private func add() {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        if store.add(TaskParser().parse(trimmed), listID: listID ?? settings.defaultListID) {
            text = ""
        }
    }
}

struct TodayPage: View {
    @Environment(\.ledgeTheme) private var theme
    @Environment(ReminderStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @ViewState private var showDone = false

    var body: some View {
        let now = Date()
        let today = store.today(now: now)
        let anytime = settings.showAnytime ? store.anytime() : []
        let nowTask = settings.nowTaskID.flatMap { id in store.open.first { $0.id == id } }

        VStack(spacing: 0) {
            AddTaskField()
                .padding(.horizontal, 12)
                .padding(.bottom, 4)

            FocusStrip()
                .padding(.horizontal, 12)

            FittedScroll {
                LazyVStack(spacing: 5) {
                    if let nowTask {
                        SectionHeader(title: "Now")
                        TaskRow(item: nowTask, now: now)
                            .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(theme.accent.opacity(0.45), lineWidth: 1))
                    }

                    SectionHeader(title: "Today", trailing: DueFormatter().longDay(now))
                    let todayRows = today.filter { $0.id != nowTask?.id }
                    if todayRows.isEmpty {
                        EmptyRow(text: today.isEmpty ? "Nothing due today." : "Only your Now task is left.")
                    } else {
                        ForEach(todayRows) { item in
                            TaskRow(item: item, now: now, showDay: item.bucket(now: now) == .overdue)
                        }
                    }

                    let anytimeRows = anytime.filter { $0.id != nowTask?.id }
                    if !anytimeRows.isEmpty {
                        SectionHeader(title: "Anytime", count: anytimeRows.count)
                        ForEach(anytimeRows) { TaskRow(item: $0, now: now) }
                    }

                    if !store.doneToday.isEmpty {
                        Button {
                            withAnimation(.snappy) { showDone.toggle() }
                        } label: {
                            HStack {
                                SectionHeader(title: "Done today", count: store.doneToday.count)
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(.secondary)
                                    .rotationEffect(.degrees(showDone ? 90 : 0))
                                    .padding(.top, 8)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        if showDone {
                            ForEach(store.doneToday) { TaskRow(item: $0, now: now) }
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 12)
            }
        }
    }
}

struct EmptyRow: View {
    @Environment(\.ledgeTheme) private var theme
    let text: String
    var body: some View {
        Text(text)
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 12)
            .background(RoundedRectangle(cornerRadius: 11).fill(theme.rowFill))
    }
}

/// Compact running-timer bar shown above the list while a session is active.
struct FocusStrip: View {
    @Environment(\.ledgeTheme) private var theme
    @Environment(PomodoroController.self) private var pomodoro
    @Environment(PopoverRouter.self) private var router

    var body: some View {
        if pomodoro.state.isActive {
            HStack(spacing: 8) {
                Image(systemName: pomodoro.state.phase.isBreak ? "cup.and.saucer.fill" : "timer")
                    .foregroundStyle(theme.accent)
                VStack(alignment: .leading, spacing: 1) {
                    Text(pomodoro.state.phase.label)
                        .font(.system(size: 11, weight: .semibold))
                    if let title = pomodoro.taskTitle, !pomodoro.state.phase.isBreak {
                        Text(title).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                Spacer()
                TimerPill(text: pomodoro.countdown,
                          systemImage: pomodoro.state.isRunning ? "pause.fill" : "play.fill",
                          prominent: true) { pomodoro.toggle() }
                Button { router.tab = .focus } label: {
                    Image(systemName: "arrow.up.left.and.arrow.down.right").font(.system(size: 10, weight: .semibold))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("Open Focus")
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 7)
            .ledgeGlass(theme, tint: theme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous),
                        fallback: theme.accent.opacity(0.1))
            .padding(.top, 4)
        }
    }
}

struct UpcomingPage: View {
    @Environment(ReminderStore.self) private var store

    var body: some View {
        let now = Date()
        let cal = Calendar.current
        let items = store.upcoming(now: now)
        let groups = Dictionary(grouping: items) { cal.startOfDay(for: $0.due ?? now) }
            .sorted { $0.key < $1.key }
        let f = DueFormatter()

        VStack(spacing: 0) {
            AddTaskField()
                .padding(.horizontal, 12)
                .padding(.bottom, 4)
            FittedScroll {
                LazyVStack(spacing: 5) {
                    if groups.isEmpty {
                        SectionHeader(title: "Upcoming")
                        EmptyRow(text: "Nothing scheduled after today.")
                    }
                    ForEach(groups, id: \.key) { day, dayItems in
                        SectionHeader(title: f.dayLabel(day, now: now),
                                      trailing: f.longDay(day),
                                      count: dayItems.count)
                        ForEach(dayItems) { TaskRow(item: $0, now: now, showDay: false) }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 12)
            }
        }
    }
}
