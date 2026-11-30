import Foundation

import LedgeCore

struct PomodoroTests {
    let t0 = Date(timeIntervalSince1970: 1_000_000)

    func startPauseResume() {
        let s = PomodoroSettings()
        var p = PomodoroState()
        p.start(at: t0, settings: s)
        check(p.remaining(at: t0.addingTimeInterval(60), settings: s) == 24 * 60)
        p.pause(at: t0.addingTimeInterval(60))
        check(p.status == .paused(remaining: 24 * 60))
        // Time passing while paused changes nothing.
        check(p.remaining(at: t0.addingTimeInterval(600), settings: s) == 24 * 60)
        p.start(at: t0.addingTimeInterval(600), settings: s)
        check(p.remaining(at: t0.addingTimeInterval(660), settings: s) == 23 * 60)
    }

    func focusFinishesIntoShortBreakAndAutoStarts() {
        let s = PomodoroSettings()
        var p = PomodoroState()
        p.start(at: t0, settings: s)
        check(p.tick(at: t0.addingTimeInterval(10), settings: s) == nil)
        let end = t0.addingTimeInterval(25 * 60)
        check(p.tick(at: end, settings: s) == .finished(.focus, next: .shortBreak))
        check(p.completedInCycle == 1)
        check(p.status == .running(endsAt: end.addingTimeInterval(5 * 60)))
    }

    func breakEndsIdleWhenFocusAutoStartOff() {
        let s = PomodoroSettings()
        var p = PomodoroState()
        p.phase = .shortBreak
        p.start(at: t0, settings: s)
        check(p.tick(at: t0.addingTimeInterval(5 * 60), settings: s) == .finished(.shortBreak, next: .focus))
        check(p.status == .idle)
    }

    func longBreakAfterConfiguredSessions() {
        var s = PomodoroSettings()
        s.sessionsBeforeLongBreak = 2
        s.autoStartFocus = true
        var p = PomodoroState()
        var t = t0
        p.start(at: t, settings: s)
        var phases: [PomodoroPhase] = []
        for _ in 0..<5 {
            t = t.addingTimeInterval(s.duration(of: p.phase))
            if case .finished(_, let next) = p.tick(at: t, settings: s) { phases.append(next) }
        }
        check(phases == [.shortBreak, .focus, .longBreak, .focus, .shortBreak])
    }

    func customDurations() {
        var s = PomodoroSettings()
        s.focusMinutes = 50
        var p = PomodoroState()
        check(p.remaining(at: t0, settings: s) == 50 * 60)
        p.start(at: t0, settings: s)
        check(p.tick(at: t0.addingTimeInterval(49 * 60), settings: s) == nil)
    }

    func skipDoesNotCountSession() {
        let s = PomodoroSettings()
        var p = PomodoroState()
        p.start(at: t0, settings: s)
        p.skip(at: t0.addingTimeInterval(30), settings: s)
        check(p.completedInCycle == 0)
        check(p.phase == .shortBreak)
    }
}
