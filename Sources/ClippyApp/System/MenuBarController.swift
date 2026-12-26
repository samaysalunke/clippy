import AppKit
import ClippyCore

@MainActor
public final class MenuBarController: NSObject, NSMenuDelegate {
    private let statusItem: NSStatusItem
    private let menu = NSMenu()
    private unowned let coordinator: WindowCoordinator

    public init(coordinator: WindowCoordinator) {
        self.coordinator = coordinator
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()

        menu.delegate = self
        statusItem.menu = menu
        configureButton()
        refreshButtonAppearance()
    }

    public func refreshButtonAppearance() {
        guard let button = statusItem.button else { return }
        if let timer = coordinator.focusTimer.snapshot, timer.isActive {
            let prefix = timer.isPaused ? " ⏸ " : " "
            button.title = "\(prefix)\(timer.formattedRemaining)"
            button.toolTip = "Clippy (\(coordinator.preferences.hotKey.displayString))"
        } else if let pill = MeetingFlowFormatter.nextMeetingPill(for: coordinator.calendarWhispers.imminentMeeting) {
            button.title = " ·\(pill.menuBarText)"
            button.toolTip = "Clippy · \(pill.meeting.title) (\(pill.meeting.overlaySubtitle()))"
        } else {
            let openCount = coordinator.store.openCount
            button.title = openCount > 0 ? " \(openCount)" : ""
            button.toolTip = "Clippy (\(coordinator.preferences.hotKey.displayString))"
        }
    }

    private func configureButton() {
        guard let button = statusItem.button else { return }
        if let image = NSImage(systemSymbolName: "paperclip", accessibilityDescription: "Clippy") {
            let config = NSImage.SymbolConfiguration(pointSize: 13, weight: .semibold)
            let configured = image.withSymbolConfiguration(config) ?? image
            configured.isTemplate = true
            button.image = configured
            button.imagePosition = .imageLeading
        }
        button.font = .monospacedDigitSystemFont(ofSize: 11.5, weight: .medium)
    }

    // MARK: - NSMenuDelegate

    public func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        let openCount = coordinator.store.openCount
        let openTitle = openCount > 0
            ? "Open Clippy (\(openCount) open) · \(coordinator.preferences.hotKey.displayString)"
            : "Open Clippy · \(coordinator.preferences.hotKey.displayString)"
        let openItem = NSMenuItem(
            title: openTitle,
            action: #selector(handleOpenMain),
            keyEquivalent: ""
        )
        openItem.target = self
        menu.addItem(openItem)

        if let meeting = coordinator.calendarWhispers.nextMeeting {
            menu.addItem(.separator())

            if meeting.joinURL != nil {
                let joinItem = NSMenuItem(
                    title: "Join \(meeting.title) (\(meeting.overlaySubtitle()))",
                    action: #selector(handleJoinNextMeeting),
                    keyEquivalent: ""
                )
                joinItem.target = self
                menu.addItem(joinItem)
            }

            let followUpItem = NSMenuItem(
                title: "Add follow-up for \(meeting.title)",
                action: #selector(handleAddNextMeetingFollowUp),
                keyEquivalent: ""
            )
            followUpItem.target = self
            menu.addItem(followUpItem)

            menu.addItem(.separator())
        }

        if let timer = coordinator.focusTimer.snapshot, timer.isActive {
            let pauseTitle = timer.isPaused
                ? "Resume \(timer.label) (\(timer.formattedRemaining))"
                : "Pause \(timer.label) (\(timer.formattedRemaining))"
            let pauseItem = NSMenuItem(
                title: pauseTitle,
                action: #selector(handleToggleFocusTimer),
                keyEquivalent: ""
            )
            pauseItem.target = self
            menu.addItem(pauseItem)

            let stopItem = NSMenuItem(
                title: "Stop Focus Timer",
                action: #selector(handleStopFocusTimer),
                keyEquivalent: ""
            )
            stopItem.target = self
            menu.addItem(stopItem)
        } else {
            let quickFocus = NSMenuItem(
                title: "Start 25m Focus Timer",
                action: #selector(handleQuickFocus25),
                keyEquivalent: ""
            )
            quickFocus.target = self
            menu.addItem(quickFocus)
        }

