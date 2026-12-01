import Foundation

/// When Ledge should check in during a Pomodoro cycle. 0 turns an alert off.
public struct FocusAlertSettings: Codable, Equatable, Sendable {
    /// Warn this many minutes before a session ends.
    public var headsUpMinutes: Int = 2
    /// After a session ends and the next one hasn't started, nudge every N minutes.
    public var idleNudgeMinutes: Int = 5
    /// How many idle nudges before Ledge goes quiet.
    public var idleNudgeRepeats: Int = 3
    /// Nudge when the timer has been paused this long.
    public var pausedNudgeMinutes: Int = 10
    /// Drop the Ledge panel down when a session ends.
    public var showPanelOnFinish: Bool = true

    public init() {}
}

public struct PlannedAlert: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        /// `phase` ends in `minutes`.
        case headsUp(PomodoroPhase, minutes: Int)
        /// `phase` ended; `next` follows and `nextStarted` says whether it began on its own.
        case finished(PomodoroPhase, next: PomodoroPhase, nextStarted: Bool)
        /// `next` is waiting to be started. `count` is 1-based.
        case idle(next: PomodoroPhase, count: Int)
        /// The timer has sat paused in `phase`.
        case paused(PomodoroPhase)
    }

    public var kind: Kind
    public var fireDate: Date

    public init(kind: Kind, fireDate: Date) {
        self.kind = kind
        self.fireDate = fireDate
    }

    public var id: String {
        switch kind {
        case .headsUp: "ledge.pomo.headsUp"
        case .finished(let phase, _, _): Self.finishedID(phase)
        case .idle(_, let count): "ledge.pomo.idle.\(count)"
        case .paused: "ledge.pomo.paused"
        }
    }

    /// One id per phase, so planning the next phase never replaces an end alert that hasn't fired yet.
    public static func finishedID(_ phase: PomodoroPhase) -> String { "ledge.pomo.finished.\(phase.rawValue)" }

    public static let allIDs: [String] = ["ledge.pomo.headsUp", "ledge.pomo.paused"]
        + [PomodoroPhase.focus, .shortBreak, .longBreak].map(finishedID)
        + (1...10).map { "ledge.pomo.idle.\($0)" }
}

public enum PomodoroAlerts {
    /// Every alert that should be pending for the current state. Call after any change and
    /// replace what's scheduled, so the system fires them on time even if the app is busy or asleep.
    ///
    /// - Parameter since: when the state last changed. Paused nudges count from the pause,
    ///   idle nudges from the moment the last session ended.
    public static func plan(
        state: PomodoroState,
        now: Date,
        since: Date,
        settings: PomodoroSettings,
        alerts: FocusAlertSettings
    ) -> [PlannedAlert] {
        var out: [PlannedAlert] = []
        switch state.status {
        case .running(let endsAt):
            let h = alerts.headsUpMinutes
            if h > 0, settings.duration(of: state.phase) > TimeInterval(h * 60) * 2 {
                let at = endsAt.addingTimeInterval(TimeInterval(-h * 60))
                if at > now { out.append(.init(kind: .headsUp(state.phase, minutes: h), fireDate: at)) }
            }
            var after = state
            _ = after.tick(at: endsAt, settings: settings)
            out.append(.init(kind: .finished(state.phase, next: after.phase, nextStarted: after.isRunning),
                             fireDate: endsAt))
            if !after.isRunning {
                out += idleNudges(next: after.phase, from: endsAt, now: now, alerts: alerts)
            }

        case .paused:
            let p = alerts.pausedNudgeMinutes
            if p > 0 {
                let at = since.addingTimeInterval(TimeInterval(p * 60))
                if at > now { out.append(.init(kind: .paused(state.phase), fireDate: at)) }
            }

        case .idle:
            out += idleNudges(next: state.phase, from: since, now: now, alerts: alerts)
        }
        return out
    }

    private static func idleNudges(next: PomodoroPhase, from start: Date, now: Date,
                                   alerts: FocusAlertSettings) -> [PlannedAlert] {
        let n = alerts.idleNudgeMinutes
        guard n > 0 else { return [] }
        return (1...max(1, min(10, alerts.idleNudgeRepeats))).compactMap { i in
            let at = start.addingTimeInterval(TimeInterval(i * n * 60))
            return at > now ? PlannedAlert(kind: .idle(next: next, count: i), fireDate: at) : nil
        }
    }
}
