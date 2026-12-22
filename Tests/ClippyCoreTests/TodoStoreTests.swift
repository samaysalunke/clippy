import ClippyCore
import Foundation
import Testing

@Suite("TodoStore")
@MainActor
struct TodoStoreTests {
    private func makeTempStorageURL() -> (dir: URL, file: URL) {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("clippy-tests-\(UUID().uuidString)", isDirectory: true)
        let file = dir.appendingPathComponent("todos.json")
        return (dir, file)
    }

    @Test("Adds single and multi-line tasks and persists across reload")
    func addAndPersist() throws {
        let (dir, file) = makeTempStorageURL()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = TodoStore(storageURL: file)
        let added = store.addFromRawInput("- Draft proposal\n- Send invite")
        #expect(added.count == 2)
        #expect(store.openCount == 2)
        #expect(store.completedCount == 0)

        let reloaded = TodoStore(storageURL: file)
        #expect(reloaded.items.map(\.text) == ["Draft proposal", "Send invite"])
        #expect(reloaded.openCount == 2)
    }

    @Test("Toggles in place without reordering, then sorts completed to bottom on demand")
    func toggleInPlaceAndSortOnReopen() {
        let (dir, file) = makeTempStorageURL()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = TodoStore(storageURL: file)
        store.addFromRawInput("First\nSecond\nThird")
        let firstID = store.items[0].id

        store.toggle(firstID)
        // Must remain at index 0 while viewing
        #expect(store.items[0].id == firstID)
        #expect(store.items[0].isCompleted == true)
        #expect(store.items[0].completedAt != nil)
        #expect(store.openCount == 2)
        #expect(store.completedCount == 1)

        // Next reopen sorts completed items cleanly to the bottom while preserving open order
        store.sortCompletedToBottom()
        #expect(store.items.map(\.text) == ["Second", "Third", "First"])
        #expect(store.items.last?.isCompleted == true)
    }

    @Test("Updates task text inline and rejects blank edits")
    func updateTextValidation() {
        let (dir, file) = makeTempStorageURL()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = TodoStore(storageURL: file)
        let item = store.addItem("Old title")!

        #expect(store.updateText(item.id, text: "   ") == false)
        #expect(store.items[0].text == "Old title")

        #expect(store.updateText(item.id, text: "  Updated title  ") == true)
        #expect(store.items[0].text == "Updated title")
    }

    @Test("Deletes single item, clears completed, and clears all")
    func deleteAndClearActions() {
        let (dir, file) = makeTempStorageURL()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = TodoStore(storageURL: file)
        store.addFromRawInput("A\nB\nC")
        store.toggle(store.items[0].id)
        store.delete(store.items[1].id)
        #expect(store.items.map(\.text) == ["A", "C"])

        store.clearCompleted()
        #expect(store.items.map(\.text) == ["C"])

        store.clearAll()
        #expect(store.items.isEmpty)
        #expect(!store.hasItems)
    }

    @Test("Backs up corrupted JSON file instead of losing data")
    func recoversFromCorruptedJSON() throws {
        let (dir, file) = makeTempStorageURL()
        defer { try? FileManager.default.removeItem(at: dir) }

        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data("{ invalid json !!!".utf8).write(to: file)

        let store = TodoStore(storageURL: file)
        #expect(store.items.isEmpty)
        #expect(store.lastLoadWarning != nil)

        let files = try FileManager.default.contentsOfDirectory(atPath: dir.path)
        let backupExists = files.contains { $0.hasPrefix("todos.corrupted.") && $0.hasSuffix(".json") }
        #expect(backupExists)
    }

    @Test("Decodes legacy todos.json without new fields using backward-compatible defaults")
    func decodesLegacyJSON() throws {
        let (dir, file) = makeTempStorageURL()
        defer { try? FileManager.default.removeItem(at: dir) }

        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let legacyJSON = """
        [
          {
            "id": "11111111-1111-1111-1111-111111111111",
            "text": "Legacy task",
            "isCompleted": false,
            "createdAt": "2025-01-15T10:00:00Z"
          }
        ]
        """
        try Data(legacyJSON.utf8).write(to: file)

        let store = TodoStore(storageURL: file)
        #expect(store.lastLoadWarning == nil)
        #expect(store.items.count == 1)
        #expect(store.items[0].text == "Legacy task")
        #expect(store.items[0].isStarred == false)
        #expect(store.items[0].isDailyHabit == false)
        #expect(store.items[0].lastResetDateKey == nil)
    }

