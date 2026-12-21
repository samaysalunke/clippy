import ClippyCore
import Foundation
import Observation

@MainActor
@Observable
public final class FocusTimerEngine {
    public private(set) var snapshot: FocusTimerSnapshot?
    public var onTick: (@MainActor () -> Void)?
    public var onCompleted: (@MainActor (_ label: String, _ duration: TimeInterval) -> Void)?

    private var endDate: Date?
    private var pausedRemaining: TimeInterval?
    private var totalDuration: TimeInterval = 0
    private var currentLabel: String = "Focus"
    private var tickTask: Task<Void, Never>?

    public init() {}

    public var isActive: Bool {
        snapshot?.isActive == true
    }

    public var isRunning: Bool {
        snapshot?.isRunning == true
    }

    public func start(duration: TimeInterval, label: String = "Focus") {
        let clamped = max(10, duration)
        let cleanLabel = label.trimmingCharacters(in: .whitespacesAndNewlines)
        currentLabel = cleanLabel.isEmpty ? "Focus" : cleanLabel
        totalDuration = clamped
        pausedRemaining = nil
        endDate = Date().addingTimeInterval(clamped)

        updateSnapshot()
        startLoop()
    }

    public func pause() {
        guard let endDate else { return }
        let rem = max(0, endDate.timeIntervalSinceNow)
        self.endDate = nil
        self.pausedRemaining = rem
        tickTask?.cancel()
        tickTask = nil
        snapshot = FocusTimerSnapshot(
            label: currentLabel,
            totalDuration: totalDuration,
            remaining: rem,
            isRunning: false,
            isPaused: true
        )
        onTick?()
    }

    public func resume() {
        guard let pausedRemaining else { return }
        self.pausedRemaining = nil
        self.endDate = Date().addingTimeInterval(max(1, pausedRemaining))
        updateSnapshot()
        startLoop()
    }

    public func togglePause() {
        if isRunning {
            pause()
        } else if snapshot?.isPaused == true {
            resume()
        }
    }

    public func addMinutes(_ minutes: Int) {
        let delta = TimeInterval(minutes * 60)
        guard delta > 0 else { return }

        if let endDate {
            self.endDate = endDate.addingTimeInterval(delta)
            totalDuration += delta
            updateSnapshot()
        } else if let pausedRemaining {
            self.pausedRemaining = pausedRemaining + delta
            totalDuration += delta
            snapshot = FocusTimerSnapshot(
                label: currentLabel,
                totalDuration: totalDuration,
                remaining: pausedRemaining + delta,
                isRunning: false,
                isPaused: true
            )
            onTick?()
        } else {
            start(duration: delta, label: "Focus")
        }
    }

    public func stop() {
        tickTask?.cancel()
        tickTask = nil
        endDate = nil
        pausedRemaining = nil
        snapshot = nil
        onTick?()
    }

    private func startLoop() {
        tickTask?.cancel()
        tickTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(500))
                guard !Task.isCancelled, let self else { break }
                self.updateSnapshot()
            }
        }
    }

    private func updateSnapshot() {
        guard let endDate else { return }
        let remaining = endDate.timeIntervalSinceNow
        if remaining <= 0 {
            let finishedLabel = currentLabel
            let finishedDuration = totalDuration
            stop()
            onCompleted?(finishedLabel, finishedDuration)
            return
        }

        snapshot = FocusTimerSnapshot(
            label: currentLabel,
            totalDuration: totalDuration,
            remaining: remaining,
            isRunning: true,
            isPaused: false
        )
        onTick?()
    }
}
