import ClippyCore
import EventKit
import Foundation
import Observation

@MainActor
@Observable
public final class CalendarWhisperManager {
    public private(set) var nextMeeting: UpcomingMeeting?
    public private(set) var statusMessage: String?
    public private(set) var isAuthorized: Bool = false

    public var onMeetingWhisper: (@MainActor (UpcomingMeeting) -> Void)?

    private let eventStore = EKEventStore()
    private let preferences: AppPreferences
    private var pollTask: Task<Void, Never>?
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
        nextMeeting = nil
    }

    public func refreshNow() {
        guard preferences.calendarWhispersEnabled, isAuthorized else {
            nextMeeting = nil
            return
        }

        let now = Date()
        let windowEnd = now.addingTimeInterval(60 * 60) // Look ahead 60 minutes
        let predicate = eventStore.predicateForEvents(withStart: now.addingTimeInterval(-60), end: windowEnd, calendars: nil)
        let events = eventStore.events(matching: predicate)
            .filter { event in
                guard !event.isAllDay else { return false }
                guard event.status != .canceled else { return false }
                // Skip events the user explicitly declined
                if let attendees = event.attendees,
                   attendees.contains(where: { $0.isCurrentUser && $0.participantStatus == .declined }) {
                    return false
                }
                return event.endDate > now && event.startDate >= now.addingTimeInterval(-60)
            }
            .sorted { $0.startDate < $1.startDate }

        guard let soonest = events.first else {
            nextMeeting = nil
            return
        }

        let joinURL = MeetingLinkExtractor.extractJoinURL(
            eventURL: soonest.url,
            location: soonest.location,
            notes: soonest.notes
        )
        let eventKey = "\(soonest.eventIdentifier ?? soonest.title ?? "evt")-\(Int(soonest.startDate.timeIntervalSince1970))"
        let meeting = UpcomingMeeting(
            id: eventKey,
            title: soonest.title?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
                ? soonest.title!
                : "Upcoming Meeting",
            startDate: soonest.startDate,
            endDate: soonest.endDate,
            joinURL: joinURL,
            calendarTitle: soonest.calendar?.title
        )

        // Surface in overlay if within 30 minutes
        let secondsUntil = meeting.startDate.timeIntervalSince(now)
        if secondsUntil <= 30 * 60 {
            nextMeeting = meeting
        } else {
            nextMeeting = nil
        }

        // Fire one-time whisper bubble when within leadMinutes (default 3m)
        let leadSeconds = TimeInterval(preferences.calendarLeadMinutes * 60)
        if secondsUntil <= leadSeconds && secondsUntil >= -45 && !whisperedEventKeys.contains(eventKey) {
            whisperedEventKeys.insert(eventKey)
            onMeetingWhisper?(meeting)
        }
    }

    private func refreshAuthorizationState() {
        isAuthorized = (EKEventStore.authorizationStatus(for: .event) == .fullAccess)
    }

    private func requestAccessAndStart() async {
        let status = EKEventStore.authorizationStatus(for: .event)
        switch status {
        case .fullAccess:
            isAuthorized = true
            statusMessage = nil
            startPolling()

        case .notDetermined:
            do {
                let granted = try await eventStore.requestFullAccessToEvents()
                isAuthorized = granted
                if granted {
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
        refreshNow()
        pollTask?.cancel()
        pollTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(40))
                guard !Task.isCancelled else { break }
                self?.refreshNow()
            }
        }
    }
}
