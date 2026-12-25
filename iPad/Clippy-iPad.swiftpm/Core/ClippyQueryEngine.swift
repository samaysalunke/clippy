import Foundation

public enum ClippyQueryKind: Equatable, Sendable {
    case nextMeeting
    case meetingsToday
    case meetingsTomorrow
    case availability(targetDate: Date, isNow: Bool)
    case searchMeetings(term: String)
    case tasksSummary
    case help
}

public struct ClippyQueryMeetingRow: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let timeLabel: String
    public let meeting: UpcomingMeeting

    public init(meeting: UpcomingMeeting, timeLabel: String) {
        self.id = meeting.id
        self.title = meeting.title
        self.timeLabel = timeLabel
        self.meeting = meeting
    }
}

public struct ClippyQueryAnswer: Equatable, Sendable {
    public enum IconKind: Equatable, Sendable {
        case calendar
        case clock
        case checkmark
        case spark
        case permission
    }

    public let queryText: String
    public let icon: IconKind
    public let title: String
    public let detail: String?
    public let primaryMeeting: UpcomingMeeting?
    public let meetingRows: [ClippyQueryMeetingRow]
    public let footnote: String?
    public let needsCalendarPermission: Bool
    public let suggestions: [String]
    public let suggestedTasks: [String]
    public let copyableText: String?
    public let isLoading: Bool
    public let isAIResponse: Bool
    public let needsAISetup: Bool

    public init(
        queryText: String,
        icon: IconKind,
        title: String,
        detail: String? = nil,
        primaryMeeting: UpcomingMeeting? = nil,
        meetingRows: [ClippyQueryMeetingRow] = [],
        footnote: String? = nil,
        needsCalendarPermission: Bool = false,
        suggestions: [String] = [],
        suggestedTasks: [String] = [],
        copyableText: String? = nil,
        isLoading: Bool = false,
        isAIResponse: Bool = false,
        needsAISetup: Bool = false
    ) {
        self.queryText = queryText
        self.icon = icon
        self.title = title
        self.detail = detail
        self.primaryMeeting = primaryMeeting
        self.meetingRows = meetingRows
        self.footnote = footnote
        self.needsCalendarPermission = needsCalendarPermission
        self.suggestions = suggestions
        self.suggestedTasks = suggestedTasks
        self.copyableText = copyableText
        self.isLoading = isLoading
        self.isAIResponse = isAIResponse
        self.needsAISetup = needsAISetup
    }
}

/// Offline instant query classifier and answer builder for `?` questions in Clippy.
public enum ClippyQueryEngine {
    public static let quickSuggestions: [String] = [
        "next meeting",
        "today",
        "tomorrow",
        "tasks"
    ]

    public static func classify(
        _ rawQuestion: String,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> ClippyQueryKind {
        let cleaned = rawQuestion
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "?!."))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = cleaned.lowercased()

        if lower.isEmpty || lower == "help" || lower == "what can you do" || lower == "commands" {
            return .help
        }

        // 1. Availability ("am i free at 3pm", "busy tomorrow at 10:30am", "free now")
        if let availability = parseAvailability(lower, now: now, calendar: calendar) {
            return availability
        }

        // 2. Tasks & focus progress ("tasks", "my tasks", "how many tasks", "progress", "stats")
        let taskKeywords = [
            "task", "todo", "to-do", "checklist", "progress", "stats",
            "wrap up", "wrap-up", "focus time", "done today"
        ]
        if taskKeywords.contains(where: { lower.contains($0) }) {
            return .tasksSummary
        }

        // 3. Next meeting ("next meeting", "when is my next meeting", "what's next", "up next")
        let exactNextPhrases: Set<String> = [
            "next", "up next", "whats next", "what's next", "what is next",
            "when is next", "when's next", "whens next"
        ]
        let genericMeetingWords = ["meeting", "call", "event", "invite", "appointment", "calendar"]
        if exactNextPhrases.contains(lower)
            || (lower.contains("next") && genericMeetingWords.contains(where: { lower.contains($0) })) {
            return .nextMeeting
        }

        // 4. Tomorrow's meetings
        if lower.contains("tomorrow") {
            return .meetingsTomorrow
        }

        // 5. Today's schedule
        let todayExact: Set<String> = [
            "today", "schedule", "my schedule", "agenda", "my agenda",
            "meetings", "my meetings", "calls", "events", "calendar"
        ]
        if todayExact.contains(lower)
            || lower.contains("today")
            || lower.contains("schedule")
            || lower.contains("agenda") {
            return .meetingsToday
        }

        // 6. Search upcoming meetings by keyword/person ("when is design sync", "call with alex")
        if let searchTerm = extractSearchTerm(from: cleaned) {
            return .searchMeetings(term: searchTerm)
        }

