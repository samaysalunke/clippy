import Foundation
import Observation

@MainActor
@Observable
public final class TodoStore {
    private struct UndoEntry {
        let items: [TodoItem]
        let label: String
    }

    public private(set) var items: [TodoItem] = []
    public private(set) var lastLoadWarning: String?
    public let storageURL: URL

    private let fileManager: FileManager
    private var undoStack: [UndoEntry] = []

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

    public var canUndo: Bool {
        !undoStack.isEmpty
    }

    public var lastUndoActionLabel: String? {
        undoStack.last?.label
    }

    @discardableResult
    public func addFromRawInput(_ raw: String, now: Date = Date()) -> [TodoItem] {
        let drafts = TodoInputParser.parseDrafts(raw)
        guard !drafts.isEmpty else { return [] }

        let newItems = drafts.map {
            TodoItem(text: $0.text, createdAt: now, isStarred: $0.isStarred)
        }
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

    public func toggleStar(_ id: UUID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].isStarred.toggle()
        save()
    }

    public func toggleDailyHabit(_ id: UUID, now: Date = Date(), calendar: Calendar = .current) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].isDailyHabit.toggle()
        if items[index].isDailyHabit {
            items[index].lastResetDateKey = Self.dayKey(for: now, calendar: calendar)
        } else {
            items[index].lastResetDateKey = nil
        }
        save()
    }

    public func resetDailyHabitsIfNeeded(now: Date = Date(), calendar: Calendar = .current) {
        let todayKey = Self.dayKey(for: now, calendar: calendar)
        var didChange = false

        for index in items.indices where items[index].isDailyHabit {
            guard items[index].lastResetDateKey != todayKey else { continue }
            if items[index].isCompleted {
                items[index].isCompleted = false
                items[index].completedAt = nil
            }
            items[index].lastResetDateKey = todayKey
            didChange = true
        }

        if didChange {
            save()
        }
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

    /// Stable-sorts starred open items first, then regular open items, then completed items.
    public func sortCompletedToBottom() {
        let starredOpen = items.filter { !$0.isCompleted && $0.isStarred }
        let regularOpen = items.filter { !$0.isCompleted && !$0.isStarred }
        let completed = items.filter(\.isCompleted)
        let sorted = starredOpen + regularOpen + completed
        guard sorted != items else { return }
        items = sorted
        save()
    }

    public func move(fromId: UUID, toId: UUID) {
        guard fromId != toId,
              let fromIndex = items.firstIndex(where: { $0.id == fromId }),
              let toIndex = items.firstIndex(where: { $0.id == toId }) else {
            return
        }
        let moved = items.remove(at: fromIndex)
        items.insert(moved, at: toIndex)
        save()
    }

    public func delete(_ id: UUID) {
        guard items.contains(where: { $0.id == id }) else { return }
        recordUndoSnapshot(label: "Deleted task")
        items.removeAll { $0.id == id }
        save()
    }

    public func clearCompleted() {
        let count = completedCount
        guard count > 0 else { return }
        recordUndoSnapshot(label: "Cleared \(count) done")
        items.removeAll { $0.isCompleted }
        save()
    }

    public func clearAll() {
        guard !items.isEmpty else { return }
        recordUndoSnapshot(label: "Cleared all tasks")
        items.removeAll()
        save()
    }

    @discardableResult
    public func undo() -> Bool {
        guard let entry = undoStack.popLast() else { return false }
        items = entry.items
        save()
        return true
    }

    public func reload() {
        load()
    }

    private func recordUndoSnapshot(label: String) {
        undoStack.append(UndoEntry(items: items, label: label))
        if undoStack.count > 10 {
            undoStack.removeFirst(undoStack.count - 10)
        }
    }

    private static func dayKey(for date: Date, calendar: Calendar) -> String {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        let year = components.year ?? 0
        let month = components.month ?? 0
        let day = components.day ?? 0
        return String(format: "%04d-%02d-%02d", year, month, day)
    }

    private func load() {
        lastLoadWarning = nil
        undoStack = []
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
            if items.contains(where: \.isDailyHabit) {
                resetDailyHabitsIfNeeded()
            }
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
