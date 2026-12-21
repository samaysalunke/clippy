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
}
