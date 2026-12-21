import Foundation

public struct UpcomingMeeting: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let startDate: Date
    public let endDate: Date
    public let joinURL: URL?
    public let calendarTitle: String?

    public init(
        id: String,
        title: String,
        startDate: Date,
        endDate: Date,
        joinURL: URL?,
        calendarTitle: String? = nil
    ) {
        self.id = id
        self.title = title
        self.startDate = startDate
        self.endDate = endDate
        self.joinURL = joinURL
        self.calendarTitle = calendarTitle
    }

    public func relativeStartLabel(from now: Date = Date()) -> String {
        let delta = startDate.timeIntervalSince(now)
        if delta <= 30 {
            return "starting now"
        }
        let mins = max(1, Int(ceil(delta / 60.0)))
        return "in \(mins)m"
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
