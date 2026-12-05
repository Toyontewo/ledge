import EventKit
import LedgeCore
import SwiftUI

/// Reads and writes Apple Reminders. Everything in the UI is a `TaskItem` snapshot;
/// writes go through EventKit and then refresh.
@MainActor
@Observable
final class ReminderStore {
    enum Access: Equatable { case notDetermined, granted, denied }

    private(set) var access: Access = .notDetermined
    private(set) var open: [TaskItem] = []
    private(set) var doneToday: [TaskItem] = []
    private(set) var lists: [ListInfo] = []
    private(set) var defaultListID: String?
    var lastError: String?
    /// Bumped when a task crosses its due time or the day rolls over, so views that read it
    /// (the menu bar) redraw on the minute instead of waiting for the next refresh.
    private(set) var clock = Date()

    @ObservationIgnored private let eventStore = EKEventStore()
    @ObservationIgnored private var dueTimer: Timer?
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var observer: NSObjectProtocol?
    @ObservationIgnored private var dayTimer: Timer?
    @ObservationIgnored private let isPreview: Bool

    init() {
        isPreview = false
        access = Self.currentAccess()
        if access == .granted { start() }
    }

    /// Static data for screenshots and previews. Never touches EventKit.
    init(preview open: [TaskItem], done: [TaskItem], lists: [ListInfo]) {
        isPreview = true
        access = .granted
        self.open = open
        self.doneToday = done
        self.lists = lists
        self.defaultListID = lists.first?.id
    }

    private static func currentAccess() -> Access {
        switch EKEventStore.authorizationStatus(for: .reminder) {
        case .fullAccess: .granted
        case .notDetermined: .notDetermined
        default: .denied
        }
    }

    func requestAccess() async {
        do {
            let granted = try await eventStore.requestFullAccessToReminders()
            access = granted ? .granted : .denied
        } catch {
            access = .denied
            lastError = error.localizedDescription
        }
        if access == .granted { start() }
    }

    private func start() {
        guard observer == nil, !isPreview else { return }
        observer = NotificationCenter.default.addObserver(
            forName: .EKEventStoreChanged, object: eventStore, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        // "Done today" and "overdue" depend on the date; refresh every few minutes and at wake.
        dayTimer = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        refresh()
    }

    func refresh() {
        guard access == .granted, !isPreview else { return }
        generation += 1
        let gen = generation

        lists = eventStore.calendars(for: .reminder)
            .map { ListInfo(id: $0.calendarIdentifier, title: $0.title, color: RGBA($0.cgColor)) }
            .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        defaultListID = eventStore.defaultCalendarForNewReminders()?.calendarIdentifier

        let incomplete = eventStore.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: nil)
        let startOfToday = Calendar.current.startOfDay(for: Date())
        let completed = eventStore.predicateForCompletedReminders(withCompletionDateStarting: startOfToday,
                                                                  ending: nil, calendars: nil)
        Task {
            let openItems = await fetch(incomplete)
            let doneItems = await fetch(completed)
            guard gen == generation else { return }
            open = openItems
            doneToday = doneItems.sorted { ($0.completionDate ?? .distantPast) > ($1.completionDate ?? .distantPast) }
            clock = Date()
            scheduleDueTick()
        }
    }

