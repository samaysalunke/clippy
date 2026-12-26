import Foundation

/// Decides when to gently ask about the task someone said they're doing now.
/// Only time spent at the computer and outside timers and meetings counts.
public struct NowTaskClock: Sendable {
    public static let defaultInterval: TimeInterval = 45 * 60
    /// Longer gaps mean the Mac was asleep, so they count for at most this much.
    private static let longestTick: TimeInterval = 90

    public private(set) var activeSeconds: TimeInterval = 0
    private var lastTick: Date?
    private let interval: TimeInterval

    public init(interval: TimeInterval = NowTaskClock.defaultInterval) {
        self.interval = interval
    }

    public mutating func restart() {
        activeSeconds = 0
        lastTick = nil
    }

    /// Returns true when it's time to check in. The clock then starts over.
    /// If it's time but `canPrompt` is false, the check-in waits for a later tick.
    public mutating func tick(at now: Date, isPaused: Bool, canPrompt: Bool) -> Bool {
        defer { lastTick = now }
        if !isPaused, let lastTick {
            activeSeconds += min(max(0, now.timeIntervalSince(lastTick)), Self.longestTick)
        }
        guard activeSeconds >= interval, !isPaused, canPrompt else { return false }
        activeSeconds = 0
        return true
    }
}
