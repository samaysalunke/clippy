import Foundation
import UserNotifications

@MainActor
final class iPadNotificationHelper {
    private static let timerNotificationID = "clippy.ipad.focusTimer"

    private let preferences: AppPreferences?
    private var didRequestPermission = false
    private var timerGeneration = 0
    private var reminderGenerations: [UUID: Int] = [:]

    init(preferences: AppPreferences? = nil) {
        self.preferences = preferences
    }

    func scheduleTimerNotification(duration: TimeInterval, label: String) {
        timerGeneration += 1
        let generation = timerGeneration
        let safeDuration = max(1, duration)
        let cleanLabel = label.trimmingCharacters(in: .whitespacesAndNewlines)
        let titleText = cleanLabel.isEmpty ? "Focus finished!" : "\(cleanLabel) finished!"
        let bodyText = "\(FocusTimerSnapshot.formatDurationShort(safeDuration)) focus session complete."
        let useSound = preferences?.soundEffectsEnabled ?? true
        let fireDate = Date().addingTimeInterval(safeDuration)

        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.timerNotificationID])

        Task { @MainActor [weak self] in
            guard let self else { return }
            await self.requestPermissionIfNeeded()
            guard self.timerGeneration == generation else { return }

            let remaining = fireDate.timeIntervalSinceNow
            guard remaining > 0.5 else { return }

            let content = UNMutableNotificationContent()
            content.title = titleText
            content.body = bodyText
            if useSound {
                content.sound = .default
            }

            let trigger = UNTimeIntervalNotificationTrigger(
                timeInterval: max(1, remaining),
                repeats: false
            )
            let request = UNNotificationRequest(
                identifier: Self.timerNotificationID,
                content: content,
                trigger: trigger
            )
            try? await center.add(request)
        }
    }

    func cancelTimerNotification() {
        timerGeneration += 1
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.timerNotificationID])
    }

    func scheduleReminderNotification(item: ReminderItem) {
        let initialInterval = item.fireDate.timeIntervalSinceNow
        guard initialInterval > 0.5 else { return }

        let nextGeneration = (reminderGenerations[item.id] ?? 0) + 1
        reminderGenerations[item.id] = nextGeneration

        let identifier = Self.reminderNotificationID(for: item.id)
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [identifier])

        let reminderText = item.text
        let fireDate = item.fireDate
        let useSound = preferences?.soundEffectsEnabled ?? true

        Task { @MainActor [weak self] in
            guard let self else { return }
            await self.requestPermissionIfNeeded()
            guard self.reminderGenerations[item.id] == nextGeneration else { return }

            let remaining = fireDate.timeIntervalSinceNow
            guard remaining > 0.5 else { return }

            let content = UNMutableNotificationContent()
            content.title = "Clippy Reminder"
            content.body = reminderText
            if useSound {
                content.sound = .default
            }

            let trigger = UNTimeIntervalNotificationTrigger(
                timeInterval: max(1, remaining),
                repeats: false
            )
            let request = UNNotificationRequest(
                identifier: identifier,
                content: content,
                trigger: trigger
            )
            try? await center.add(request)
        }
    }

    func cancelReminderNotification(id: UUID) {
        reminderGenerations[id] = (reminderGenerations[id] ?? 0) + 1
        let identifier = Self.reminderNotificationID(for: id)
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
    }

    private func requestPermissionIfNeeded() async {
        guard !didRequestPermission else { return }
        didRequestPermission = true
        let center = UNUserNotificationCenter.current()
        _ = try? await center.requestAuthorization(options: [.alert, .sound])
    }

    private static func reminderNotificationID(for id: UUID) -> String {
        "clippy.ipad.reminder.\(id.uuidString)"
    }
}
