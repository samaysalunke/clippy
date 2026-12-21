import Foundation
import Observation
import ServiceManagement

@MainActor
@Observable
public final class LaunchAtLoginManager {
    public private(set) var isEnabled: Bool = false
    public private(set) var isSupportedInCurrentRun: Bool = false
    public private(set) var statusMessage: String?

    public init() {
        isSupportedInCurrentRun = Bundle.main.bundleURL.pathExtension.lowercased() == "app"
        refresh()
    }

    public func refresh() {
        guard isSupportedInCurrentRun else {
            isEnabled = false
            return
        }

        switch SMAppService.mainApp.status {
        case .enabled:
            isEnabled = true
            statusMessage = nil
        case .requiresApproval:
            isEnabled = true
            statusMessage = "Approve Clippy in System Settings → General → Login Items."
        case .notRegistered, .notFound:
            isEnabled = false
            statusMessage = nil
        @unknown default:
            isEnabled = false
        }
    }

    public func setEnabled(_ enabled: Bool) {
        guard isSupportedInCurrentRun else {
            isEnabled = false
            statusMessage = "Launch Clippy.app (from Applications) to enable Launch at Login."
            return
        }

        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            statusMessage = nil
            refresh()
        } catch {
            statusMessage = "Could not update Login Item: \(error.localizedDescription)"
            refresh()
        }
    }
}
