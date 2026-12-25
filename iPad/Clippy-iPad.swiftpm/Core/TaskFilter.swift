import Foundation

public enum TaskFilter: Hashable, Sendable {
    case all
    case today
    case tag(String)

    public func matches(_ item: TodoItem, today: String) -> Bool {
        switch self {
        case .all:
            return true
        case .today:
            guard !item.isDailyHabit else { return true }
            return item.dueDay.map { $0 <= today } ?? false
        case .tag(let name):
            return item.tags.contains(name)
        }
    }
}

public enum TaskTags {
    private static let regex = try! NSRegularExpression(
        pattern: #"(?<![^\s(])#(\p{L}[\p{L}\p{N}_-]*)"#
    )

    /// Lowercased, de-duplicated `#tags` in order of appearance. "#42" is an issue number, not a tag.
    public static func extract(from text: String) -> [String] {
        var seen = Set<String>()
        return ranges(in: text)
            .map { text[$0].dropFirst().lowercased() }
            .filter { seen.insert($0).inserted }
    }

    /// Ranges of each tag including its `#`, for highlighting.
    public static func ranges(in text: String) -> [Range<String.Index>] {
        guard text.contains("#") else { return [] }
        return regex
            .matches(in: text, range: NSRange(text.startIndex..., in: text))
            .compactMap { Range($0.range, in: text) }
    }
}