    @Test("Leading ! creates starred item and sortCompletedToBottom orders starred open -> regular open -> completed")
    func starredDraftAndSorting() {
        let (dir, file) = makeTempStorageURL()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = TodoStore(storageURL: file)
        store.addFromRawInput("Regular A\n!Ship roadmap\nRegular B\n- ! Review PR")

        #expect(store.items.map(\.text) == ["Regular A", "Ship roadmap", "Regular B", "Review PR"])
        #expect(store.items.map(\.isStarred) == [false, true, false, true])

        // Mark one starred item and one regular item completed
        store.toggle(store.items[0].id) // Regular A -> done
        store.toggle(store.items[3].id) // Review PR (starred) -> done

        store.sortCompletedToBottom()
        #expect(store.items.map(\.text) == ["Ship roadmap", "Regular B", "Regular A", "Review PR"])
    }

    @Test("Daily habits auto-reset when calendar day advances while normal completed tasks stay checked")
    func dailyHabitResetAcrossDays() throws {
        let (dir, file) = makeTempStorageURL()
        defer { try? FileManager.default.removeItem(at: dir) }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let day1 = calendar.date(from: DateComponents(year: 2026, month: 3, day: 10, hour: 9))!
        let day2 = calendar.date(from: DateComponents(year: 2026, month: 3, day: 11, hour: 8))!

        let store = TodoStore(storageURL: file)
        let habit = store.addItem("Stretch 5m", now: day1)!
        let normal = store.addItem("File taxes", now: day1)!

        store.toggleDailyHabit(habit.id, now: day1, calendar: calendar)
        store.toggle(habit.id, now: day1)
        store.toggle(normal.id, now: day1)

        // Same day: nothing resets
        store.resetDailyHabitsIfNeeded(now: day1, calendar: calendar)
        #expect(store.items[0].isCompleted == true)
        #expect(store.items[1].isCompleted == true)

        // Next day: daily habit resets to open, normal completed task stays completed
        store.resetDailyHabitsIfNeeded(now: day2, calendar: calendar)
        #expect(store.items[0].isCompleted == false)
        #expect(store.items[0].completedAt == nil)
        #expect(store.items[0].lastResetDateKey == "2026-03-11")
        #expect(store.items[1].isCompleted == true)
    }

    @Test("Reorders items via move(fromId:toId:) and persists across reload")
    func moveReordersAndPersists() {
        let (dir, file) = makeTempStorageURL()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = TodoStore(storageURL: file)
        store.addFromRawInput("One\nTwo\nThree")
        let oneID = store.items[0].id
        let threeID = store.items[2].id

        store.move(fromId: threeID, toId: oneID)
        #expect(store.items.map(\.text) == ["Three", "One", "Two"])

        let reloaded = TodoStore(storageURL: file)
        #expect(reloaded.items.map(\.text) == ["Three", "One", "Two"])
    }

    @Test("Undo restores items after delete, clearCompleted, and clearAll")
    func undoRestoresDestructiveActions() {
        let (dir, file) = makeTempStorageURL()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = TodoStore(storageURL: file)
        store.addFromRawInput("Alpha\nBeta\nGamma")
        #expect(store.canUndo == false)

        // Delete single item
        store.delete(store.items[1].id)
        #expect(store.items.map(\.text) == ["Alpha", "Gamma"])
        #expect(store.canUndo == true)
        #expect(store.lastUndoActionLabel == "Deleted task")
        #expect(store.undo() == true)
        #expect(store.items.map(\.text) == ["Alpha", "Beta", "Gamma"])

        // Clear completed
        store.toggle(store.items[0].id)
        store.clearCompleted()
        #expect(store.items.map(\.text) == ["Beta", "Gamma"])
        #expect(store.lastUndoActionLabel == "Cleared 1 done")
        #expect(store.undo() == true)
        #expect(store.items.map(\.text) == ["Alpha", "Beta", "Gamma"])

        // Clear all
        store.clearAll()
        #expect(store.items.isEmpty)
        #expect(store.lastUndoActionLabel == "Cleared all tasks")
        #expect(store.undo() == true)
        #expect(store.items.map(\.text) == ["Alpha", "Beta", "Gamma"])
        #expect(store.canUndo == false)
    }
}
