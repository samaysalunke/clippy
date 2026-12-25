import Foundation

/// Pulls a trailing due date and/or repeat out of a task, e.g. "Pay rent jan 1 every month".
/// Only the end of the text is considered, and phrases that read as part of the sentence
/// ("notes from Friday", "plan for tomorrow") are left untouched.
public enum TaskScheduleParser {
    public struct Result: Equatable, Sendable {
        public var text: String
        public var dueDay: String?
        public var recurrence: TaskRecurrence?

        public init(text: String, dueDay: String? = nil, recurrence: TaskRecurrence? = nil) {
            self.text = text
            self.dueDay = dueDay
            self.recurrence = recurrence
        }

        public var hasSchedule: Bool { dueDay != nil || recurrence != nil }
    }

    private static let weekdayNames = [
        "sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"
    ]
    private static let monthNames = [
        "jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"
    ]

    /// If one of these precedes the date, the date belongs to the sentence rather than the schedule.
    private static let bindingWords: Set<String> = [
        "for", "of", "the", "a", "an", "about", "until", "till", "from", "since", "before", "after",
        "at", "in", "to", "with", "and", "or", "vs", "than", "this", "last", "every", "between",
        "through", "my", "our", "next", "black", "good", "cyber", "is", "&", "-"
    ]

    private static let fullWeekday = "sunday|monday|tuesday|wednesday|thursday|friday|saturday"
    private static let anyWeekday = fullWeekday + "|sun|mon|tues?|wed|thurs?|thu|fri|sat"
    private static let month =
        "jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|june?|july?|aug(?:ust)?|sept?(?:ember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?"

