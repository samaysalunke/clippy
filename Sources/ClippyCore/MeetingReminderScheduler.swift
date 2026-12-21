import Foundation

public enum MeetingWhisperStage: Int, CaseIterable, Codable, Comparable, Identifiable, Sendable {
    case headsUp30m = 30
    case soon5m = 5
    case startingNow = 0

    public static let defaultStages: [MeetingWhisperStage] = [.headsUp30m, .soon5m, .startingNow]

    public var id: Int { rawValue }
    public var leadMinutes: Int { rawValue }

    public var chipLabel: String {
        switch self {
        case .headsUp30m: return "30m"
        case .soon5m: return "5m"
        case .startingNow: return "At start"
        }
    }

    /// Chronological order: 30m heads-up -> 5m reminder -> starting now.
    public static func < (lhs: MeetingWhisperStage, rhs: MeetingWhisperStage) -> Bool {
        lhs.rawValue > rhs.rawValue
    }

    public static func summaryLabel(for stages: [MeetingWhisperStage]) -> String {
        let ordered = Array(Set(stages)).sorted()
        guard !ordered.isEmpty else { return "before meetings" }
        let labels = ordered.map { stage -> String in
            switch stage {
            case .headsUp30m: return "30m before"
            case .soon5m: return "5m before"
            case .startingNow: return "at start"
            }
        }
        if labels.count == 1 {
            return labels[0]
        }
        if labels.count == 2 {
            return "\(labels[0]) & \(labels[1])"
        }
        return "\(labels.dropLast().joined(separator: ", ")) & \(labels.last!)"
    }
}

public struct MeetingWhisperTrigger: Equatable, Sendable {
    public let meeting: UpcomingMeeting
    public let stage: MeetingWhisperStage

    public init(meeting: UpcomingMeeting, stage: MeetingWhisperStage) {
        self.meeting = meeting
        self.stage = stage
    }
}

/// Tracks multi-stage meeting reminders (`30m` -> `5m` -> `At start`) with catch-up suppression,
/// anti-double-buzz spacing, and per-event muting (for joined or dismissed meetings).
public struct MeetingReminderTracker: Sendable {
    public private(set) var firedStageKeys: Set<String> = []
    public private(set) var mutedEventIDs: Set<String> = []

    /// Tolerance window ahead of a stage threshold so periodic polling fires crisply on time.
    private let earlyTolerance: TimeInterval = 30
    /// Grace window after event start during which `.startingNow` can still alert.
    private let lateGrace: TimeInterval = 120

    public init() {}

    public mutating func muteEvent(_ eventID: String) {
        mutedEventIDs.insert(eventID)
    }

    public mutating func reset() {
        firedStageKeys.removeAll()
        mutedEventIDs.removeAll()
    }

    /// Drops stale tracking entries once storage grows large while keeping all currently active meetings.
    public mutating func pruneIfNeeded(keeping activeMeetingIDs: Set<String>, threshold: Int = 120) {
        guard firedStageKeys.count > threshold || mutedEventIDs.count > threshold else { return }
        mutedEventIDs = mutedEventIDs.intersection(activeMeetingIDs)
        firedStageKeys = firedStageKeys.filter { key in
            guard let hashIndex = key.lastIndex(of: "#") else { return false }
            let eventID = String(key[..<hashIndex])
            return activeMeetingIDs.contains(eventID)
        }
    }

    /// Evaluates upcoming meetings and returns at most one due `(meeting, stage)` trigger per poll tick.
    public mutating func nextTrigger(
        for meetings: [UpcomingMeeting],
        enabledStages: Set<MeetingWhisperStage>,
        at now: Date
    ) -> MeetingWhisperTrigger? {
        let sortedStages = enabledStages.sorted() // chronological: 30m -> 5m -> 0m
        guard !sortedStages.isEmpty else { return nil }

        for meeting in meetings {
            guard !mutedEventIDs.contains(meeting.id) else { continue }
            guard meeting.endDate > now else { continue }

            let secondsUntil = meeting.startDate.timeIntervalSince(now)
            guard secondsUntil >= -lateGrace else { continue }

            // Find all enabled stages whose threshold has been crossed.
            let reachedStages = sortedStages.filter { stage in
                secondsUntil <= TimeInterval(stage.leadMinutes * 60) + earlyTolerance
            }
            // Pick the most urgent reached stage so late wakeups / freshly created short-lead invites
            // never retroactively spam earlier skipped stages.
            guard let candidate = reachedStages.last else { continue }

            let key = stageKey(meetingID: meeting.id, stage: candidate)
            guard !firedStageKeys.contains(key) else { continue }

            // Anti-double-buzz: if a more urgent enabled stage is right around the corner,
            // skip the earlier stage and let the upcoming stage fire cleanly on cue.
            if let candidateIndex = sortedStages.firstIndex(of: candidate),
               candidateIndex + 1 < sortedStages.count {
                let nextStage = sortedStages[candidateIndex + 1]
                let minBuffer: TimeInterval = (nextStage == .startingNow) ? 90 : 180
                if secondsUntil <= TimeInterval(nextStage.leadMinutes * 60) + minBuffer {
                    markHandledThrough(candidate, for: meeting.id, in: sortedStages)
                    continue
                }
            }

            markHandledThrough(candidate, for: meeting.id, in: sortedStages)
            return MeetingWhisperTrigger(meeting: meeting, stage: candidate)
        }

        return nil
    }

    private mutating func markHandledThrough(
        _ stage: MeetingWhisperStage,
        for meetingID: String,
        in sortedStages: [MeetingWhisperStage]
    ) {
        for s in sortedStages where s <= stage {
            firedStageKeys.insert(stageKey(meetingID: meetingID, stage: s))
        }
    }

    private func stageKey(meetingID: String, stage: MeetingWhisperStage) -> String {
        "\(meetingID)#\(stage.rawValue)"
    }
}
