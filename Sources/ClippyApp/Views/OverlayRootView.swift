import ClippyCore
import SwiftUI

private struct OverlayHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 220
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

struct OverlayRootView: View {
    let coordinator: WindowCoordinator

    @Environment(\.colorScheme) private var colorScheme
    private var accentColor: Color { coordinator.preferences.theme.accent }
    private var readableAccent: Color { coordinator.preferences.theme.readableAccent(for: colorScheme) }

    private var hasFocusOrReminders: Bool {
        coordinator.focusTimer.isActive
            || coordinator.reminderStore.hasUpcoming
            || coordinator.calendarWhispers.nextMeeting != nil
    }

    var body: some View {
        cardContent
            .background(
                GeometryReader { proxy in
                    Color.clear
                        .preference(key: OverlayHeightKey.self, value: proxy.size.height)
                }
            )
            .onPreferenceChange(OverlayHeightKey.self) { height in
                coordinator.updateOverlayContentHeight(height)
            }
            .frame(width: 384)
            .tint(accentColor)
    }

    private var cardContent: some View {
        VStack(spacing: 0) {
            headerBar

            Divider()
                .opacity(0.5)

            if let warning = activeBannerMessage {
                warningBanner(warning)
                Divider().opacity(0.35)
            }

            if coordinator.updateManager.shouldShowBanner {
                updateBanner
                Divider().opacity(0.35)
            }

            Group {
                switch coordinator.overlayMode {
                case .main:
                    VStack(spacing: 0) {
                        if let meeting = coordinator.followUpMeeting {
                            FollowUpBanner(coordinator: coordinator, meeting: meeting)
                        }
                        QuickAddView(coordinator: coordinator)
                        if !coordinator.preferences.hasCompletedOnboarding {
                            Divider()
                                .opacity(0.45)
                            WelcomeCardView(coordinator: coordinator)
                        }
                        if coordinator.activeQueryAnswer != nil {
                            Divider()
                                .opacity(0.45)
                            QueryAnswerCardView(coordinator: coordinator)
                        }
                        if hasFocusOrReminders {
                            Divider()
                                .opacity(0.45)
                            FocusAndRemindersSection(coordinator: coordinator)
                        }
                        if coordinator.store.hasItems {
                            Divider()
                                .opacity(0.45)
                            TodayStripView(coordinator: coordinator)
                            ChecklistView(coordinator: coordinator)
                        } else if coordinator.store.canUndo {
                            Divider()
                                .opacity(0.45)
                            HStack(spacing: 8) {
                                Text(coordinator.store.lastUndoActionLabel ?? "Tasks cleared")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.secondary)
                                Spacer(minLength: 4)
                                Button {
                                    coordinator.undoTodoChange()
                                } label: {
                                    HStack(spacing: 4) {
                                        Image(systemName: "arrow.uturn.backward")
                                            .font(.system(size: 10.5, weight: .semibold))
                                        Text("Undo")
                                            .font(.system(size: 12, weight: .semibold))
                                    }
                                    .foregroundStyle(readableAccent)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 4)
                                    .background(
                                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                                            .fill(accentColor.opacity(colorScheme == .dark ? 0.22 : 0.12))
                                    )
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                        }
                    }
                case .settings:
                    SettingsInlineView(coordinator: coordinator)
                case .insights:
                    InsightsView(coordinator: coordinator)
                case .plan:
                    PlanDayView(coordinator: coordinator)
                }
            }
        }
        .frame(width: 384)
        .background(ClippySurfaceBackground(cornerRadius: 16))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(
                    colorScheme == .dark ? Color.white.opacity(0.18) : Color.black.opacity(0.14),
                    lineWidth: 1
                )
        )
    }

    private var headerBar: some View {
        ZStack {
            // Draggable window handle behind controls
            WindowDragArea()

            HStack(spacing: 9) {
                Button {
                    coordinator.switchOverlayMode(
                        to: coordinator.overlayMode == .settings ? .main : .settings
                    )
                } label: {
                    CompanionCharacterView(
                        style: coordinator.preferences.companionStyle,
                        theme: coordinator.preferences.theme,
                        size: 26,
                        isLookingUp: false,
                        isHappy: coordinator.reaction != .none,
                        customImage: coordinator.activeCustomAvatarImage
                    )
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Customize avatar & color")

                HStack(spacing: 7) {
                    Text(headerTitle)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(.primary)

                    if coordinator.overlayMode == .main && coordinator.store.hasItems {
                        if coordinator.store.openCount > 0 {
                            Text("\(coordinator.store.openCount) open")
                                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                                .foregroundStyle(.white)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(accentColor))
                                .contentTransition(.numericText())
                        } else {
                            Text("All done")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Color.green)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Color.green.opacity(0.14)))
                        }
                    }
                }
                .allowsHitTesting(false)

                Spacer(minLength: 4)

                if coordinator.overlayMode != .main {
                    Button {
                        coordinator.switchOverlayMode(to: .main)
                    } label: {
                        Text("Done")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(readableAccent)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(accentColor.opacity(colorScheme == .dark ? 0.22 : 0.13))
                            )
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                } else {
                    headerIconButton(
                        systemName: "chart.bar",
                        isActive: false,
                        helpText: "Insights (⌘I)"
                    ) {
                        coordinator.switchOverlayMode(to: .insights)
                    }

                    // Toggle floating hovering widget on screen vs. menu-bar only
                    headerIconButton(
                        systemName: coordinator.preferences.isCompanionVisible ? "eye" : "eye.slash",
                        isActive: !coordinator.preferences.isCompanionVisible,
                        helpText: coordinator.preferences.isCompanionVisible
                            ? "Hide hovering widget (menu bar + \(coordinator.preferences.hotKey.displayString) only)"
                            : "Show hovering widget on screen"
                    ) {
                        coordinator.setCompanionVisible(!coordinator.preferences.isCompanionVisible)
                    }

                    // Pin toggle (keeps Clippy floating while working in other apps)
                    headerIconButton(
                        systemName: coordinator.preferences.isOverlayPinned ? "pin.fill" : "pin",
                        isActive: coordinator.preferences.isOverlayPinned,
                        helpText: coordinator.preferences.isOverlayPinned ? "Unpin overlay" : "Pin on screen"
                    ) {
                        coordinator.togglePin()
                    }

                    // Inline settings gear
                    headerIconButton(
                        systemName: "gearshape",
                        isActive: false,
                        helpText: "Settings (⌘,)"
                    ) {
                        coordinator.switchOverlayMode(to: .settings)
                    }
                }

                // Dismiss button
                headerIconButton(
                    systemName: "xmark",
                    isActive: false,
                    helpText: "Close (⎋)"
                ) {
                    coordinator.dismissOverlay(restoreFocus: true)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
        }
        .frame(height: 48)
    }

    private var headerTitle: String {
        switch coordinator.overlayMode {
        case .main: return "Clippy"
        case .settings: return "Settings"
        case .insights: return "Insights"
        case .plan: return "Plan my day"
        }
    }

    private func headerIconButton(
        systemName: String,
        isActive: Bool,
        helpText: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(isActive ? readableAccent : .secondary)
                .frame(width: 28, height: 28)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(isActive ? accentColor.opacity(colorScheme == .dark ? 0.22 : 0.14) : .clear)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(helpText)
    }

    private var activeBannerMessage: String? {
        if let err = coordinator.hotKeyErrorMessage, coordinator.overlayMode != .settings {
            return err
        }
        return coordinator.store.lastLoadWarning
    }

    private func warningBanner(_ message: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11))
                .foregroundStyle(Color.orange)
            Text(message)
                .font(.system(size: 11))
                .foregroundStyle(.primary)
                .lineLimit(2)
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Color.orange.opacity(0.10))
    }

    @ViewBuilder
    private var updateBanner: some View {
        switch coordinator.updateManager.state {
        case .available(let update):
            HStack(spacing: 8) {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(readableAccent)

                Text("Clippy v\(update.version.description) available")
                    .font(.system(size: 12, weight: .medium).monospacedDigit())
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Spacer(minLength: 4)

                Button("Update") {
                    coordinator.updateManager.installAvailableUpdate()
                }
                .buttonStyle(.plain)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Capsule().fill(accentColor))
                .contentShape(Rectangle())

                Button {
                    coordinator.updateManager.dismissBannerForCurrentUpdate()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 20, height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Remind me later")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(accentColor.opacity(0.10))

        case .downloading, .verifying, .installing:
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                Text(updateProgressLabel)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.primary)
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(accentColor.opacity(0.10))

        default:
            EmptyView()
        }
    }

    private var updateProgressLabel: String {
        switch coordinator.updateManager.state {
        case .downloading: return "Downloading Clippy update…"
        case .verifying: return "Verifying update integrity…"
        case .installing: return "Installing & relaunching…"
        default: return ""
        }
    }
}
