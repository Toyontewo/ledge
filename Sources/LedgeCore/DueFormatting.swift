import Foundation

/// Where a task belongs in the popover.
public enum TaskBucket: Equatable, Sendable {
    case overdue, today, upcoming, noDate

    public static func classify(due: Date?, hasTime: Bool, now: Date, calendar: Calendar = .current) -> TaskBucket {
        guard let due else { return .noDate }
        let startOfToday = calendar.startOfDay(for: now)
        let startOfTomorrow = calendar.date(byAdding: .day, value: 1, to: startOfToday)!
        if hasTime {
            if due < now { return .overdue }
            return due < startOfTomorrow ? .today : .upcoming
        }
        if due < startOfToday { return .overdue }
        return due < startOfTomorrow ? .today : .upcoming
    }

    /// True once a task's due time has arrived: timed tasks from their time, all-day tasks
    /// from the start of their day. This is what the menu bar number counts.
    public static func isDue(due: Date?, hasTime: Bool, now: Date, calendar: Calendar = .current) -> Bool {
        guard let due else { return false }
        if hasTime { return due <= now }
        return calendar.startOfDay(for: due) <= calendar.startOfDay(for: now)
    }

    /// The next moment any of these tasks changes bucket: the earliest timed due date still
    /// ahead, or midnight, whichever comes first. The menu bar redraws then.
    public static func nextChange(dues: [(due: Date, hasTime: Bool)], now: Date,
                                  calendar: Calendar = .current) -> Date {
        let startOfTomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))!
        let nextTimed = dues.lazy.filter { $0.hasTime && $0.due > now }.map(\.due).min()
        return min(nextTimed ?? startOfTomorrow, startOfTomorrow)
    }
}

public struct DueFormatter: Sendable {
    public var calendar: Calendar
    public var locale: Locale

    public init(calendar: Calendar = .current, locale: Locale = .current) {
        self.calendar = calendar
        self.locale = locale
    }

    /// "Today", "Tomorrow, 3:00 PM", "Friday", "Dec 5", "Yesterday".
    public func describe(_ due: Date, hasTime: Bool, now: Date = Date()) -> String {
        let day = dayLabel(due, now: now)
        guard hasTime else { return day }
        return "\(day), \(timeLabel(due))"
    }

    public func timeLabel(_ date: Date) -> String {
        let f = DateFormatter()
        f.calendar = calendar
        f.locale = locale
        f.timeZone = calendar.timeZone
        f.setLocalizedDateFormatFromTemplate("jmm")
        return f.string(from: date)
    }

    public func dayLabel(_ date: Date, now: Date = Date()) -> String {
        let start = calendar.startOfDay(for: now)
        let target = calendar.startOfDay(for: date)
        let diff = calendar.dateComponents([.day], from: start, to: target).day ?? 0
        switch diff {
        case 0: return "Today"
        case 1: return "Tomorrow"
        case -1: return "Yesterday"
        default:
            let f = DateFormatter()
            f.calendar = calendar
            f.locale = locale
            f.timeZone = calendar.timeZone
            if (2...6).contains(diff) {
                f.setLocalizedDateFormatFromTemplate("EEEE")
            } else if calendar.component(.year, from: date) == calendar.component(.year, from: now) {
                f.setLocalizedDateFormatFromTemplate("MMMd")
            } else {
                f.setLocalizedDateFormatFromTemplate("yMMMd")
            }
            return f.string(from: date)
        }
    }

    /// "Thursday, Oct 29" style header.
    public func longDay(_ date: Date) -> String {
        let f = DateFormatter()
        f.calendar = calendar
        f.locale = locale
        f.timeZone = calendar.timeZone
        f.setLocalizedDateFormatFromTemplate("EEEEMMMd")
        return f.string(from: date)
    }
}

/// "18:42" for a remaining interval.
public func formatCountdown(_ interval: TimeInterval) -> String {
    let total = max(0, Int(interval.rounded(.up)))
    let h = total / 3600, m = (total % 3600) / 60, s = total % 60
    if h > 0 { return String(format: "%d:%02d:%02d", h, m, s) }
    return String(format: "%02d:%02d", m, s)
}
