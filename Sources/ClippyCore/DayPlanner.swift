import Foundation

public struct PlannedBlock: Codable, Equatable, Identifiable, Sendable {
    /// Id of the task this time is set aside for.
    public let id: UUID
    public let start: Date
    public let end: Date

    public init(id: UUID, start: Date, end: Date) {
        self.id = id
        self.start = start
        self.end = end
    }

    public var minutes: Int { Int((end.timeIntervalSince(start) / 60).rounded()) }
}

/// The plan the user accepted for one day.
public struct DayPlan: Codable, Equatable, Sendable {
    public let dayKey: String
    public var blocks: [PlannedBlock]
    /// Tasks whose start time was already announced or skipped.
    public private(set) var announced: Set<UUID>

    public init(dayKey: String, blocks: [PlannedBlock], announced: Set<UUID> = []) {
        self.dayKey = dayKey
        self.blocks = blocks
        self.announced = announced
    }

    public mutating func markAnnounced(_ id: UUID) {
        announced.insert(id)
    }

    /// A block that has just started. Late wake-ups are ignored rather than announced long after the fact.
    public func blockToAnnounce(at now: Date, openTaskIDs: Set<UUID>, grace: TimeInterval = 10 * 60) -> PlannedBlock? {
        blocks.first {
            $0.start <= now && now < min($0.end, $0.start.addingTimeInterval(grace))
                && !announced.contains($0.id) && openTaskIDs.contains($0.id)
        }
    }

    /// The block under way, or the next one still to come.
    public func currentOrNext(at now: Date, openTaskIDs: Set<UUID>) -> PlannedBlock? {
        blocks.first { $0.end > now && openTaskIDs.contains($0.id) }
    }
}

public struct DayPlanDraft: Equatable, Sendable {
    public let blocks: [PlannedBlock]
    /// Suggested tasks that didn't fit in the time left today.
    public let unplacedIDs: [UUID]
}

/// Fits today's most pressing tasks into the free time between meetings.
public enum DayPlanner {
    public static let defaultMinutes = 30
    public static let minuteChoices = [15, 30, 60, 90]
    /// Room to breathe on both sides of a meeting.
    static let meetingBuffer: TimeInterval = 5 * 60
    static let suggestedCount = 5
    static let maximumCount = 8

    /// Tasks worth planning today, most pressing first. Tasks due on a later day are left out.
    public static func candidates(
        from items: [TodoItem],
        nowTaskID: UUID? = nil,
        today: String
    ) -> [TodoItem] {
        func rank(_ item: TodoItem) -> Int {
            if item.id == nowTaskID { return 0 }
            if let due = item.dueDay { return due < today ? 1 : 2 }
            if item.isStarred { return 3 }
            return item.isDailyHabit ? 4 : 5
        }
        let ranked = items
            .filter { item in
                !item.isCompleted && (item.id == nowTaskID || (item.dueDay.map { $0 <= today } ?? true))
            }
            .enumerated()
            .sorted { lhs, rhs in
                let left = (rank(lhs.element), lhs.element.dueDay ?? "", lhs.offset)
                let right = (rank(rhs.element), rhs.element.dueDay ?? "", rhs.offset)
                return left < right
            }
            .map(\.element)
        let pressing = ranked.filter { rank($0) < 5 }.count
        return Array(ranked.prefix(max(suggestedCount, min(pressing, maximumCount))))
    }

    /// Places each task in the earliest gap long enough for it.
    public static func draft(
        tasks: [TodoItem],
        meetings: [UpcomingMeeting],
        minutes: [UUID: Int] = [:],
        dayEndHour: Int,
        now: Date,
        calendar: Calendar = .current
    ) -> DayPlanDraft {
        var gaps = freeGaps(meetings: meetings, dayEndHour: dayEndHour, now: now, calendar: calendar)
        var blocks: [PlannedBlock] = []
        var unplaced: [UUID] = []

        for task in tasks {
            let length = TimeInterval((minutes[task.id] ?? defaultMinutes) * 60)
            guard let index = gaps.firstIndex(where: { $0.duration >= length }) else {
                unplaced.append(task.id)
                continue
            }
            let start = gaps[index].start
            let end = start.addingTimeInterval(length)
            blocks.append(PlannedBlock(id: task.id, start: start, end: end))
            gaps[index] = DateInterval(start: end, end: gaps[index].end)
        }
        return DayPlanDraft(blocks: blocks.sorted { $0.start < $1.start }, unplacedIDs: unplaced)
    }

    static func freeGaps(
        meetings: [UpcomingMeeting],
        dayEndHour: Int,
        now: Date,
        calendar: Calendar
    ) -> [DateInterval] {
        guard let dayEnd = calendar.date(bySettingHour: dayEndHour, minute: 0, second: 0, of: now) else { return [] }
        let step: TimeInterval = 5 * 60
        var cursor = Date(timeIntervalSinceReferenceDate: (now.timeIntervalSinceReferenceDate / step).rounded(.up) * step)
        var gaps: [DateInterval] = []

        for meeting in meetings.filter(\.blocksTime).sorted(by: { $0.startDate < $1.startDate }) {
            let busyStart = min(meeting.startDate.addingTimeInterval(-meetingBuffer), dayEnd)
            if busyStart > cursor { gaps.append(DateInterval(start: cursor, end: busyStart)) }
            cursor = max(cursor, meeting.endDate.addingTimeInterval(meetingBuffer))
        }
        if dayEnd > cursor { gaps.append(DateInterval(start: cursor, end: dayEnd)) }
        return gaps
    }
}
