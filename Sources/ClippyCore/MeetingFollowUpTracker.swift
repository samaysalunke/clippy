import Foundation

/// Notices when a meeting ends so Clippy can ask about follow-ups, once per meeting.
public struct MeetingFollowUpTracker: Sendable {
    /// After this long the question has gone stale, for example when the Mac was asleep.
    private static let expiry: TimeInterval = 60 * 60

    private var ongoing: [String: UpcomingMeeting] = [:]
    private var pending: [UpcomingMeeting] = []
    private var ignoredIDs: Set<String> = []

    public init() {}

    public var isInMeeting: Bool { !ongoing.isEmpty }

    public mutating func ignore(_ meetingID: String) {
        ignoredIDs.insert(meetingID)
        pending.removeAll { $0.id == meetingID }
    }

    public mutating func reset() {
        self = MeetingFollowUpTracker()
    }

    public mutating func observe(_ meetings: [UpcomingMeeting], at now: Date) {
        let current = meetings.filter { $0.involvesOthers && $0.startDate <= now && $0.endDate > now }
        let currentIDs = Set(current.map(\.id))
        // A meeting that vanished before its end was cancelled or moved, so there's nothing to ask about.
        let ended = ongoing.values
            .filter { !currentIDs.contains($0.id) && $0.endDate <= now && !ignoredIDs.contains($0.id) }
            .sorted { $0.endDate < $1.endDate }
        pending.append(contentsOf: ended)
        pending.removeAll { now.timeIntervalSince($0.endDate) > Self.expiry }
        ongoing = Dictionary(current.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    /// The next meeting to ask about. Back-to-back meetings wait until there's a gap.
    public mutating func nextPrompt(canPrompt: Bool) -> UpcomingMeeting? {
        guard canPrompt, !isInMeeting, !pending.isEmpty else { return nil }
        return pending.removeFirst()
    }
}