        return .help
    }

    /// Short live preview label for the smart chip while typing `? ...`.
    public static func previewLabel(
        for rawQuestion: String,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> String {
        switch classify(rawQuestion, now: now, calendar: calendar) {
        case .nextMeeting:
            return "Next meeting"
        case .meetingsToday:
            return "Today's schedule"
        case .meetingsTomorrow:
            return "Tomorrow's schedule"
        case .availability(let targetDate, let isNow):
            if isNow { return "Check availability now" }
            return "Check \(formatClock(targetDate, calendar: calendar))"
        case .searchMeetings(let term):
            return "Find \"\(term)\""
        case .tasksSummary:
            return "Tasks & today's progress"
        case .help:
            return "Ask Clippy"
        }
    }

    public static func requiresCalendar(
        for rawQuestion: String,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> Bool {
        switch classify(rawQuestion, now: now, calendar: calendar) {
        case .nextMeeting, .meetingsToday, .meetingsTomorrow, .availability, .searchMeetings:
            return true
        case .tasksSummary, .help:
            return false
        }
    }

    public static func answer(
        question rawQuestion: String,
        calendarAuthorized: Bool,
        meetings: [UpcomingMeeting],
        openTasksCount: Int,
        completedTodayCount: Int,
        focusSecondsToday: TimeInterval,
        overdueCount: Int = 0,
        dueTodayCount: Int = 0,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> ClippyQueryAnswer {
        let kind = classify(rawQuestion, now: now, calendar: calendar)
        let activeMeetings = meetings
            .filter { $0.endDate > now }
            .sorted { $0.startDate < $1.startDate }

        switch kind {
        case .tasksSummary:
            let title = openTasksCount == 0
                ? "All caught up!"
                : "\(openTasksCount) open \(openTasksCount == 1 ? "task" : "tasks")"
            let detail: String
            if completedTodayCount > 0 || focusSecondsToday >= 60 {
                detail = DailyStatsStore.formatSummary(
                    tasksCompleted: completedTodayCount,
                    focusSeconds: focusSecondsToday
                )
            } else {
                detail = "Nothing checked off yet today."
            }
            return ClippyQueryAnswer(
                queryText: rawQuestion,
                icon: .checkmark,
                title: title,
                detail: detail,
                footnote: MeetingFlowFormatter.duePhrase(overdue: overdueCount, today: dueTodayCount)
            )

        case .help:
            return ClippyQueryAnswer(
                queryText: rawQuestion,
                icon: .spark,
                title: "Ask Clippy with ?",
                detail: "Try asking about your Calendar meetings, availability, or tasks:",
                suggestions: quickSuggestions
            )

        case .nextMeeting, .meetingsToday, .meetingsTomorrow, .availability, .searchMeetings:
            guard calendarAuthorized else {
                return ClippyQueryAnswer(
                    queryText: rawQuestion,
                    icon: .permission,
                    title: "Calendar access needed",
                    detail: "Allow Apple Calendar access so Clippy can look up your meetings.",
                    needsCalendarPermission: true
                )
            }
            return answerCalendarQuery(
                kind: kind,
                rawQuestion: rawQuestion,
                meetings: activeMeetings,
                now: now,
                calendar: calendar
            )
        }
    }

    // MARK: - Calendar Query Handlers

    private static func answerCalendarQuery(
        kind: ClippyQueryKind,
        rawQuestion: String,
        meetings: [UpcomingMeeting],
        now: Date,
        calendar: Calendar
    ) -> ClippyQueryAnswer {
        switch kind {
        case .nextMeeting:
            guard let first = meetings.first else {
                return ClippyQueryAnswer(
                    queryText: rawQuestion,
                    icon: .calendar,
                    title: "No upcoming meetings",
                    detail: "Your calendar looks clear for the next 14 days."
                )
            }

            let detail: String
            if first.startDate <= now {
                detail = "Happening now · ends at \(formatClock(first.endDate, calendar: calendar))"
            } else {
                detail = describeUpcomingStart(first, now: now, calendar: calendar)
            }

            var footnote: String? = nil
            if meetings.count > 1 {
                let second = meetings[1]
                if calendar.isDate(second.startDate, inSameDayAs: now) {
                    footnote = "After that: \(second.title) at \(formatClock(second.startDate, calendar: calendar))"
                }
            }

            return ClippyQueryAnswer(
                queryText: rawQuestion,
                icon: .calendar,
                title: first.title,
                detail: detail,
                primaryMeeting: first,
                footnote: footnote
            )

        case .meetingsToday:
            let todayMeetings = meetings.filter { calendar.isDate($0.startDate, inSameDayAs: now) }
            guard !todayMeetings.isEmpty else {
                var detail = "No meetings left on your calendar today."
                if let nextLater = meetings.first {
                    detail = "Next up: \(nextLater.title) · \(dayAndTimeLabel(nextLater.startDate, now: now, calendar: calendar))"
                }
                return ClippyQueryAnswer(
                    queryText: rawQuestion,
                    icon: .calendar,
                    title: "Clear for the rest of today",
                    detail: detail
                )
            }

            let rows = todayMeetings.prefix(5).map { meeting in
                let label = meeting.startDate <= now
                    ? "Now"
                    : formatClock(meeting.startDate, calendar: calendar)
                return ClippyQueryMeetingRow(meeting: meeting, timeLabel: label)
            }
            let overflow = todayMeetings.count - rows.count
            return ClippyQueryAnswer(
                queryText: rawQuestion,
                icon: .calendar,
                title: "\(todayMeetings.count) \(todayMeetings.count == 1 ? "meeting" : "meetings") left today",
                meetingRows: rows,
                footnote: overflow > 0 ? "+\(overflow) more later today" : nil
            )

        case .meetingsTomorrow:
            guard let tomorrowDate = calendar.date(byAdding: .day, value: 1, to: now) else {
                return ClippyQueryAnswer(
                    queryText: rawQuestion,
                    icon: .calendar,
                    title: "No meetings tomorrow"
                )
            }
            let tomorrowMeetings = meetings.filter { calendar.isDate($0.startDate, inSameDayAs: tomorrowDate) }
            guard !tomorrowMeetings.isEmpty else {
                return ClippyQueryAnswer(
                    queryText: rawQuestion,
                    icon: .calendar,
                    title: "No meetings tomorrow",
                    detail: "Your calendar is clear tomorrow."
                )
            }

            let rows = tomorrowMeetings.prefix(5).map { meeting in
                ClippyQueryMeetingRow(
                    meeting: meeting,
                    timeLabel: formatClock(meeting.startDate, calendar: calendar)
                )
            }
            let overflow = tomorrowMeetings.count - rows.count
            return ClippyQueryAnswer(
                queryText: rawQuestion,
                icon: .calendar,
                title: "\(tomorrowMeetings.count) \(tomorrowMeetings.count == 1 ? "meeting" : "meetings") tomorrow",
                meetingRows: rows,
                footnote: overflow > 0 ? "+\(overflow) more tomorrow" : nil
            )

        case .availability(let targetDate, let isNow):
            let timeText = isNow ? "right now" : dayAndTimeLabel(targetDate, now: now, calendar: calendar)
            if let conflict = meetings.first(where: { $0.startDate <= targetDate && $0.endDate > targetDate }) {
                let range = "\(formatClock(conflict.startDate, calendar: calendar)) – \(formatClock(conflict.endDate, calendar: calendar))"
                return ClippyQueryAnswer(
                    queryText: rawQuestion,
                    icon: .clock,
                    title: "Busy \(timeText)",
                    detail: "\(conflict.title) (\(range))",
                    primaryMeeting: conflict
                )
            }

            let nextAfter = meetings.first(where: { $0.startDate > targetDate })
            let detail: String
            if let nextAfter {
                detail = "Next after that: \(nextAfter.title) · \(dayAndTimeLabel(nextAfter.startDate, now: now, calendar: calendar))"
            } else {
                detail = "Nothing else scheduled after that."
            }

            return ClippyQueryAnswer(
                queryText: rawQuestion,
                icon: .checkmark,
                title: "You're free \(timeText)",
                detail: detail
            )

        case .searchMeetings(let term):
            let needle = term.lowercased()
            let matches = meetings.filter { meeting in
                meeting.title.lowercased().contains(needle)
                    || (meeting.calendarTitle?.lowercased().contains(needle) ?? false)
            }

            guard !matches.isEmpty else {
                return ClippyQueryAnswer(
                    queryText: rawQuestion,
                    icon: .calendar,
                    title: "No match for \"\(term)\"",
                    detail: "No upcoming events matching \"\(term)\" in the next 14 days."
                )
            }

            if matches.count == 1, let only = matches.first {
                return ClippyQueryAnswer(
                    queryText: rawQuestion,
                    icon: .calendar,
                    title: only.title,
                    detail: describeUpcomingStart(only, now: now, calendar: calendar),
                    primaryMeeting: only
                )
            }

            let rows = matches.prefix(4).map { meeting in
                ClippyQueryMeetingRow(
                    meeting: meeting,
                    timeLabel: dayAndTimeLabel(meeting.startDate, now: now, calendar: calendar)
                )
            }
            return ClippyQueryAnswer(
                queryText: rawQuestion,
                icon: .calendar,
                title: "\(matches.count) upcoming matches for \"\(term)\"",
                meetingRows: rows
            )

        case .tasksSummary, .help:
            return ClippyQueryAnswer(
                queryText: rawQuestion,
                icon: .spark,
                title: "Ask Clippy with ?",
                suggestions: quickSuggestions
            )
        }
    }

    // MARK: - Parsing Helpers

    private static func parseAvailability(
        _ lower: String,
        now: Date,
        calendar: Calendar
    ) -> ClippyQueryKind? {
        let triggers = ["free", "busy", "available"]
        guard triggers.contains(where: { lower.contains($0) }) else { return nil }

        if lower.contains("now") {
            return .availability(targetDate: now, isNow: true)
        }

        let isTomorrow = lower.contains("tomorrow")
        let pattern = #"(?:at\s+)?(\d{1,2}(?::\d{2})?\s*(?:am|pm)|\d{1,2}:\d{2})\b"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: lower, range: NSRange(lower.startIndex..., in: lower)),
              let timeRange = Range(match.range(at: 1), in: lower) else {
            return nil
        }

        let timeString = String(lower[timeRange])
        guard let parsed = SmartInputParser.consumeLeadingClockTime(timeString, now: now, calendar: calendar) else {
            return nil
        }

        var target = parsed.fireDate
        if isTomorrow, let tomorrowBase = calendar.date(byAdding: .day, value: 1, to: now) {
            let hm = calendar.dateComponents([.hour, .minute], from: target)
            var comps = calendar.dateComponents([.year, .month, .day], from: tomorrowBase)
            comps.hour = hm.hour
            comps.minute = hm.minute
            comps.second = 0
            if let adjusted = calendar.date(from: comps) {
                target = adjusted
            }
        }
        return .availability(targetDate: target, isNow: false)
    }

    private static func extractSearchTerm(from cleaned: String) -> String? {
        let prefixes = [
            "when is my next ", "when is my ", "when is the ", "when is ",
            "when's my next ", "when's my ", "when's the ", "when's ",
            "whens my ", "whens the ", "whens ",
            "find my ", "find ",
            "do i have a ", "do i have ",
            "meeting with ", "call with ", "sync with "
        ]

        var working = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = working.lowercased()
        var matchedPrefix = false
        for prefix in prefixes {
            if lower.hasPrefix(prefix) {
                working = String(working.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
                matchedPrefix = true
                break
            }
        }

        guard matchedPrefix else { return nil }

        let suffixes = [" meeting", " call", " event", " invite"]
        for suffix in suffixes {
            if working.lowercased().hasSuffix(suffix) && working.count > suffix.count + 1 {
                working = String(working.dropLast(suffix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }

        let stopWords: Set<String> = ["it", "this", "that", "my", "the", "a", "an", "next"]
        guard working.count >= 2, !stopWords.contains(working.lowercased()) else {
            return nil
        }
        return working
    }

    // MARK: - Formatting Helpers

    private static func describeUpcomingStart(
        _ meeting: UpcomingMeeting,
        now: Date,
        calendar: Calendar
    ) -> String {
        let startClock = formatClock(meeting.startDate, calendar: calendar)
        let endClock = formatClock(meeting.endDate, calendar: calendar)
        let range = "\(startClock) – \(endClock)"
        let delta = meeting.startDate.timeIntervalSince(now)

        if delta <= 30 {
            return "Starting now · \(range)"
        }
        if delta < 6 * 3600 && calendar.isDate(meeting.startDate, inSameDayAs: now) {
            return "\(formatRelativeDuration(delta)) · \(range)"
        }
        if calendar.isDate(meeting.startDate, inSameDayAs: now) {
            return "Today · \(range)"
        }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now),
           calendar.isDate(meeting.startDate, inSameDayAs: tomorrow) {
            return "Tomorrow · \(range)"
        }
        return "\(formatWeekdayDay(meeting.startDate, calendar: calendar)) · \(range)"
    }

    private static func dayAndTimeLabel(_ date: Date, now: Date, calendar: Calendar) -> String {
        let clock = formatClock(date, calendar: calendar)
        if calendar.isDate(date, inSameDayAs: now) {
            return "at \(clock)"
        }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now),
           calendar.isDate(date, inSameDayAs: tomorrow) {
            return "tomorrow at \(clock)"
        }
        return "\(formatWeekdayDay(date, calendar: calendar)) at \(clock)"
    }

    private static func formatRelativeDuration(_ seconds: TimeInterval) -> String {
        let totalMinutes = max(1, Int(ceil(seconds / 60.0)))
        if totalMinutes < 60 {
            return "In \(totalMinutes)m"
        }
        let hours = totalMinutes / 60
        let mins = totalMinutes % 60
        return mins == 0 ? "In \(hours)h" : "In \(hours)h \(mins)m"
    }

    private static func formatClock(_ date: Date, calendar: Calendar) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "h:mm a"
        return formatter.string(from: date)
    }

    private static func formatWeekdayDay(_ date: Date, calendar: Calendar) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "EEE, MMM d"
        return formatter.string(from: date)
    }
}
