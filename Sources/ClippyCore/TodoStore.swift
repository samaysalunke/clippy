import Foundation
import Observation

@MainActor
@Observable
public final class TodoStore {
    public private(set) var items: [TodoItem] = []
    public private(set) var lastLoadWarning: String?
    public let storageURL: URL

    private let fileManager: FileManager

    public static func defaultStorageURL(fileManager: FileManager = .default) -> URL {
        let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support", isDirectory: true)
        return base
            .appendingPathComponent("Clippy", isDirectory: true)
            .appendingPathComponent("todos.json")
    }

    public init(
        storageURL: URL = TodoStore.defaultStorageURL(),
        fileManager: FileManager = .default
    ) {
        self.storageURL = storageURL
        self.fileManager = fileManager
        load()
    }

    public var openCount: Int {
        items.reduce(into: 0) { count, item in
            if !item.isCompleted { count += 1 }
        }
    }

    public var completedCount: Int {
        items.count - openCount
    }

    public var hasItems: Bool {
        !items.isEmpty
    }

    @discardableResult
    public func addFromRawInput(_ raw: String, now: Date = Date()) -> [TodoItem] {
        let parsed = TodoInputParser.parse(raw)
        guard !parsed.isEmpty else { return [] }

        let newItems = parsed.map { TodoItem(text: $0, createdAt: now) }
        items.append(contentsOf: newItems)
        save()
        return newItems
    }

    @discardableResult
    public func addItem(_ text: String, now: Date = Date()) -> TodoItem? {
        addFromRawInput(text, now: now).first
    }

    /// Toggles completion in place so an accidental click does not jump the row away while viewing.
    public func toggle(_ id: UUID, now: Date = Date()) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].isCompleted.toggle()
        items[index].completedAt = items[index].isCompleted ? now : nil
        save()
    }

    /// Trims and updates an existing task's text. Rejects empty edits.
    @discardableResult
    public func updateText(_ id: UUID, text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let index = items.firstIndex(where: { $0.id == id }) else {
            return false
        }
        guard items[index].text != trimmed else { return true }
        items[index].text = trimmed
        save()
        return true
    }

    /// Stable-sorts open items ahead of completed items; called when the overlay reopens.
    public func sortCompletedToBottom() {
        let open = items.filter { !$0.isCompleted }
        let completed = items.filter(\.isCompleted)
        let sorted = open + completed
        guard sorted != items else { return }
        items = sorted
        save()
    }

    public func delete(_ id: UUID) {
        let originalCount = items.count
        items.removeAll { $0.id == id }
        if items.count != originalCount {
            save()
        }
    }

    public func clearCompleted() {
        let originalCount = items.count
        items.removeAll { $0.isCompleted }
        if items.count != originalCount {
            save()
        }
    }

    public func clearAll() {
        guard !items.isEmpty else { return }
        items.removeAll()
        save()
    }

    public func reload() {
        load()
    }

    private func load() {
        lastLoadWarning = nil
        guard fileManager.fileExists(atPath: storageURL.path) else {
            items = []
            return
        }

        do {
            let data = try Data(contentsOf: storageURL)
            if data.isEmpty {
                items = []
                return
            }
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            items = try decoder.decode([TodoItem].self, from: data)
        } catch {
            let backupURL = backupCorruptedFile()
            items = []
            if let backupURL {
                lastLoadWarning = "Recovered from corrupted checklist file. Backup saved to \(backupURL.lastPathComponent)."
            } else {
                lastLoadWarning = "Recovered from corrupted checklist file."
            }
        }
    }

    private func backupCorruptedFile() -> URL? {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        let stamp = formatter.string(from: Date())

        let directory = storageURL.deletingLastPathComponent()
        let stem = storageURL.deletingPathExtension().lastPathComponent
        let ext = storageURL.pathExtension.isEmpty ? "json" : storageURL.pathExtension
        let backupURL = directory.appendingPathComponent("\(stem).corrupted.\(stamp).\(ext)")

        do {
            if fileManager.fileExists(atPath: backupURL.path) {
                try fileManager.removeItem(at: backupURL)
            }
            try fileManager.copyItem(at: storageURL, to: backupURL)
            return backupURL
        } catch {
            return nil
        }
    }

    private func save() {
        do {
            let directory = storageURL.deletingLastPathComponent()
            if !fileManager.fileExists(atPath: directory.path) {
                try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
            }
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(items)
            try data.write(to: storageURL, options: .atomic)
        } catch {
            // Keep in-memory state intact; surface non-fatal warning
            lastLoadWarning = "Could not save checklist: \(error.localizedDescription)"
        }
    }
}
