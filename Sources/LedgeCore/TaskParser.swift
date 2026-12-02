import Foundation

/// How often a task repeats. Weekday numbers follow `Calendar`: 1 = Sunday ... 7 = Saturday.
public enum Recurrence: Equatable, Hashable, Sendable, Codable {
    case daily
    case weekdays
    case weekly(weekday: Int?)
    case monthly
    case yearly

    public var label: String {
        switch self {
        case .daily: "Every day"
        case .weekdays: "Every weekday"
        case .weekly(let weekday?):
            "Every \(Calendar(identifier: .gregorian).weekdaySymbols[weekday - 1])"
        case .weekly(nil): "Every week"
        case .monthly: "Every month"
        case .yearly: "Every year"
        }
    }
}

/// The result of reading a line like "call mom tomorrow 3pm".
public struct ParsedTask: Equatable, Sendable {
    public var title: String
    public var dueDate: Date?
    public var hasTime: Bool
    public var recurrence: Recurrence?
    public var isHighPriority: Bool

    public init(title: String, dueDate: Date? = nil, hasTime: Bool = false,
                recurrence: Recurrence? = nil, isHighPriority: Bool = false) {
        self.title = title
        self.dueDate = dueDate
        self.hasTime = hasTime
        self.recurrence = recurrence
        self.isHighPriority = isHighPriority
    }

    public var hasSchedule: Bool { dueDate != nil || recurrence != nil }
}

/// Small, predictable natural-language parser for task entry.
///
/// Understands: today, tonight, tomorrow/tmr, weekdays (fri, next fri, this fri),
/// next week, weekend, in N days/weeks/hours/minutes, month dates (dec 5, 5th december),
/// times (3pm, 3:30pm, 15:00, at 3, noon, morning/afternoon/evening after a day),
/// recurrence (daily, every mon, every weekday, weekly, monthly, yearly) and "!" for priority.
/// The same in German, French, Spanish, Portuguese, Italian and Dutch when those are on:
/// their words are first mapped onto the English ones (`DateLexicon`).
public struct TaskParser: Sendable {
    public var calendar: Calendar
    public var eveningHour = 19
    public var morningHour = 9
    public var afternoonHour = 15
    let lexicon: DateLexicon

    public init(calendar: Calendar = .current, languages: [DateLanguage] = [.english]) {
        self.calendar = calendar
        self.lexicon = DateLexicon(Set(languages))
    }

    /// Words as typed, and the English tokens the rules run on. `spans[k]` are the typed
    /// words behind `tokens[k]`; a typed word leaves the title if any of its tokens is used.
    struct Tokens {
        var raw: [String] = []
        var tokens: [String] = []
        var spans: [Range<Int>] = []
        /// Lowercased typed text behind each token, for connector checks.
        var typed: [String] = []
    }

    func tokenize(_ input: String) -> Tokens {
        var out = Tokens()
        out.raw = input.split(whereSeparator: \.isWhitespace).map(String.init)
        let typed = out.raw.map(Self.normalize)
        let folded = typed.map(DateLexicon.fold)
        let longest = lexicon.phrases.keys.map(\.count).max() ?? 0

        func emit(_ words: [String], _ span: Range<Int>) {
            let text = typed[span].joined(separator: " ")
            for w in words {
                out.tokens.append(w); out.spans.append(span); out.typed.append(text)
            }
        }

        var i = 0
        tokens: while i < typed.count {
            if longest >= 2 {
                for length in stride(from: min(longest, typed.count - i), through: 2, by: -1) {
                    let key = Array(lexicon.phrases.keys.first { key in
                        key.count == length && key.indices.allSatisfy {
                            DateLexicon.matches(key[$0], typed: typed[i + $0], folded: folded[i + $0])
                        }
                    } ?? [])
                    if !key.isEmpty, let words = lexicon.phrases[key] {
                        emit(words, i..<(i + length)); i += length; continue tokens
                    }
                }
            }
            if lexicon.hourLetterTimes, let clock = Self.hourLetterTime(typed[i]) {
                emit([clock], i..<(i + 1))
            } else if let words = lexicon.lookup(typed[i]) {
                emit(words, i..<(i + 1))
            } else {
                emit([typed[i]], i..<(i + 1))
            }
            i += 1
        }

        // "vendredi prochain" -> "next friday"; a "next" word before the day just means "next".
        let dayWords: Set<String> = Set(Self.fullWeekdays.keys).union(Self.shortWeekdays.keys).union(["week", "weekend"])
        for k in out.tokens.indices where out.tokens[k] == DateLexicon.postNext {
            if k > 0, dayWords.contains(out.tokens[k - 1]), k < 2 || out.tokens[k - 2] != "next" {
                out.tokens.swapAt(k - 1, k); out.spans.swapAt(k - 1, k); out.typed.swapAt(k - 1, k)
                out.tokens[k - 1] = "next"
            } else {
                out.tokens[k] = "next"
            }
        }
        return out
    }

