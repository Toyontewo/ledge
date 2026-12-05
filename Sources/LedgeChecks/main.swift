// Dependency-free test runner. Swift Testing's macros need Xcode, so `swift run LedgeChecks` stands in.
import Foundation

nonisolated(unsafe) var failures = 0
nonisolated(unsafe) var checks = 0
nonisolated(unsafe) var currentTest = ""

func check(_ condition: @autoclosure () -> Bool, file: StaticString = #fileID, line: UInt = #line) {
    checks += 1
    if !condition() {
        failures += 1
        print("  ✘ \(currentTest) failed at \(file):\(line)")
    }
}

func run(_ name: String, _ body: () -> Void) {
    currentTest = name
    let before = failures
    body()
    if failures == before { print("  ✓ \(name)") }
}

let parser = TaskParserTests()
run("plainTitleHasNoDate", parser.plainTitleHasNoDate)
run("tomorrowWithTime", parser.tomorrowWithTime)
run("shorthandTomorrowAndAt", parser.shorthandTomorrowAndAt)
run("atBareNumberMeansAfternoon", parser.atBareNumberMeansAfternoon)
run("timeAlreadyPassedRollsToTomorrow", parser.timeAlreadyPassedRollsToTomorrow)
run("timeLaterTodayStaysToday", parser.timeLaterTodayStaysToday)
run("weekdayShortAtEnd", parser.weekdayShortAtEnd)
run("shortWeekdayInsideSentenceIsKept", parser.shortWeekdayInsideSentenceIsKept)
run("todayWeekdayMeansToday_nextMeansNextWeek", parser.todayWeekdayMeansToday_nextMeansNextWeek)
run("onConnectorIsRemoved", parser.onConnectorIsRemoved)
run("atWithoutTimeIsKeptInTitle", parser.atWithoutTimeIsKeptInTitle)
run("tonightDefaultsToEvening", parser.tonightDefaultsToEvening)
run("tomorrowMorning", parser.tomorrowMorning)
run("inRelativeDuration", parser.inRelativeDuration)
run("monthDates", parser.monthDates)
run("pastMonthDateGoesToNextYear", parser.pastMonthDateGoesToNextYear)
run("recurrence", parser.recurrence)
run("priority", parser.priority)
run("onlyDateWordsKeepsInput", parser.onlyDateWordsKeepsInput)

let multi = MultilingualParserTests()
run("german", multi.german)
run("french", multi.french)
run("spanish", multi.spanish)
run("portuguese", multi.portuguese)
run("italian", multi.italian)
run("dutch", multi.dutch)
run("offLanguagesLeaveEnglishAlone", multi.offLanguagesLeaveEnglishAlone)
run("systemLanguages", multi.systemLanguages)

let due = DueFormattingTests()
run("relativeDays", due.relativeDays)
run("withTime", due.withTime)
run("buckets", due.buckets)
run("isDue", due.isDue)
run("nextChange", due.nextChange)
run("countdown", due.countdown)

let pomo = PomodoroTests()
run("startPauseResume", pomo.startPauseResume)
run("focusFinishesIntoShortBreakAndAutoStarts", pomo.focusFinishesIntoShortBreakAndAutoStarts)
run("breakEndsIdleWhenFocusAutoStartOff", pomo.breakEndsIdleWhenFocusAutoStartOff)
run("longBreakAfterConfiguredSessions", pomo.longBreakAfterConfiguredSessions)
run("customDurations", pomo.customDurations)
run("skipDoesNotCountSession", pomo.skipDoesNotCountSession)

let alerts = PomodoroAlertTests()
run("runningFocusPlansHeadsUpAndFinish", alerts.runningFocusPlansHeadsUpAndFinish)
run("waitingBreakGetsIdleNudges", alerts.waitingBreakGetsIdleNudges)
run("idleAfterFinishSkipsPastNudges", alerts.idleAfterFinishSkipsPastNudges)
run("pausedNudgeCountsFromPause", alerts.pausedNudgeCountsFromPause)
run("alertsCanBeTurnedOff", alerts.alertsCanBeTurnedOff)
run("shortSessionSkipsHeadsUp", alerts.shortSessionSkipsHeadsUp)

print("\n\(checks - failures)/\(checks) checks passed")
exit(failures == 0 ? 0 : 1)
