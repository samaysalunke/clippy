import Foundation
import Observation

public struct DailyStats: Codable, Equatable, Sendable {
    public var dateKey: String
    public var tasksCompleted: Int
    public var focusSessionsCompleted: Int
    public var focusSeconds: TimeInterval

    public init(
        dateKey: String,
        tasksCompleted: Int = 0,
        focusSessionsCompleted: Int = 0,
        focusSeconds: TimeInterval = 0
    ) {
        self.dateKey = dateKey
        self.tasksCompleted = max(0, tasksCompleted)
        self.focusSessionsCompleted = max(0, focusSessionsCompleted)
        self.focusSeconds = max(0, focusSeconds)
    }

    public var hasActivity: Bool {
        tasksCompleted > 0 || focusSessionsCompleted > 0 || focusSeconds > 0
    }

    func mergedKeepingHigher(_ other: DailyStats) -> DailyStats {
        DailyStats(
            dateKey: dateKey,
            tasksCompleted: max(tasksCompleted, other.tasksCompleted),
            focusSessionsCompleted: max(focusSessionsCompleted, other.focusSessionsCompleted),
            focusSeconds: max(focusSeconds, other.focusSeconds)
        )
    }
}

@MainActor
@Observable
public final class DailyStatsStore {
    public private(set) var stats: DailyStats
    /// Finished days with activity, oldest first. Today lives in `stats`.
    public private(set) var pastDays: [DailyStats] = []
    public let storageURL: URL

    private var historyURL: URL {
        storageURL.deletingLastPathComponent().appendingPathComponent("stats-history.json")
    }

    private let fileManager: FileManager
    private let calendar: Calendar

    public static func defaultStorageURL(fileManager: FileManager = .default) -> URL {
        let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support", isDirectory: true)
        return base
            .appendingPathComponent("Clippy", isDirectory: true)
            .appendingPathComponent("daily-stats.json")
    }

    public static func dateKey(for date: Date, calendar: Calendar = .current) -> String {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        let year = components.year ?? 1970
        let month = components.month ?? 1
        let day = components.day ?? 1
        return String(format: "%04d-%02d-%02d", year, month, day)
    }

    public init(
        storageURL: URL = DailyStatsStore.defaultStorageURL(),
        fileManager: FileManager = .default,
        calendar: Calendar = .current,
        now: Date = Date()
    ) {
        self.storageURL = storageURL
        self.fileManager = fileManager
        self.calendar = calendar
        self.stats = DailyStats(dateKey: Self.dateKey(for: now, calendar: calendar))
        loadHistory()
        load(now: now)
    }

    public var todayKey: String {
        stats.dateKey
    }

    public var hasActivityToday: Bool {
        stats.hasActivity
    }

    public func resetIfNeeded(now: Date = Date()) {
        let currentKey = Self.dateKey(for: now, calendar: calendar)
        guard stats.dateKey != currentKey else { return }
        archive(stats)
        stats = DailyStats(dateKey: currentKey)
        save()
    }

    public func recordTaskCompleted(now: Date = Date()) {
        resetIfNeeded(now: now)
        stats.tasksCompleted += 1
        save()
    }

    /// Takes back a completion when a task checked off today is unchecked.
    public func recordTaskReopened(completedAt: Date?, now: Date = Date()) {
        resetIfNeeded(now: now)
        guard let completedAt, calendar.isDate(completedAt, inSameDayAs: now), stats.tasksCompleted > 0 else { return }
        stats.tasksCompleted -= 1
        save()
    }

