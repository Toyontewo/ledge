import EventKit
import LedgeCore
import SwiftUI

/// Sendable color snapshot (EKCalendar colors are CGColors, which aren't Sendable).
struct RGBA: Equatable, Hashable, Sendable {
    var r: Double, g: Double, b: Double, a: Double = 1

    init(r: Double, g: Double, b: Double, a: Double = 1) {
        self.r = r; self.g = g; self.b = b; self.a = a
    }

    init(_ cg: CGColor?) {
        let c = cg.flatMap { NSColor(cgColor: $0)?.usingColorSpace(.sRGB) }
        r = c.map { Double($0.redComponent) } ?? 0.5
        g = c.map { Double($0.greenComponent) } ?? 0.5
        b = c.map { Double($0.blueComponent) } ?? 0.5
        a = c.map { Double($0.alphaComponent) } ?? 1
    }

    var color: Color { Color(.sRGB, red: r, green: g, blue: b, opacity: a) }
}

struct ListInfo: Identifiable, Equatable, Hashable, Sendable {
    let id: String
    var title: String
    var color: RGBA
}

/// A value snapshot of an EKReminder, safe to hand to SwiftUI.
struct TaskItem: Identifiable, Equatable, Hashable, Sendable {
    let id: String
    var title: String
    var notes: String?
    var due: Date?
    var hasTime: Bool
    var isCompleted: Bool
    var completionDate: Date?
    var list: ListInfo
    var isHighPriority: Bool
    var recurrence: Recurrence?
    var creationDate: Date?

    func bucket(now: Date) -> TaskBucket {
        TaskBucket.classify(due: due, hasTime: hasTime, now: now)
    }
}

extension TaskItem {
    init(_ r: EKReminder) {
        id = r.calendarItemIdentifier
        title = r.title ?? ""
        notes = r.notes
        let comps = r.dueDateComponents
        hasTime = comps?.hour != nil
        due = comps.flatMap { c in
            var c = c
            if c.calendar == nil { c.calendar = .current }
            return c.date ?? Calendar.current.date(from: c)
        }
        isCompleted = r.isCompleted
        completionDate = r.completionDate
        list = ListInfo(id: r.calendar?.calendarIdentifier ?? "",
                        title: r.calendar?.title ?? "Reminders",
                        color: RGBA(r.calendar?.cgColor))
        // EventKit: 1-4 high, 5 medium, 6-9 low, 0 none.
        isHighPriority = (1...4).contains(r.priority)
        recurrence = r.recurrenceRules?.first.flatMap(Recurrence.init(rule:))
        creationDate = r.creationDate
    }
}

extension Recurrence {
    init?(rule: EKRecurrenceRule) {
        switch rule.frequency {
        case .daily: self = .daily
        case .weekly:
            let days = rule.daysOfTheWeek?.map { $0.dayOfTheWeek.rawValue } ?? []
            if Set(days) == [2, 3, 4, 5, 6] {
                self = .weekdays
            } else {
                self = .weekly(weekday: days.count == 1 ? days[0] : nil)
            }
        case .monthly: self = .monthly
        case .yearly: self = .yearly
        @unknown default: return nil
        }
    }

    var ekRule: EKRecurrenceRule {
        switch self {
        case .daily:
            EKRecurrenceRule(recurrenceWith: .daily, interval: 1, end: nil)
        case .weekdays:
            EKRecurrenceRule(recurrenceWith: .weekly, interval: 1,
                             daysOfTheWeek: (2...6).map { EKRecurrenceDayOfWeek(EKWeekday(rawValue: $0)!) },
                             daysOfTheMonth: nil, monthsOfTheYear: nil, weeksOfTheYear: nil,
                             daysOfTheYear: nil, setPositions: nil, end: nil)
        case .weekly(let weekday?):
            EKRecurrenceRule(recurrenceWith: .weekly, interval: 1,
                             daysOfTheWeek: [EKRecurrenceDayOfWeek(EKWeekday(rawValue: weekday)!)],
                             daysOfTheMonth: nil, monthsOfTheYear: nil, weeksOfTheYear: nil,
                             daysOfTheYear: nil, setPositions: nil, end: nil)
        case .weekly(nil):
            EKRecurrenceRule(recurrenceWith: .weekly, interval: 1, end: nil)
        case .monthly:
            EKRecurrenceRule(recurrenceWith: .monthly, interval: 1, end: nil)
        case .yearly:
            EKRecurrenceRule(recurrenceWith: .yearly, interval: 1, end: nil)
        }
    }

    static let pickerOptions: [Recurrence?] = [nil, .daily, .weekdays, .weekly(weekday: nil), .monthly, .yearly]
}

/// Editable copy of a task used by the editor.
struct TaskDraft: Equatable {
    var title: String
    var notes: String
    var hasDate: Bool
    var date: Date
    var hasTime: Bool
    var listID: String
    var recurrence: Recurrence?
    var isHighPriority: Bool

    init(_ item: TaskItem) {
        title = item.title
        notes = item.notes ?? ""
        hasDate = item.due != nil
        let fallback = Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: Date()) ?? Date()
        date = item.due ?? fallback
        if item.due != nil && !item.hasTime {
            date = Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: item.due!) ?? item.due!
        }
        hasTime = item.hasTime
        listID = item.list.id
        recurrence = item.recurrence
        isHighPriority = item.isHighPriority
    }
}
