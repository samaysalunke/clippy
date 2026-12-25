import Foundation

/// How often a task comes back after it is checked off.
public enum TaskRecurrence: String, CaseIterable, Codable, Identifiable, Sendable {
    case daily
    case weekdays
    case weekly
    case monthly

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .daily: return "Daily"
        case .weekdays: return "Weekdays"
        case .weekly: return "Weekly"
        case .monthly: return "Monthly"
        }
    }
}

/// Calendar-day helpers. Due days are stored as `yyyy-MM-dd` strings so that a task due "Friday"
/// stays due Friday when the user changes time zone. Keys sort chronologically as plain strings.
public enum DayKey {
    private static func gregorian(_ calendar: Calendar) -> Calendar {
        var result = Calendar(identifier: .gregorian)
        result.timeZone = calendar.timeZone
        return result
    }

    public static func make(_ date: Date, calendar: Calendar = .current) -> String {
        let parts = gregorian(calendar).dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// Builds a key, returning nil for days that don't exist (e.g. Feb 30).
    public static func make(year: Int, month: Int, day: Int) -> String? {
        let key = String(format: "%04d-%02d-%02d", year, month, day)
        return date(key).map { make($0) } == key ? key : nil
    }

    /// Noon on the given day, which sidesteps daylight-saving gaps at midnight.
    public static func date(_ key: String, calendar: Calendar = .current) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return gregorian(calendar).date(
            from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12)
        )
    }

    public static func adding(days: Int, to key: String, calendar: Calendar = .current) -> String {
        guard let start = date(key, calendar: calendar),
              let end = gregorian(calendar).date(byAdding: .day, value: days, to: start) else { return key }
        return make(end, calendar: calendar)
    }

    /// 1 = Sunday … 7 = Saturday.
    public static func weekday(_ key: String, calendar: Calendar = .current) -> Int {
        guard let day = date(key, calendar: calendar) else { return 1 }
        return gregorian(calendar).component(.weekday, from: day)
    }

    public static func dayOfMonth(_ key: String) -> Int {
        Int(key.suffix(2)) ?? 1
    }

    /// Same day next month, clamped to the month's length. `anchorDay` keeps "the 31st" from
    /// drifting to the 28th forever after passing through February.
    public static func addingMonth(to key: String, anchorDay: Int) -> String {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return key }
        let year = parts[1] == 12 ? parts[0] + 1 : parts[0]
        let month = parts[1] == 12 ? 1 : parts[1] + 1
        for day in stride(from: min(max(anchorDay, 1), 31), through: 28, by: -1) {
            if let match = make(year: year, month: month, day: day) { return match }
        }
        return make(year: year, month: month, day: min(max(anchorDay, 1), 28)) ?? key
    }
}

public enum TaskScheduler {
    /// The next occurrence strictly after `key`.
    public static func nextOccurrence(
        after key: String,
        recurrence: TaskRecurrence,
        anchorDay: Int? = nil,
        calendar: Calendar = .current
    ) -> String {
        switch recurrence {
        case .daily:
            return DayKey.adding(days: 1, to: key, calendar: calendar)
        case .weekdays:
            var next = DayKey.adding(days: 1, to: key, calendar: calendar)
            while [1, 7].contains(DayKey.weekday(next, calendar: calendar)) {
                next = DayKey.adding(days: 1, to: next, calendar: calendar)
            }
            return next
        case .weekly:
            return DayKey.adding(days: 7, to: key, calendar: calendar)
        case .monthly:
            return DayKey.addingMonth(to: key, anchorDay: anchorDay ?? DayKey.dayOfMonth(key))
        }
    }

    /// First due day for a repeat chosen without an explicit date.
    public static func firstDueDay(
        for recurrence: TaskRecurrence,
        today: String,
        calendar: Calendar = .current
    ) -> String? {
        switch recurrence {
        case .daily:
            return nil
        case .weekdays:
            return [1, 7].contains(DayKey.weekday(today, calendar: calendar))
                ? nextOccurrence(after: today, recurrence: .weekdays, calendar: calendar)
                : today
        case .weekly, .monthly:
            return today
        }
    }

    /// Short label for a due chip: "Today", "Tomorrow", "Fri", "Jan 5", "Jan 5, 2028".
    public static func label(for dueDay: String, today: String, calendar: Calendar = .current) -> String {
        if dueDay == today { return "Today" }
        if dueDay == DayKey.adding(days: 1, to: today, calendar: calendar) { return "Tomorrow" }
        if dueDay == DayKey.adding(days: -1, to: today, calendar: calendar) { return "Yesterday" }
        guard let date = DayKey.date(dueDay, calendar: calendar) else { return dueDay }

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = calendar.timeZone
        if dueDay > today, dueDay < DayKey.adding(days: 7, to: today, calendar: calendar) {
            formatter.dateFormat = "EEE"
        } else {
            // The year only helps when the date is far enough away to be ambiguous.
            let isNear = dueDay.prefix(4) == today.prefix(4)
                || (dueDay > today && dueDay < DayKey.adding(days: 180, to: today, calendar: calendar))
            formatter.dateFormat = isNear ? "MMM d" : "MMM d, yyyy"
        }
        return formatter.string(from: date)
    }
}