    /// "15h", "15h30", "9h05" -> "15:00", "15:30", "9:05".
    static func hourLetterTime(_ t: String) -> String? {
        let parts = t.split(separator: "h", maxSplits: 1, omittingEmptySubsequences: false)
        guard parts.count == 2, let h = Int(parts[0]), (0...23).contains(h), parts[0].count <= 2 else { return nil }
        if parts[1].isEmpty { return "\(h):00" }
        guard parts[1].count == 2, let m = Int(parts[1]), (0..<60).contains(m) else { return nil }
        return "\(h):\(parts[1])"
    }

    public func parse(_ input: String, now: Date = Date()) -> ParsedTask {
        let lexed = tokenize(input)
        let raw = lexed.raw
        let tokens = lexed.tokens
        var used = [Bool](repeating: false, count: tokens.count)

        var day: Date?           // start of the chosen day
        var time: (hour: Int, minute: Int)?
        var exact: Date?         // "in 2 hours"
        var recurrence: Recurrence?
        var priority = false
        var tonight = false

        let today = calendar.startOfDay(for: now)

        func token(_ i: Int) -> String? {
            (i >= 0 && i < tokens.count && !used[i]) ? tokens[i] : nil
        }
        func consume(_ range: ClosedRange<Int>) {
            for j in range { used[j] = true }
        }
        func addDays(_ n: Int, to date: Date) -> Date {
            calendar.date(byAdding: .day, value: n, to: date)!
        }
        func next(weekday: Int, strictlyAfterToday: Bool) -> Date {
            let current = calendar.component(.weekday, from: today)
            var diff = (weekday - current + 7) % 7
            if diff == 0 && strictlyAfterToday { diff = 7 }
            return addDays(diff, to: today)
        }

        var i = 0
        while i < tokens.count {
            guard let t = token(i) else { i += 1; continue }
            let n1 = token(i + 1)
            let n2 = token(i + 2)

            // Priority
            if t.allSatisfy({ $0 == "!" }) && !t.isEmpty {
                priority = true; consume(i...i); i += 1; continue
            }

            // Recurrence
            if t == "every", let n1 {
                var matched = true
                switch n1 {
                case "day": recurrence = .daily
                case "weekday": recurrence = .weekdays
                case "week": recurrence = .weekly(weekday: nil)
                case "month": recurrence = .monthly
                case "year": recurrence = .yearly
                default:
                    if let wd = Self.weekday(n1, allowShort: true) {
                        recurrence = .weekly(weekday: wd)
                        if day == nil { day = next(weekday: wd, strictlyAfterToday: false) }
                    } else {
                        matched = false
                    }
                }
                if matched { consume(i...(i + 1)); i += 2; continue }
            }
            if let rec = Self.recurrenceWords[t] {
                recurrence = rec; consume(i...i); i += 1; continue
            }

            // Days
            switch t {
            case "today", "tod":
                day = today; consume(i...i); i += 1; continue
            case "tonight":
                day = today; tonight = true; consume(i...i); i += 1; continue
            case "tomorrow", "tmr", "tmrw", "tomorow", "tommorow":
                day = addDays(1, to: today); consume(i...i); i += 1; continue
            case "overmorrow":
                day = addDays(2, to: today); consume(i...i); i += 1; continue
            case "weekend":
                day = next(weekday: 7, strictlyAfterToday: false); consume(i...i); i += 1; continue
            default: break
            }
            if t == "next" || t == "this", let n1 {
                if n1 == "week" && t == "next" {
                    day = next(weekday: 2, strictlyAfterToday: true); consume(i...(i + 1)); i += 2; continue
                }
                if n1 == "weekend" {
                    day = next(weekday: 7, strictlyAfterToday: t == "next"); consume(i...(i + 1)); i += 2; continue
                }
                if let wd = Self.weekday(n1, allowShort: true) {
                    day = next(weekday: wd, strictlyAfterToday: t == "next"); consume(i...(i + 1)); i += 2; continue
                }
                if t == "this", let h = Self.partOfDay(n1, parser: self) {
                    if day == nil { day = today }
                    if time == nil { time = (h, 0) }
                    consume(i...(i + 1)); i += 2; continue
                }
            }
            if let wd = Self.weekday(t, allowShort: false) {
                day = next(weekday: wd, strictlyAfterToday: false); consume(i...i); i += 1; continue
            }
            if let wd = Self.weekday(t, allowShort: true) {
                // Short forms ("sat", "sun") are ordinary words too; only accept them in a date-like spot.
                let prev = i > 0 ? tokens[i - 1] : ""
                let atEnd = n1 == nil
                let beforeTime = n1.map { Self.parseTime($0, next: n2) != nil } ?? false
                let typedPrev = i > 0 ? lexed.typed[i - 1] : ""
                let afterConnector = ["on", "by", "due", "until", "next", "this", "every"].contains { $0 == prev || $0 == typedPrev }
                    || lexicon.connectors.contains(typedPrev)
                if afterConnector || atEnd || beforeTime {
                    day = next(weekday: wd, strictlyAfterToday: false); consume(i...i); i += 1; continue
                }
            }

            // "in 3 days", "in an hour"
            if t == "in", let n1, let n2, let amount = Self.number(n1) {
                if let unit = Self.durationUnit(n2) {
                    switch unit {
                    case .day: day = addDays(amount, to: today)
                    case .week: day = addDays(amount * 7, to: today)
                    case .hour: exact = calendar.date(byAdding: .hour, value: amount, to: now)
                    case .minute: exact = calendar.date(byAdding: .minute, value: amount, to: now)
                    }
                    consume(i...(i + 2)); i += 3; continue
                }
            }

            // Month dates: "dec 5", "december 5th", "5 dec"
            if let month = Self.month(t), let n1, let d = Self.dayOfMonth(n1) {
                day = resolveMonthDay(month: month, day: d, today: today); consume(i...(i + 1)); i += 2; continue
            }
            if let d = Self.dayOfMonth(t), let n1, let month = Self.month(n1) {
                day = resolveMonthDay(month: month, day: d, today: today); consume(i...(i + 1)); i += 2; continue
            }
            // "5 de diciembre"
            if let d = Self.dayOfMonth(t), n1 == "de", let n2, let month = Self.month(n2) {
                day = resolveMonthDay(month: month, day: d, today: today); consume(i...(i + 2)); i += 3; continue
            }

            // Times
            if t == "at", let n1 {
                if let parsed = Self.parseTime(n1, next: n2) {
                    time = (parsed.hour, parsed.minute)
                    consume(i...(i + parsed.consumed)); i += parsed.consumed + 1; continue
                }
                if let h = Int(n1), (1...23).contains(h) {
                    time = (h <= 7 ? h + 12 : h, 0)   // "at 3" means 3pm; "alle 15" is 15:00
                    consume(i...(i + 1)); i += 2; continue
                }
            }
            if t == "noon" || t == "midday" {
                time = (12, 0); consume(i...i); i += 1; continue
            }
            if let parsed = Self.parseTime(t, next: n1) {
                time = (parsed.hour, parsed.minute)
                consume(i...(i + parsed.consumed - 1)); i += parsed.consumed; continue
            }
            if let h = Self.partOfDay(t, parser: self), i > 0, used[i - 1], day != nil {
                if time == nil { time = (h, 0) }
                consume(i...i); i += 1; continue
            }

            i += 1
        }

        // Connector words that only make sense next to a date ("call mom on fri").
        let connectors: Set<String> = ["at", "on", "by", "due", "next", "this", "in", "every", "until"]
        for j in stride(from: tokens.count - 2, through: 0, by: -1)
        where !used[j] && used[j + 1]
            && (connectors.contains(tokens[j]) || connectors.contains(lexed.typed[j]) || lexicon.connectors.contains(lexed.typed[j])) {
            used[j] = true
        }

        var rawUsed = [Bool](repeating: false, count: raw.count)
        for k in tokens.indices where used[k] {
            for j in lexed.spans[k] { rawUsed[j] = true }
        }
        var title = zip(raw, rawUsed).filter { !$0.1 }.map(\.0).joined(separator: " ")
        title = title.trimmingCharacters(in: CharacterSet(charactersIn: " ,;-–—"))
        if title.isEmpty { title = input.trimmingCharacters(in: .whitespacesAndNewlines) }

        if tonight && time == nil { time = (eveningHour, 0) }
        if recurrence != nil && day == nil && time == nil && exact == nil { day = today }

        var result = ParsedTask(title: title, recurrence: recurrence, isHighPriority: priority)
        if let exact {
            result.dueDate = exact; result.hasTime = true
        } else if let time {
            var base = day ?? today
            var date = calendar.date(bySettingHour: time.hour, minute: time.minute, second: 0, of: base)!
            if day == nil && date <= now {   // "3pm" when it's already 4pm means tomorrow
                base = addDays(1, to: base)
                date = calendar.date(bySettingHour: time.hour, minute: time.minute, second: 0, of: base)!
            }
            result.dueDate = date; result.hasTime = true
        } else if let day {
            result.dueDate = day; result.hasTime = false
        }
        return result
    }

