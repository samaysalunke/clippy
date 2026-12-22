import Foundation

public enum TodoInputParser {
    public struct ParsedTaskDraft: Equatable, Sendable {
        public let text: String
        public let isStarred: Bool

        public init(text: String, isStarred: Bool = false) {
            self.text = text
            self.isStarred = isStarred
        }
    }

    /// Splits single-line or multi-line input into clean task strings.
    /// Strips common bullet, checkbox, and numbered-list prefixes while preserving commas inside tasks.
    public static func parse(_ rawInput: String) -> [String] {
        let normalized = rawInput
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")

        return normalized
            .components(separatedBy: "\n")
            .compactMap { cleanLine($0) }
    }

    /// Splits raw input into task drafts, recognizing a leading `!` marker (e.g. `!Ship roadmap`)
    /// as a priority/starred task while ignoring bare `!` or repeated `!!!`.
    public static func parseDrafts(_ rawInput: String) -> [ParsedTaskDraft] {
        parse(rawInput).map { cleaned in
            if cleaned.hasPrefix("!"), !cleaned.hasPrefix("!!") {
                let remainder = cleaned.dropFirst().trimmingCharacters(in: .whitespaces)
                if !remainder.isEmpty {
                    return ParsedTaskDraft(text: remainder, isStarred: true)
                }
            }
            return ParsedTaskDraft(text: cleaned, isStarred: false)
        }
    }

    private static func cleanLine(_ line: String) -> String? {
        var text = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }

        // Strip common leading list markers repeatedly (e.g. "- [ ] Buy milk" -> "Buy milk"),
        // including bare empty markers like "-", "1.", or "[ ]", while preserving "-5C".
        let patterns: [String] = [
            #"^(?:[-*•◦▪–—](?:\s+|$))"#,
            #"^(?:\[[ xX]?\](?:\s+|$))"#,
            #"^(?:\d+[.)](?:\s+|$))"#
        ]

        var changed = true
        while changed {
            changed = false
            for pattern in patterns {
                if let range = text.range(of: pattern, options: .regularExpression) {
                    text.removeSubrange(range)
                    text = text.trimmingCharacters(in: .whitespaces)
                    changed = true
                }
            }
        }

        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
