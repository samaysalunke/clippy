import ClippyCore
import Foundation
import Testing

/// Reference "now" is Wednesday 2026-12-23 10:00 UTC.
private let utc: Calendar = {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(secondsFromGMT: 0)!
    return cal
}()

private func at(_ key: String, _ hour: Int = 10) -> Date {
    utc.date(bySettingHour: hour, minute: 0, second: 0, of: DayKey.date(key, calendar: utc)!)!
}

private let now = at("2026-12-23")

private func tempDir() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent("clippy-sched-\(UUID().uuidString)")
}

@Suite("Task scheduling")
@MainActor
struct TaskScheduleTests {
    @Test("Parses trailing due dates", arguments: [
        ("Buy milk today", "Buy milk", "2026-12-23"),
        ("Buy milk tomorrow", "Buy milk", "2026-12-24"),
        ("Send deck by friday", "Send deck", "2026-12-25"),
        ("Send deck on fri", "Send deck", "2026-12-25"),
        ("Team lunch next friday", "Team lunch", "2027-01-01"),
        ("Plan sprint next week", "Plan sprint", "2026-12-28"),
        ("Gym wednesday", "Gym", "2026-12-30"),
        ("Pay rent jan 5", "Pay rent", "2027-01-05"),
        ("Pay rent 5th January", "Pay rent", "2027-01-05"),
        ("Renew passport due 2027-03-01", "Renew passport", "2027-03-01"),
        ("Call bank in 3 days", "Call bank", "2026-12-26"),
        ("Review PR in 2 weeks", "Review PR", "2027-01-06"),
        ("Pay rent tomorrow #home", "Pay rent #home", "2026-12-24"),
        ("What's going on today", "What's going on", "2026-12-23")
    ])
    func dueDates(input: String, text: String, day: String) {
        let result = TaskScheduleParser.parse(input, now: now, calendar: utc)
        #expect(result == .init(text: text, dueDay: day, recurrence: nil))
    }

    @Test("Leaves ordinary sentences alone", arguments: [
        "Tomorrow", "Prepare notes for tomorrow", "Read notes from Friday", "Shop Black Friday",
        "Sit in the sun", "Buy 3 apples", "Party feb 30", "Follow up: Friday", "Read the daily", "Fix #42"
    ])
    func noFalsePositives(input: String) {
        let result = TaskScheduleParser.parse(input, now: now, calendar: utc)
        #expect(result == .init(text: input))
    }

    @Test("Parses repeats in either order")
    func repeats() {
        func parse(_ text: String) -> TaskScheduleParser.Result {
            TaskScheduleParser.parse(text, now: now, calendar: utc)
        }
        #expect(parse("Stretch every day") == .init(text: "Stretch", dueDay: nil, recurrence: .daily))
        #expect(parse("Standup every weekday") == .init(text: "Standup", dueDay: "2026-12-23", recurrence: .weekdays))
        #expect(parse("Standup on weekdays").recurrence == .weekdays)
        #expect(parse("Report every monday") == .init(text: "Report", dueDay: "2026-12-28", recurrence: .weekly))
        #expect(parse("Pay rent jan 1 every month") == .init(text: "Pay rent", dueDay: "2027-01-01", recurrence: .monthly))
        #expect(parse("Pay rent every month jan 1") == .init(text: "Pay rent", dueDay: "2027-01-01", recurrence: .monthly))
    }

    @Test("Monthly repeats keep the 31st through short months")
    func monthlyAnchor() {
        let feb = TaskScheduler.nextOccurrence(after: "2027-01-31", recurrence: .monthly, anchorDay: 31)
        #expect(feb == "2027-02-28")
        #expect(TaskScheduler.nextOccurrence(after: feb, recurrence: .monthly, anchorDay: 31) == "2027-03-31")
    }

    @Test("Due labels")
    func labels() {
        func label(_ day: String) -> String { TaskScheduler.label(for: day, today: "2026-12-23", calendar: utc) }
        #expect(label("2026-12-23") == "Today")
        #expect(label("2026-12-22") == "Yesterday")
        #expect(label("2026-12-26") == "Sat")
        #expect(label("2026-12-30") == "Dec 30")
        #expect(label("2027-01-05") == "Jan 5")
        #expect(label("2027-11-05") == "Nov 5, 2027")
    }

