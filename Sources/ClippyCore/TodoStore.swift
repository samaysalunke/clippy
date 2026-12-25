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

    /// Completed one-off tasks. Repeating tasks are excluded because clearing them would end the repeat.
    public var clearableCount: Int {
        items.filter { $0.isCompleted && $0.recurrence == nil }.count
    }

    /// Hides repeating tasks finished on an earlier day until their next occurrence comes around.
    public func visibleItems(now: Date = Date(), calendar: Calendar = .current) -> [TodoItem] {
        items.filter { item in
            guard item.isCompleted, item.recurrence != nil, let done = item.completedAt else { return true }
            return calendar.isDate(done, inSameDayAs: now)
        }
    }

    public func dueCounts(now: Date = Date(), calendar: Calendar = .current) -> (overdue: Int, today: Int) {
        let today = DayKey.make(now, calendar: calendar)
        let dueDays = items.filter { !$0.isCompleted }.compactMap(\.dueDay)
        return (dueDays.filter { $0 < today }.count, dueDays.filter { $0 == today }.count)
    }

    /// Tags on open tasks, most used first.
    public var openTags: [String] {
        var counts: [String: Int] = [:]
        for item in items where !item.isCompleted {
            for tag in item.tags { counts[tag, default: 0] += 1 }
        }
        return counts.sorted { ($1.value, $0.key) < ($0.value, $1.key) }.map(\.key)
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
    public func addFromRawInput(
        _ raw: String,
        now: Date = Date(),
        calendar: Calendar = .current,
        detectsSchedule: Bool = true
    ) -> [TodoItem] {
        let drafts = TodoInputParser.parseDrafts(raw)
        guard !drafts.isEmpty else { return [] }

        let newItems = drafts.map { draft in
            let parsed = detectsSchedule
                ? TaskScheduleParser.parse(draft.text, now: now, calendar: calendar)
                : TaskScheduleParser.Result(text: draft.text)
            return TodoItem(
                text: parsed.text,
                createdAt: now,
                isStarred: draft.isStarred,
                lastResetDateKey: parsed.recurrence == .daily ? Self.dayKey(for: now, calendar: calendar) : nil,
                recurrence: parsed.recurrence,
                dueDay: parsed.dueDay
            )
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
        guard let item = items.first(where: { $0.id == id }) else { return }
        setRecurrence(id, item.isDailyHabit ? nil : .daily, now: now, calendar: calendar)
    }

    public func setRecurrence(
        _ id: UUID,
        _ recurrence: TaskRecurrence?,
        now: Date = Date(),
        calendar: Calendar = .current
    ) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].recurrence = recurrence
        items[index].lastResetDateKey = recurrence == .daily ? Self.dayKey(for: now, calendar: calendar) : nil
        if recurrence == .daily {
            // A daily task is always about today, so a leftover date would only read as overdue.
            items[index].dueDay = nil
        } else if let recurrence, items[index].dueDay == nil {
            items[index].dueDay = TaskScheduler.firstDueDay(
                for: recurrence,
                today: DayKey.make(now, calendar: calendar),
                calendar: calendar
            )
        }
        items[index].recurrenceAnchorDay = recurrence == .monthly
            ? items[index].dueDay.map(DayKey.dayOfMonth)
            : nil
        save()
    }

    /// Sets or clears the due day. Clearing it also ends any date-based repeat, which needs a date.
    public func setDueDay(_ id: UUID, _ dueDay: String?) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        // Daily tasks have no date to clear.
        if dueDay == nil, items[index].recurrence == .daily { return }
        items[index].dueDay = dueDay
        if dueDay == nil || items[index].recurrence == .daily {
            items[index].recurrence = nil
            items[index].lastResetDateKey = nil
        }
        items[index].recurrenceAnchorDay = items[index].recurrence == .monthly
            ? dueDay.map(DayKey.dayOfMonth)
            : nil
        save()
    }

    /// Adds tasks whose id isn't already present. Existing tasks are never modified.
    @discardableResult
    public func merge(_ imported: [TodoItem]) -> Int {
        var known = Set(items.map(\.id))
        let missing = imported.filter { known.insert($0.id).inserted }
        guard !missing.isEmpty else { return 0 }
        recordUndoSnapshot(label: "Imported \(missing.count)")
        items.append(contentsOf: missing)
        resetDailyHabitsIfNeeded()
        save()
        return missing.count
    }

    /// Reopens repeating tasks whose next occurrence has arrived.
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

        let today = DayKey.make(now, calendar: calendar)
        for index in items.indices where items[index].isCompleted {
            guard let recurrence = items[index].recurrence, recurrence != .daily,
                  let completedAt = items[index].completedAt else { continue }
            let completedDay = DayKey.make(completedAt, calendar: calendar)
            let anchorDay = items[index].recurrenceAnchorDay
            func next(after day: String) -> String {
                TaskScheduler.nextOccurrence(
                    after: day, recurrence: recurrence, anchorDay: anchorDay, calendar: calendar
                )
            }

            // Step from the due day so the weekday/date is kept even when finished late.
            var upcoming = next(after: items[index].dueDay ?? completedDay)
            while upcoming <= completedDay { upcoming = next(after: upcoming) }
            guard upcoming <= today else { continue }
            // After a long absence show only the latest missed occurrence.
            while next(after: upcoming) <= today { upcoming = next(after: upcoming) }

            items[index].isCompleted = false
            items[index].completedAt = nil
            items[index].dueDay = upcoming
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

    /// Stable-sorts starred open items first, then items due today or earlier (oldest first),
    /// then other open items, then completed items.
    public func sortCompletedToBottom(now: Date = Date(), calendar: Calendar = .current) {
        let today = DayKey.make(now, calendar: calendar)
        func isDue(_ item: TodoItem) -> Bool { item.dueDay.map { $0 <= today } ?? false }

        let starredOpen = items.filter { !$0.isCompleted && $0.isStarred }
        let regularOpen = items.filter { !$0.isCompleted && !$0.isStarred }
        let dueOpen = regularOpen.filter(isDue).enumerated()
            .sorted { ($0.element.dueDay ?? "", $0.offset) < ($1.element.dueDay ?? "", $1.offset) }
            .map(\.element)
        let completed = items.filter(\.isCompleted)
        let sorted = starredOpen + dueOpen + regularOpen.filter { !isDue($0) } + completed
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
        let count = clearableCount
        guard count > 0 else { return }
        recordUndoSnapshot(label: "Cleared \(count) done")
        items.removeAll { $0.isCompleted && $0.recurrence == nil }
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
            if items.contains(where: { $0.recurrence != nil }) {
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
