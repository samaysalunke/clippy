import Foundation

public struct NextMeetingPillInfo: Equatable, Sendable {
    public let meeting: UpcomingMeeting
    public let badgeText: String
    public let menuBarText: String
    public let isImminentNow: Bool

    public init(
        meeting: UpcomingMeeting,
        badgeText: String,
        menuBarText: String,
        isImminentNow: Bool
    ) {
        self.meeting = meeting
        self.badgeText = badgeText
        self.menuBarText = menuBarText
        self.isImminentNow = isImminentNow
    }
}

public struct MorningKickoffContent: Equatable, Sendable {
    public let title: String
    public let detail: String

    public init(title: String, detail: String) {
        self.title = title
        self.detail = detail
    }
}

public enum MeetingFlowFormatter {
    public static func nextMeetingPill(
        for meeting: UpcomingMeeting?,
        at now: Date = Date(),
        maxLeadMinutes: Int = 15
    ) -> NextMeetingPillInfo? {
        guard let meeting else { return nil }
        guard meeting.endDate > now else { return nil }

        let delta = meeting.startDate.timeIntervalSince(now)
        let maxLeadSeconds = TimeInterval(max(0, maxLeadMinutes) * 60)
        guard delta >= -300, delta <= maxLeadSeconds else { return nil }

        let isImminentNow = delta <= 60
        if delta <= 30 {
            return NextMeetingPillInfo(
                meeting: meeting,
                badgeText: "Now",
                menuBarText: " Now",
                isImminentNow: isImminentNow
            )
        }

        let mins = max(1, Int(ceil(delta / 60.0)))
        return NextMeetingPillInfo(
            meeting: meeting,
            badgeText: "Meet · \(mins)m",
            menuBarText: " \(mins)m",
            isImminentNow: isImminentNow
        )
    }

    public static func buildMorningKickoff(
        todayMeetings: [UpcomingMeeting],
        openTasksCount: Int,
        overdueCount: Int = 0,
        dueTodayCount: Int = 0,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> MorningKickoffContent? {
        let remainingToday = todayMeetings
            .filter { calendar.isDate($0.startDate, inSameDayAs: now) && $0.endDate > now }
            .sorted { $0.startDate < $1.startDate }

        let taskCount = max(0, openTasksCount)
        guard !remainingToday.isEmpty || taskCount > 0 else { return nil }

        var taskPhrase = taskCount == 1 ? "1 open task" : "\(taskCount) open tasks"
        if let duePhrase = duePhrase(overdue: overdueCount, today: dueTodayCount) {
            taskPhrase += " (\(duePhrase))"
        }
        let detail: String

        if let first = remainingToday.first {
            let meetingPhrase = remainingToday.count == 1
                ? "1 meeting today"
                : "\(remainingToday.count) meetings today"
            let firstTime = formatTime(first.startDate, calendar: calendar)

            if taskCount > 0 {
                detail = "\(meetingPhrase) (first: \(first.title) at \(firstTime)) · \(taskPhrase)"
            } else {
                detail = "\(meetingPhrase) · first is \(first.title) at \(firstTime)"
            }
        } else {
            detail = "Clear calendar today · \(taskPhrase)"
        }

        return MorningKickoffContent(title: "Good morning!", detail: detail)
    }

    /// "1 overdue, 2 due today", or nil when nothing is due.
    public static func duePhrase(overdue: Int, today: Int) -> String? {
        var parts: [String] = []
        if overdue > 0 { parts.append("\(overdue) overdue") }
        if today > 0 { parts.append("\(today) due today") }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }

    public static func followUpTaskText(for meeting: UpcomingMeeting) -> String {
        let trimmed = meeting.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = trimmed.isEmpty ? "Meeting" : trimmed
        return "Follow up: \(title)"
    }

    private static func formatTime(_ date: Date, calendar: Calendar) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "h:mm a"
        return formatter.string(from: date)
    }
}
