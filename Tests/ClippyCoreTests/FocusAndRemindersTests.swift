import ClippyCore
import Foundation
import Testing

@Suite("Focus & Reminders Core")
@MainActor
struct FocusAndRemindersTests {
    private var fixedCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return cal
    }

    private func makeDate(hour: Int, minute: Int, day: Int = 21) -> Date {
        var comps = DateComponents()
        comps.year = 2026
        comps.month = 12
        comps.day = day
        comps.hour = hour
        comps.minute = minute
        comps.second = 0
        return fixedCalendar.date(from: comps)!
    }

    @Test("SmartInputParser detects natural and slash timers")
    func detectsTimers() {
        let now = makeDate(hour: 10, minute: 0)

        #expect(SmartInputParser.parse("25m focus", now: now, calendar: fixedCalendar)
                == .timer(durationSeconds: 1500, label: "focus"))
        #expect(SmartInputParser.parse("1h 30m writing", now: now, calendar: fixedCalendar)
                == .timer(durationSeconds: 5400, label: "writing"))
        #expect(SmartInputParser.parse("/timer 10m tea", now: now, calendar: fixedCalendar)
                == .timer(durationSeconds: 600, label: "tea"))
        #expect(SmartInputParser.parse("15m", now: now, calendar: fixedCalendar)
                == .timer(durationSeconds: 900, label: "Focus"))
    }

    @Test("SmartInputParser detects relative and clock-time reminders")
    func detectsReminders() {
        let now = makeDate(hour: 14, minute: 0) // 2:00 PM

        let rel = SmartInputParser.parse("in 20m check oven", now: now, calendar: fixedCalendar)
        #expect(rel == .reminder(fireDate: now.addingTimeInterval(1200), text: "check oven"))

        let clock = SmartInputParser.parse("remind 4pm call Alex", now: now, calendar: fixedCalendar)
        #expect(clock == .reminder(fireDate: makeDate(hour: 16, minute: 0), text: "call Alex"))

        let atClock = SmartInputParser.parse("at 6:30pm leave for gym", now: now, calendar: fixedCalendar)
        #expect(atClock == .reminder(fireDate: makeDate(hour: 18, minute: 30), text: "leave for gym"))

        // Past clock time rolls cleanly to tomorrow
        let pastTime = SmartInputParser.parse("remind me at 9am standup", now: now, calendar: fixedCalendar)
        #expect(pastTime == .reminder(fireDate: makeDate(hour: 9, minute: 0, day: 22), text: "standup"))
    }

    @Test("SmartInputParser keeps multi-line lists and normal sentences as tasks")
    func preservesTasks() {
        let now = makeDate(hour: 10, minute: 0)

        let multiLine = SmartInputParser.parse("25m focus\nBuy groceries", now: now, calendar: fixedCalendar)
        #expect(multiLine == .tasks(["25m focus", "Buy groceries"]))

        let plain = SmartInputParser.parse("Review 2026 Q4 roadmap", now: now, calendar: fixedCalendar)
        #expect(plain == .tasks(["Review 2026 Q4 roadmap"]))
    }

    @Test("ReminderStore persists, fires due reminders, and snoozes")
    func reminderStoreLifecycle() {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("clippy-rem-\(UUID().uuidString)", isDirectory: true)
        let file = dir.appendingPathComponent("reminders.json")
        defer { try? FileManager.default.removeItem(at: dir) }

        let now = makeDate(hour: 10, minute: 0)
        let store = ReminderStore(storageURL: file)
        let r1 = store.add(text: "Check oven", fireDate: now.addingTimeInterval(60), now: now)
        #expect(store.upcoming.count == 1)
        #expect(store.dueItems(at: now).isEmpty)
        #expect(store.dueItems(at: now.addingTimeInterval(65)).map(\.id) == [r1.id])

        store.markFired(r1.id)
        #expect(store.upcoming.isEmpty)

        store.snooze(r1.id, minutes: 5, now: now.addingTimeInterval(65))
        #expect(store.upcoming.count == 1)
        #expect(store.upcoming[0].fireDate == now.addingTimeInterval(365))

        let reloaded = ReminderStore(storageURL: file)
        #expect(reloaded.upcoming.map(\.text) == ["Check oven"])
    }

    @Test("FocusTimerSnapshot formats clock and compact badge text cleanly")
    func timerFormatting() {
        let snap = FocusTimerSnapshot(
            label: "Deep work",
            totalDuration: 1500,
            remaining: 750,
            isRunning: true,
            isPaused: false
        )
        #expect(snap.remainingFraction == 0.5)
        #expect(snap.formattedRemaining == "12:30")
        #expect(snap.compactBadgeText == "12m")
        #expect(FocusTimerSnapshot.formatClock(seconds: 3665) == "1:01:05")
    }

    @Test("MeetingLinkExtractor prioritizes video conferencing links over generic URLs")
    func extractsMeetingLinks() {
        let notes = """
        Agenda: https://docs.google.com/document/d/123
        Join video call: https://meet.google.com/abc-defg-hij
        """
        let url = MeetingLinkExtractor.extractJoinURL(
            eventURL: URL(string: "https://example.com/agenda"),
            location: "Room 4",
            notes: notes
        )
        #expect(url?.absoluteString == "https://meet.google.com/abc-defg-hij")

        let zoom = MeetingLinkExtractor.extractJoinURL(
            eventURL: nil,
            location: "https://us02web.zoom.us/j/123456789",
            notes: nil
        )
        #expect(zoom?.host?.contains("zoom.us") == true)
    }

    @Test("MeetingReminderTracker fires 30m, 5m, and At start stages cleanly once each")
    func multiStageMeetingLifecycle() {
        let start = makeDate(hour: 11, minute: 0)
        let meeting = UpcomingMeeting(
            id: "evt-standup-1",
            title: "Design Sync",
            startDate: start,
            endDate: start.addingTimeInterval(1800),
            joinURL: URL(string: "https://meet.google.com/abc-defg-hij")
        )
        let allStages = Set(MeetingWhisperStage.defaultStages)
        var tracker = MeetingReminderTracker()

        // 45m before: too early
        #expect(tracker.nextTrigger(for: [meeting], enabledStages: allStages, at: start.addingTimeInterval(-45 * 60)) == nil)

        // 30m before: fires heads-up once
        let t30 = tracker.nextTrigger(for: [meeting], enabledStages: allStages, at: start.addingTimeInterval(-30 * 60))
        #expect(t30?.stage == .headsUp30m)
        #expect(tracker.nextTrigger(for: [meeting], enabledStages: allStages, at: start.addingTimeInterval(-20 * 60)) == nil)

        // 5m before: fires 5m reminder once
        let t5 = tracker.nextTrigger(for: [meeting], enabledStages: allStages, at: start.addingTimeInterval(-5 * 60))
        #expect(t5?.stage == .soon5m)
        #expect(tracker.nextTrigger(for: [meeting], enabledStages: allStages, at: start.addingTimeInterval(-3 * 60)) == nil)

        // Right at start (T-15s): fires startingNow once
        let tNow = tracker.nextTrigger(for: [meeting], enabledStages: allStages, at: start.addingTimeInterval(-15))
        #expect(tNow?.stage == .startingNow)
        #expect(tracker.nextTrigger(for: [meeting], enabledStages: allStages, at: start.addingTimeInterval(30)) == nil)
    }

    @Test("MeetingReminderTracker skips stale stages on short-lead invites and avoids double-buzz")
    func shortLeadAndAntiDoubleBuzz() {
        let start = makeDate(hour: 14, minute: 0)
        let meeting4m = UpcomingMeeting(
            id: "evt-4m",
            title: "Quick Sync",
            startDate: start,
            endDate: start.addingTimeInterval(1800),
            joinURL: URL(string: "https://zoom.us/j/999")
        )
        let allStages = Set(MeetingWhisperStage.defaultStages)
        var tracker = MeetingReminderTracker()

        // Created 4m away -> fires 5m immediately (never retroactively fires 30m), then fires At start
        let first = tracker.nextTrigger(for: [meeting4m], enabledStages: allStages, at: start.addingTimeInterval(-4 * 60))
        #expect(first?.stage == .soon5m)
        let second = tracker.nextTrigger(for: [meeting4m], enabledStages: allStages, at: start.addingTimeInterval(-10))
        #expect(second?.stage == .startingNow)

        // Created 1m away -> skips 5m (within 90s of At start) and fires only At start cleanly
        let meeting1m = UpcomingMeeting(
            id: "evt-1m",
            title: "Urgent Call",
            startDate: start,
            endDate: start.addingTimeInterval(1800),
            joinURL: nil
        )
        #expect(tracker.nextTrigger(for: [meeting1m], enabledStages: allStages, at: start.addingTimeInterval(-60)) == nil)
        let nowOnly = tracker.nextTrigger(for: [meeting1m], enabledStages: allStages, at: start.addingTimeInterval(-20))
        #expect(nowOnly?.stage == .startingNow)

        // If user disables At start (only 5m enabled), 1m-away invite fires 5m immediately
        var tracker5mOnly = MeetingReminderTracker()
        let only5m = tracker5mOnly.nextTrigger(for: [meeting1m], enabledStages: [.soon5m], at: start.addingTimeInterval(-60))
        #expect(only5m?.stage == .soon5m)
    }

    @Test("Muting a joined meeting suppresses later At start popup and preferences persist stages")
    func muteJoinedEventAndPersistStages() {
        let start = makeDate(hour: 15, minute: 0)
        let meeting = UpcomingMeeting(
            id: "evt-joined",
            title: "1:1",
            startDate: start,
            endDate: start.addingTimeInterval(1800),
            joinURL: URL(string: "https://meet.google.com/xyz-abcd-efg")
        )
        let allStages = Set(MeetingWhisperStage.defaultStages)
        var tracker = MeetingReminderTracker()

        let at5m = tracker.nextTrigger(for: [meeting], enabledStages: allStages, at: start.addingTimeInterval(-5 * 60))
        #expect(at5m?.stage == .soon5m)

        // User clicks Join meeting at 5m -> mute remaining alerts for this event
        tracker.muteEvent(meeting.id)
        #expect(tracker.nextTrigger(for: [meeting], enabledStages: allStages, at: start) == nil)

        // AppPreferences persists selected stages and keeps at least one enabled
        let suiteName = "clippy.stages.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let prefs = AppPreferences(defaults: defaults)
        #expect(prefs.calendarReminderStages == [.headsUp30m, .soon5m, .startingNow])

        prefs.toggleCalendarReminderStage(.headsUp30m)
        #expect(prefs.calendarReminderStages == [.soon5m, .startingNow])

        prefs.toggleCalendarReminderStage(.soon5m)
        #expect(prefs.calendarReminderStages == [.startingNow])

        // Cannot disable the final active stage
        prefs.toggleCalendarReminderStage(.startingNow)
        #expect(prefs.calendarReminderStages == [.startingNow])

        let reloaded = AppPreferences(defaults: defaults)
        #expect(reloaded.calendarReminderStages == [.startingNow])
    }

    @Test("SmartInputParser only triggers query intent when line starts with ?")
    func queryPrefixOnly() {
        let now = makeDate(hour: 10, minute: 0)

        // Plain questions WITHOUT leading '?' must remain regular to-do tasks
        #expect(SmartInputParser.parse("when is the next meeting?", now: now, calendar: fixedCalendar)
                == .tasks(["when is the next meeting?"]))
        #expect(SmartInputParser.parse("next meeting", now: now, calendar: fixedCalendar)
                == .tasks(["next meeting"]))
        #expect(SmartInputParser.parse("am i free at 3pm", now: now, calendar: fixedCalendar)
                == .tasks(["am i free at 3pm"]))

        // Multi-line pastes stay tasks even if line 1 starts with '?'
        #expect(SmartInputParser.parse("? next meeting\nBuy coffee", now: now, calendar: fixedCalendar)
                == .tasks(["? next meeting", "Buy coffee"]))

        // Single-line starting with '?' triggers query
        #expect(SmartInputParser.parse("? when is the next meeting?", now: now, calendar: fixedCalendar)
                == .query("when is the next meeting?"))
        #expect(SmartInputParser.parse("?next meeting", now: now, calendar: fixedCalendar)
                == .query("next meeting"))
        #expect(SmartInputParser.parse("?", now: now, calendar: fixedCalendar)
                == .query(""))
    }

    @Test("ClippyQueryEngine answers next meeting, today, tomorrow, availability, search, and tasks")
    func answersCalendarAndTaskQueries() {
        let now = makeDate(hour: 10, minute: 0) // 10:00 AM UTC, Dec 21
        let meetURL = URL(string: "https://meet.google.com/abc-defg-hij")!
        let m1 = UpcomingMeeting(
            id: "m1",
            title: "Design Sync",
            startDate: makeDate(hour: 10, minute: 45),
            endDate: makeDate(hour: 11, minute: 15),
            joinURL: meetURL
        )
        let m2 = UpcomingMeeting(
            id: "m2",
            title: "1:1 with Alex",
            startDate: makeDate(hour: 15, minute: 0),
            endDate: makeDate(hour: 15, minute: 30),
            joinURL: nil
        )
        let mTomorrow = UpcomingMeeting(
            id: "m3",
            title: "Sprint Planning",
            startDate: makeDate(hour: 9, minute: 30, day: 22),
            endDate: makeDate(hour: 10, minute: 30, day: 22),
            joinURL: URL(string: "https://zoom.us/j/123456")
        )
        let allMeetings = [m1, m2, mTomorrow]

        // 1. Next meeting
        let nextAns = ClippyQueryEngine.answer(
            question: "when is the next meeting?",
            calendarAuthorized: true,
            meetings: allMeetings,
            openTasksCount: 2,
            completedTodayCount: 3,
            focusSecondsToday: 1500,
            now: now,
            calendar: fixedCalendar
        )
        #expect(nextAns.title == "Design Sync")
        #expect(nextAns.primaryMeeting == m1)
        #expect(nextAns.detail?.contains("In 45m") == true)
        #expect(nextAns.footnote?.contains("1:1 with Alex") == true)

        // 2. Today's schedule
        let todayAns = ClippyQueryEngine.answer(
            question: "meetings today",
            calendarAuthorized: true,
            meetings: allMeetings,
            openTasksCount: 2,
            completedTodayCount: 3,
            focusSecondsToday: 1500,
            now: now,
            calendar: fixedCalendar
        )
        #expect(todayAns.title == "2 meetings left today")
        #expect(todayAns.meetingRows.map(\.title) == ["Design Sync", "1:1 with Alex"])

        // 3. Tomorrow's schedule
        let tmrwAns = ClippyQueryEngine.answer(
            question: "tomorrow",
            calendarAuthorized: true,
            meetings: allMeetings,
            openTasksCount: 2,
            completedTodayCount: 3,
            focusSecondsToday: 1500,
            now: now,
            calendar: fixedCalendar
        )
        #expect(tmrwAns.title == "1 meeting tomorrow")
        #expect(tmrwAns.meetingRows.map(\.title) == ["Sprint Planning"])

        // 4. Availability (busy at 3:15 PM, free at 2:00 PM)
        let busyAns = ClippyQueryEngine.answer(
            question: "am i free at 3:15pm?",
            calendarAuthorized: true,
            meetings: allMeetings,
            openTasksCount: 2,
            completedTodayCount: 3,
            focusSecondsToday: 1500,
            now: now,
            calendar: fixedCalendar
        )
        #expect(busyAns.title.hasPrefix("Busy"))
        #expect(busyAns.primaryMeeting == m2)

        let freeAns = ClippyQueryEngine.answer(
            question: "am i free at 2pm?",
            calendarAuthorized: true,
            meetings: allMeetings,
            openTasksCount: 2,
            completedTodayCount: 3,
            focusSecondsToday: 1500,
            now: now,
            calendar: fixedCalendar
        )
        #expect(freeAns.title.hasPrefix("You're free"))
        #expect(freeAns.detail?.contains("1:1 with Alex") == true)

        // 5. Search by event name
        let searchAns = ClippyQueryEngine.answer(
            question: "when is sprint planning?",
            calendarAuthorized: true,
            meetings: allMeetings,
            openTasksCount: 2,
            completedTodayCount: 3,
            focusSecondsToday: 1500,
            now: now,
            calendar: fixedCalendar
        )
        #expect(searchAns.title == "Sprint Planning")
        #expect(searchAns.primaryMeeting == mTomorrow)

        // 6. Unauthorized calendar returns permission prompt flag
        let noPerm = ClippyQueryEngine.answer(
            question: "next meeting",
            calendarAuthorized: false,
            meetings: [],
            openTasksCount: 2,
            completedTodayCount: 3,
            focusSecondsToday: 1500,
            now: now,
            calendar: fixedCalendar
        )
        #expect(noPerm.needsCalendarPermission == true)

        // 7. Tasks summary works even without Calendar permission
        let taskAns = ClippyQueryEngine.answer(
            question: "my tasks",
            calendarAuthorized: false,
            meetings: [],
            openTasksCount: 2,
            completedTodayCount: 3,
            focusSecondsToday: 1500,
            now: now,
            calendar: fixedCalendar
        )
        #expect(taskAns.needsCalendarPermission == false)
        #expect(taskAns.title == "2 open tasks")
        #expect(taskAns.detail?.contains("3 tasks") == true)
    }
}