    @Test("Weekly task hides once done, returns on schedule, and survives Clear done")
    func weeklyLifecycle() {
        let dir = tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = TodoStore(storageURL: dir.appendingPathComponent("todos.json"))
        let item = store.addFromRawInput("Report every wednesday", now: now, calendar: utc)[0]
        #expect(item.dueDay == "2026-12-23")

        // Finished a day late: still comes back on Wednesday.
        store.toggle(item.id, now: at("2026-12-24"))
        #expect(store.clearableCount == 0)
        store.clearCompleted()
        #expect(store.items.count == 1)
        #expect(store.visibleItems(now: at("2026-12-24"), calendar: utc).count == 1)
        #expect(store.visibleItems(now: at("2026-12-25"), calendar: utc).isEmpty)

        store.resetDailyHabitsIfNeeded(now: at("2026-12-29"), calendar: utc)
        #expect(store.items[0].isCompleted)
        store.resetDailyHabitsIfNeeded(now: at("2027-01-14"), calendar: utc)
        #expect(!store.items[0].isCompleted)
        #expect(store.items[0].dueDay == "2027-01-13")
    }

    @Test("Due tasks sort ahead of undated ones and are counted")
    func sortingAndCounts() {
        let dir = tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = TodoStore(storageURL: dir.appendingPathComponent("todos.json"))
        store.addFromRawInput("Someday\nLater jan 5\nNow today\n!Star", now: now, calendar: utc)
        let old = store.addFromRawInput("Old", now: now, calendar: utc)[0]
        store.setDueDay(old.id, "2026-12-20")
        store.sortCompletedToBottom(now: now, calendar: utc)
        #expect(store.items.map(\.text) == ["Star", "Old", "Now", "Someday", "Later"])
        #expect(store.dueCounts(now: now, calendar: utc) == (1, 1))
    }

    @Test("Literal adds skip date detection")
    func literalAdd() {
        let dir = tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = TodoStore(storageURL: dir.appendingPathComponent("todos.json"))
        let item = store.addFromRawInput("Demo friday", now: now, calendar: utc, detectsSchedule: false)[0]
        #expect(item.text == "Demo friday")
        #expect(item.dueDay == nil)
    }

    @Test("Reads 2.2 files and tolerates unknown future repeats")
    func fileCompatibility() throws {
        let base = #""id":"5B0E7C1E-3A55-4E1C-9F0B-0B1B6A1F7A11","text":"A","isCompleted":false,"createdAt":"2026-12-01T00:00:00Z""#
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let legacy = try decoder.decode(TodoItem.self, from: Data("{\(base),\"isDailyHabit\":true}".utf8))
        #expect(legacy.recurrence == .daily)
        let future = try decoder.decode(TodoItem.self, from: Data("{\(base),\"recurrence\":\"lunar\"}".utf8))
        #expect(future.recurrence == nil)
        let written = String(decoding: try JSONEncoder().encode(legacy), as: UTF8.self)
        #expect(written.contains(#""isDailyHabit":true"#))
    }

    @Test("Clearing the date ends a dated repeat but not a daily one")
    func clearingDate() {
        let dir = tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = TodoStore(storageURL: dir.appendingPathComponent("todos.json"))
        let added = store.addFromRawInput("Stretch daily\nReport weekly", now: now, calendar: utc)
        added.forEach { store.setDueDay($0.id, nil) }
        #expect(store.items.map(\.recurrence) == [.daily, nil])
    }

    @Test("Tags and filters")
    func tagsAndFilters() {
        #expect(TaskTags.extract(from: "Fix #42 for #Work and #work, #home-lab") == ["work", "home-lab"])
        #expect(TaskTags.extract(from: "see example.com/page#anchor").isEmpty)
        let due = TodoItem(text: "x #work", dueDay: "2026-12-20")
        #expect(TaskFilter.today.matches(due, today: "2026-12-23"))
        #expect(!TaskFilter.today.matches(TodoItem(text: "y"), today: "2026-12-23"))
        #expect(TaskFilter.tag("work").matches(due, today: "2026-12-23"))
    }

