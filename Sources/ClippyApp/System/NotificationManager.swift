import AppKit
import ClippyCore
import Foundation
import UserNotifications

public enum ClippyChime {
    case timerComplete
    case reminderDue
    case meetingWhisper
    case meetingStarting
    case dailyWrapUp
}

@MainActor
public final class NotificationManager {
    private let preferences: AppPreferences
    private let isBundledApp: Bool
    private var didRequestPermission = false

    public init(preferences: AppPreferences) {
        self.preferences = preferences
        self.isBundledApp = Bundle.main.bundleURL.pathExtension.lowercased() == "app"
            && Bundle.main.bundleIdentifier != nil
    }

    public func playChime(_ kind: ClippyChime) {
        guard preferences.soundEffectsEnabled else { return }
        let name: NSSound.Name
        switch kind {
        case .timerComplete:
            name = NSSound.Name("Glass")
        case .reminderDue:
            name = NSSound.Name("Pop")
        case .meetingWhisper:
            name = NSSound.Name("Tink")
        case .meetingStarting:
            name = NSSound.Name("Glass")
        case .dailyWrapUp:
            name = NSSound.Name("Tink")
        }
        NSSound(named: name)?.play()
    }

    public func postSystemNotification(title: String, body: String) {
        guard isBundledApp else { return }

        Task { @MainActor [weak self] in
            guard let self else { return }
            let center = UNUserNotificationCenter.current()
            if !self.didRequestPermission {
                self.didRequestPermission = true
                _ = try? await center.requestAuthorization(options: [.alert, .sound])
            }

            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            if self.preferences.soundEffectsEnabled {
                content.sound = .default
            }

            let request = UNNotificationRequest(
                identifier: "clippy-\(UUID().uuidString)",
                content: content,
                trigger: nil
            )
            try? await center.add(request)
        }
    }
}
