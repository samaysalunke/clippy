import AppKit
import ClippyCore
import EventKit
import Foundation
import Observation

@MainActor
@Observable
public final class CalendarWhisperManager {
    public private(set) var nextMeeting: UpcomingMeeting?
    public private(set) var imminentMeeting: UpcomingMeeting?
    public private(set) var nextMeeting24h: UpcomingMeeting?
    public private(set) var calendarCount: Int = 0
    public private(set) var statusMessage: String?
    public private(set) var isAuthorized: Bool = false

    public var onMeetingWhisper: (@MainActor (MeetingWhisperTrigger) -> Void)?
    public var onStateChanged: (@MainActor () -> Void)?

    private var eventStore = EKEventStore()
    private let preferences: AppPreferences
    private var pollTask: Task<Void, Never>?
    private var storeChangedObserver: NSObjectProtocol?
    private var tracker = MeetingReminderTracker()
    @ObservationIgnored private var followUps = MeetingFollowUpTracker()

    public init(preferences: AppPreferences) {
        self.preferences = preferences
        refreshAuthorizationState()
    }

    public func startIfEnabled() {
        refreshAuthorizationState()
        guard preferences.calendarWhispersEnabled else {
            stop()
            return
        }

        if isAuthorized {
            // Recreate store to guarantee fresh authorized calendar sources
            eventStore = EKEventStore()
            statusMessage = nil
            startPolling()
        } else {
            isAuthorized = false
            statusMessage = "Calendar permission reset after update — toggle off and on to reconnect."
            stop()
        }
    }

    public func setEnabled(_ enabled: Bool) {
        preferences.calendarWhispersEnabled = enabled
        if enabled {
            Task { @MainActor [weak self] in
                await self?.requestAccessAndStart()
            }
        } else {
            statusMessage = nil
            stop()
        }
    }

    public func muteEvent(_ eventID: String) {
        tracker.muteEvent(eventID)
    }

    public var isInMeeting: Bool { followUps.isInMeeting }

    public func skipFollowUp(_ eventID: String) {
        followUps.ignore(eventID)
    }

    /// A meeting that has ended and hasn't been asked about yet.
    public func nextFollowUpPrompt(canPrompt: Bool) -> UpcomingMeeting? {
        followUps.nextPrompt(canPrompt: canPrompt)
    }

    public func stop() {
        followUps.reset()
        pollTask?.cancel()
        pollTask = nil
        if let storeChangedObserver {
            NotificationCenter.default.removeObserver(storeChangedObserver)
            self.storeChangedObserver = nil
        }
        nextMeeting = nil
        imminentMeeting = nil
        nextMeeting24h = nil
        calendarCount = 0
        onStateChanged?()
    }

    public func fetchTodayMeetings(now: Date = Date()) -> [UpcomingMeeting] {
        refreshAuthorizationState()
        guard hasCalendarAccess else { return [] }

        if calendarCount == 0 {
            eventStore = EKEventStore()
        }
        eventStore.refreshSourcesIfNecessary()
        let calendars = eventStore.calendars(for: .event)
        calendarCount = calendars.count

        let calendar = Calendar.current
        let startOfDay = calendar.startOfDay(for: now)
        let endOfDay = calendar.date(byAdding: .day, value: 1, to: startOfDay)
            ?? now.addingTimeInterval(24 * 60 * 60)
        return loadMeetings(from: startOfDay, to: endOfDay, now: now, calendars: calendars)
    }

    public func fetchUpcomingMeetings(daysAhead: Int = 14) -> [UpcomingMeeting] {
        refreshAuthorizationState()
        guard isAuthorized else { return [] }

        if calendarCount == 0 {
            eventStore = EKEventStore()
        }
        eventStore.refreshSourcesIfNecessary()
        let calendars = eventStore.calendars(for: .event)
        calendarCount = calendars.count

        let now = Date()
        let windowStart = now.addingTimeInterval(-600)
        let windowEnd = now.addingTimeInterval(TimeInterval(max(1, daysAhead) * 24 * 60 * 60))
        return loadMeetings(from: windowStart, to: windowEnd, now: now, calendars: calendars)
    }

    public var hasCalendarAccess: Bool {
        EKEventStore.authorizationStatus(for: .event) == .fullAccess
    }

    public func refreshNow() {
        refreshAuthorizationState()
        guard preferences.calendarWhispersEnabled, isAuthorized else {
            nextMeeting = nil
            imminentMeeting = nil
            nextMeeting24h = nil
            onStateChanged?()
            return
        }

        eventStore.refreshSourcesIfNecessary()
        let calendars = eventStore.calendars(for: .event)
        calendarCount = calendars.count

        let now = Date()
        let windowEnd = now.addingTimeInterval(24 * 60 * 60) // Look ahead 24 hours for diagnostics
        let current = loadMeetings(
            from: now.addingTimeInterval(-300),
            to: windowEnd,
            now: now,
            calendars: calendars
        )
        followUps.observe(current, at: now)
        let mapped = current.filter { $0.startDate >= now.addingTimeInterval(-300) }

        nextMeeting24h = mapped.first

        // Surface in main overlay if within 30 minutes before start through 5 minutes after start
        if let soon = mapped.first(where: { $0.startDate.timeIntervalSince(now) <= 30 * 60 }) {
            nextMeeting = soon
        } else {
            nextMeeting = nil
        }

        imminentMeeting = mapped.first(where: {
            MeetingFlowFormatter.nextMeetingPill(for: $0, at: now) != nil
        })

        tracker.pruneIfNeeded(keeping: Set(mapped.map(\.id)))

        // Evaluate all upcoming events across enabled stages (30m -> 5m -> At start)
        if let trigger = tracker.nextTrigger(
            for: mapped,
            enabledStages: Set(preferences.calendarReminderStages),
            at: now
        ) {
            onMeetingWhisper?(trigger)
        }

        onStateChanged?()
    }

