import Foundation

public struct TodoItem: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public var text: String
    public var isCompleted: Bool
    public var createdAt: Date
    public var completedAt: Date?
    public var isStarred: Bool
    public var isDailyHabit: Bool
    public var lastResetDateKey: String?

    public init(
        id: UUID = UUID(),
        text: String,
        isCompleted: Bool = false,
        createdAt: Date = Date(),
        completedAt: Date? = nil,
        isStarred: Bool = false,
        isDailyHabit: Bool = false,
        lastResetDateKey: String? = nil
    ) {
        self.id = id
        self.text = text
        self.isCompleted = isCompleted
        self.createdAt = createdAt
        self.completedAt = completedAt
        self.isStarred = isStarred
        self.isDailyHabit = isDailyHabit
        self.lastResetDateKey = lastResetDateKey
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
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(UUID.self, forKey: .id)
        self.text = try container.decode(String.self, forKey: .text)
        self.isCompleted = try container.decode(Bool.self, forKey: .isCompleted)
        self.createdAt = try container.decode(Date.self, forKey: .createdAt)
        self.completedAt = try container.decodeIfPresent(Date.self, forKey: .completedAt)
        self.isStarred = try container.decodeIfPresent(Bool.self, forKey: .isStarred) ?? false
        self.isDailyHabit = try container.decodeIfPresent(Bool.self, forKey: .isDailyHabit) ?? false
        self.lastResetDateKey = try container.decodeIfPresent(String.self, forKey: .lastResetDateKey)
    }
}