    private func resolveMonthDay(month: Int, day: Int, today: Date) -> Date? {
        let year = calendar.component(.year, from: today)
        guard let candidate = calendar.date(from: DateComponents(year: year, month: month, day: day)) else { return nil }
        if candidate < today {
            return calendar.date(from: DateComponents(year: year + 1, month: month, day: day))
        }
        return candidate
    }

    // MARK: - Token helpers

    static func normalize(_ token: String) -> String {
        token.lowercased()
            .replacingOccurrences(of: "\u{2019}", with: "'")
            .trimmingCharacters(in: CharacterSet(charactersIn: ",.;?¿¡"))
    }

    static let recurrenceWords: [String: Recurrence] = [
        "daily": .daily, "everyday": .daily,
        "weekdays": .weekdays,
        "weekly": .weekly(weekday: nil),
        "monthly": .monthly,
        "yearly": .yearly, "annually": .yearly,
    ]

    static let fullWeekdays = ["sunday": 1, "monday": 2, "tuesday": 3, "wednesday": 4, "thursday": 5,
                               "friday": 6, "saturday": 7]
    static let shortWeekdays = ["sun": 1, "mon": 2, "tue": 3, "tues": 3, "wed": 4, "thu": 5, "thur": 5,
                                "thurs": 5, "fri": 6, "sat": 7]

