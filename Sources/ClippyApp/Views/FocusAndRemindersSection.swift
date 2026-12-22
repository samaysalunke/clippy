import AppKit
import ClippyCore
import SwiftUI

struct FocusAndRemindersSection: View {
    let coordinator: WindowCoordinator

    @Environment(\.colorScheme) private var colorScheme
    private var accentColor: Color { coordinator.preferences.theme.accent }
    private var readableAccent: Color { coordinator.preferences.theme.readableAccent(for: colorScheme) }

    private var hasAnyContent: Bool {
        coordinator.focusTimer.isActive
            || coordinator.reminderStore.hasUpcoming
            || coordinator.calendarWhispers.nextMeeting != nil
    }

    var body: some View {
        if hasAnyContent {
            VStack(alignment: .leading, spacing: 8) {
                if let timer = coordinator.focusTimer.snapshot, timer.isActive {
                    activeTimerCard(timer)
                }

                if let meeting = coordinator.calendarWhispers.nextMeeting {
                    upcomingMeetingRow(meeting)
                }

                if coordinator.reminderStore.hasUpcoming {
                    VStack(spacing: 4) {
                        ForEach(coordinator.reminderStore.upcoming.prefix(4)) { reminder in
                            ReminderRowView(
                                item: reminder,
                                accentColor: readableAccent,
                                onDelete: { coordinator.deleteReminder(reminder.id) }
                            )
                        }
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
        }
    }

    private func activeTimerCard(_ timer: FocusTimerSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                Image(systemName: timer.isPaused ? "pause.circle.fill" : "timer")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(readableAccent)

                Text(timer.label)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Spacer(minLength: 4)

                Text(timer.formattedRemaining)
                    .font(.system(size: 14, weight: .bold).monospacedDigit())
                    .foregroundStyle(timer.isPaused ? .secondary : readableAccent)
                    .contentTransition(.numericText())

                HStack(spacing: 4) {
                    timerMiniButton(
                        systemName: timer.isPaused ? "play.fill" : "pause.fill",
                        helpText: timer.isPaused ? "Resume timer" : "Pause timer"
                    ) {
                        coordinator.focusTimer.togglePause()
                        coordinator.onStatusBarNeedsRefresh?()
                    }

                    Button("+5m") {
                        coordinator.focusTimer.addMinutes(5)
                        coordinator.onStatusBarNeedsRefresh?()
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3.5)
                    .background(RoundedRectangle(cornerRadius: 5.5, style: .continuous).fill(Color.primary.opacity(0.08)))
                    .contentShape(Rectangle())
                    .help("Add 5 minutes")

                    timerMiniButton(systemName: "stop.fill", helpText: "Stop timer") {
                        coordinator.stopFocusTimer()
                    }
                }
            }

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(accentColor.opacity(0.16))
                        .frame(height: 4)
                    Capsule()
                        .fill(accentColor)
                        .frame(width: max(4, proxy.size.width * timer.remainingFraction), height: 4)
                        .animation(.linear(duration: 0.45), value: timer.remainingFraction)
                }
            }
            .frame(height: 4)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(accentColor.opacity(colorScheme == .dark ? 0.16 : 0.10))
        )
    }

    private func upcomingMeetingRow(_ meeting: UpcomingMeeting) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "video.fill")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(readableAccent)
                .frame(width: 22, height: 22)
                .background(Circle().fill(accentColor.opacity(colorScheme == .dark ? 0.22 : 0.14)))

            VStack(alignment: .leading, spacing: 1) {
                Text(meeting.title)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text(meeting.overlaySubtitle())
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 4)

            HStack(spacing: 6) {
                Button {
                    coordinator.addMeetingFollowUp(meeting)
                } label: {
                    Image(systemName: "plus.circle")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(readableAccent)
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Add follow-up task")

                if meeting.joinURL != nil {
                    Button("Join") {
                        coordinator.joinMeeting(meeting)
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(accentColor))
                    .contentShape(Rectangle())
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.primary.opacity(0.05))
        )
    }

    private func timerMiniButton(systemName: String, helpText: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.secondary)
                .frame(width: 22, height: 22)
                .background(RoundedRectangle(cornerRadius: 5.5, style: .continuous).fill(Color.primary.opacity(0.08)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(helpText)
    }
}

private struct ReminderRowView: View {
    let item: ReminderItem
    let accentColor: Color
    let onDelete: () -> Void

    @ViewState private var isHovered = false

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.timeStyle = .short
        f.dateStyle = .none
        return f
    }()

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "bell.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(accentColor)

            Text(Self.timeFormatter.string(from: item.fireDate))
                .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                .foregroundStyle(accentColor)

            Text(item.text)
                .font(.system(size: 12.5))
                .foregroundStyle(.primary)
                .lineLimit(1)

            Spacer(minLength: 4)

            if isHovered {
                Button(action: onDelete) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 20, height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Cancel reminder")
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(isHovered ? Color.primary.opacity(0.06) : Color.primary.opacity(0.035))
        )
        .onHover { hovering in
            isHovered = hovering
        }
    }
}
