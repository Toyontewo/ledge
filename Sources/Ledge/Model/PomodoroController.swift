import AppKit
import LedgeCore

/// Shown on the Focus tab right after a session ends, asking what's next.
struct CheckIn: Equatable {
    enum Kind { case focusDone, breakDone }
    var kind: Kind
    var minutes: Int
    var taskID: String?
    var taskTitle: String?
    /// The next phase already started on its own.
    var nextStarted: Bool
}

/// Drives the pure `PomodoroState` with a one-second timer, plays sounds,
/// schedules check-in notifications and keeps a per-day focus log.
@MainActor
@Observable
final class PomodoroController {
    private(set) var state = PomodoroState()
    private(set) var now = Date()
    private(set) var taskTitle: String?
    private(set) var sessionsToday = 0
    private(set) var minutesToday = 0
    /// Set when a session ends; cleared once you pick what's next.
    var checkIn: CheckIn?

    @ObservationIgnored private let settings: AppSettings
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private let defaults = UserDefaults.standard
    /// When the state last changed in a way that matters for nudges (pause, or a session ending idle).
    @ObservationIgnored private var since = Date()
    /// True while idle because a session ended, as opposed to never started or stopped.
    @ObservationIgnored private var waitingForNext = false
    @ObservationIgnored var notifier: Notifier?
    /// Debug sessions don't count toward today's focus log.
    @ObservationIgnored private var skipLogOnce = false
    /// Called when a session ends, so the app can drop the panel down.
    @ObservationIgnored var onSessionEnded: (() -> Void)?
    /// Called from the "Mark task done" button.
    @ObservationIgnored var onCompleteTask: ((String) -> Void)?

    init(settings: AppSettings) {
        self.settings = settings
        loadLog()
    }

    var remaining: TimeInterval { state.remaining(at: now, settings: settings.pomodoro) }
    var progress: Double { state.progress(at: now, settings: settings.pomodoro) }
    var countdown: String { formatCountdown(remaining) }

    func isFocusing(on taskID: String) -> Bool {
        state.isActive && state.taskID == taskID
    }

    /// Start focus on a task (or without one). Restarts if a different task was running.
    func startFocus(taskID: String?, title: String?) {
        if state.taskID != taskID || state.phase != .focus {
            state.reset()
        }
        state.taskID = taskID
        taskTitle = title
        start()
    }

    func setTarget(id: String?, title: String?) {
        state.taskID = id
        taskTitle = title
        reschedule()
    }

    /// Screenshot helper: a session already `elapsed` seconds in, without notifications.
    func simulateForPreview(taskID: String?, title: String?, elapsed: TimeInterval, completed: Int) {
        state.taskID = taskID
        taskTitle = title
        state.completedInCycle = completed
        now = Date()
        state.start(at: now.addingTimeInterval(-elapsed), settings: settings.pomodoro)
    }

    /// Screenshot helper: the moment a focus session ended and its break auto-started.
    func simulateFinishedForPreview(taskID: String?, title: String?) {
        state.taskID = taskID
        taskTitle = title
        now = Date()
        state.start(at: now.addingTimeInterval(-settings.pomodoro.duration(of: .focus)), settings: settings.pomodoro)
        _ = state.tick(at: now, settings: settings.pomodoro)
        checkIn = CheckIn(kind: .focusDone, minutes: settings.pomodoro.focusMinutes, taskID: taskID,
                          taskTitle: title, nextStarted: state.isRunning)
    }

    /// Debug: a focus session that ends in `seconds`, with real notifications.
    func debugStartEnding(in seconds: TimeInterval) {
        state.reset()
        skipLogOnce = true
        now = Date()
        state.start(at: now.addingTimeInterval(seconds - settings.pomodoro.duration(of: .focus)), settings: settings.pomodoro)
        settle()
        ensureTimer()
    }

    func toggle() {
        state.isRunning ? pause() : start()
    }

    func start() {
        now = Date()
        state.start(at: now, settings: settings.pomodoro)
        settle()
        ensureTimer()
    }

    func pause() {
        now = Date()
        state.pause(at: now)
        settle()
        stopTimer()
    }

    func skip() {
        now = Date()
        state.skip(at: now, settings: settings.pomodoro)
        settle()
        state.isRunning ? ensureTimer() : stopTimer()
    }

    func stop() {
        state.reset()
        state.taskID = nil
        taskTitle = nil
        settle()
        stopTimer()
    }

    /// Skip whatever break is next or running and focus again on the same task.
    func keepGoing() {
        now = Date()
        if state.phase.isBreak { state.skip(at: now, settings: settings.pomodoro) }
        state.start(at: now, settings: settings.pomodoro)
        settle()
        ensureTimer()
    }

    /// Add five minutes to the session that's running.
    func extend(minutes: Int = 5) {
        guard case .running(let endsAt) = state.status else { return }
        state.status = .running(endsAt: endsAt.addingTimeInterval(TimeInterval(minutes * 60)))
        reschedule()
    }

    /// Ask again later without changing the timer.
    func snooze() {
        since = Date()
        waitingForNext = !state.isActive
        reschedule()
    }

    func completeTask() {
        guard let id = checkIn?.taskID ?? state.taskID else { return }
        onCompleteTask?(id)
        if state.taskID == id {
            state.taskID = nil
            taskTitle = nil
        }
        checkIn = nil
        reschedule()
    }

    /// Handle a notification button.
    func handle(_ action: AlertAction) {
        switch action {
        case .keepGoing: keepGoing()
        case .startBreak, .startFocus, .resume: if !state.isRunning { start() }
        case .extend: extend()
        case .markDone: completeTask()
        case .snooze: snooze()
        case .stop: stop()
        case .open: break
        }
    }

