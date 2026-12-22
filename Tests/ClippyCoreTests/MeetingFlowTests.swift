import Foundation
import Testing
@testable import ClippyCore

@Suite("Meeting & Day Flow")
struct MeetingFlowTests {
    private func makeCalendar() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    private func makeDate(year: Int = 2026, month: Int = 6, day: Int = 15, hour: Int, minute: Int = 0, second: Int = 0) -> Date {
        let calendar = makeCalendar()
        return calendar.date(from: DateComponents(
            year: year,
            month: month,
            day: day,
            hour: hour,
            minute: minute,
            second: second
        ))!
    }

    private func makeMeeting(
        id: String = "evt-1",
        title: String = "Design Sync",
        start: Date,
        durationMinutes: Int = 30,
        joinURL: URL? = URL(string: "https://meet.google.com/abc-defg-hij")
    ) -> UpcomingMeeting {
        UpcomingMeeting(
            id: id,
            title: title,
            startDate: start,
            endDate: start.addingTimeInterval(TimeInterval(durationMinutes * 60)),
            joinURL: joinURL
        )
    }

    // MARK: - nextMeetingPill

    @Test("nextMeetingPill returns nil for nil meeting or meeting more than 15m away")
    func pillNilWhenAbsentOrTooFar() {
        let now = makeDate(hour: 10, minute: 0)
        #expect(MeetingFlowFormatter.nextMeetingPill(for: nil, at: now) == nil)

        let farMeeting = makeMeeting(start: now.addingTimeInterval(16 * 60))
        #expect(MeetingFlowFormatter.nextMeetingPill(for: farMeeting, at: now) == nil)
    }

    @Test("nextMeetingPill formats 15m and 8m lead times")
    func pillLeadTimeMinutes() {
        let now = makeDate(hour: 10, minute: 0)

        let at15m = makeMeeting(start: now.addingTimeInterval(15 * 60))
        let pill15 = MeetingFlowFormatter.nextMeetingPill(for: at15m, at: now)
        #expect(pill15?.badgeText == "Meet · 15m")
        #expect(pill15?.menuBarText == " 15m")
        #expect(pill15?.isImminentNow == false)

        let at8m = makeMeeting(start: now.addingTimeInterval(8 * 60))
        let pill8 = MeetingFlowFormatter.nextMeetingPill(for: at8m, at: now)
        #expect(pill8?.badgeText == "Meet · 8m")
        #expect(pill8?.menuBarText == " 8m")
        #expect(pill8?.isImminentNow == false)
    }

    @Test("nextMeetingPill shows Now within 30s before start and up to 5m after start")
    func pillNowWindow() {
        let now = makeDate(hour: 10, minute: 0)

        let in20s = makeMeeting(start: now.addingTimeInterval(20))
        let pill20s = MeetingFlowFormatter.nextMeetingPill(for: in20s, at: now)
        #expect(pill20s?.badgeText == "Now")
        #expect(pill20s?.menuBarText == " Now")
        #expect(pill20s?.isImminentNow == true)

        let started2mAgo = makeMeeting(start: now.addingTimeInterval(-120))
        let pill2mAgo = MeetingFlowFormatter.nextMeetingPill(for: started2mAgo, at: now)
        #expect(pill2mAgo?.badgeText == "Now")
        #expect(pill2mAgo?.menuBarText == " Now")
        #expect(pill2mAgo?.isImminentNow == true)
    }

    @Test("nextMeetingPill returns nil once started >5m ago or already ended")
    func pillExpiredOrEnded() {
        let now = makeDate(hour: 10, minute: 0)

        let started6mAgo = makeMeeting(start: now.addingTimeInterval(-6 * 60), durationMinutes: 30)
        #expect(MeetingFlowFormatter.nextMeetingPill(for: started6mAgo, at: now) == nil)

        let endedMeeting = UpcomingMeeting(
            id: "ended",
            title: "Quick Check-in",
            startDate: now.addingTimeInterval(-2 * 60),
            endDate: now,
            joinURL: nil
        )
        #expect(MeetingFlowFormatter.nextMeetingPill(for: endedMeeting, at: now) == nil)
    }