    /// The last `count` days ending today, with empty days filled in.
    public func recentDays(_ count: Int = 7, now: Date = Date()) -> [DailyStats] {
        let byKey = Dictionary(history.map { ($0.dateKey, $0) }, uniquingKeysWith: { _, last in last })
        return (0..<max(1, count)).reversed().compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: -offset, to: now) else { return nil }
            let key = Self.dateKey(for: day, calendar: calendar)
            return byKey[key] ?? DailyStats(dateKey: key)
        }
    }

    /// Consecutive active days. A quiet today doesn't break the streak until the day is over.
    public func currentStreak(now: Date = Date()) -> Int {
        let active = Set(history.filter(\.hasActivity).map(\.dateKey))
        func isActive(_ offset: Int) -> Bool {
            calendar.date(byAdding: .day, value: -offset, to: now)
                .map { active.contains(Self.dateKey(for: $0, calendar: calendar)) } ?? false
        }
        var offset = isActive(0) ? 0 : 1
        var streak = 0
        while isActive(offset) {
            streak += 1
            offset += 1
        }
        return streak
    }

    public var history: [DailyStats] {
        stats.hasActivity ? pastDays + [stats] : pastDays
    }

    /// Merges imported days, keeping the higher count where both sides have the same day.
    public func merge(_ imported: [DailyStats], now: Date = Date()) {
        resetIfNeeded(now: now)
        for day in imported where day.hasActivity && day.dateKey <= stats.dateKey {
            if day.dateKey == stats.dateKey {
                stats = stats.mergedKeepingHigher(day)
            } else {
                archive(day)
            }
        }
        save()
    }

    public func recordFocusSession(duration: TimeInterval, now: Date = Date()) {
        resetIfNeeded(now: now)
        guard duration > 0 else { return }
        stats.focusSessionsCompleted += 1
        stats.focusSeconds += duration
        save()
    }

    public func summaryText() -> String {
        Self.formatSummary(
            tasksCompleted: stats.tasksCompleted,
            focusSeconds: stats.focusSeconds
        )
    }

    public nonisolated static func formatSummary(tasksCompleted: Int, focusSeconds: TimeInterval) -> String {
        var parts: [String] = []

        if tasksCompleted > 0 {
            let noun = tasksCompleted == 1 ? "task" : "tasks"
            parts.append("\(tasksCompleted) \(noun) done")
        }

        if focusSeconds > 0 {
            let formatted = FocusTimerSnapshot.formatDurationShort(focusSeconds)
            parts.append("\(formatted) focused")
        }

        if parts.isEmpty {
            return "No activity recorded yet today"
        }
        return parts.joined(separator: " · ")
    }

    private func load(now: Date) {
        let currentKey = Self.dateKey(for: now, calendar: calendar)
        guard fileManager.fileExists(atPath: storageURL.path) else {
            stats = DailyStats(dateKey: currentKey)
            return
        }

        do {
            let data = try Data(contentsOf: storageURL)
            guard !data.isEmpty else {
                stats = DailyStats(dateKey: currentKey)
                return
            }
            let decoded = try JSONDecoder().decode(DailyStats.self, from: data)
            if decoded.dateKey == currentKey {
                stats = decoded
            } else {
                archive(decoded)
                stats = DailyStats(dateKey: currentKey)
                save()
            }
        } catch {
            stats = DailyStats(dateKey: currentKey)
        }
    }

    private func archive(_ day: DailyStats) {
        guard day.hasActivity else { return }
        if let index = pastDays.firstIndex(where: { $0.dateKey == day.dateKey }) {
            pastDays[index] = pastDays[index].mergedKeepingHigher(day)
        } else {
            pastDays.append(day)
            pastDays.sort { $0.dateKey < $1.dateKey }
        }
        saveHistory()
    }

    private func loadHistory() {
        guard let data = try? Data(contentsOf: historyURL),
              let decoded = try? JSONDecoder().decode([DailyStats].self, from: data) else { return }
        pastDays = decoded.sorted { $0.dateKey < $1.dateKey }
    }

    private func saveHistory() {
        do {
            try fileManager.createDirectory(
                at: historyURL.deletingLastPathComponent(), withIntermediateDirectories: true
            )
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(pastDays).write(to: historyURL, options: .atomic)
        } catch {
            // Preserve in-memory history on transient write error
        }
    }

    private func save() {
        do {
            let dir = storageURL.deletingLastPathComponent()
            if !fileManager.fileExists(atPath: dir.path) {
                try fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
            }
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(stats)
            try data.write(to: storageURL, options: .atomic)
        } catch {
            // Preserve in-memory stats on transient write error
        }
    }
}
