import Foundation

public struct FocusTimerSnapshot: Equatable, Sendable {
    public let label: String
    public let totalDuration: TimeInterval
    public let remaining: TimeInterval
    public let isRunning: Bool
    public let isPaused: Bool

    public init(
        label: String,
        totalDuration: TimeInterval,
        remaining: TimeInterval,
        isRunning: Bool,
        isPaused: Bool
    ) {
        self.label = label
        self.totalDuration = max(1, totalDuration)
        self.remaining = max(0, remaining)
        self.isRunning = isRunning
        self.isPaused = isPaused
    }

    public var isActive: Bool {
        isRunning || isPaused
    }

    /// Fraction remaining from 1.0 (fresh) down to 0.0 (finished).
    public var remainingFraction: Double {
        guard totalDuration > 0 else { return 0 }
        return min(max(remaining / totalDuration, 0), 1)
    }

    /// Fraction elapsed from 0.0 to 1.0.
    public var elapsedFraction: Double {
        1.0 - remainingFraction
    }

    public var formattedRemaining: String {
        Self.formatClock(seconds: remaining)
    }

    public var compactBadgeText: String {
        let ceilSeconds = Int(ceil(remaining))
        if ceilSeconds >= 3600 {
            let h = ceilSeconds / 3600
            let m = (ceilSeconds % 3600) / 60
            return m > 0 ? "\(h)h\(m)m" : "\(h)h"
        } else if ceilSeconds >= 60 {
            return "\(ceilSeconds / 60)m"
        } else {
            return "\(max(0, ceilSeconds))s"
        }
    }

    public static func formatClock(seconds: TimeInterval) -> String {
        let total = max(0, Int(ceil(seconds)))
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, s)
        }
        return String(format: "%02d:%02d", m, s)
    }

    public static func formatDurationShort(_ seconds: TimeInterval) -> String {
        let total = max(1, Int(round(seconds)))
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        if h > 0 && m > 0 { return "\(h)h \(m)m" }
        if h > 0 { return "\(h)h" }
        if m > 0 && s == 0 { return "\(m)m" }
        if m > 0 { return "\(m)m \(s)s" }
        return "\(s)s"
    }
}
