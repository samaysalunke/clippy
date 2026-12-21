import Foundation

public enum TodoInputParser {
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
