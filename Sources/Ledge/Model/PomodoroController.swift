import AppKit
import LedgeCore
import UserNotifications

/// Drives the pure `PomodoroState` with a one-second timer, plays sounds,
/// posts notifications and keeps a per-day focus log.
@MainActor
@Observable
final class PomodoroController {
    private(set) var state = PomodoroState()
    private(set) var now = Date()
    private(set) var taskTitle: String?
    private(set) var sessionsToday = 0
    private(set) var minutesToday = 0

    @ObservationIgnored private let settings: AppSettings
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private let defaults = UserDefaults.standard
    @ObservationIgnored private var askedForNotifications = false
    /// Set by the app so a finished focus session can offer to complete the task.
    @ObservationIgnored var onFocusFinished: ((String?) -> Void)?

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
    }

    /// Screenshot helper: a session already `elapsed` seconds in, without notifications.
    func simulateForPreview(taskID: String?, title: String?, elapsed: TimeInterval, completed: Int) {
        state.taskID = taskID
        taskTitle = title
        state.completedInCycle = completed
        now = Date()
        state.start(at: now.addingTimeInterval(-elapsed), settings: settings.pomodoro)
    }

    func toggle() {
        state.isRunning ? pause() : start()
    }

    func start() {
        requestNotificationsIfNeeded()
        now = Date()
        state.start(at: now, settings: settings.pomodoro)
        ensureTimer()
    }

    func pause() {
        now = Date()
        state.pause(at: now)
        stopTimer()
    }

    func skip() {
        now = Date()
        state.skip(at: now, settings: settings.pomodoro)
        state.isRunning ? ensureTimer() : stopTimer()
    }

    func stop() {
        state.reset()
        state.taskID = nil
        taskTitle = nil
        stopTimer()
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
        if case .finished(let phase, let next) = event {
            if phase == .focus { logSession(minutes: settings.pomodoro.focusMinutes) }
            announce(finished: phase, next: next)
            if phase == .focus { onFocusFinished?(state.taskID) }
        }
        if !state.isRunning { stopTimer() }
    }

    private func announce(finished phase: PomodoroPhase, next: PomodoroPhase) {
        if settings.playSounds { NSSound(named: phase == .focus ? "Glass" : "Hero")?.play() }
        let content = UNMutableNotificationContent()
        switch phase {
        case .focus:
            content.title = "Focus session done"
            content.body = taskTitle.map { "\($0). Time for a \(next.label.lowercased())." }
                ?? "Time for a \(next.label.lowercased())."
        case .shortBreak, .longBreak:
            content.title = "Break's over"
            content.body = settings.pomodoro.autoStartFocus ? "Next focus session started." : "Start the next focus session when ready."
        }
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }

    private func requestNotificationsIfNeeded() {
        guard !askedForNotifications else { return }
        askedForNotifications = true
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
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