    private func loadMeetings(
        from windowStart: Date,
        to windowEnd: Date,
        now: Date,
        calendars: [EKCalendar]
    ) -> [UpcomingMeeting] {
        let predicate = eventStore.predicateForEvents(
            withStart: windowStart,
            end: windowEnd,
            calendars: calendars.isEmpty ? nil : calendars
        )

        let upcomingEvents = eventStore.events(matching: predicate)
            .filter { event in
                guard !event.isAllDay else { return false }
                guard event.status != .canceled else { return false }
                if let attendees = event.attendees,
                   attendees.contains(where: { $0.isCurrentUser && $0.participantStatus == .declined }) {
                    return false
                }
                guard event.endDate > now else { return false }
                return true
            }
            .sorted { lhs, rhs in
                if lhs.startDate != rhs.startDate {
                    return lhs.startDate < rhs.startDate
                }
                // Prefer events that have a video link when two overlap at the same time
                let lHasLink = MeetingLinkExtractor.extractJoinURL(eventURL: lhs.url, location: lhs.location, notes: lhs.notes) != nil
                let rHasLink = MeetingLinkExtractor.extractJoinURL(eventURL: rhs.url, location: rhs.location, notes: rhs.notes) != nil
                return lHasLink && !rHasLink
            }

        return upcomingEvents.map { event in
            let joinURL = MeetingLinkExtractor.extractJoinURL(
                eventURL: event.url,
                location: event.location,
                notes: event.notes
            )
            let eventKey = "\(event.eventIdentifier ?? event.title ?? "evt")-\(Int(event.startDate.timeIntervalSince1970))"
            return UpcomingMeeting(
                id: eventKey,
                title: event.title?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
                    ? event.title!
                    : "Upcoming Meeting",
                startDate: event.startDate,
                endDate: event.endDate,
                joinURL: joinURL,
                calendarTitle: event.calendar?.title,
                hasOtherAttendees: event.attendees?.contains {
                    !$0.isCurrentUser && $0.participantType != .room && $0.participantType != .resource
                } ?? false,
                blocksTime: event.availability != .free
            )
        }
    }

    public var connectionSummary: String? {
        guard preferences.calendarWhispersEnabled, isAuthorized else { return nil }
        if calendarCount == 0 {
            return "Connected, but Apple Calendar has 0 calendars. Add your Google/iCloud account in macOS Calendar."
        }
        if let next = nextMeeting24h {
            let formatter = DateFormatter()
            formatter.timeStyle = .short
            formatter.dateStyle = .none
            return "Connected (\(calendarCount) calendars) · Next: \(next.title) at \(formatter.string(from: next.startDate))"
        }
        return "Connected (\(calendarCount) calendars) · No events in the next 24h"
    }

    public var needsAuthorizationAction: Bool {
        preferences.calendarWhispersEnabled && !isAuthorized
    }

    public var authorizationActionTitle: String {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .notDetermined:
            return "Allow access"
        default:
            return "Open Calendar Settings"
        }
    }

    public func promptOrOpenSystemSettings(onGranted: (@MainActor () -> Void)? = nil) {
        let status = EKEventStore.authorizationStatus(for: .event)
        switch status {
        case .notDetermined:
            Task { @MainActor [weak self] in
                guard let self else { return }
                await self.requestAccessAndStart()
                if self.isAuthorized {
                    onGranted?()
                }
            }
        case .fullAccess:
            eventStore = EKEventStore()
            isAuthorized = true
            statusMessage = nil
            if preferences.calendarWhispersEnabled {
                startPolling()
            }
            onGranted?()
        default:
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
                NSWorkspace.shared.open(url)
            }
        }
    }

    private func refreshAuthorizationState() {
        isAuthorized = (EKEventStore.authorizationStatus(for: .event) == .fullAccess)
    }

    private func requestAccessAndStart() async {
        let status = EKEventStore.authorizationStatus(for: .event)
        switch status {
        case .fullAccess:
            eventStore = EKEventStore()
            isAuthorized = true
            statusMessage = nil
            startPolling()

        case .notDetermined:
            do {
                let granted = try await eventStore.requestFullAccessToEvents()
                isAuthorized = granted
                if granted {
                    // Crucial on macOS: recreate EKEventStore after authorization so calendars populate immediately
                    eventStore = EKEventStore()
                    statusMessage = nil
                    startPolling()
                } else {
                    preferences.calendarWhispersEnabled = false
                    statusMessage = "Calendar access denied. Enable Clippy in System Settings → Privacy → Calendars."
                }
            } catch {
                preferences.calendarWhispersEnabled = false
                statusMessage = "Calendar access error: \(error.localizedDescription)"
            }

        case .denied, .restricted, .writeOnly:
            isAuthorized = false
            preferences.calendarWhispersEnabled = false
            statusMessage = "Allow Calendar access in System Settings → Privacy & Security → Calendars."

        @unknown default:
            isAuthorized = false
            preferences.calendarWhispersEnabled = false
        }
    }

    private func startPolling() {
        observeStoreChanges()
        refreshNow()
        pollTask?.cancel()
        pollTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(15))
                guard !Task.isCancelled else { break }
                self?.refreshNow()
            }
        }
    }

    private func observeStoreChanges() {
        if let storeChangedObserver {
            NotificationCenter.default.removeObserver(storeChangedObserver)
        }
        storeChangedObserver = NotificationCenter.default.addObserver(
            forName: .EKEventStoreChanged,
            object: eventStore,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.refreshNow()
            }
        }
    }
}