        if let nowTask = coordinator.nowTask {
            let finishItem = NSMenuItem(
                title: "Finish \"\(nowTask.text.prefix(40))\"", action: #selector(handleFinishNowTask), keyEquivalent: ""
            )
            finishItem.target = self
            menu.addItem(finishItem)
        }
        let planItem = NSMenuItem(title: "Plan My Day…", action: #selector(handlePlanDay), keyEquivalent: "")
        planItem.target = self
        menu.addItem(planItem)

        menu.addItem(.separator())

        let floatingToggle = NSMenuItem(
            title: "Show Hovering Widget",
            action: #selector(handleToggleCompanion),
            keyEquivalent: ""
        )
        floatingToggle.target = self
        floatingToggle.state = coordinator.preferences.isCompanionVisible ? .on : .off
        menu.addItem(floatingToggle)

        let styleItem = NSMenuItem(title: "Avatar", action: nil, keyEquivalent: "")
        let styleMenu = NSMenu()
        for style in CompanionStyle.allCases {
            let item = NSMenuItem(
                title: style.displayName,
                action: #selector(handleSelectStyle(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.representedObject = style.rawValue
            item.state = (!coordinator.preferences.useCustomAvatar && coordinator.preferences.companionStyle == style) ? .on : .off
            styleMenu.addItem(item)
        }
        if coordinator.customAvatarStore.hasImage {
            styleMenu.addItem(.separator())
            let customItem = NSMenuItem(
                title: "Custom Photo",
                action: #selector(handleSelectCustomAvatar),
                keyEquivalent: ""
            )
            customItem.target = self
            customItem.state = coordinator.preferences.useCustomAvatar ? .on : .off
            styleMenu.addItem(customItem)
        }
        styleItem.submenu = styleMenu
        menu.addItem(styleItem)

        let colorItem = NSMenuItem(title: "Color", action: nil, keyEquivalent: "")
        let colorMenu = NSMenu()
        for theme in ClippyTheme.allCases {
            let item = NSMenuItem(
                title: theme.displayName,
                action: #selector(handleSelectTheme(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.representedObject = theme.rawValue
            item.image = theme.menuSwatchImage()
            item.state = coordinator.preferences.theme == theme ? .on : .off
            colorMenu.addItem(item)
        }
        colorItem.submenu = colorMenu
        menu.addItem(colorItem)

        coordinator.launchAtLogin.refresh()
        let loginItem = NSMenuItem(
            title: "Launch at Login",
            action: #selector(handleToggleLaunchAtLogin),
            keyEquivalent: ""
        )
        loginItem.target = self
        loginItem.state = coordinator.launchAtLogin.isEnabled ? .on : .off
        loginItem.isEnabled = coordinator.launchAtLogin.isSupportedInCurrentRun
        menu.addItem(loginItem)

        let settingsItem = NSMenuItem(
            title: "Settings…",
            action: #selector(handleOpenSettings),
            keyEquivalent: ""
        )
        settingsItem.target = self
        menu.addItem(settingsItem)

        let updateTitle: String
        if let available = coordinator.updateManager.availableUpdate {
            updateTitle = "Update Available (v\(available.version))…"
        } else {
            updateTitle = "Check for Updates…"
        }
        let updateItem = NSMenuItem(
            title: updateTitle,
            action: #selector(handleCheckUpdates),
            keyEquivalent: ""
        )
        updateItem.target = self
        menu.addItem(updateItem)

        menu.addItem(.separator())

        let quit = NSMenuItem(
            title: "Quit Clippy",
            action: #selector(handleQuit),
            keyEquivalent: "q"
        )
        quit.target = self
        menu.addItem(quit)
    }

    @objc private func handleFinishNowTask() {
        coordinator.finishNowTask()
    }

    @objc private func handlePlanDay() {
        coordinator.openPlanner()
    }

    @objc private func handleOpenMain() {
        coordinator.toggleOverlay(preferredMode: .main, ignoreDebounce: true, switchIfVisible: true)
    }

    @objc private func handleJoinNextMeeting() {
        guard let meeting = coordinator.calendarWhispers.nextMeeting else { return }
        coordinator.joinMeeting(meeting)
    }

    @objc private func handleAddNextMeetingFollowUp() {
        guard let meeting = coordinator.calendarWhispers.nextMeeting else { return }
        coordinator.addMeetingFollowUp(meeting)
    }

    @objc private func handleQuickFocus25() {
        coordinator.startFocusTimer(duration: 25 * 60, label: "Focus")
    }

    @objc private func handleToggleFocusTimer() {
        coordinator.focusTimer.togglePause()
        refreshButtonAppearance()
    }

    @objc private func handleStopFocusTimer() {
        coordinator.stopFocusTimer()
    }

    @objc private func handleToggleCompanion() {
        coordinator.setCompanionVisible(!coordinator.preferences.isCompanionVisible)
    }

    @objc private func handleSelectStyle(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let style = CompanionStyle(rawValue: raw) else {
            return
        }
        coordinator.setCompanionStyle(style)
    }

    @objc private func handleSelectCustomAvatar() {
        coordinator.selectCustomAvatar()
    }

    @objc private func handleSelectTheme(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let theme = ClippyTheme(rawValue: raw) else {
            return
        }
        coordinator.setTheme(theme)
    }

    @objc private func handleToggleLaunchAtLogin() {
        coordinator.launchAtLogin.setEnabled(!coordinator.launchAtLogin.isEnabled)
    }

    @objc private func handleOpenSettings() {
        coordinator.showOverlay(mode: .settings)
    }

    @objc private func handleCheckUpdates() {
        coordinator.showOverlay(mode: .settings)
        if coordinator.updateManager.availableUpdate == nil {
            coordinator.updateManager.checkForUpdates(userInitiated: true)
        }
    }

    @objc private func handleQuit() {
        NSApp.terminate(nil)
    }
}
