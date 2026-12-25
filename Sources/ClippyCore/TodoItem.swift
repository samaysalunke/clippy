import Foundation

public struct TodoItem: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public var text: String
    public var isCompleted: Bool
    public var createdAt: Date
    public var completedAt: Date?
    public var isStarred: Bool
    public var recurrence: TaskRecurrence?
    /// Calendar day (`yyyy-MM-dd`) this task is due, if any.
    public var dueDay: String?
    /// Original day of month for monthly repeats, so "the 31st" survives short months.
    public var recurrenceAnchorDay: Int?
    public var lastResetDateKey: String?

    public init(
        id: UUID = UUID(),
        text: String,
        isCompleted: Bool = false,
        createdAt: Date = Date(),
        completedAt: Date? = nil,
        isStarred: Bool = false,
        isDailyHabit: Bool = false,
        lastResetDateKey: String? = nil,
        recurrence: TaskRecurrence? = nil,
        dueDay: String? = nil
    ) {
        self.id = id
        self.text = text
        self.isCompleted = isCompleted
        self.createdAt = createdAt
        self.completedAt = completedAt
        self.isStarred = isStarred
        self.recurrence = recurrence ?? (isDailyHabit ? .daily : nil)
        self.dueDay = dueDay
        self.recurrenceAnchorDay = self.recurrence == .monthly ? dueDay.map(DayKey.dayOfMonth) : nil
        self.lastResetDateKey = lastResetDateKey
    }

    public var isDailyHabit: Bool { recurrence == .daily }

    public var tags: [String] { TaskTags.extract(from: text) }

    public func isOverdue(today: String) -> Bool {
        !isCompleted && (dueDay.map { $0 < today } ?? false)
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case text
        case isCompleted
        case createdAt
        case completedAt
        case isStarred
        case isDailyHabit
        case lastResetDateKey
        case recurrence
        case dueDay
        case recurrenceAnchorDay
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(UUID.self, forKey: .id)
        self.text = try container.decode(String.self, forKey: .text)
        self.isCompleted = try container.decode(Bool.self, forKey: .isCompleted)
        self.createdAt = try container.decode(Date.self, forKey: .createdAt)
        self.completedAt = try container.decodeIfPresent(Date.self, forKey: .completedAt)
        self.isStarred = try container.decodeIfPresent(Bool.self, forKey: .isStarred) ?? false
        // Decode through String so a repeat added by a future version never invalidates the whole file.
        let rawRecurrence = try container.decodeIfPresent(String.self, forKey: .recurrence)
        let legacyDaily = try container.decodeIfPresent(Bool.self, forKey: .isDailyHabit) ?? false
        self.recurrence = rawRecurrence.flatMap(TaskRecurrence.init(rawValue:)) ?? (legacyDaily ? .daily : nil)
        self.dueDay = try container.decodeIfPresent(String.self, forKey: .dueDay)
        self.recurrenceAnchorDay = try container.decodeIfPresent(Int.self, forKey: .recurrenceAnchorDay)
        self.lastResetDateKey = try container.decodeIfPresent(String.self, forKey: .lastResetDateKey)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(text, forKey: .text)
        try container.encode(isCompleted, forKey: .isCompleted)
        try container.encode(createdAt, forKey: .createdAt)
        try container.encodeIfPresent(completedAt, forKey: .completedAt)
        try container.encode(isStarred, forKey: .isStarred)
        // Still written so downgrading to 2.2 keeps daily habits.
        try container.encode(isDailyHabit, forKey: .isDailyHabit)
        try container.encodeIfPresent(lastResetDateKey, forKey: .lastResetDateKey)
        try container.encodeIfPresent(recurrence, forKey: .recurrence)
        try container.encodeIfPresent(dueDay, forKey: .dueDay)
        try container.encodeIfPresent(recurrenceAnchorDay, forKey: .recurrenceAnchorDay)
    }
}