    @Test("Reminders accept a day before or after the time", arguments: [
        "remind me to call mom tomorrow at 5pm", "remind me to call mom at 5pm tomorrow", "at 5pm call mom tomorrow"
    ])
    func reminderDays(input: String) {
        #expect(SmartInputParser.parse(input, now: now, calendar: utc)
            == .reminder(fireDate: at("2026-12-24", 17), text: "call mom"))
    }
}

@Suite("History & backup")
@MainActor
struct HistoryAndBackupTests {
    @Test("Keeps finished days, survives relaunch, and computes streaks")
    func historyAndStreak() {
        let dir = tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("daily-stats.json")
        let store = DailyStatsStore(storageURL: file, calendar: utc, now: at("2026-12-20"))
        store.recordTaskCompleted(now: at("2026-12-20"))
        store.recordTaskCompleted(now: at("2026-12-21"))

        let relaunched = DailyStatsStore(storageURL: file, calendar: utc, now: at("2026-12-22"))
        #expect(relaunched.pastDays.map(\.dateKey) == ["2026-12-20", "2026-12-21"])
        #expect(relaunched.currentStreak(now: at("2026-12-22")) == 2)
        relaunched.recordTaskCompleted(now: at("2026-12-22"))
        #expect(relaunched.currentStreak(now: at("2026-12-22")) == 3)
        #expect(relaunched.currentStreak(now: at("2026-12-24")) == 0)

        let week = relaunched.recentDays(7, now: at("2026-12-22"))
        #expect(week.map(\.tasksCompleted) == [0, 0, 0, 0, 1, 1, 1])
    }

    @Test("Unchecking takes back only today's completions")
    func reopen() {
        let dir = tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = DailyStatsStore(storageURL: dir.appendingPathComponent("s.json"), calendar: utc, now: now)
        store.recordTaskCompleted(now: now)
        store.recordTaskReopened(completedAt: at("2026-12-22"), now: now)
        #expect(store.stats.tasksCompleted == 1)
        store.recordTaskReopened(completedAt: now, now: now)
        #expect(store.stats.tasksCompleted == 0)
    }

    @Test("Backup round-trips and merging never duplicates or overwrites")
    func backupRoundTrip() throws {
        let dir = tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let task = TodoItem(text: "Rent", createdAt: now, isStarred: true, recurrence: .monthly, dueDay: "2027-01-31")
        let past = ReminderItem(text: "old", fireDate: at("2026-12-01"), createdAt: now)
        let next = ReminderItem(text: "new", fireDate: at("2027-01-01"), createdAt: now)
        let backup = ClippyBackup(
            tasks: [task], reminders: [past, next],
            history: [DailyStats(dateKey: "2026-12-20", tasksCompleted: 4)], exportedAt: now
        )
        let decoded = try ClippyBackup.decode(backup.encoded())
        #expect(decoded == backup)

        let store = TodoStore(storageURL: dir.appendingPathComponent("todos.json"))
        #expect(store.merge(decoded.tasks) == 1)
        store.updateText(task.id, text: "Rent (edited)")
        #expect(store.merge(decoded.tasks) == 0)
        #expect(store.items.map(\.text) == ["Rent (edited)"])

        let reminders = ReminderStore(storageURL: dir.appendingPathComponent("r.json"))
        #expect(reminders.merge(decoded.reminders, now: now) == 1)

        let stats = DailyStatsStore(storageURL: dir.appendingPathComponent("s.json"), calendar: utc, now: now)
        stats.merge(decoded.history, now: now)
        stats.merge(decoded.history, now: now)
        #expect(stats.pastDays == decoded.history)
        #expect(ClippyBackup.markdown(for: [task]) == "- [ ] **Rent** (due 2027-01-31, repeats monthly)")
    }

    @Test("Rejects foreign and newer files")
    func backupErrors() {
        #expect(throws: ClippyBackup.BackupError.unreadable) { try ClippyBackup.decode(Data("[]".utf8)) }
        #expect(throws: ClippyBackup.BackupError.newerVersion) {
            try ClippyBackup.decode(Data(#"{"formatVersion":99}"#.utf8))
        }
    }
}
