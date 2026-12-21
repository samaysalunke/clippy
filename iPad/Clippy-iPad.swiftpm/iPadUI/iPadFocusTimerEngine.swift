import Foundation
import Observation

@MainActor
@Observable
final class iPadFocusTimerEngine {
    private(set) var snapshot: FocusTimerSnapshot?
    var onTick: (@MainActor () -> Void)?
    var onCompleted: (@MainActor (_ label: String, _ duration: TimeInterval) -> Void)?

    private let notificationHelper: iPadNotificationHelper?
    private var endDate: Date?
    private var pausedRemaining: TimeInterval?
    private var totalDuration: TimeInterval = 0
    private var currentLabel: String = "Focus"
    private var tickTask: Task<Void, Never>?

    init(notificationHelper: iPadNotificationHelper? = nil) {
        self.notificationHelper = notificationHelper
    }

    var isActive: Bool {
        snapshot?.isActive == true
    }

    var isRunning: Bool {
        snapshot?.isRunning == true
    }

    var isPaused: Bool {
        snapshot?.isPaused == true
    }

    var remainingFraction: Double {
        snapshot?.remainingFraction ?? 0
    }

    func start(duration: TimeInterval, label: String = "Focus") {
        let clamped = max(10, duration)
        let cleanLabel = label.trimmingCharacters(in: .whitespacesAndNewlines)
        currentLabel = cleanLabel.isEmpty ? "Focus" : cleanLabel
        totalDuration = clamped
        pausedRemaining = nil
        endDate = Date().addingTimeInterval(clamped)

        notificationHelper?.scheduleTimerNotification(duration: clamped, label: currentLabel)
        updateSnapshot()
        startLoop()
    }

    func pause() {
        guard let endDate else { return }
        let remaining = max(0, endDate.timeIntervalSinceNow)
        self.endDate = nil
        self.pausedRemaining = remaining
        tickTask?.cancel()
        tickTask = nil
        notificationHelper?.cancelTimerNotification()

        snapshot = FocusTimerSnapshot(
            label: currentLabel,
            totalDuration: totalDuration,
            remaining: remaining,
            isRunning: false,
            isPaused: true
        )
        onTick?()
    }

    func resume() {
        guard let pausedRemaining else { return }
        let remaining = max(1, pausedRemaining)
        self.pausedRemaining = nil
        self.endDate = Date().addingTimeInterval(remaining)

        notificationHelper?.scheduleTimerNotification(duration: remaining, label: currentLabel)
        updateSnapshot()
        startLoop()
    }

    func togglePause() {
        if isRunning {
            pause()
        } else if snapshot?.isPaused == true {
            resume()
        }
    }

    func addMinutes(_ minutes: Int) {
        let delta = TimeInterval(minutes * 60)
        guard delta > 0 else { return }

        if let endDate {
            let newEnd = endDate.addingTimeInterval(delta)
            self.endDate = newEnd
            totalDuration += delta
            let remaining = max(1, newEnd.timeIntervalSinceNow)
            notificationHelper?.scheduleTimerNotification(duration: remaining, label: currentLabel)
            updateSnapshot()
        } else if let pausedRemaining {
            let updatedRemaining = pausedRemaining + delta
            self.pausedRemaining = updatedRemaining
            totalDuration += delta
            snapshot = FocusTimerSnapshot(
                label: currentLabel,
                totalDuration: totalDuration,
                remaining: updatedRemaining,
                isRunning: false,
                isPaused: true
            )
            onTick?()
        } else {
            start(duration: delta, label: "Focus")
        }
    }

    func stop() {
        tickTask?.cancel()
        tickTask = nil
        endDate = nil
        pausedRemaining = nil
        snapshot = nil
        notificationHelper?.cancelTimerNotification()
        onTick?()
    }

    /// Re-evaluates end-time math immediately (useful when returning from background or Slide Over).
    func refresh() {
        guard endDate != nil else { return }
        updateSnapshot()
        if endDate != nil && tickTask == nil {
            startLoop()
        }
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
