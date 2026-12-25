import Foundation
import Observation

public struct ReminderItem: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public var text: String
    public var fireDate: Date
    public var createdAt: Date
    public var isFired: Bool

    public init(
        id: UUID = UUID(),
        text: String,
        fireDate: Date,
        createdAt: Date = Date(),
        isFired: Bool = false
    ) {
        self.id = id
        self.text = text
        self.fireDate = fireDate
        self.createdAt = createdAt
        self.isFired = isFired
    }
}

@MainActor
@Observable
public final class ReminderStore {
    public private(set) var items: [ReminderItem] = []
    public let storageURL: URL
    private let fileManager: FileManager

    public static func defaultStorageURL(fileManager: FileManager = .default) -> URL {
        let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support", isDirectory: true)
        return base
            .appendingPathComponent("Clippy", isDirectory: true)
            .appendingPathComponent("reminders.json")
    }

    public init(
        storageURL: URL = ReminderStore.defaultStorageURL(),
        fileManager: FileManager = .default
    ) {
        self.storageURL = storageURL
        self.fileManager = fileManager
        load()
    }

    public var upcoming: [ReminderItem] {
        items
            .filter { !$0.isFired }
            .sorted { $0.fireDate < $1.fireDate }
    }

    public var hasUpcoming: Bool {
        !upcoming.isEmpty
    }

    @discardableResult
    public func add(text: String, fireDate: Date, now: Date = Date()) -> ReminderItem {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let item = ReminderItem(
            text: clean.isEmpty ? "Reminder" : clean,
            fireDate: fireDate,
            createdAt: now,
            isFired: false
        )
        items.append(item)
        items.sort { $0.fireDate < $1.fireDate }
        save()
        return item
    }

    /// Restores reminders that are still in the future; past ones would all fire at once.
    @discardableResult
    public func merge(_ imported: [ReminderItem], now: Date = Date()) -> Int {
        var known = Set(items.map(\.id))
        let missing = imported.filter { !$0.isFired && $0.fireDate > now && known.insert($0.id).inserted }
        guard !missing.isEmpty else { return 0 }
        items.append(contentsOf: missing)
        items.sort { $0.fireDate < $1.fireDate }
        save()
        return missing.count
    }

    public func dueItems(at now: Date = Date()) -> [ReminderItem] {
        items.filter { !$0.isFired && $0.fireDate <= now }
    }

    public func markFired(_ id: UUID) {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        items[idx].isFired = true
        save()
    }

    public func snooze(_ id: UUID, minutes: Int = 5, now: Date = Date()) {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        items[idx].fireDate = now.addingTimeInterval(TimeInterval(max(1, minutes) * 60))
        items[idx].isFired = false
        items.sort { $0.fireDate < $1.fireDate }
        save()
    }

    public func delete(_ id: UUID) {
        let before = items.count
        items.removeAll { $0.id == id }
        if items.count != before {
            save()
        }
    }

    public func clearFired() {
        let before = items.count
        items.removeAll { $0.isFired }
        if items.count != before {
            save()
        }
    }

    private func load() {
        guard fileManager.fileExists(atPath: storageURL.path) else {
            items = []
            return
        }
        do {
            let data = try Data(contentsOf: storageURL)
            guard !data.isEmpty else { items = []; return }
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            items = try decoder.decode([ReminderItem].self, from: data)
        } catch {
            items = []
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
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(items)
            try data.write(to: storageURL, options: .atomic)
        } catch {
            // Preserve in-memory items on transient write error
        }
    }
}
