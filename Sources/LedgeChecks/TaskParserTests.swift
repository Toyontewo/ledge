import Foundation

import LedgeCore

private let cal: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "Europe/Berlin")!
    return c
}()

/// Monday 30 Nov 2026, 10:00.
private let now = cal.date(from: DateComponents(year: 2026, month: 11, day: 30, hour: 10))!

private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int? = nil, _ min: Int = 0) -> Date {
    cal.date(from: DateComponents(year: y, month: m, day: d, hour: h ?? 0, minute: h == nil ? 0 : min))!
}

private func parse(_ s: String) -> ParsedTask {
    TaskParser(calendar: cal).parse(s, now: now)
}

struct TaskParserTests {
    func plainTitleHasNoDate() {
        let p = parse("Buy 3 apples")
        check(p.title == "Buy 3 apples")
        check(p.dueDate == nil)
        check(!p.hasTime)
    }

    func tomorrowWithTime() {
        let p = parse("call mom tomorrow 3pm")
        check(p.title == "call mom")
        check(p.dueDate == date(2026, 12, 1, 15))
        check(p.hasTime)
    }

    func shorthandTomorrowAndAt() {
        let p = parse("dentist tmr at 9:30am")
        check(p.title == "dentist")
        check(p.dueDate == date(2026, 12, 1, 9, 30))
    }

    func atBareNumberMeansAfternoon() {
        let p = parse("standup today at 3")
        check(p.title == "standup")
        check(p.dueDate == date(2026, 11, 30, 15))
    }

    func timeAlreadyPassedRollsToTomorrow() {
        let p = parse("stretch 8am")
        check(p.dueDate == date(2026, 12, 1, 8))
    }

    func timeLaterTodayStaysToday() {
        let p = parse("stretch 18:00")
        check(p.dueDate == date(2026, 11, 30, 18))
    }

    func weekdayShortAtEnd() {
        let p = parse("pay rent fri")
        check(p.title == "pay rent")
        check(p.dueDate == date(2026, 12, 4))
        check(!p.hasTime)
    }

    func shortWeekdayInsideSentenceIsKept() {
        let p = parse("sat down with sun cream notes")
        check(p.title == "sat down with sun cream notes")
        check(p.dueDate == nil)
    }

    func todayWeekdayMeansToday_nextMeansNextWeek() {
        check(parse("review monday").dueDate == date(2026, 11, 30))
        check(parse("review next monday").dueDate == date(2026, 12, 7))
        check(parse("plan next week").dueDate == date(2026, 12, 7))
    }

    func onConnectorIsRemoved() {
        let p = parse("Lunch with Sam on thursday at noon")
        check(p.title == "Lunch with Sam")
        check(p.dueDate == date(2026, 12, 3, 12))
    }

    func atWithoutTimeIsKeptInTitle() {
        let p = parse("meet bob at cafe")
        check(p.title == "meet bob at cafe")
        check(p.dueDate == nil)
    }

    func tonightDefaultsToEvening() {
        let p = parse("take out trash tonight")
        check(p.title == "take out trash")
        check(p.dueDate == date(2026, 11, 30, 19))
    }

    func tomorrowMorning() {
        let p = parse("gym tomorrow morning")
        check(p.title == "gym")
        check(p.dueDate == date(2026, 12, 1, 9))
    }

    func inRelativeDuration() {
        check(parse("check oven in 20 min").dueDate == now.addingTimeInterval(20 * 60))
        check(parse("follow up in 3 days").dueDate == date(2026, 12, 3))
        check(parse("follow up in a week").dueDate == date(2026, 12, 7))
    }

    func monthDates() {
        check(parse("Toyo birthday dec 5").dueDate == date(2026, 12, 5))
        check(parse("tax 5th january").dueDate == date(2027, 1, 5))
        check(parse("tax 5th january").title == "tax")
    }

    func pastMonthDateGoesToNextYear() {
        check(parse("renew nov 2").dueDate == date(2027, 11, 2))
    }

