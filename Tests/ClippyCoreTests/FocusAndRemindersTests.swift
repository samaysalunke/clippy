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
}
