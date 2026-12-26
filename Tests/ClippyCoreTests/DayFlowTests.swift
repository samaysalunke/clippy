import Foundation
import Testing
@testable import ClippyCore

@Suite("Now task, follow-ups and day plan")
struct DayFlowTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    private func time(_ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 6, day: 15, hour: hour, minute: minute))!
    }

    private func meeting(
        _ id: String = "m", _ start: Date, _ end: Date, link: Bool = true, attendees: Bool = false, blocks: Bool = true
    ) -> UpcomingMeeting {
        UpcomingMeeting(
            id: id, title: id, startDate: start, endDate: end,
            joinURL: link ? URL(string: "https://zoom.us/j/1") : nil,
            hasOtherAttendees: attendees, blocksTime: blocks
        )
    }

    // MARK: - Planner

    @Test("Candidates put the now task first, then overdue, today, starred, daily and the rest")
    func candidateOrder() {
        let later = TodoItem(text: "later", dueDay: "2026-06-16")
        let plain = TodoItem(text: "plain")
        let daily = TodoItem(text: "daily", isDailyHabit: true)
        let star = TodoItem(text: "star", isStarred: true)
        let today = TodoItem(text: "today", dueDay: "2026-06-15")
        let overdue = TodoItem(text: "overdue", dueDay: "2026-06-10")
        let done = TodoItem(text: "done", isCompleted: true)
        let now = TodoItem(text: "now")
        let result = DayPlanner.candidates(
            from: [later, plain, daily, star, today, overdue, done, now], nowTaskID: now.id, today: "2026-06-15"
        )
        #expect(result.map(\.text) == ["now", "overdue", "today", "star", "daily"])
    }

    @Test("Undated tasks fill up to five, pressing tasks up to eight")
    func candidateLimits() {
        let plain = (0..<12).map { TodoItem(text: "p\($0)") }
        #expect(DayPlanner.candidates(from: plain, today: "2026-06-15").count == 5)
        let due = (0..<12).map { TodoItem(text: "d\($0)", dueDay: "2026-06-15") }
        #expect(DayPlanner.candidates(from: due, today: "2026-06-15").count == 8)
    }

    @Test("Tasks fit around meetings with a buffer and never overlap")
    func fitsBetweenMeetings() {
        let tasks = (0..<4).map { TodoItem(text: "t\($0)") }
        let meetings = [
            meeting("b", time(10, 30), time(11)), meeting("a", time(10), time(10, 45)),
            meeting("free", time(11), time(12), blocks: false)
        ]
        let draft = DayPlanner.draft(
            tasks: tasks, meetings: meetings, minutes: [tasks[1].id: 60],
            dayEndHour: 18, now: time(9, 2), calendar: calendar
        )
        // 9:05-9:55 is free, then 11:05 onwards. The hour-long task needs the later gap.
        #expect(draft.blocks.map(\.start) == [time(9, 5), time(11, 5), time(12, 5), time(12, 35)])
        #expect(draft.blocks.map(\.id) == [tasks[0].id, tasks[1].id, tasks[2].id, tasks[3].id])
        #expect(draft.unplacedIDs.isEmpty)
    }

    @Test("A short later task uses a gap that a longer earlier task could not")
    func fillsSmallGap() {
        let long = TodoItem(text: "long"), short = TodoItem(text: "short")
        let draft = DayPlanner.draft(
            tasks: [long, short], meetings: [meeting("m", time(9, 25), time(10))],
            minutes: [long.id: 60, short.id: 15], dayEndHour: 18, now: time(9), calendar: calendar
        )
        #expect(draft.blocks.map(\.id) == [short.id, long.id])
        #expect(draft.blocks.map(\.start) == [time(9), time(10, 5)])
    }

    @Test("Nothing is placed past the end of the day or during an all-day clash")
    func respectsDayEnd() {
        let tasks = [TodoItem(text: "a"), TodoItem(text: "b")]
        let late = DayPlanner.draft(tasks: tasks, meetings: [], dayEndHour: 18, now: time(17, 20), calendar: calendar)
        #expect(late.blocks.count == 1)
        #expect(late.unplacedIDs == [tasks[1].id])
        #expect(DayPlanner.draft(tasks: tasks, meetings: [], dayEndHour: 18, now: time(20), calendar: calendar).blocks.isEmpty)
        let overrun = meeting("m", time(9), time(19))
        #expect(DayPlanner.draft(tasks: tasks, meetings: [overrun], dayEndHour: 18, now: time(9), calendar: calendar).blocks.isEmpty)
    }

    @Test("A block is announced once, only near its start and only while the task is open")
    func announcesBlocks() {
        let id = UUID()
        var plan = DayPlan(dayKey: "2026-06-15", blocks: [PlannedBlock(id: id, start: time(10), end: time(10, 30))])
        #expect(plan.blockToAnnounce(at: time(9, 59), openTaskIDs: [id]) == nil)
        #expect(plan.blockToAnnounce(at: time(10), openTaskIDs: []) == nil)
        #expect(plan.blockToAnnounce(at: time(10, 9), openTaskIDs: [id])?.id == id)
        #expect(plan.blockToAnnounce(at: time(10, 10), openTaskIDs: [id]) == nil)
        plan.markAnnounced(id)
        #expect(plan.blockToAnnounce(at: time(10), openTaskIDs: [id]) == nil)
        #expect(plan.currentOrNext(at: time(10, 29), openTaskIDs: [id])?.id == id)
        #expect(plan.currentOrNext(at: time(10, 30), openTaskIDs: [id]) == nil)
    }

    // MARK: - After-meeting prompt

    @Test("Asks once when a meeting ends")
    func asksAfterMeeting() {
        var tracker = MeetingFollowUpTracker()
        let call = meeting("call", time(10), time(10, 30))
        tracker.observe([call], at: time(10, 29))
        #expect(tracker.isInMeeting)
        let result1 = tracker.nextPrompt(canPrompt: true)
        #expect(result1 == nil)
        tracker.observe([], at: time(10, 30))
        let result2 = tracker.nextPrompt(canPrompt: false)
        #expect(result2 == nil)
        let result3 = tracker.nextPrompt(canPrompt: true)
        #expect(result3?.id == "call")
        tracker.observe([], at: time(10, 31))
        let result4 = tracker.nextPrompt(canPrompt: true)
        #expect(result4 == nil)
    }

    @Test("Skips private blocks, muted meetings and meetings cancelled midway")
    func skipsIrrelevantMeetings() {
        var tracker = MeetingFollowUpTracker()
        tracker.ignore("muted")
        tracker.observe([
            meeting("lunch", time(12), time(13), link: false),
            meeting("muted", time(12), time(13)),
            meeting("cancelled", time(12), time(13))
        ], at: time(12, 30))
        tracker.observe([meeting("muted", time(12), time(13))], at: time(12, 40))
        tracker.observe([], at: time(13))
        let result5 = tracker.nextPrompt(canPrompt: true)
        #expect(result5 == nil)
    }

    @Test("In-person meetings with other people count")
    func asksAfterInPersonMeeting() {
        var tracker = MeetingFollowUpTracker()
        tracker.observe([meeting("room", time(12), time(13), link: false, attendees: true)], at: time(12, 30))
        tracker.observe([], at: time(13))
        let result6 = tracker.nextPrompt(canPrompt: true)
        #expect(result6?.id == "room")
    }

    @Test("Back-to-back meetings wait for a gap, and stale prompts expire")
    func waitsForGap() {
        var tracker = MeetingFollowUpTracker()
        let first = meeting("first", time(10), time(10, 30)), second = meeting("second", time(10, 30), time(11))
        tracker.observe([first], at: time(10, 20))
        tracker.observe([second], at: time(10, 30))
        let result7 = tracker.nextPrompt(canPrompt: true)
        #expect(result7 == nil)
        tracker.observe([], at: time(11))
        let result8 = tracker.nextPrompt(canPrompt: true)
        #expect(result8?.id == "first")
        let result9 = tracker.nextPrompt(canPrompt: true)
        #expect(result9?.id == "second")

        tracker.observe([first], at: time(10, 20))
        tracker.observe([], at: time(14))
        let result10 = tracker.nextPrompt(canPrompt: true)
        #expect(result10 == nil)
    }

    // MARK: - Check-ins

    @Test("Checks in after the interval of active time and then starts over")
    func checksInAfterActiveTime() {
        var clock = NowTaskClock(interval: 180)
        var fired: [Int] = []
        for minute in 0...8 where clock.tick(at: time(9, minute), isPaused: false, canPrompt: true) {
            fired.append(minute)
        }
        #expect(fired == [3, 6])
    }

    @Test("Paused time, sleep and busy moments don't trigger a check-in")
    func ignoresAwayTime() {
        var clock = NowTaskClock(interval: 180)
        let result11 = clock.tick(at: time(9), isPaused: false, canPrompt: true)
        #expect(!result11)
        let result12 = clock.tick(at: time(9, 1), isPaused: true, canPrompt: true)
        #expect(!result12)
        let result13 = clock.tick(at: time(17), isPaused: false, canPrompt: true) // asleep for hours
        #expect(!result13)
        #expect(clock.activeSeconds == 90)
        let result14 = clock.tick(at: time(17, 1), isPaused: false, canPrompt: true)
        #expect(!result14)
        let result15 = clock.tick(at: time(17, 2), isPaused: false, canPrompt: false)
        #expect(!result15)
        let result16 = clock.tick(at: time(17, 3), isPaused: false, canPrompt: true)
        #expect(result16)
    }

    // MARK: - Storage and placement

    @Test("Now task and plan survive a relaunch")
    @MainActor
    func persists() {
        let name = "clippy-dayflow-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        let id = UUID()
        let plan = DayPlan(dayKey: "2026-06-15", blocks: [PlannedBlock(id: id, start: time(10), end: time(11))], announced: [id])
        let first = AppPreferences(defaults: defaults)
        #expect(first.nowCheckInsEnabled && first.afterMeetingPromptEnabled && first.showsNowTaskLabel)
        first.nowTaskID = id
        first.dayPlan = plan
        let second = AppPreferences(defaults: defaults)
        #expect(second.nowTaskID == id)
        #expect(second.dayPlan == plan)
        second.nowTaskID = nil
        second.dayPlan = nil
        let third = AppPreferences(defaults: defaults)
        #expect(third.nowTaskID == nil)
        #expect(third.dayPlan == nil)
    }

    @Test("The label sits beside the character, towards the middle of the screen")
    func labelPlacement() {
        let screen = CGRect(x: 0, y: 0, width: 1000, height: 800)
        let size = CGSize(width: 180, height: 26)
        let right = PanelPlacement.nowLabelFrame(
            size: size, companionFrame: CGRect(x: 900, y: 20, width: 80, height: 80), companionDiameter: 40, in: screen
        )
        #expect(right.maxX == 912 && right.midY == 60)
        let left = PanelPlacement.nowLabelFrame(
            size: size, companionFrame: CGRect(x: 20, y: 20, width: 80, height: 80), companionDiameter: 40, in: screen
        )
        #expect(left.minX == 88)
    }
}
