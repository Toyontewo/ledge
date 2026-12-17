import LedgeCore
import SwiftUI

struct AddTaskField: View {
    @Environment(\.ledgeTheme) private var theme
    @Environment(ReminderStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @ViewState private var text = ""
    @ViewState private var listID: String?
    @FocusState private var focused: Bool

    private var parsed: ParsedTask { settings.parser.parse(text) }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 9) {
                Image(systemName: "plus")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 20, height: 20)
                    .background(Circle().fill(theme.accent))
                TextField("", text: $text, prompt: Text("New task"))
                    .textFieldStyle(.plain)
                    .font(.system(size: 13.5))
                    .focused($focused)
                    .focusEffectDisabled()
                    .onSubmit(add)
                ListMenu(listID: $listID)
                    .opacity(text.isEmpty && !focused ? 0.55 : 1)
            }
            .padding(.leading, 7)
            .padding(.trailing, 12)
            .padding(.vertical, 6)
            .ledgeGlass(theme, in: Capsule(), fallback: Color.primary.opacity(focused ? 0.075 : 0.05))
            .animation(.easeOut(duration: 0.15), value: focused)

            if !text.isEmpty && (parsed.hasSchedule || parsed.isHighPriority) {
                ParsePreview(parsed: parsed).padding(.leading, 8)
            } else if focused && text.isEmpty {
                Text(settings.dateLanguages.last.flatMap { $0 == .english ? nil : "Try “\($0.example)”" }
                     ?? "Try “call mom tomorrow 3pm” or “gym every mon”")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                    .padding(.leading, 10)
                    .transition(.opacity)
            }
        }
        .animation(.snappy(duration: 0.2), value: parsed.hasSchedule)
        .focusEffectDisabled()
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
        if store.add(settings.parser.parse(trimmed), listID: listID ?? settings.defaultListID) {
            text = ""
        }
    }
}

/// The single most important thing right now: the pinned task, or the first one due.
struct NowCard: View {
    @Environment(\.ledgeTheme) private var theme
    @Environment(ReminderStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @Environment(PomodoroController.self) private var pomodoro
    @Environment(PopoverRouter.self) private var router
    let item: TaskItem
    let isPinned: Bool
    var now: Date = Date()

    var body: some View {
        let focusing = pomodoro.isFocusing(on: item.id)
        let f = DueFormatter()
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: isPinned ? "pin.fill" : "arrow.right.circle.fill")
                    .font(.system(size: 10.5, weight: .semibold))
                Text(isPinned ? "Now" : "Up next")
                    .font(.system(size: 11.5, weight: .semibold))
                Spacer()
                if isPinned {
                    Button { settings.nowTaskID = nil } label: {
                        Image(systemName: "pin.slash").font(.system(size: 10.5, weight: .semibold))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .help("Unpin")
                } else {
                    Button { settings.nowTaskID = item.id } label: {
                        Image(systemName: "pin").font(.system(size: 10.5, weight: .semibold))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .help("Pin so it stays here")
                }
            }
            .foregroundStyle(theme.accent)

            VStack(alignment: .leading, spacing: 4) {
                Text(item.title)
                    .font(.system(size: 16, weight: .semibold))
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .onTapGesture(count: 2) { router.editingTaskID = item.id }
                HStack(spacing: 9) {
                    if let due = item.due {
                        let overdue = item.bucket(now: now) == .overdue
                        Label(f.describe(due, hasTime: item.hasTime, now: now),
                              systemImage: overdue ? "exclamationmark.circle" : (item.hasTime ? "clock" : "calendar"))
                            .foregroundStyle(overdue ? Theme.overdue : .secondary)
                    }
                    Text(item.list.title).foregroundStyle(.secondary)
                }
                .font(.system(size: 11.5))
                .labelStyle(TightLabel())
            }

            HStack(spacing: 8) {
                if focusing {
                    CapsuleButton(title: pomodoro.countdown,
                                  systemImage: pomodoro.state.isRunning ? "pause.fill" : "play.fill",
                                  prominent: true) { pomodoro.toggle() }
                } else {
                    CapsuleButton(title: "Focus \(settings.pomodoro.focusMinutes) min", systemImage: "play.fill",
                                  prominent: true) {
                        pomodoro.startFocus(taskID: item.id, title: item.title)
                    }
                }
                CapsuleButton(title: "Done", systemImage: "checkmark") {
                    SoundPlayer.play(.complete, settings: settings)
                    if focusing { pomodoro.stop() }
                    if isPinned { settings.nowTaskID = nil }
                    withAnimation(.snappy) { store.setCompleted(item.id, true) }
                }
                Spacer()
                Menu { TaskActions(item: item) } label: {
                    Image(systemName: "ellipsis").font(.system(size: 12, weight: .semibold)).frame(width: 22, height: 22)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .tint(.secondary)
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: Theme.groupRadius, style: .continuous)
                .fill(theme.accent.opacity(0.11))
        )
        .overlay(
            RoundedRectangle(cornerRadius: Theme.groupRadius, style: .continuous)
                .strokeBorder(theme.accent.opacity(0.22), lineWidth: 1)
        )
        .contextMenu { TaskActions(item: item) }
    }
}

struct TightLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 3) {
            configuration.icon.font(.system(size: 9.5, weight: .semibold))
            configuration.title
        }
    }
}

