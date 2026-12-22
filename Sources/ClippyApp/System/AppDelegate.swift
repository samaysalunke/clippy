import AppKit
import ClippyCore

@MainActor
public final class AppDelegate: NSObject, NSApplicationDelegate {
    private var coordinator: WindowCoordinator?
    private var menuBarController: MenuBarController?

    public func applicationDidFinishLaunching(_ notification: Notification) {
        if forwardToExistingInstanceIfRunning() {
            NSApp.terminate(nil)
            return
        }

        NSApp.setActivationPolicy(.accessory)
        installStandardEditMenu()

        let store = TodoStore()
        let reminderStore = ReminderStore()
        let dailyStats = DailyStatsStore()
        let customAvatarStore = CustomAvatarStore()
        let preferences = AppPreferences()
        let launchAtLogin = LaunchAtLoginManager()
        let hotKeyManager = HotKeyManager()
        let updateManager = UpdateManager(preferences: preferences)
        let focusTimer = FocusTimerEngine()
        let calendarWhispers = CalendarWhisperManager(preferences: preferences)
        let notifications = NotificationManager(preferences: preferences)
        let aiClient = AIClient(preferences: preferences)

        let coordinator = WindowCoordinator(
            store: store,
            reminderStore: reminderStore,
            dailyStats: dailyStats,
            customAvatarStore: customAvatarStore,
            preferences: preferences,
            launchAtLogin: launchAtLogin,
            hotKeyManager: hotKeyManager,
            updateManager: updateManager,
            focusTimer: focusTimer,
            calendarWhispers: calendarWhispers,
            notifications: notifications,
            aiClient: aiClient
        )
        let menuBar = MenuBarController(coordinator: coordinator)
        coordinator.onStatusBarNeedsRefresh = { [weak menuBar] in
            menuBar?.refreshButtonAppearance()
        }
        updateManager.onUpdateStateChanged = { [weak coordinator] in
            coordinator?.scheduleOverlaySizeSync()
            coordinator?.onStatusBarNeedsRefresh?()
        }

        self.coordinator = coordinator
        self.menuBarController = menuBar
        coordinator.start()
    }

    public func applicationWillTerminate(_ notification: Notification) {
        coordinator?.teardown()
    }

    /// Prevents duplicate instances when launched from Finder/Spotlight; wakes the running instance instead.
    private func forwardToExistingInstanceIfRunning() -> Bool {
        guard let bundleID = Bundle.main.bundleIdentifier, !bundleID.isEmpty else {
            return false
        }
        let currentPID = ProcessInfo.processInfo.processIdentifier
        let duplicates = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
            .filter { $0.processIdentifier != currentPID }
        guard !duplicates.isEmpty else { return false }

        DistributedNotificationCenter.default().postNotificationName(
            WindowCoordinator.summonNotificationName,
            object: nil,
            userInfo: nil,
            deliverImmediately: true
        )
        return true
    }

    /// Installs an invisible Edit menu so ⌘C, ⌘V, ⌘X, ⌘A, ⌘Z work natively inside NSTextView / TextField
    /// even when running as an LSUIElement / .accessory SwiftPM executable.
    private func installStandardEditMenu() {
        let mainMenu = NSMenu()

        let appMenuItem = NSMenuItem()
        mainMenu.addItem(appMenuItem)
        let appSubmenu = NSMenu(title: "Clippy")
        appSubmenu.addItem(
            withTitle: "Quit Clippy",
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        )
        appMenuItem.submenu = appSubmenu

        let editMenuItem = NSMenuItem()
        mainMenu.addItem(editMenuItem)
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        let redo = editMenu.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu

        NSApp.mainMenu = mainMenu
    }
}