    /// A user action moved the timer on: drop the check-in and stale nudges.
    private func settle() {
        since = now
        waitingForNext = false
        checkIn = nil
        notifier?.clearDelivered(PlannedAlert.allIDs)
        reschedule()
    }

    private func ensureTimer() {
        guard timer == nil else { return }
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        t.tolerance = 0.1
        RunLoop.main.add(t, forMode: .common)   // keep ticking while the popover is tracking
        timer = t
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    private func tick() {
        now = Date()
        guard let event = state.tick(at: now, settings: settings.pomodoro) else { return }
        if case .finished(let phase, _) = event {
            if phase == .focus && !skipLogOnce { logSession(minutes: settings.pomodoro.focusMinutes) }
            skipLogOnce = false
            SoundPlayer.play(phase == .focus ? .focusEnd : .breakEnd, settings: settings)
            checkIn = CheckIn(
                kind: phase == .focus ? .focusDone : .breakDone,
                minutes: Int(settings.pomodoro.duration(of: phase) / 60),
                taskID: state.taskID,
                taskTitle: taskTitle,
                nextStarted: state.isRunning
            )
            since = now
            waitingForNext = !state.isRunning
            // The "finished" notification was scheduled ahead and fires on its own. Plan the next phase.
            reschedule(keeping: PlannedAlert.finishedID(phase))
            if settings.focusAlerts.showPanelOnFinish { onSessionEnded?() }
        }
        if !state.isRunning { stopTimer() }
    }

    // MARK: - Notifications

    /// Replace pending notifications with the plan for the current state.
    /// - Parameter keeping: an id to leave alone (the end alert of the phase that just finished,
    ///   which may still be about to fire).
    func reschedule(keeping: String? = nil) {
        guard let notifier else { return }
        let idleWithoutReason = !state.isActive && !waitingForNext
        let plan = idleWithoutReason ? [] : PomodoroAlerts.plan(
            state: state, now: Date(), since: since,
            settings: settings.pomodoro, alerts: settings.focusAlerts
        )
        notifier.cancel(PlannedAlert.allIDs.filter { $0 != keeping })
        for alert in plan {
            let c = content(for: alert.kind)
            var info = ["kind": alert.id]
            if let id = state.taskID { info["taskID"] = id }
            notifier.schedule(id: alert.id, title: c.title, body: c.body, category: c.category,
                              at: alert.fireDate, userInfo: info)
        }
    }

    private func content(for kind: PlannedAlert.Kind) -> (title: String, body: String, category: String) {
        let p = settings.pomodoro
        let task = taskTitle
        let hasTask = state.taskID != nil
        switch kind {
        case .headsUp(let phase, let minutes):
            let m = "\(minutes) minute\(minutes == 1 ? "" : "s")"
            if phase == .focus {
                return ("\(m) left", task.map { "Start wrapping up “\($0)”." } ?? "Start wrapping up this session.", "headsUp")
            }
            return ("Break ends in \(m)", "Get ready to focus again.", "headsUp")

        case .finished(let phase, let next, let nextStarted):
            if phase == .focus {
                let breakText = "\(Int(p.duration(of: next) / 60)) min \(next == .longBreak ? "long break" : "break")"
                let title = task.map { "Focus done: \($0)" } ?? "Focus done"
                let body = nextStarted
                    ? "\(p.focusMinutes) min logged. Your \(breakText) has started. \(hasTask ? "Done with the task, or keep going?" : "Keep going instead?")"
                    : "\(p.focusMinutes) min logged. Take a \(breakText), or keep going?"
                let category = (nextStarted ? "focusDone.breakStarted" : "focusDone.waiting") + (hasTask ? ".task" : "")
                return (title, body, category)
            }
            let nextNumber = phase == .longBreak ? 1 : state.completedInCycle + 1
            let round = "session \(nextNumber) of \(p.sessionsBeforeLongBreak)"
            if nextStarted {
                return ("Break's over", "Focus started\(task.map { " on “\($0)”" } ?? ""). This is \(round).", "breakDone.focusStarted")
            }
            return ("Break's over", "Ready for \(round)\(task.map { " on “\($0)”" } ?? "")?", "breakDone.waiting")

        case .idle(let next, let count):
            let waited = settings.focusAlerts.idleNudgeMinutes * count
            if next.isBreak {
                return ("Still there?", "Your session ended \(waited) min ago. Take your break, or keep going.", "idle.break")
            }
            return ("Ready for the next round?", "Your break ended \(waited) min ago\(task.map { ". Next up: \($0)" } ?? "").", "idle.focus")

        case .paused(let phase):
            let m = settings.focusAlerts.pausedNudgeMinutes
            let what = phase == .focus ? (task.map { "“\($0)”" } ?? "Your focus session") : "Your break"
            return ("Timer still paused", "\(what) has been paused for \(m) min. Pick it back up?", "paused")
        }
    }

    // MARK: - Daily log

    private var todayKey: String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return "focusLog." + f.string(from: Date())
    }

    private func loadLog() {
        let entry = defaults.dictionary(forKey: todayKey) as? [String: Int] ?? [:]
        sessionsToday = entry["sessions"] ?? 0
        minutesToday = entry["minutes"] ?? 0
    }

    private func logSession(minutes: Int) {
        loadLog()   // the day may have rolled over
        sessionsToday += 1
        minutesToday += minutes
        defaults.set(["sessions": sessionsToday, "minutes": minutesToday], forKey: todayKey)
    }
}
