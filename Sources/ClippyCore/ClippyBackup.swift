import Foundation

/// Portable snapshot of everything the user created. Settings and API keys are deliberately excluded.
public struct ClippyBackup: Codable, Equatable, Sendable {
    public static let currentFormatVersion = 1

    public var formatVersion: Int
    public var exportedAt: Date
    public var tasks: [TodoItem]
    public var reminders: [ReminderItem]
    public var history: [DailyStats]

    public init(tasks: [TodoItem], reminders: [ReminderItem], history: [DailyStats], exportedAt: Date = Date()) {
        self.formatVersion = Self.currentFormatVersion
        self.exportedAt = exportedAt
        self.tasks = tasks
        self.reminders = reminders
        self.history = history
    }

    public enum BackupError: LocalizedError, Equatable {
        case unreadable
        case newerVersion

        public var errorDescription: String? {
            switch self {
            case .unreadable: return "That file isn't a Clippy backup."
            case .newerVersion: return "This backup was made by a newer Clippy. Update Clippy and try again."
            }
        }
    }

    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(self)
    }

    public static func decode(_ data: Data) throws -> ClippyBackup {
        struct Header: Decodable { let formatVersion: Int }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let header = try? decoder.decode(Header.self, from: data) else { throw BackupError.unreadable }
        guard header.formatVersion <= currentFormatVersion else { throw BackupError.newerVersion }
        guard let backup = try? decoder.decode(ClippyBackup.self, from: data) else { throw BackupError.unreadable }
        return backup
    }

    /// Checklist as Markdown, ready to paste into Notes, Notion, or GitHub.
    public static func markdown(for tasks: [TodoItem]) -> String {
        tasks.map { item in
            var line = "- [\(item.isCompleted ? "x" : " ")] "
            line += item.isStarred ? "**\(item.text)**" : item.text
            var notes: [String] = []
            if let due = item.dueDay { notes.append("due \(due)") }
            if let recurrence = item.recurrence { notes.append("repeats \(recurrence.displayName.lowercased())") }
            return notes.isEmpty ? line : line + " (\(notes.joined(separator: ", ")))"
        }
        .joined(separator: "\n")
    }
}