struct TodayPage: View {
    @Environment(\.ledgeTheme) private var theme
    @Environment(ReminderStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @Environment(PomodoroController.self) private var pomodoro
    @ViewState private var showDone = false

    var body: some View {
        let now = Date()
        let today = store.today(now: now)
        let anytime = settings.showAnytime ? store.anytime() : []
        let pinned = settings.nowTaskID.flatMap { id in store.open.first { $0.id == id } }
        let nowTask = pinned ?? today.first
        let todayRows = today.filter { $0.id != nowTask?.id }
        let anytimeRows = anytime.filter { $0.id != nowTask?.id }
        let showStrip = pomodoro.state.isActive && pomodoro.state.taskID != nowTask?.id

        VStack(spacing: 0) {
            AddTaskField()
                .padding(.horizontal, Theme.gutter)
                .padding(.bottom, 6)

            if showStrip {
                FocusStrip()
                    .padding(.horizontal, Theme.gutter)
                    .padding(.bottom, 4)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }

            FittedScroll(key: "today") {
                VStack(spacing: 0) {
                    if let nowTask {
                        NowCard(item: nowTask, isPinned: pinned != nil, now: now)
                            .padding(.top, 6)
                            .transition(.asymmetric(insertion: .scale(scale: 0.97).combined(with: .opacity),
                                                    removal: .opacity))
                            .id(nowTask.id)
                    }

                    if !todayRows.isEmpty {
                        SectionHeader(title: "Today", count: todayRows.count)
                        TaskGroup(items: todayRows, now: now) { $0.bucket(now: now) == .overdue }
                    }

                    if !anytimeRows.isEmpty {
                        Button {
                            withAnimation(Motion.page) { settings.anytimeExpanded.toggle() }
                        } label: {
                            HStack(spacing: 6) {
                                SectionHeader(title: "Anytime", count: anytimeRows.count)
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 9.5, weight: .bold))
                                    .foregroundStyle(.tertiary)
                                    .rotationEffect(.degrees(settings.anytimeExpanded ? 90 : 0))
                                    .padding(.top, 7)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(settings.anytimeExpanded ? "Hide tasks without a date" : "Show tasks without a date")
                        .accessibilityLabel("Anytime, \(anytimeRows.count)")
                        .accessibilityValue(settings.anytimeExpanded ? "expanded" : "collapsed")
                        if settings.anytimeExpanded {
                            TaskGroup(items: anytimeRows, now: now)
                                .transition(.opacity)
                        }
                    }

                    if nowTask == nil && anytimeRows.isEmpty {
                        TodayEmptyState(doneCount: store.doneToday.count)
                    }

                    if !store.doneToday.isEmpty {
                        Button {
                            withAnimation(.snappy) { showDone.toggle() }
                        } label: {
                            HStack(spacing: 6) {
                                SectionHeader(title: "Done today", count: store.doneToday.count)
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 9.5, weight: .bold))
                                    .foregroundStyle(.tertiary)
                                    .rotationEffect(.degrees(showDone ? 90 : 0))
                                    .padding(.top, 7)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        if showDone {
                            TaskGroup(items: store.doneToday, now: now)
                                .transition(.opacity)
                        }
                    }
                }
                .padding(.horizontal, Theme.gutter)
                .padding(.bottom, Theme.gutter)
                .animation(.snappy(duration: 0.3), value: today.map(\.id))
                .animation(.snappy(duration: 0.3), value: nowTask?.id)
            }
        }
        .animation(.snappy(duration: 0.25), value: showStrip)
    }
}

struct TodayEmptyState: View {
    @Environment(\.ledgeTheme) private var theme
    let doneCount: Int

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: doneCount > 0 ? "checkmark.seal.fill" : "sun.horizon.fill")
                .font(.system(size: 30))
                .foregroundStyle(doneCount > 0 ? theme.accent : Color.orange.opacity(0.85))
                .symbolRenderingMode(.hierarchical)
            Text(doneCount > 0 ? "All done for today" : "Nothing due today")
                .font(.system(size: 14, weight: .semibold))
            Text(doneCount > 0
                 ? "You finished \(doneCount) today."
                 : "Add something above, or press the shortcut from any app.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 26)
        .padding(.horizontal, 20)
        .ledgeGroup(theme)
        .padding(.top, 8)
    }
}

