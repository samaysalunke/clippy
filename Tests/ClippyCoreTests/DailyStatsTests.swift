import ClippyCore
import Foundation
import Testing

@Suite("DailyStatsStore & Wrap-Up Preferences")
@MainActor
struct DailyStatsTests {
    private var fixedCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return cal
    }

    private func makeDate(year: Int = 2026, month: Int = 12, day: Int, hour: Int, minute: Int = 0) -> Date {
        var comps = DateComponents()
        comps.year = year
        comps.month = month
        comps.day = day
        comps.hour = hour
        comps.minute = minute
        comps.second = 0
        return fixedCalendar.date(from: comps)!
    }

    private func makeTempStorageURL() -> (dir: URL, file: URL) {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("clippy-daily-stats-\(UUID().uuidString)", isDirectory: true)
        let file = dir.appendingPathComponent("daily-stats.json")
        return (dir, file)
    }

    @Test("Accumulates tasks and focus sessions on the same day")
    func sameDayAccumulation() {
        let (dir, file) = makeTempStorageURL()
        defer { try? FileManager.default.removeItem(at: dir) }

        let morning = makeDate(day: 21, hour: 9, minute: 30)
        let afternoon = makeDate(day: 21, hour: 15, minute: 10)
        let store = DailyStatsStore(storageURL: file, calendar: fixedCalendar, now: morning)

        #expect(store.todayKey == "2026-12-21")
        #expect(!store.hasActivityToday)

        store.recordTaskCompleted(now: morning)
        store.recordTaskCompleted(now: afternoon)
        store.recordTaskCompleted(now: afternoon)
        store.recordFocusSession(duration: 25 * 60, now: morning)
        store.recordFocusSession(duration: 25 * 60, now: afternoon)
        // Non-positive durations are ignored cleanly
        store.recordFocusSession(duration: 0, now: afternoon)

        #expect(store.hasActivityToday)
        #expect(store.stats.dateKey == "2026-12-21")
        #expect(store.stats.tasksCompleted == 3)
        #expect(store.stats.focusSessionsCompleted == 2)
        #expect(store.stats.focusSeconds == 3000)
        #expect(store.summaryText() == "3 tasks done · 50m focused")
    }

    @Test("Automatically resets counters when date crosses midnight")
    func midnightRolloverResetsCounters() {
        let (dir, file) = makeTempStorageURL()
        defer { try? FileManager.default.removeItem(at: dir) }

        let dayOneLate = makeDate(day: 21, hour: 23, minute: 55)
        let dayTwoEarly = makeDate(day: 22, hour: 0, minute: 5)
        let store = DailyStatsStore(storageURL: file, calendar: fixedCalendar, now: dayOneLate)

        store.recordTaskCompleted(now: dayOneLate)
        store.recordTaskCompleted(now: dayOneLate)
        store.recordFocusSession(duration: 1500, now: dayOneLate)
        #expect(store.stats.tasksCompleted == 2)
        #expect(store.stats.focusSeconds == 1500)

        // Recording after midnight resets previous day's counters before incrementing
        store.recordTaskCompleted(now: dayTwoEarly)
        #expect(store.todayKey == "2026-12-22")
        #expect(store.stats.tasksCompleted == 1)
        #expect(store.stats.focusSessionsCompleted == 0)
        #expect(store.stats.focusSeconds == 0)
        #expect(store.summaryText() == "1 task done")

        // Explicit rollover check on day three clears activity completely
        let dayThree = makeDate(day: 23, hour: 8, minute: 0)
        store.resetIfNeeded(now: dayThree)
        #expect(store.todayKey == "2026-12-23")
        #expect(!store.hasActivityToday)
        #expect(store.stats.tasksCompleted == 0)
        #expect(store.stats.focusSessionsCompleted == 0)
        #expect(store.stats.focusSeconds == 0)
    }

    @Test("Formats summary text cleanly for tasks, focus time, or both")
    func summaryTextFormatting() {
        #expect(
            DailyStatsStore.formatSummary(tasksCompleted: 6, focusSeconds: 50 * 60)
                == "6 tasks done · 50m focused"
        )
        #expect(
            DailyStatsStore.formatSummary(tasksCompleted: 3, focusSeconds: 0)
                == "3 tasks done"
        )
        #expect(
            DailyStatsStore.formatSummary(tasksCompleted: 1, focusSeconds: 0)
                == "1 task done"
        )
        #expect(
            DailyStatsStore.formatSummary(tasksCompleted: 0, focusSeconds: 25 * 60)
                == "25m focused"
        )
        #expect(
            DailyStatsStore.formatSummary(tasksCompleted: 2, focusSeconds: 90 * 60)
                == "2 tasks done · 1h 30m focused"
        )
    }

    @Test("Persists JSON across same-day reload and resets when reloaded on a new day")
    func jsonPersistenceAndNextDayReload() {
        let (dir, file) = makeTempStorageURL()
        defer { try? FileManager.default.removeItem(at: dir) }

        let dayOne = makeDate(day: 21, hour: 14, minute: 0)
        let dayOneEvening = makeDate(day: 21, hour: 18, minute: 0)
        let dayTwo = makeDate(day: 22, hour: 9, minute: 0)

        let store = DailyStatsStore(storageURL: file, calendar: fixedCalendar, now: dayOne)
        store.recordTaskCompleted(now: dayOne)
        store.recordFocusSession(duration: 1500, now: dayOne)

        let sameDayReloaded = DailyStatsStore(storageURL: file, calendar: fixedCalendar, now: dayOneEvening)
        #expect(sameDayReloaded.stats == store.stats)
        #expect(sameDayReloaded.hasActivityToday)
        #expect(sameDayReloaded.summaryText() == "1 task done · 25m focused")

        let nextDayReloaded = DailyStatsStore(storageURL: file, calendar: fixedCalendar, now: dayTwo)
        #expect(nextDayReloaded.todayKey == "2026-12-22")
        #expect(!nextDayReloaded.hasActivityToday)
        #expect(nextDayReloaded.stats.tasksCompleted == 0)
        #expect(nextDayReloaded.stats.focusSessionsCompleted == 0)
        #expect(nextDayReloaded.stats.focusSeconds == 0)
    }

    @Test("AppPreferences persists Track D defaults and clamps dailyWrapUpHour to 12...23")
    func preferencesTrackDDefaultsAndClamping() {
        let suiteName = "clippy.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let prefs = AppPreferences(defaults: defaults)
        #expect(prefs.useCustomAvatar == false)
        #expect(prefs.dailyWrapUpEnabled == true)
        #expect(prefs.dailyWrapUpHour == 18)
        #expect(prefs.lastWrapUpDateKey == "")
        #expect(CompanionStyle.allCases.count == 6)

        prefs.useCustomAvatar = true
        prefs.dailyWrapUpEnabled = false
        prefs.dailyWrapUpHour = 25
        #expect(prefs.dailyWrapUpHour == 23)
        prefs.dailyWrapUpHour = 5
        #expect(prefs.dailyWrapUpHour == 12)
        prefs.dailyWrapUpHour = 19
        prefs.lastWrapUpDateKey = "2026-12-21"

        let reloaded = AppPreferences(defaults: defaults)
        #expect(reloaded.useCustomAvatar == true)
        #expect(reloaded.dailyWrapUpEnabled == false)
        #expect(reloaded.dailyWrapUpHour == 19)
        #expect(reloaded.lastWrapUpDateKey == "2026-12-21")
    }
}
