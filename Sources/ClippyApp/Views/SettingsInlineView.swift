import ClippyCore
import SwiftUI

struct SettingsInlineView: View {
    let coordinator: WindowCoordinator

    @Environment(\.colorScheme) private var colorScheme

    private var theme: ClippyTheme { coordinator.preferences.theme }
    private var readableAccent: Color { theme.readableAccent(for: colorScheme) }
    private let avatarColumns = [
        GridItem(.flexible(), spacing: 6),
        GridItem(.flexible(), spacing: 6),
        GridItem(.flexible(), spacing: 6)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Compact Appearance | General | AI | Data switcher so every control fits cleanly with zero clipping
            HStack(spacing: 4) {
                ForEach(SettingsTab.allCases) { tab in
                    let isSelected = coordinator.selectedSettingsTab == tab
                    Button {
                        coordinator.selectedSettingsTab = tab
                        coordinator.scheduleOverlaySizeSync()
                    } label: {
                        HStack(spacing: 4) {
                            Text(tab.rawValue)
                                .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                            if tab == .ai && coordinator.preferences.aiModeEnabled {
                                Circle()
                                    .fill(readableAccent)
                                    .frame(width: 5, height: 5)
                            }
                        }
                        .foregroundStyle(isSelected ? .primary : .secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5.5)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(
                                    isSelected
                                        ? Color.primary.opacity(colorScheme == .dark ? 0.14 : 0.09)
                                        : .clear
                                )
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color.primary.opacity(0.055))
            )

            switch coordinator.selectedSettingsTab {
            case .appearance:
                appearanceTab
            case .general:
                // The calendar rows make this tab taller than the window can grow.
                if coordinator.preferences.calendarWhispersEnabled {
                    ScrollView { generalTab }.frame(height: 560)
                } else {
                    generalTab
                }
            case .ai:
                AISettingsTabView(coordinator: coordinator)
            case .data:
                DataSettingsTabView(coordinator: coordinator)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .onAppear {
            coordinator.launchAtLogin.refresh()
            coordinator.scheduleOverlaySizeSync()
        }
    }

    // MARK: - Appearance Tab

    private var appearanceTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            // 1. Hovering widget visibility (top-most for instant access)
            settingRow(
                title: "Hovering widget on screen",
                subtitle: coordinator.preferences.isCompanionVisible
                    ? "Turn off to hide the floating icon (use \(coordinator.preferences.hotKey.displayString) or menu bar)"
                    : "Hidden · press \(coordinator.preferences.hotKey.displayString) or click the menu bar icon"
            ) {
                Toggle("", isOn: Binding(
                    get: { coordinator.preferences.isCompanionVisible },
                    set: { coordinator.setCompanionVisible($0) }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
            }

            if coordinator.preferences.isCompanionVisible {
                settingRow(title: "Size", subtitle: "Drag it anywhere on screen") {
                    Picker("Size", selection: Binding(
                        get: { coordinator.preferences.companionSize },
                        set: { coordinator.setCompanionSize($0) }
                    )) {
                        ForEach(CompanionSize.allCases) { Text($0.displayName).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .controlSize(.small)
                    .fixedSize()
                }
            }

            Divider().opacity(0.4)

            // 2. Avatar picker (6 expressive styles rendered live in current color)
            VStack(alignment: .leading, spacing: 7) {
                Text("Avatar")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.primary)

                LazyVGrid(columns: avatarColumns, spacing: 6) {
                    ForEach(CompanionStyle.allCases) { style in
                        let isSelected = !coordinator.preferences.useCustomAvatar
                            && coordinator.preferences.companionStyle == style
                        Button {
                            coordinator.setCompanionStyle(style)
                        } label: {
                            HStack(spacing: 6) {
                                CompanionCharacterView(
                                    style: style,
                                    theme: theme,
                                    size: 24
                                )
                                Text(style.displayName)
                                    .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium))
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .padding(.horizontal, 8)
                            .foregroundStyle(isSelected ? readableAccent : .primary)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(isSelected ? theme.accent.opacity(colorScheme == .dark ? 0.22 : 0.14) : Color.primary.opacity(0.06))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(
                                        isSelected ? readableAccent.opacity(0.65) : .clear,
                                        lineWidth: 1.1
                                    )
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }

                // Compact custom photo upload row
                customAvatarRow
            }

            Divider().opacity(0.4)

            // 3. Color palette picker (7 curated themes)
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Text("Color")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(.primary)
                    Spacer()
                    Text(theme.displayName)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                }

                HStack(spacing: 12) {
                    ForEach(ClippyTheme.allCases) { option in
                        let isSelected = theme == option
                        Button {
                            coordinator.setTheme(option)
                        } label: {
                            ZStack {
                                Circle()
                                    .fill(
                                        LinearGradient(
                                            colors: [option.gradientTop, option.gradientBottom],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                    )
                                    .frame(width: 26, height: 26)

                                if isSelected {
                                    Circle()
                                        .strokeBorder(Color.white, lineWidth: 2)
                                        .frame(width: 20, height: 20)
                                    Circle()
                                        .strokeBorder(option.accent, lineWidth: 1.75)
                                        .frame(width: 31, height: 31)
                                }
                            }
                            .frame(width: 32, height: 32)
                            .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .help(option.displayName)
                        .accessibilityLabel("\(option.displayName) color")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: - General Tab

    private var generalTab: some View {
        VStack(alignment: .leading, spacing: 10) {
            // 1. Global shortcut recorder
            settingRow(
                title: "Global shortcut",
                subtitle: "Summon or dismiss from any app"
            ) {
                ShortcutRecorderView(coordinator: coordinator)
            }

            Divider().opacity(0.4)

            // 2. Sound effects
            settingRow(
                title: "Sound effects",
                subtitle: "Soft chime when a timer or reminder fires"
            ) {
                Toggle("", isOn: Binding(
                    get: { coordinator.preferences.soundEffectsEnabled },
                    set: { coordinator.preferences.soundEffectsEnabled = $0 }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
            }

            Divider().opacity(0.4)

            // 3. Calendar meeting whispers
            VStack(alignment: .leading, spacing: 6) {
                settingRow(
                    title: "Calendar meeting whispers",
                    subtitle: "Remind \(MeetingWhisperStage.summaryLabel(for: coordinator.preferences.calendarReminderStages))"
                ) {
                    Toggle("", isOn: Binding(
                        get: { coordinator.preferences.calendarWhispersEnabled },
                        set: {
                            coordinator.calendarWhispers.setEnabled($0)
                            coordinator.scheduleOverlaySizeSync()
                        }
                    ))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
                }

                if coordinator.preferences.calendarWhispersEnabled {
                    HStack(spacing: 6) {
                        Text("Alerts")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)

                        ForEach(MeetingWhisperStage.allCases) { stage in
                            let isOn = coordinator.preferences.calendarReminderStages.contains(stage)
                            Button {
                                coordinator.preferences.toggleCalendarReminderStage(stage)
                                coordinator.calendarWhispers.refreshNow()
                            } label: {
                                Text(stage.chipLabel)
                                    .font(.system(size: 10.5, weight: isOn ? .semibold : .medium).monospacedDigit())
                                    .foregroundStyle(isOn ? .white : .secondary)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3.5)
                                    .background(
                                        Capsule().fill(isOn ? theme.accent : Color.primary.opacity(0.07))
                                    )
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }

                        Spacer(minLength: 0)
                    }
                }

                if coordinator.preferences.calendarWhispersEnabled {
                    settingRow(
                        title: "Ask for follow-ups",
                        subtitle: "When a meeting with others ends"
                    ) {
                        settingToggle(\.afterMeetingPromptEnabled)
                    }
                }

                if let calMsg = coordinator.calendarWhispers.statusMessage {
                    HStack(spacing: 8) {
                        Text(calMsg)
                            .font(.system(size: 10.5))
                            .foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 4)
                        Button(coordinator.calendarWhispers.authorizationActionTitle) {
                            coordinator.calendarWhispers.promptOrOpenSystemSettings()
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(theme.accent))
                        .contentShape(Rectangle())
                    }
                } else if let summary = coordinator.calendarWhispers.connectionSummary {
                    HStack(spacing: 6) {
                        Text(summary)
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                        Spacer(minLength: 4)
                        Button("Refresh") {
                            coordinator.calendarWhispers.refreshNow()
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(readableAccent)
                        .contentShape(Rectangle())
                    }
                }
            }

            Divider().opacity(0.4)

            // 4. Morning kickoff & Daily wrap-up
            VStack(alignment: .leading, spacing: 8) {
                settingRow(
                    title: "Morning kickoff",
                    subtitle: "Day overview at \(morningKickoffTimeLabel)"
                ) {
                    HStack(spacing: 8) {
                        Button("Preview") {
                            coordinator.previewMorningKickoff()
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3.5)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(Color.primary.opacity(0.07))
                        )
                        .contentShape(Rectangle())
                        .help("Preview morning kickoff bubble")

                        Toggle("", isOn: Binding(
                            get: { coordinator.preferences.morningKickoffEnabled },
                            set: { coordinator.preferences.morningKickoffEnabled = $0 }
                        ))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                    }
                }

                settingRow(
                    title: "Daily wrap-up",
                    subtitle: "Evening summary at \(dailyWrapUpTimeLabel)"
                ) {
                    HStack(spacing: 8) {
                        Button("Preview") {
                            coordinator.previewDailyWrapUp()
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3.5)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(Color.primary.opacity(0.07))
                        )
                        .contentShape(Rectangle())
                        .help("Preview daily wrap-up bubble")

                        Toggle("", isOn: Binding(
                            get: { coordinator.preferences.dailyWrapUpEnabled },
                            set: { coordinator.preferences.dailyWrapUpEnabled = $0 }
                        ))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                    }
                }
            }

            Divider().opacity(0.4)

            VStack(alignment: .leading, spacing: 8) {
                settingRow(title: "Current task label", subtitle: "Shown beside the character") {
                    settingToggle(\.showsNowTaskLabel)
                }
                settingRow(title: "Current task check-ins", subtitle: "After about 45 quiet minutes") {
                    settingToggle(\.nowCheckInsEnabled)
                }
            }

            Divider().opacity(0.4)

            // 5. Auto-hide toggle
            settingRow(
                title: "Auto-hide after saving",
                subtitle: "Return focus to your app on submit"
            ) {
                Toggle("", isOn: Binding(
                    get: { coordinator.preferences.autoHideOnSubmit },
                    set: { coordinator.preferences.autoHideOnSubmit = $0 }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
            }

            Divider().opacity(0.4)

            // 5. Launch at Login
            VStack(alignment: .leading, spacing: 4) {
                settingRow(
                    title: "Launch at login",
                    subtitle: "Start Clippy automatically with macOS"
                ) {
                    Toggle("", isOn: Binding(
                        get: { coordinator.launchAtLogin.isEnabled },
                        set: { coordinator.launchAtLogin.setEnabled($0) }
                    ))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .disabled(!coordinator.launchAtLogin.isSupportedInCurrentRun)
                }

                if let loginMessage = coordinator.launchAtLogin.statusMessage {
                    Text(loginMessage)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else if !coordinator.launchAtLogin.isSupportedInCurrentRun {
                    Text("Available when launched from Clippy.app.")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                }
            }

            Divider().opacity(0.4)

            // 6. Automatic Updates (GitHub Releases)
            VStack(alignment: .leading, spacing: 7) {
                HStack(alignment: .center, spacing: 8) {
                    VStack(alignment: .leading, spacing: 1.5) {
                        HStack(spacing: 5) {
                            Text("Updates")
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(.primary)
                            Text("v\(coordinator.updateManager.currentVersion.description)")
                                .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(
                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .fill(Color.primary.opacity(0.07))
                                )
                        }
                        Text(updateSubtitle)
                            .font(.system(size: 11))
                            .foregroundStyle(updateSubtitleColor)
                            .lineLimit(2)
                    }

                    Spacer(minLength: 6)

                    updateActionButton
                }

                HStack(spacing: 8) {
                    if let bakedRepo = coordinator.updateManager.embeddedRepo {
                        Text("Source: \(bakedRepo)")
                            .font(.system(size: 11).monospaced())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        Spacer(minLength: 4)
                    } else {
                        Text("GitHub repo")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)

                        TextField(
                            "owner/clippy",
                            text: Binding(
                                get: { coordinator.preferences.customUpdateRepo },
                                set: { coordinator.preferences.customUpdateRepo = $0 }
                            )
                        )
                        .textFieldStyle(.plain)
                        .font(.system(size: 11.5).monospaced())
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(Color.primary.opacity(0.06))
                        )
                    }

                    Toggle("Auto", isOn: Binding(
                        get: { coordinator.preferences.autoCheckUpdates },
                        set: { coordinator.preferences.autoCheckUpdates = $0 }
                    ))
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var customAvatarRow: some View {
        let isCustomActive = coordinator.preferences.useCustomAvatar && coordinator.customAvatarStore.hasImage

        return HStack(spacing: 8) {
            Button {
                if coordinator.customAvatarStore.hasImage {
                    coordinator.selectCustomAvatar()
                } else {
                    coordinator.presentCustomAvatarPicker()
                }
            } label: {
                HStack(spacing: 7) {
                    if let image = coordinator.customAvatarStore.image {
                        Image(nsImage: image)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 22, height: 22)
                            .clipShape(Circle())
                    } else {
                        Image(systemName: "photo.circle")
                            .font(.system(size: 17, weight: .medium))
                            .foregroundStyle(.secondary)
                            .frame(width: 22, height: 22)
                    }

                    Text("Custom photo")
                        .font(.system(size: 12, weight: isCustomActive ? .semibold : .medium))
                        .foregroundStyle(isCustomActive ? readableAccent : .primary)
                        .lineLimit(1)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Spacer(minLength: 4)

            Button("Upload…") {
                coordinator.presentCustomAvatarPicker()
            }
            .buttonStyle(.plain)
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(.primary)
            .padding(.horizontal, 8.5)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.primary.opacity(0.08))
            )
            .contentShape(Rectangle())

            if coordinator.customAvatarStore.hasImage {
                Button("Remove") {
                    coordinator.removeCustomAvatar()
                }
                .buttonStyle(.plain)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 7.5)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.primary.opacity(0.06))
                )
                .contentShape(Rectangle())
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6.5)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isCustomActive ? theme.accent.opacity(colorScheme == .dark ? 0.22 : 0.14) : Color.primary.opacity(0.06))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(
                    isCustomActive ? readableAccent.opacity(0.65) : .clear,
                    lineWidth: 1.1
                )
        )
    }

    private var morningKickoffTimeLabel: String {
        let hour = coordinator.preferences.morningKickoffHour
        return "\(hour) AM"
    }

    private var dailyWrapUpTimeLabel: String {
        let hour = coordinator.preferences.dailyWrapUpHour
        if hour == 12 { return "12 PM" }
        return "\(hour - 12) PM"
    }

    private func settingToggle(_ keyPath: ReferenceWritableKeyPath<AppPreferences, Bool>) -> some View {
        Toggle("", isOn: Binding(
            get: { coordinator.preferences[keyPath: keyPath] },
            set: { coordinator.preferences[keyPath: keyPath] = $0 }
        ))
        .labelsHidden()
        .toggleStyle(.switch)
        .controlSize(.small)
    }

    private func settingRow<Control: View>(
        title: String,
        subtitle: String,
        @ViewBuilder control: () -> Control
    ) -> some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 1.5) {
                Text(title)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.primary)
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            control()
        }
    }

    @ViewBuilder
    private var updateActionButton: some View {
        switch coordinator.updateManager.state {
        case .checking, .downloading, .verifying, .installing:
            ProgressView()
                .controlSize(.small)
                .frame(width: 24, height: 24)
        case .available(let update):
            Button("Install v\(update.version.description)") {
                coordinator.updateManager.installAvailableUpdate()
            }
            .buttonStyle(.plain)
            .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(theme.accent))
            .contentShape(Rectangle())
        default:
            Button("Check now") {
                coordinator.updateManager.checkForUpdates(userInitiated: true)
            }
            .buttonStyle(.plain)
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(.primary)
            .padding(.horizontal, 9)
            .padding(.vertical, 4.5)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.primary.opacity(0.08)))
            .contentShape(Rectangle())
        }
    }

    private var updateSubtitle: String {
        switch coordinator.updateManager.state {
        case .idle:
            return coordinator.updateManager.activeRepo == nil
                ? "Set your GitHub repo to enable 1-click updates"
                : "Checks GitHub Releases automatically"
        case .checking:
            return "Checking GitHub Releases…"
        case .upToDate:
            return "You're on the latest version"
        case .available(let update):
            return "Version \(update.version.description) is ready to install"
        case .downloading:
            return "Downloading update…"
        case .verifying:
            return "Verifying SHA-256 & signature…"
        case .installing:
            return "Installing & relaunching…"
        case .failed(let message):
            return message
        }
    }

    private var updateSubtitleColor: Color {
        switch coordinator.updateManager.state {
        case .available: return readableAccent
        case .failed: return .orange
        default: return .secondary
        }
    }
}