    func recurrence() {
        let daily = parse("meds daily 8pm")
        check(daily.recurrence == .daily)
        check(daily.title == "meds")
        check(daily.dueDate == date(2026, 11, 30, 20))

        let weekly = parse("gym every wed")
        check(weekly.recurrence == .weekly(weekday: 4))
        check(weekly.dueDate == date(2026, 12, 2))
        check(weekly.title == "gym")

        let noDate = parse("water plants every week")
        check(noDate.recurrence == .weekly(weekday: nil))
        check(noDate.dueDate == date(2026, 11, 30))
    }

    func priority() {
        let p = parse("send invoice ! tomorrow")
        check(p.isHighPriority)
        check(p.title == "send invoice")
    }

    func onlyDateWordsKeepsInput() {
        let p = parse("tomorrow")
        check(p.title == "tomorrow")
        check(p.dueDate == date(2026, 12, 1))
    }
}

struct DueFormattingTests {
    let f = DueFormatter(calendar: cal, locale: Locale(identifier: "en_US"))

    func relativeDays() {
        check(f.dayLabel(date(2026, 11, 30), now: now) == "Today")
        check(f.dayLabel(date(2026, 12, 1), now: now) == "Tomorrow")
        check(f.dayLabel(date(2026, 11, 29), now: now) == "Yesterday")
        check(f.dayLabel(date(2026, 12, 4), now: now) == "Friday")
        check(f.dayLabel(date(2026, 12, 20), now: now) == "Dec 20")
    }

    func withTime() {
        check(f.describe(date(2026, 12, 1, 15), hasTime: true, now: now) == "Tomorrow, 3:00\u{202F}PM")
    }

    func buckets() {
        check(TaskBucket.classify(due: nil, hasTime: false, now: now, calendar: cal) == .noDate)
        check(TaskBucket.classify(due: date(2026, 11, 30), hasTime: false, now: now, calendar: cal) == .today)
        check(TaskBucket.classify(due: date(2026, 11, 30, 9), hasTime: true, now: now, calendar: cal) == .overdue)
        check(TaskBucket.classify(due: date(2026, 11, 30, 11), hasTime: true, now: now, calendar: cal) == .today)
        check(TaskBucket.classify(due: date(2026, 11, 29), hasTime: false, now: now, calendar: cal) == .overdue)
        check(TaskBucket.classify(due: date(2026, 12, 1), hasTime: false, now: now, calendar: cal) == .upcoming)
    }

    func isDue() {
        // now is 10:00 on Nov 30.
        check(TaskBucket.isDue(due: date(2026, 11, 30, 9), hasTime: true, now: now, calendar: cal))
        check(TaskBucket.isDue(due: date(2026, 11, 30, 10), hasTime: true, now: now, calendar: cal))
        check(!TaskBucket.isDue(due: date(2026, 11, 30, 11), hasTime: true, now: now, calendar: cal))
        check(TaskBucket.isDue(due: date(2026, 11, 30), hasTime: false, now: now, calendar: cal))
        check(TaskBucket.isDue(due: date(2026, 11, 29), hasTime: false, now: now, calendar: cal))
        check(!TaskBucket.isDue(due: date(2026, 12, 1), hasTime: false, now: now, calendar: cal))
        check(!TaskBucket.isDue(due: nil, hasTime: false, now: now, calendar: cal))
        // 6am, task at 9am the same day: not counted yet.
        check(!TaskBucket.isDue(due: date(2026, 11, 30, 9), hasTime: true, now: date(2026, 11, 30, 6), calendar: cal))
    }

    func nextChange() {
        // Earliest timed due still ahead wins; past and all-day dues are ignored.
        let dues: [(due: Date, hasTime: Bool)] = [
            (date(2026, 11, 30, 9), true), (date(2026, 11, 30, 14), true),
            (date(2026, 11, 30, 11), true), (date(2026, 11, 30), false),
        ]
        check(TaskBucket.nextChange(dues: dues, now: now, calendar: cal) == date(2026, 11, 30, 11))
        // Nothing timed later today: next change is midnight.
        check(TaskBucket.nextChange(dues: [(date(2026, 12, 2, 9), true)], now: now, calendar: cal) == date(2026, 12, 1))
        check(TaskBucket.nextChange(dues: [], now: now, calendar: cal) == date(2026, 12, 1))
    }

    func countdown() {
        check(formatCountdown(25 * 60) == "25:00")
        check(formatCountdown(61.2) == "01:02")
        check(formatCountdown(3725) == "1:02:05")
    }
}
