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
}

@MainActor
@Observable
public final class DailyStatsStore {
    public private(set) var stats: DailyStats
    public let storageURL: URL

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
        load(now: now)
    }

    public var todayKey: String {
        stats.dateKey
    }

    public var hasActivityToday: Bool {
        stats.tasksCompleted > 0 || stats.focusSessionsCompleted > 0 || stats.focusSeconds > 0
    }

    public func resetIfNeeded(now: Date = Date()) {
        let currentKey = Self.dateKey(for: now, calendar: calendar)
        guard stats.dateKey != currentKey else { return }
        stats = DailyStats(dateKey: currentKey)
        save()
    }

    public func recordTaskCompleted(now: Date = Date()) {
        resetIfNeeded(now: now)
        stats.tasksCompleted += 1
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
                stats = DailyStats(dateKey: currentKey)
                save()
            }
        } catch {
            stats = DailyStats(dateKey: currentKey)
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
