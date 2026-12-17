import Foundation

import LedgeCore

struct PomodoroAlertTests {
    let t0 = Date(timeIntervalSince1970: 1_000_000)

    func runningFocusPlansHeadsUpAndFinish() {
        let s = PomodoroSettings()   // auto-start breaks is on
        var p = PomodoroState()
        p.start(at: t0, settings: s)
        let plan = PomodoroAlerts.plan(state: p, now: t0, since: t0, settings: s, alerts: FocusAlertSettings())
        let end = t0.addingTimeInterval(25 * 60)
        check(plan.count == 2)
        check(plan.first == PlannedAlert(kind: .headsUp(.focus, minutes: 2), fireDate: end.addingTimeInterval(-120)))
        check(plan.last == PlannedAlert(kind: .finished(.focus, next: .shortBreak, nextStarted: true), fireDate: end))
    }

    func waitingBreakGetsIdleNudges() {
        var s = PomodoroSettings()
        s.autoStartBreaks = false
        var p = PomodoroState()
        p.start(at: t0, settings: s)
        let plan = PomodoroAlerts.plan(state: p, now: t0, since: t0, settings: s, alerts: FocusAlertSettings())
        let end = t0.addingTimeInterval(25 * 60)
        check(plan.contains(.init(kind: .finished(.focus, next: .shortBreak, nextStarted: false), fireDate: end)))
        check(plan.contains(.init(kind: .idle(next: .shortBreak, count: 1), fireDate: end.addingTimeInterval(300))))
        check(plan.contains(.init(kind: .idle(next: .shortBreak, count: 3), fireDate: end.addingTimeInterval(900))))
        check(plan.count == 5)
    }

    func idleAfterFinishSkipsPastNudges() {
        let s = PomodoroSettings()
        var p = PomodoroState()
        p.phase = .focus   // break ended, focus waiting
        let ended = t0
        let plan = PomodoroAlerts.plan(state: p, now: ended.addingTimeInterval(6 * 60), since: ended,
                                       settings: s, alerts: FocusAlertSettings())
        check(plan.map(\.id) == ["ledge.pomo.idle.2", "ledge.pomo.idle.3"])
    }

    func pausedNudgeCountsFromPause() {
        let s = PomodoroSettings()
        var p = PomodoroState()
        p.start(at: t0, settings: s)
        p.pause(at: t0.addingTimeInterval(60))
        let plan = PomodoroAlerts.plan(state: p, now: t0.addingTimeInterval(120), since: t0.addingTimeInterval(60),
                                       settings: s, alerts: FocusAlertSettings())
        check(plan == [.init(kind: .paused(.focus), fireDate: t0.addingTimeInterval(660))])
    }

    func alertsCanBeTurnedOff() {
        var s = PomodoroSettings()
        s.autoStartBreaks = false
        var a = FocusAlertSettings()
        a.headsUpMinutes = 0
        a.idleNudgeMinutes = 0
        var p = PomodoroState()
        p.start(at: t0, settings: s)
        let plan = PomodoroAlerts.plan(state: p, now: t0, since: t0, settings: s, alerts: a)
        check(plan.map(\.id) == ["ledge.pomo.finished.focus"])
    }

    func shortSessionSkipsHeadsUp() {
        var s = PomodoroSettings()
        s.shortBreakMinutes = 3   // heads-up of 2 min would fire almost at once
        var p = PomodoroState()
        p.phase = .shortBreak
        p.start(at: t0, settings: s)
        let plan = PomodoroAlerts.plan(state: p, now: t0, since: t0, settings: s, alerts: FocusAlertSettings())
        check(!plan.map(\.id).contains("ledge.pomo.headsUp"))
    }
}