    private static let dueRegex: NSRegularExpression = {
        let phrase = [
            "today", "tonight", "tomorrow", "tmrw", "tmr",
            #"next\s+week"#, #"next\s+month"#,
            #"(?:next\s+|this\s+)?(?:\#(anyWeekday))"#,
            #"in\s+(?:\d{1,3}|an?)\s+(?:days?|weeks?)"#,
            #"(?:\#(month))\s+\d{1,2}(?:st|nd|rd|th)?(?:,?\s+\d{4})?"#,
            #"\d{1,2}(?:st|nd|rd|th)?\s+(?:\#(month))(?:,?\s+\d{4})?"#,
            #"\d{4}-\d{2}-\d{2}"#
        ].joined(separator: "|")
        return regex(#"^(.*?)\s+(?:(due\s+on|due\s+by|due|by|on)\s+)?(\#(phrase))$"#)
    }()

    private static let repeatRegex = regex(
        #"^(.*?)\s+(every\s*day|each\s+day|daily|every\s+weekday|(?:on\s+)?weekdays|every\s+week|weekly|every\s+month|monthly|(?:every|each)\s+(?:\#(anyWeekday)))$"#
    )

    private static let trailingTags = regex(#"^(.*?)((?:\s+#\p{L}[\p{L}\p{N}_-]*)+)$"#)

    private static func regex(_ pattern: String) -> NSRegularExpression {
        // Patterns are compile-time constants covered by tests.
        try! NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
    }

    public static func parse(
        _ input: String,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> Result {
        let today = DayKey.make(now, calendar: calendar)
        var body = input.trimmingCharacters(in: .whitespacesAndNewlines)
        var tags = ""
        if let groups = match(trailingTags, body), let head = groups[1], let tail = groups[2] {
            body = head
            tags = tail
        }

        var due: String?
        var recurrence: TaskRecurrence?
        var repeatWeekday: Int?

        // Two passes so the date and the repeat can appear in either order.
        for _ in 0..<2 {
            if recurrence == nil, let found = trailingRepeat(body) {
                body = found.text
                recurrence = found.recurrence
                repeatWeekday = found.weekday
            }
            if due == nil, let found = trailingDue(body, today: today, calendar: calendar) {
                body = found.text
                due = found.dueDay
            }
        }

        guard due != nil || recurrence != nil else {
            return Result(text: input.trimmingCharacters(in: .whitespacesAndNewlines))
        }

        if let recurrence, due == nil {
            if let repeatWeekday {
                due = upcoming(repeatWeekday, from: today, includingToday: true, calendar: calendar)
            } else {
                due = TaskScheduler.firstDueDay(for: recurrence, today: today, calendar: calendar)
            }
        }
        return Result(text: body + tags, dueDay: due, recurrence: recurrence)
    }

    // MARK: - Pieces

    private static func trailingRepeat(
        _ text: String
    ) -> (text: String, recurrence: TaskRecurrence, weekday: Int?)? {
        guard let groups = match(repeatRegex, text),
              let rest = groups[1], let rawPhrase = groups[2],
              canDetach(from: rest) else { return nil }

        let phrase = collapse(rawPhrase)
        if phrase.contains("weekday") { return (rest, .weekdays, nil) }
        if phrase == "daily" || phrase.hasSuffix("day") && weekdayIndex(lastWord(phrase)) == nil {
            return (rest, .daily, nil)
        }
        if phrase == "weekly" || phrase == "every week" { return (rest, .weekly, nil) }
        if phrase == "monthly" || phrase == "every month" { return (rest, .monthly, nil) }
        guard let weekday = weekdayIndex(lastWord(phrase)) else { return nil }
        return (rest, .weekly, weekday)
    }

    private static func trailingDue(
        _ text: String,
        today: String,
        calendar: Calendar
    ) -> (text: String, dueDay: String)? {
        guard let groups = match(dueRegex, text), var rest = groups[1], let rawPhrase = groups[3] else {
            return nil
        }
        let connector = groups[2].map(collapse)
        let phrase = collapse(rawPhrase)
        guard let dueDay = resolve(phrase, hasConnector: connector != nil, today: today, calendar: calendar) else {
            return nil
        }
        // "What's going on today": "on" belongs to the sentence, since nobody writes "due on today".
        if connector == "on", ["today", "tonight", "tomorrow", "tmr", "tmrw"].contains(phrase) {
            rest += " on"
        }
        guard connector?.hasPrefix("due") == true || canDetach(from: rest) else { return nil }
        guard !rest.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        return (rest, dueDay)
    }

    private static func resolve(
        _ phrase: String,
        hasConnector: Bool,
        today: String,
        calendar: Calendar
    ) -> String? {
        switch phrase {
        case "today", "tonight":
            return today
        case "tomorrow", "tmr", "tmrw":
            return DayKey.adding(days: 1, to: today, calendar: calendar)
        case "next week":
            return upcoming(2, from: today, includingToday: false, calendar: calendar)
        case "next month":
            return DayKey.addingMonth(to: today, anchorDay: 1)
        default:
            break
        }

        let words = phrase.split(separator: " ").map(String.init)

        if words.count == 3, words[0] == "in" {
            let count = Int(words[1]) ?? 1
            guard count > 0 else { return nil }
            return DayKey.adding(
                days: words[2].hasPrefix("week") ? count * 7 : count,
                to: today,
                calendar: calendar
            )
        }

        if let last = words.last, let weekday = weekdayIndex(last) {
            // Bare short forms are too often ordinary words ("Sit in the sun").
            guard words.count == 2 || hasConnector || weekdayNames.contains(last) else { return nil }
            let next = upcoming(weekday, from: today, includingToday: false, calendar: calendar)
            guard words.first == "next" else { return next }
            // "Next Friday" means the one in the following Monday-based week.
            let daysLeftInWeek = (8 - DayKey.weekday(today, calendar: calendar)) % 7
            let endOfWeek = DayKey.adding(days: daysLeftInWeek, to: today, calendar: calendar)
            return next <= endOfWeek ? DayKey.adding(days: 7, to: next, calendar: calendar) : next
        }

        let isoParts = phrase.split(separator: "-").compactMap { Int($0) }
        if isoParts.count == 3 {
            return DayKey.make(year: isoParts[0], month: isoParts[1], day: isoParts[2])
        }
        return resolveMonthDay(words, today: today)
    }

    private static func resolveMonthDay(_ words: [String], today: String) -> String? {
        var month: Int?
        var day: Int?
        var year: Int?
        for word in words {
            let clean = word.trimmingCharacters(in: CharacterSet(charactersIn: ","))
            if let index = monthNames.firstIndex(where: { clean.hasPrefix($0) }) {
                month = index + 1
            } else if let number = Int(clean.prefix(while: \.isNumber)) {
                if clean.count == 4, number > 31 { year = number } else { day = number }
            }
        }
        guard let month, let day, let thisYear = Int(today.prefix(4)) else { return nil }
        if let year { return DayKey.make(year: year, month: month, day: day) }

        if let sameYear = DayKey.make(year: thisYear, month: month, day: day), sameYear >= today {
            return sameYear
        }
        return DayKey.make(year: thisYear + 1, month: month, day: day)
    }

    private static func upcoming(
        _ weekday: Int,
        from today: String,
        includingToday: Bool,
        calendar: Calendar
    ) -> String {
        var delta = (weekday - DayKey.weekday(today, calendar: calendar) + 7) % 7
        if delta == 0 && !includingToday { delta = 7 }
        return DayKey.adding(days: delta, to: today, calendar: calendar)
    }

    /// 1 = Sunday … 7 = Saturday, accepting "fri", "tues", "thurs".
    private static func weekdayIndex(_ word: String) -> Int? {
        guard word.count >= 3 else { return nil }
        return weekdayNames.firstIndex { $0.hasPrefix(word) }.map { $0 + 1 }
    }

    private static func canDetach(from rest: String) -> Bool {
        let trimmed = rest.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, !trimmed.hasSuffix(":") else { return false }
        return !bindingWords.contains(lastWord(trimmed.lowercased()))
    }

    private static func lastWord(_ text: String) -> String {
        text.split(separator: " ").last.map(String.init) ?? ""
    }

    private static func collapse(_ text: String) -> String {
        text.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private static func match(_ regex: NSRegularExpression, _ text: String) -> [String?]? {
        guard let result = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else {
            return nil
        }
        return (0..<result.numberOfRanges).map { index in
            Range(result.range(at: index), in: text).map { String(text[$0]) }
        }
    }
}
