import AppKit
import ClippyCore
import EventKit
import Foundation
import Observation

@MainActor
@Observable
public final class CalendarWhisperManager {
    public private(set) var nextMeeting: UpcomingMeeting?
    public private(set) var nextMeeting24h: UpcomingMeeting?
    public private(set) var calendarCount: Int = 0
    public private(set) var statusMessage: String?
    public private(set) var isAuthorized: Bool = false

    public var onMeetingWhisper: (@MainActor (UpcomingMeeting) -> Void)?

    private var eventStore = EKEventStore()
    private let preferences: AppPreferences
    private var pollTask: Task<Void, Never>?
    private var storeChangedObserver: NSObjectProtocol?
    private var whisperedEventKeys: Set<String> = []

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

    public func stop() {
        pollTask?.cancel()
        pollTask = nil
        if let storeChangedObserver {
            NotificationCenter.default.removeObserver(storeChangedObserver)
            self.storeChangedObserver = nil
        }
        nextMeeting = nil
        nextMeeting24h = nil
        calendarCount = 0
    }

    public func refreshNow() {
        refreshAuthorizationState()
        guard preferences.calendarWhispersEnabled, isAuthorized else {
            nextMeeting = nil
            nextMeeting24h = nil
            return
        }

        eventStore.refreshSourcesIfNecessary()
        let calendars = eventStore.calendars(for: .event)
        calendarCount = calendars.count

        let now = Date()
        let windowEnd = now.addingTimeInterval(24 * 60 * 60) // Look ahead 24 hours for diagnostics
        let predicate = eventStore.predicateForEvents(
            withStart: now.addingTimeInterval(-120),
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
                return event.endDate > now && event.startDate >= now.addingTimeInterval(-120)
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

        let mapped: [UpcomingMeeting] = upcomingEvents.map { event in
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
                calendarTitle: event.calendar?.title
            )
        }

        nextMeeting24h = mapped.first

        // Surface in main overlay if within 30 minutes
        if let soon = mapped.first(where: { $0.startDate.timeIntervalSince(now) <= 30 * 60 }) {
            nextMeeting = soon
        } else {
            nextMeeting = nil
        }

        // Check ALL events inside the whisper window (not just events.first!) so overlapping blocks never hide a real meeting
        let leadSeconds = TimeInterval(preferences.calendarLeadMinutes * 60)
        for meeting in mapped {
            let secondsUntil = meeting.startDate.timeIntervalSince(now)
            if secondsUntil <= leadSeconds && secondsUntil >= -120 && !whisperedEventKeys.contains(meeting.id) {
                whisperedEventKeys.insert(meeting.id)
                onMeetingWhisper?(meeting)
                break
            }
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

    public func promptOrOpenSystemSettings() {
        let status = EKEventStore.authorizationStatus(for: .event)
        switch status {
        case .notDetermined:
            Task { @MainActor [weak self] in
                await self?.requestAccessAndStart()
            }
        case .fullAccess:
            eventStore = EKEventStore()
            isAuthorized = true
            statusMessage = nil
            startPolling()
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
                try? await Task.sleep(for: .seconds(25))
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
