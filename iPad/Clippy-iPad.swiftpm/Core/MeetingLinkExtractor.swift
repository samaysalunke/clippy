import Foundation

public struct UpcomingMeeting: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let startDate: Date
    public let endDate: Date
    public let joinURL: URL?
    public let calendarTitle: String?
    public let hasOtherAttendees: Bool
    /// False for events marked as free in the calendar.
    public let blocksTime: Bool

    public init(
        id: String,
        title: String,
        startDate: Date,
        endDate: Date,
        joinURL: URL?,
        calendarTitle: String? = nil,
        hasOtherAttendees: Bool = false,
        blocksTime: Bool = true
    ) {
        self.id = id
        self.title = title
        self.startDate = startDate
        self.endDate = endDate
        self.joinURL = joinURL
        self.calendarTitle = calendarTitle
        self.hasOtherAttendees = hasOtherAttendees
        self.blocksTime = blocksTime
    }

    /// Tells a call or shared event apart from a private block such as "Lunch".
    public var involvesOthers: Bool { joinURL != nil || hasOtherAttendees }

    public func relativeStartLabel(from now: Date = Date()) -> String {
        let delta = startDate.timeIntervalSince(now)
        if delta <= 30 {
            return "starting now"
        }
        let mins = max(1, Int(ceil(delta / 60.0)))
        return "in \(mins)m"
    }

    public func overlaySubtitle(from now: Date = Date()) -> String {
        let delta = startDate.timeIntervalSince(now)
        if delta <= 0 {
            return "Happening now"
        }
        if delta <= 30 {
            return "Starting now"
        }
        return "Starts \(relativeStartLabel(from: now))"
    }

    public func stageSubtitle(for stage: MeetingWhisperStage, from now: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        formatter.dateStyle = .none
        let clock = formatter.string(from: startDate)
        let delta = startDate.timeIntervalSince(now)

        switch stage {
        case .headsUp30m:
            return "Heads-up · \(relativeStartLabel(from: now)) · \(clock)"
        case .soon5m:
            if delta <= 30 {
                return "Starting now · \(clock)"
            }
            return "Starts \(relativeStartLabel(from: now)) · \(clock)"
        case .startingNow:
            if delta < -15 {
                return "Happening now · \(clock)"
            }
            return "Starting now · \(clock)"
        }
    }
}

public enum MeetingLinkExtractor {
    private static let priorityHosts: [String] = [
        "meet.google.com",
        "zoom.us",
        "teams.microsoft.com",
        "teams.live.com",
        "webex.com",
        "app.slack.com",
        "whereby.com",
        "meet.jit.si",
        "facetime.apple.com",
        "cal.com",
        "around.co",
        "huddle"
    ]

    /// Finds the highest-priority video meeting link across event URL, location, and notes.
    public static func extractJoinURL(
        eventURL: URL?,
        location: String?,
        notes: String?
    ) -> URL? {
        var candidates: [URL] = []
        if let eventURL, isWebURL(eventURL) {
            candidates.append(eventURL)
        }

        for source in [location, notes].compactMap({ $0 }) {
            candidates.append(contentsOf: findURLs(in: source))
        }

        // First pass: known video-conferencing domains
        for url in candidates {
            let host = (url.host ?? "").lowercased()
            if priorityHosts.contains(where: { host.contains($0) }) {
                return url
            }
        }

        // Second pass: explicit eventURL if it's an https link
        if let eventURL, isWebURL(eventURL) {
            return eventURL
        }

        return nil
    }

    private static func isWebURL(_ url: URL) -> Bool {
        let scheme = (url.scheme ?? "").lowercased()
        return scheme == "https" || scheme == "http"
    }

    private static func findURLs(in text: String) -> [URL] {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else {
            return []
        }
        let range = NSRange(text.startIndex..., in: text)
        return detector.matches(in: text, options: [], range: range)
            .compactMap(\.url)
            .filter { isWebURL($0) }
    }
}
