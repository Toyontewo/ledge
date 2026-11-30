import Foundation

public enum PomodoroPhase: String, Codable, Sendable {
    case focus, shortBreak, longBreak

    public var label: String {
        switch self {
        case .focus: "Focus"
        case .shortBreak: "Short break"
        case .longBreak: "Long break"
        }
    }

    public var isBreak: Bool { self != .focus }
}

public struct PomodoroSettings: Codable, Equatable, Sendable {
    public var focusMinutes: Int = 25
    public var shortBreakMinutes: Int = 5
    public var longBreakMinutes: Int = 15
    public var sessionsBeforeLongBreak: Int = 4
    public var autoStartBreaks: Bool = true
    public var autoStartFocus: Bool = false

    public init() {}

    public func duration(of phase: PomodoroPhase) -> TimeInterval {
        let minutes = switch phase {
        case .focus: focusMinutes
        case .shortBreak: shortBreakMinutes
        case .longBreak: longBreakMinutes
        }
        return TimeInterval(max(1, minutes) * 60)
    }
}

public enum PomodoroEvent: Equatable, Sendable {
    /// A phase ran to zero. `next` is the phase that follows.
    case finished(PomodoroPhase, next: PomodoroPhase)
}

/// Pure timer state machine. The app drives it with `tick(at:)` once a second.
public struct PomodoroState: Equatable, Sendable {
    public enum Status: Equatable, Sendable {
        case idle
        case running(endsAt: Date)
        case paused(remaining: TimeInterval)
    }

    public var phase: PomodoroPhase = .focus
    public var status: Status = .idle
    /// Focus sessions finished in the current cycle (resets after a long break).
    public var completedInCycle = 0
    /// The task this session is attached to, if any.
    public var taskID: String?

    public init() {}

    public var isActive: Bool { status != .idle }
    public var isRunning: Bool { if case .running = status { true } else { false } }

    public func remaining(at now: Date, settings: PomodoroSettings) -> TimeInterval {
        switch status {
        case .idle: settings.duration(of: phase)
        case .running(let endsAt): max(0, endsAt.timeIntervalSince(now))
        case .paused(let remaining): remaining
        }
    }

    /// 0...1 of the current phase elapsed.
    public func progress(at now: Date, settings: PomodoroSettings) -> Double {
        let total = settings.duration(of: phase)
        return min(1, max(0, 1 - remaining(at: now, settings: settings) / total))
    }

    public mutating func start(at now: Date, settings: PomodoroSettings) {
        switch status {
        case .idle: status = .running(endsAt: now.addingTimeInterval(settings.duration(of: phase)))
        case .paused(let remaining): status = .running(endsAt: now.addingTimeInterval(remaining))
        case .running: break
        }
    }

    public mutating func pause(at now: Date) {
        guard case .running(let endsAt) = status else { return }
        status = .paused(remaining: max(0, endsAt.timeIntervalSince(now)))
    }

    public mutating func toggle(at now: Date, settings: PomodoroSettings) {
        if isRunning { pause(at: now) } else { start(at: now, settings: settings) }
    }

    /// Stop and go back to a fresh focus phase.
    public mutating func reset() {
        phase = .focus
        status = .idle
        completedInCycle = 0
    }

    /// End the current phase early without counting it.
    public mutating func skip(at now: Date, settings: PomodoroSettings) {
        advance(countFocus: false, at: now, settings: settings)
    }

    /// Call regularly. Returns an event when a phase reaches zero.
    @discardableResult
    public mutating func tick(at now: Date, settings: PomodoroSettings) -> PomodoroEvent? {
        guard case .running(let endsAt) = status, now >= endsAt else { return nil }
        let finished = phase
        advance(countFocus: true, at: now, settings: settings)
        return .finished(finished, next: phase)
    }

    private mutating func advance(countFocus: Bool, at now: Date, settings: PomodoroSettings) {
        let next: PomodoroPhase
        if phase == .focus {
            if countFocus { completedInCycle += 1 }
            let n = max(1, settings.sessionsBeforeLongBreak)
            next = (countFocus && completedInCycle >= n) ? .longBreak : .shortBreak
        } else {
            if phase == .longBreak { completedInCycle = 0 }
            next = .focus
        }
        phase = next
        let autoStart = next.isBreak ? settings.autoStartBreaks : settings.autoStartFocus
        status = autoStart ? .running(endsAt: now.addingTimeInterval(settings.duration(of: next))) : .idle
    }
}
