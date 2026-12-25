import Foundation

public enum ParsedIntent: Equatable, Sendable {
    case tasks([String])
    case timer(durationSeconds: TimeInterval, label: String)
    case reminder(fireDate: Date, text: String)
    case query(String)
}

public enum SmartInputParser {
    public static let minTimerSeconds: TimeInterval = 10
    public static let maxTimerSeconds: TimeInterval = 12 * 3600

    /// Evaluates raw input into a timer, a timed reminder, or plain checklist task(s).
    /// Multi-line input always parses as checklist tasks so pasted lists never accidentally fire timers.
    public static func parse(
        _ rawInput: String,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> ParsedIntent {
        let normalized = rawInput
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let nonEmptyLines = normalized
            .components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        if nonEmptyLines.count != 1 {
            return .tasks(TodoInputParser.parse(rawInput))
        }

        let line = nonEmptyLines[0]

        if line.hasPrefix("?") {
            let question = String(line.dropFirst()).trimmingCharacters(in: .whitespacesAndNewlines)
            return .query(question)
        }

        if let timer = parseTimer(line) {
            return .timer(durationSeconds: timer.duration, label: timer.label)
        }

        if let reminder = parseReminder(line, now: now, calendar: calendar) {
            return .reminder(fireDate: reminder.fireDate, text: reminder.text)
        }

        return .tasks(TodoInputParser.parse(rawInput))
    }

    // MARK: - Timer Parsing

    private static func parseTimer(_ line: String) -> (duration: TimeInterval, label: String)? {
        var remainder = line.trimmingCharacters(in: .whitespacesAndNewlines)
        var explicitSlash = false

        // Optional explicit prefix: /timer, /t, /focus, timer:
        let slashPrefixes = ["/timer ", "/t ", "/focus ", "timer ", "timer:"]
        let lower = remainder.lowercased()
        for prefix in slashPrefixes {
            if lower.hasPrefix(prefix) {
                remainder = String(remainder.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
                explicitSlash = true
                break
            }
        }

        guard let (seconds, rest) = consumeLeadingDuration(remainder) else {
            return nil
        }

        let clamped = min(max(seconds, minTimerSeconds), maxTimerSeconds)
        let label = rest.isEmpty ? (explicitSlash ? "Focus" : "Focus") : rest
        return (clamped, label)
    }

    // MARK: - Reminder Parsing

    private static func parseReminder(
        _ line: String,
        now: Date,
        calendar: Calendar
    ) -> (fireDate: Date, text: String)? {
        var remainder = line.trimmingCharacters(in: .whitespacesAndNewlines)
        var hasExplicitRemindPrefix = false

        let remindPrefixes = [
            "/remind me ", "/remind ", "/r ",
            "remind me to ", "remind me ", "remind "
        ]
        let lower = remainder.lowercased()
        for prefix in remindPrefixes {
            if lower.hasPrefix(prefix) {
                remainder = String(remainder.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
                hasExplicitRemindPrefix = true
                break
            }
        }

        // "… at 5pm tomorrow": set the day aside, then parse what's left as a clock time.
        let dayFirst = TaskScheduleParser.parse(remainder, now: now, calendar: calendar)
        var requestedDay: String?
        if let day = dayFirst.dueDay, dayFirst.recurrence == nil {
            requestedDay = day
            remainder = dayFirst.text
        }

        // Case 1: Relative duration ("in 15m check oven", "in 1h 30m leave")
        if remainder.lowercased().hasPrefix("in ") {
            let afterIn = String(remainder.dropFirst(3)).trimmingCharacters(in: .whitespaces)
            if let (seconds, textPart) = consumeLeadingDuration(afterIn) {
                let cleanText = stripLeadingTo(textPart)
                if !cleanText.isEmpty || hasExplicitRemindPrefix {
                    let finalText = cleanText.isEmpty ? "Reminder" : cleanText
                    let fireDate = now.addingTimeInterval(min(max(seconds, 10), 7 * 24 * 3600))
                    return (fireDate, finalText)
                }
            }
        }

        // Case 2: Clock time ("at 4pm call Alex", "at 6:30pm gym", "remind 4pm call Alex", "remind 16:30 standup")
        let startsWithAt = remainder.lowercased().hasPrefix("at ")
        if startsWithAt || hasExplicitRemindPrefix {
            let candidate = startsWithAt
                ? String(remainder.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                : remainder

            if let (fireDate, textPart) = consumeLeadingClockTime(candidate, now: now, calendar: calendar) {
                let cleanText = stripLeadingTo(textPart)
                if !cleanText.isEmpty || hasExplicitRemindPrefix {
                    let finalText = cleanText.isEmpty ? "Reminder" : cleanText
                    return move(fireDate, finalText, to: requestedDay, now: now, calendar: calendar)
                }
            }

            // Support trailing time after "remind me ... at 4pm" or "remind me ... in 20m"
            if hasExplicitRemindPrefix, let trailing = parseTrailingTimeExpression(remainder, now: now, calendar: calendar) {
                return move(trailing.fireDate, trailing.text, to: requestedDay, now: now, calendar: calendar)
            }
        }

        return nil
    }

    /// Moves a clock time onto the requested day, also accepting the day inside the text
    /// ("call mom tomorrow at 5pm"). Leaves the reminder alone if that moment has already passed.
    private static func move(
        _ fireDate: Date,
        _ text: String,
        to requestedDay: String?,
        now: Date,
        calendar: Calendar
    ) -> (fireDate: Date, text: String) {
        var day = requestedDay
        var cleanText = text
        if day == nil {
            let parsed = TaskScheduleParser.parse(text, now: now, calendar: calendar)
            if parsed.recurrence == nil, let due = parsed.dueDay {
                day = due
                cleanText = parsed.text
            }
        }
        guard let day, let dayDate = DayKey.date(day, calendar: calendar) else { return (fireDate, text) }
        let time = calendar.dateComponents([.hour, .minute], from: fireDate)
        guard let moved = calendar.date(
            bySettingHour: time.hour ?? 9, minute: time.minute ?? 0, second: 0, of: dayDate
        ), moved > now else {
            return (fireDate, cleanText)
        }
        return (moved, cleanText)
    }

    private static func parseTrailingTimeExpression(
        _ input: String,
        now: Date,
        calendar: Calendar
    ) -> (fireDate: Date, text: String)? {
        // Match "... in <duration>" at end
        let inPattern = #"^(.*)\s+in\s+(.+)$"#
        if let regex = try? NSRegularExpression(pattern: inPattern, options: [.caseInsensitive]),
           let match = regex.firstMatch(in: input, range: NSRange(input.startIndex..., in: input)),
           let textRange = Range(match.range(at: 1), in: input),
           let durRange = Range(match.range(at: 2), in: input) {
            let durStr = String(input[durRange]).trimmingCharacters(in: .whitespaces)
            if let (seconds, leftover) = consumeLeadingDuration(durStr), leftover.isEmpty {
                let text = stripLeadingTo(String(input[textRange]))
                if !text.isEmpty {
                    return (now.addingTimeInterval(min(max(seconds, 10), 7 * 24 * 3600)), text)
                }
            }
        }

        // Match "... at <clockTime>" at end
        let atPattern = #"^(.*)\s+at\s+(.+)$"#
        if let regex = try? NSRegularExpression(pattern: atPattern, options: [.caseInsensitive]),
           let match = regex.firstMatch(in: input, range: NSRange(input.startIndex..., in: input)),
           let textRange = Range(match.range(at: 1), in: input),
           let timeRange = Range(match.range(at: 2), in: input) {
            let timeStr = String(input[timeRange]).trimmingCharacters(in: .whitespaces)
            if let (fireDate, leftover) = consumeLeadingClockTime(timeStr, now: now, calendar: calendar), leftover.isEmpty {
                let text = stripLeadingTo(String(input[textRange]))
                if !text.isEmpty {
                    return (fireDate, text)
                }
            }
        }

        return nil
    }

    /// Consumes leading duration tokens like `25m`, `1h 30m`, `1h30m`, `10 min`, `45s`.
    public static func consumeLeadingDuration(_ input: String) -> (seconds: TimeInterval, remainder: String)? {
        let trimmed = input.trimmingCharacters(in: .whitespaces)
        let pattern = #"^(?:(\d+)\s*(?:hours?|hrs?|h)\b\s*)?(?:(\d+)\s*(?:minutes?|mins?|m)\b\s*)?(?:(\d+)\s*(?:seconds?|secs?|s)\b\s*)?(.*)$"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: trimmed, range: NSRange(trimmed.startIndex..., in: trimmed)) else {
            return nil
        }

        func captureInt(_ idx: Int) -> Int? {
            guard let r = Range(match.range(at: idx), in: trimmed) else { return nil }
            return Int(trimmed[r])
        }

        let hours = captureInt(1)
        let minutes = captureInt(2)
        let seconds = captureInt(3)
        guard hours != nil || minutes != nil || seconds != nil else { return nil }

        let totalSeconds = TimeInterval((hours ?? 0) * 3600 + (minutes ?? 0) * 60 + (seconds ?? 0))
        guard totalSeconds > 0 else { return nil }

        let remainder: String
        if let remRange = Range(match.range(at: 4), in: trimmed) {
            remainder = String(trimmed[remRange]).trimmingCharacters(in: .whitespaces)
        } else {
            remainder = ""
        }
        return (totalSeconds, remainder)
    }

    /// Consumes leading clock time like `4pm`, `4:30 pm`, `16:45`, `9:05am`.
    public static func consumeLeadingClockTime(
        _ input: String,
        now: Date,
        calendar: Calendar
    ) -> (fireDate: Date, remainder: String)? {
        let trimmed = input.trimmingCharacters(in: .whitespaces)
        // Must have either am/pm OR explicit :mm so plain numbers like "4 apples" never match
        let pattern = #"^(\d{1,2})(?::(\d{2}))?\s*(am|pm)?\b(.*)$"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: trimmed, range: NSRange(trimmed.startIndex..., in: trimmed)),
              let hourRange = Range(match.range(at: 1), in: trimmed),
              var hour = Int(trimmed[hourRange]) else {
            return nil
        }

        let minuteRange = Range(match.range(at: 2), in: trimmed)
        let ampmRange = Range(match.range(at: 3), in: trimmed)

        // Require either :mm or am/pm
        guard minuteRange != nil || ampmRange != nil else { return nil }

        let minute = minuteRange.flatMap { Int(trimmed[$0]) } ?? 0
        guard (0...59).contains(minute) else { return nil }

        if let ampmRange {
            let period = trimmed[ampmRange].lowercased()
            guard (1...12).contains(hour) else { return nil }
            if period == "am" {
                hour = (hour == 12) ? 0 : hour
            } else {
                hour = (hour == 12) ? 12 : hour + 12
            }
        } else {
            guard (0...23).contains(hour) else { return nil }
        }

        var comps = calendar.dateComponents([.year, .month, .day], from: now)
        comps.hour = hour
        comps.minute = minute
        comps.second = 0

        guard var target = calendar.date(from: comps) else { return nil }
        if target.timeIntervalSince(now) <= 5 {
            target = calendar.date(byAdding: .day, value: 1, to: target) ?? target.addingTimeInterval(86400)
        }

        let remainder: String
        if let remRange = Range(match.range(at: 4), in: trimmed) {
            remainder = String(trimmed[remRange]).trimmingCharacters(in: .whitespaces)
        } else {
            remainder = ""
        }

        return (target, remainder)
    }

    private static func stripLeadingTo(_ text: String) -> String {
        var result = text.trimmingCharacters(in: .whitespacesAndNewlines)
        for prefix in ["to ", "- ", ": "] {
            if result.lowercased().hasPrefix(prefix) {
                result = String(result.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
            }
        }
        return result
    }
}