/// Compact running-timer bar when the timer is on something other than the Now card.
struct FocusStrip: View {
    @Environment(\.ledgeTheme) private var theme
    @Environment(PomodoroController.self) private var pomodoro
    @Environment(PopoverRouter.self) private var router

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: pomodoro.state.phase.isBreak ? "cup.and.saucer.fill" : "timer")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(theme.accent)
            VStack(alignment: .leading, spacing: 1) {
                Text(pomodoro.state.phase.label).font(.system(size: 11.5, weight: .semibold))
                if let title = pomodoro.taskTitle, !pomodoro.state.phase.isBreak {
                    Text(title).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer()
            TimerPill(text: pomodoro.countdown,
                      systemImage: pomodoro.state.isRunning ? "pause.fill" : "play.fill",
                      prominent: true) { pomodoro.toggle() }
            Button { router.tab = .focus } label: {
                Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold))
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help("Open Focus")
        }
        .padding(.leading, 12)
        .padding(.trailing, 10)
        .padding(.vertical, 7)
        .ledgeGlass(theme, tint: theme.accent.opacity(0.1), in: Capsule(), fallback: theme.accent.opacity(0.1))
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

        VStack(spacing: 0) {
            AddTaskField()
                .padding(.horizontal, Theme.gutter)
                .padding(.bottom, 6)
            FittedScroll(key: "upcoming") {
                VStack(alignment: .leading, spacing: 12) {
                    if groups.isEmpty {
                        UpcomingEmptyState()
                    }
                    ForEach(groups, id: \.key) { day, dayItems in
                        HStack(alignment: .top, spacing: 10) {
                            DateTile(day: day, now: now)
                            TaskGroup(items: dayItems, now: now) { _ in false }
                        }
                    }
                }
                .padding(.horizontal, Theme.gutter)
                .padding(.top, 6)
                .padding(.bottom, Theme.gutter)
            }
        }
    }
}

/// Calendar-style day marker for the Upcoming list.
struct DateTile: View {
    @Environment(\.ledgeTheme) private var theme
    let day: Date
    let now: Date

    var body: some View {
        let cal = Calendar.current
        let isTomorrow = cal.isDate(day, inSameDayAs: cal.date(byAdding: .day, value: 1, to: now)!)
        let f = DateFormatter()
        VStack(spacing: 0) {
            Text({ f.setLocalizedDateFormatFromTemplate("EEE"); return f.string(from: day).uppercased() }())
                .font(.system(size: 9.5, weight: .bold))
                .foregroundStyle(isTomorrow ? theme.accent : .secondary)
            Text("\(cal.component(.day, from: day))")
                .font(.system(size: 19, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(isTomorrow ? theme.accent : .primary)
        }
        .frame(width: 40)
        .padding(.top, 8)
        .help(DueFormatter().longDay(day))
    }
}

struct UpcomingEmptyState: View {
    @Environment(\.ledgeTheme) private var theme
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "calendar.badge.checkmark")
                .font(.system(size: 28))
                .foregroundStyle(theme.accent)
                .symbolRenderingMode(.hierarchical)
            Text("Nothing upcoming").font(.system(size: 14, weight: .semibold))
            Text("Nothing is scheduled after today.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 26)
        .ledgeGroup(theme)
    }
}