    static func weekday(_ t: String, allowShort: Bool) -> Int? {
        if let d = fullWeekdays[t] { return d }
        guard allowShort else { return nil }
        return shortWeekdays[t]
    }

    static func month(_ t: String) -> Int? {
        let names = ["jan": 1, "january": 1, "feb": 2, "february": 2, "mar": 3, "march": 3, "apr": 4, "april": 4,
                     "may": 5, "jun": 6, "june": 6, "jul": 7, "july": 7, "aug": 8, "august": 8,
                     "sep": 9, "sept": 9, "september": 9, "oct": 10, "october": 10, "nov": 11, "november": 11,
                     "dec": 12, "december": 12]
        return names[t]
    }

    static func dayOfMonth(_ t: String) -> Int? {
        var s = t
        for suffix in ["st", "nd", "rd", "th", "er"] where s.hasSuffix(suffix) {
            s.removeLast(2)
            break
        }
        guard let d = Int(s), (1...31).contains(d) else { return nil }
        return d
    }

    static func number(_ t: String) -> Int? {
        if t == "a" || t == "an" { return 1 }
        let words = ["one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "ten": 10]
        if let w = words[t] { return w }
        guard let n = Int(t), n > 0, n < 1000 else { return nil }
        return n
    }

    enum DurationUnit { case minute, hour, day, week }

    static func durationUnit(_ t: String) -> DurationUnit? {
        switch t {
        case "min", "mins", "minute", "minutes", "m": .minute
        case "hr", "hrs", "hour", "hours", "h", DateLexicon.clock: .hour
        case "day", "days", "d": .day
        case "week", "weeks", "wk", "wks", "w": .week
        default: nil
        }
    }

    static func partOfDay(_ t: String, parser: TaskParser) -> Int? {
        switch t {
        case "morning": parser.morningHour
        case "afternoon": parser.afternoonHour
        case "evening", "night": parser.eveningHour
        default: nil
        }
    }

    /// Parses "3pm", "3:30pm", "15:00", "3 pm". Returns how many tokens it used (1 or 2).
    static func parseTime(_ t: String, next: String?) -> (hour: Int, minute: Int, consumed: Int)? {
        var body = t
        var meridiem: String?
        var consumed = 1
        for suffix in ["am", "pm", "a", "p"] where body.hasSuffix(suffix) && body.count > suffix.count {
            meridiem = String(suffix.prefix(1))
            body.removeLast(suffix.count)
            break
        }
        if meridiem == nil, let next, ["am", "pm", "a.m", "p.m", "a.m.", "p.m."].contains(next) {
            meridiem = String(next.prefix(1))
            consumed = 2
        }
        // "15 Uhr", "15.30 Uhr", "9 uur": 24-hour clock.
        let clock = meridiem == nil && next == DateLexicon.clock
        if clock {
            consumed = 2
            body = body.replacingOccurrences(of: ".", with: ":")
        }
        let parts = body.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count <= 2, let h = Int(parts[0]) else { return nil }
        var minute = 0
        if parts.count == 2 {
            guard parts[1].count == 2, let m = Int(parts[1]), (0..<60).contains(m) else { return nil }
            minute = m
        }
        // A bare number is not a time ("buy 3 apples"). Needs am/pm or a colon.
        guard meridiem != nil || parts.count == 2 || clock else { return nil }
        var hour = h
        if let meridiem {
            guard (1...12).contains(h) else { return nil }
            if meridiem == "p" && h != 12 { hour += 12 }
            if meridiem == "a" && h == 12 { hour = 0 }
        } else {
            guard (0...23).contains(h) else { return nil }
        }
        return (hour, minute, consumed)
    }
}