    /// One-shot timer at the next due time (or midnight). Sleep is covered by the wake refresh.
    private func scheduleDueTick() {
        dueTimer?.invalidate()
        let dues = open.compactMap { t in t.due.map { (due: $0, hasTime: t.hasTime) } }
        let fire = TaskBucket.nextChange(dues: dues, now: Date())
        let timer = Timer(fire: fire.addingTimeInterval(0.5), interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.clock = Date()
                self.scheduleDueTick()
            }
        }
        timer.tolerance = 1
        RunLoop.main.add(timer, forMode: .common)
        dueTimer = timer
    }

    private func fetch(_ predicate: NSPredicate) async -> [TaskItem] {
        await withCheckedContinuation { continuation in
            eventStore.fetchReminders(matching: predicate) { reminders in
                continuation.resume(returning: (reminders ?? []).map(TaskItem.init))
            }
        }
    }

    // MARK: - Queries

    func item(id: String) -> TaskItem? {
        open.first { $0.id == id } ?? doneToday.first { $0.id == id }
    }

    func list(id: String?) -> ListInfo? {
        guard let id else { return nil }
        return lists.first { $0.id == id }
    }

    // MARK: - Writes

    private func reminder(_ id: String) -> EKReminder? {
        eventStore.calendarItem(withIdentifier: id) as? EKReminder
    }

    private func save(_ r: EKReminder) {
        do {
            try eventStore.save(r, commit: true)
            lastError = nil
        } catch {
            lastError = error.localizedDescription
        }
        refresh()
    }

    @discardableResult
    func add(_ parsed: ParsedTask, listID: String?) -> Bool {
        guard !isPreview else { return true }
        let r = EKReminder(eventStore: eventStore)
        r.title = parsed.title
        let calendar = listID.flatMap { eventStore.calendar(withIdentifier: $0) }
            ?? eventStore.defaultCalendarForNewReminders()
        guard let calendar else {
            lastError = "No Reminders list is available. Create one in the Reminders app."
            return false
        }
        r.calendar = calendar
        applyDue(parsed.dueDate, hasTime: parsed.hasTime, to: r)
        if let rec = parsed.recurrence {
            if r.dueDateComponents == nil {   // EventKit needs a due date for repeats
                applyDue(Calendar.current.startOfDay(for: Date()), hasTime: false, to: r)
            }
            r.addRecurrenceRule(rec.ekRule)
        }
        if parsed.isHighPriority { r.priority = 1 }
        save(r)
        return lastError == nil
    }

    func setCompleted(_ id: String, _ completed: Bool) {
        // Optimistic update so the row reacts instantly.
        if completed, let idx = open.firstIndex(where: { $0.id == id }) {
            var item = open.remove(at: idx)
            item.isCompleted = true
            item.completionDate = Date()
            doneToday.insert(item, at: 0)
        } else if !completed, let idx = doneToday.firstIndex(where: { $0.id == id }) {
            var item = doneToday.remove(at: idx)
            item.isCompleted = false
            item.completionDate = nil
            open.append(item)
        }
        guard !isPreview, let r = reminder(id) else { return }
        r.isCompleted = completed
        save(r)
    }

    func update(_ id: String, with draft: TaskDraft) {
        guard !isPreview, let r = reminder(id) else { return }
        let title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        r.title = title.isEmpty ? r.title : title
        r.notes = draft.notes.isEmpty ? nil : draft.notes
        if let cal = eventStore.calendar(withIdentifier: draft.listID) { r.calendar = cal }

        let newDue: Date? = draft.hasDate
            ? (draft.hasTime ? draft.date : Calendar.current.startOfDay(for: draft.date))
            : nil
        let old = TaskItem(r)
        if old.due != newDue || old.hasTime != (draft.hasDate && draft.hasTime) {
            applyDue(newDue, hasTime: draft.hasDate && draft.hasTime, to: r)
        }

        if old.recurrence != draft.recurrence {
            r.recurrenceRules?.forEach { r.removeRecurrenceRule($0) }
            if let rec = draft.recurrence {
                if r.dueDateComponents == nil {
                    applyDue(Calendar.current.startOfDay(for: Date()), hasTime: false, to: r)
                }
                r.addRecurrenceRule(rec.ekRule)
            }
        }
        if draft.isHighPriority != old.isHighPriority {
            r.priority = draft.isHighPriority ? 1 : 0
        }
        save(r)
    }

    func reschedule(_ id: String, to date: Date?, hasTime: Bool) {
        guard !isPreview, let r = reminder(id) else { return }
        applyDue(date, hasTime: hasTime, to: r)
        if date == nil { r.recurrenceRules?.forEach { r.removeRecurrenceRule($0) } }
        save(r)
    }

    func move(_ id: String, toList listID: String) {
        guard !isPreview, let r = reminder(id), let cal = eventStore.calendar(withIdentifier: listID) else { return }
        r.calendar = cal
        save(r)
    }

    func togglePriority(_ id: String) {
        guard !isPreview, let r = reminder(id) else { return }
        r.priority = (1...4).contains(r.priority) ? 0 : 1
        save(r)
    }

    func delete(_ id: String) {
        open.removeAll { $0.id == id }
        doneToday.removeAll { $0.id == id }
        guard !isPreview, let r = reminder(id) else { return }
        do {
            try eventStore.remove(r, commit: true)
        } catch {
            lastError = error.localizedDescription
        }
        refresh()
    }

    /// Minutes before a timed task's due time for an extra heads-up alarm (0 = none).
    @ObservationIgnored var dueLeadMinutes: () -> Int = { 0 }

    /// Sets the due date and its alarms (one at the due time, plus an optional heads-up),
    /// so Reminders notifies on Mac, iPhone and Watch even when Ledge isn't running.
    private func applyDue(_ date: Date?, hasTime: Bool, to r: EKReminder) {
        r.alarms?.forEach { r.removeAlarm($0) }
        guard let date else {
            r.dueDateComponents = nil
            r.startDateComponents = nil
            return
        }
        let units: Set<Calendar.Component> = hasTime
            ? [.year, .month, .day, .hour, .minute]
            : [.year, .month, .day]
        var comps = Calendar.current.dateComponents(units, from: date)
        comps.calendar = .current
        comps.timeZone = hasTime ? .current : nil
        r.dueDateComponents = comps
        if hasTime {
            r.addAlarm(EKAlarm(absoluteDate: date))
            let lead = dueLeadMinutes()
            if lead > 0 { r.addAlarm(EKAlarm(relativeOffset: TimeInterval(-lead * 60))) }
        }
    }

    // MARK: - Derived

    func today(now: Date) -> [TaskItem] {
        open.filter { [.overdue, .today].contains($0.bucket(now: now)) }
            .sorted(by: Self.dueOrder)
    }

    func anytime() -> [TaskItem] {
        open.filter { $0.due == nil }
            .sorted { ($0.creationDate ?? .distantPast) < ($1.creationDate ?? .distantPast) }
    }

    func upcoming(now: Date) -> [TaskItem] {
        open.filter { $0.bucket(now: now) == .upcoming }.sorted(by: Self.dueOrder)
    }

    func remainingTodayCount(now: Date) -> Int { today(now: now).count }

    /// Tasks whose due time has arrived (all-day ones from midnight). The menu bar number.
    func dueNowCount(now: Date) -> Int {
        open.filter { TaskBucket.isDue(due: $0.due, hasTime: $0.hasTime, now: now) }.count
    }

    nonisolated static func dueOrder(_ a: TaskItem, _ b: TaskItem) -> Bool {
        let cal = Calendar.current
        let da = a.due ?? .distantFuture, db = b.due ?? .distantFuture
        let dayA = cal.startOfDay(for: da), dayB = cal.startOfDay(for: db)
        if dayA != dayB { return dayA < dayB }
        if a.isHighPriority != b.isHighPriority { return a.isHighPriority }
        // Timed tasks in time order, then all-day ones.
        switch (a.hasTime, b.hasTime) {
        case (true, true): return da < db
        case (true, false): return true
        case (false, true): return false
        default: return a.title.localizedCaseInsensitiveCompare(b.title) == .orderedAscending
        }
    }
}