    // MARK: - buildMorningKickoff

    @Test("buildMorningKickoff returns nil when there are no meetings and no open tasks")
    func morningKickoffEmpty() {
        let now = makeDate(hour: 9, minute: 0)
        let content = MeetingFlowFormatter.buildMorningKickoff(
            todayMeetings: [],
            openTasksCount: 0,
            now: now,
            calendar: makeCalendar()
        )
        #expect(content == nil)
    }

    @Test("buildMorningKickoff formats meetings + tasks and sorts chronologically")
    func morningKickoffMeetingsAndTasks() {
        let calendar = makeCalendar()
        let now = makeDate(hour: 9, minute: 0)
        let meetings = [
            makeMeeting(id: "m3", title: "Retro", start: makeDate(hour: 15, minute: 0)),
            makeMeeting(id: "m1", title: "Design Sync", start: makeDate(hour: 10, minute: 30)),
            makeMeeting(id: "m2", title: "1:1", start: makeDate(hour: 13, minute: 0)),
            // Ended before now -> should be excluded
            makeMeeting(id: "past", title: "Early Bird", start: makeDate(hour: 7, minute: 30), durationMinutes: 30),
            // Tomorrow -> should be excluded
            makeMeeting(id: "tomorrow", title: "Next Day", start: makeDate(day: 16, hour: 9, minute: 30))
        ]

        let content = MeetingFlowFormatter.buildMorningKickoff(
            todayMeetings: meetings,
            openTasksCount: 4,
            now: now,
            calendar: calendar
        )

        #expect(content == MorningKickoffContent(
            title: "Good morning!",
            detail: "3 meetings today (first: Design Sync at 10:30 AM) · 4 open tasks"
        ))
    }

    @Test("buildMorningKickoff formats meetings only when there are 0 open tasks")
    func morningKickoffMeetingsOnly() {
        let calendar = makeCalendar()
        let now = makeDate(hour: 9, minute: 0)
        let meetings = [
            makeMeeting(id: "m2", title: "Demo", start: makeDate(hour: 14, minute: 0)),
            makeMeeting(id: "m1", title: "Standup", start: makeDate(hour: 9, minute: 30))
        ]

        let content = MeetingFlowFormatter.buildMorningKickoff(
            todayMeetings: meetings,
            openTasksCount: 0,
            now: now,
            calendar: calendar
        )

        #expect(content == MorningKickoffContent(
            title: "Good morning!",
            detail: "2 meetings today · first is Standup at 9:30 AM"
        ))
    }

    @Test("buildMorningKickoff formats tasks only when calendar is clear")
    func morningKickoffTasksOnly() {
        let calendar = makeCalendar()
        let now = makeDate(hour: 9, minute: 0)

        let single = MeetingFlowFormatter.buildMorningKickoff(
            todayMeetings: [],
            openTasksCount: 1,
            now: now,
            calendar: calendar
        )
        #expect(single == MorningKickoffContent(
            title: "Good morning!",
            detail: "Clear calendar today · 1 open task"
        ))

        let multiple = MeetingFlowFormatter.buildMorningKickoff(
            todayMeetings: [],
            openTasksCount: 4,
            now: now,
            calendar: calendar
        )
        #expect(multiple == MorningKickoffContent(
            title: "Good morning!",
            detail: "Clear calendar today · 4 open tasks"
        ))
    }

    // MARK: - followUpTaskText

    @Test("followUpTaskText trims whitespace and falls back cleanly")
    func followUpTaskTextFormatting() {
        let now = makeDate(hour: 10, minute: 0)

        let normal = makeMeeting(title: "  Design Sync  ", start: now)
        #expect(MeetingFlowFormatter.followUpTaskText(for: normal) == "Follow up: Design Sync")

        let blank = makeMeeting(title: "   ", start: now)
        #expect(MeetingFlowFormatter.followUpTaskText(for: blank) == "Follow up: Meeting")
    }
}
