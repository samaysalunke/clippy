import AppKit
import ClippyCore
import SwiftUI

public enum ClippyBubblePayload: Equatable, Sendable {
    case timerFinished(label: String, duration: TimeInterval)
    case reminderDue(ReminderItem)
    case meetingWhisper(UpcomingMeeting, stage: MeetingWhisperStage)
    case dailyWrapUp(tasksCompleted: Int, focusSeconds: TimeInterval)
    case morningKickoff(title: String, detail: String)
    case meetingEnded(UpcomingMeeting)
    case nowCheckIn(TodoItem)
    case planBlock(TodoItem, minutes: Int)
}

struct SpeechBubbleView: View {
    let coordinator: WindowCoordinator

    @Environment(\.colorScheme) private var colorScheme

    private var theme: ClippyTheme { coordinator.preferences.theme }
    private var readableAccent: Color { theme.readableAccent(for: colorScheme) }

    var body: some View {
        if let payload = coordinator.activeBubble {
            VStack(alignment: .trailing, spacing: 0) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .top, spacing: 9) {
                        bubbleIcon(for: payload)

                        VStack(alignment: .leading, spacing: 2.5) {
                            Text(bubbleTitle(for: payload))
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.primary)
                                .lineLimit(2)

                            Text(bubbleSubtitle(for: payload))
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }

                        Spacer(minLength: 4)

                        Button {
                            coordinator.dismissBubble()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.secondary)
                                .frame(width: 22, height: 22)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("Dismiss")
                    }

                    HStack(spacing: 8) {
                        actionButtons(for: payload)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .frame(width: 292)
                .background(ClippySurfaceBackground(cornerRadius: 14))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(
                            readableAccent.opacity(isUrgentPayload(payload) ? 0.78 : 0.45),
                            lineWidth: isUrgentPayload(payload) ? 1.5 : 1.2
                        )
                )

                // Classic Clippy speech-bubble pointer when floating badge is visible
                if coordinator.preferences.isCompanionVisible {
                    BubbleTailTriangle()
                        .fill(
                            colorScheme == .dark
                                ? Color(red: 0.105, green: 0.115, blue: 0.140)
                                : Color(red: 0.985, green: 0.988, blue: 0.994)
                        )
                        .frame(width: 14, height: 7)
                        .padding(.trailing, 24)
                }
            }
            .padding(4)
        }
    }

    private func isUrgentPayload(_ payload: ClippyBubblePayload) -> Bool {
        if case .meetingWhisper(_, let stage) = payload {
            return stage == .startingNow
        }
        return false
    }

    private func bubbleIcon(for payload: ClippyBubblePayload) -> some View {
        let iconName: String = switch payload {
        case .timerFinished: "timer"
        case .reminderDue: "bell.badge.fill"
        case .meetingWhisper(let meeting, let stage):
            switch stage {
            case .headsUp30m: "calendar.badge.clock"
            case .soon5m: "clock.badge.exclamationmark"
            case .startingNow: meeting.joinURL != nil ? "video.fill" : "calendar.circle.fill"
            }
        case .dailyWrapUp: "sparkles"
        case .morningKickoff: "sun.max.fill"
        case .meetingEnded: "text.badge.plus"
        case .nowCheckIn: "scope"
        case .planBlock: "calendar.day.timeline.left"
        }

        return ZStack {
            Circle()
                .fill(theme.accent.opacity(isUrgentPayload(payload) ? 0.26 : 0.20))
                .frame(width: 30, height: 30)
            Image(systemName: iconName)
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(readableAccent)
        }
    }

    private func bubbleTitle(for payload: ClippyBubblePayload) -> String {
        switch payload {
        case .timerFinished(let label, _):
            return "\(label) finished!"
        case .reminderDue(let item):
            return item.text
        case .meetingWhisper(let meeting, _):
            return meeting.title
        case .dailyWrapUp:
            return "Nice work today!"
        case .morningKickoff(let title, _):
            return title
        case .meetingEnded(let meeting):
            return "\(meeting.title) is over"
        case .nowCheckIn(let item), .planBlock(let item, _):
            return item.text
        }
    }

    private func bubbleSubtitle(for payload: ClippyBubblePayload) -> String {
        switch payload {
        case .timerFinished(_, let duration):
            return "\(FocusTimerSnapshot.formatDurationShort(duration)) focus session complete"
        case .reminderDue:
            return "Reminder · Just now"
        case .meetingWhisper(let meeting, let stage):
            return meeting.stageSubtitle(for: stage)
        case .dailyWrapUp(let tasksCompleted, let focusSeconds):
            return DailyStatsStore.formatSummary(
                tasksCompleted: tasksCompleted,
                focusSeconds: focusSeconds
            )
        case .morningKickoff(_, let detail):
            return detail
        case .meetingEnded:
            return "Any follow-ups while it's fresh?"
        case .nowCheckIn:
            return "Still on this?"
        case .planBlock(_, let minutes):
            return "Next on your plan · \(minutes)m"
        }
    }

    @ViewBuilder
    private func actionButtons(for payload: ClippyBubblePayload) -> some View {
        switch payload {
        case .timerFinished(let label, _):
            bubblePrimaryButton("Done") {
                coordinator.dismissBubble()
            }
            bubbleSecondaryButton("+5m more") {
                coordinator.dismissBubble()
                coordinator.startFocusTimer(duration: 5 * 60, label: label)
            }

        case .reminderDue(let item):
            bubblePrimaryButton("Done") {
                coordinator.completeReminderFromBubble(item.id)
            }
            bubbleSecondaryButton("Snooze 5m") {
                coordinator.snoozeReminderFromBubble(item.id, minutes: 5)
            }

        case .meetingWhisper(let meeting, let stage):
            switch stage {
            case .headsUp30m:
                bubblePrimaryButton("Got it") {
                    coordinator.dismissBubble()
                }
                bubbleSecondaryButton("Mute event") {
                    coordinator.muteMeetingReminders(meeting.id)
                }

            case .soon5m:
                if meeting.joinURL != nil {
                    bubblePrimaryButton("Join meeting", systemImage: "video.fill") {
                        coordinator.joinMeeting(meeting)
                    }
                    bubbleSecondaryButton("Follow-up", systemImage: "plus.circle") {
                        coordinator.addMeetingFollowUp(meeting)
                    }
                } else {
                    bubblePrimaryButton("Got it") {
                        coordinator.dismissBubble()
                    }
                    bubbleSecondaryButton("Follow-up", systemImage: "plus.circle") {
                        coordinator.addMeetingFollowUp(meeting)
                    }
                }

            case .startingNow:
                if meeting.joinURL != nil {
                    bubblePrimaryButton("Join now", systemImage: "video.fill") {
                        coordinator.joinMeeting(meeting)
                    }
                    bubbleSecondaryButton("Follow-up", systemImage: "plus.circle") {
                        coordinator.addMeetingFollowUp(meeting)
                    }
                } else {
                    bubblePrimaryButton("Got it") {
                        coordinator.dismissBubble()
                    }
                    bubbleSecondaryButton("Follow-up", systemImage: "plus.circle") {
                        coordinator.addMeetingFollowUp(meeting)
                    }
                }
            }

        case .dailyWrapUp:
            bubblePrimaryButton("Done") {
                coordinator.dismissBubble()
            }

        case .morningKickoff:
            if coordinator.store.openCount > 0 {
                bubblePrimaryButton("Plan my day") {
                    coordinator.openPlanner()
                }
            } else {
                bubblePrimaryButton("Open Clippy") {
                    coordinator.openFromMorningKickoff()
                }
            }
            bubbleSecondaryButton("Got it") {
                coordinator.dismissBubble()
            }

        case .meetingEnded(let meeting):
            bubblePrimaryButton("Add follow-ups") {
                coordinator.beginFollowUps(for: meeting)
            }
            bubbleSecondaryButton("None") {
                coordinator.dismissBubble()
            }

        case .nowCheckIn:
            bubblePrimaryButton("Still on it") {
                coordinator.keepGoingFromBubble()
            }
            bubbleSecondaryButton("Done", systemImage: "checkmark") {
                coordinator.finishNowTask()
            }
            bubbleSecondaryButton("Switch") {
                coordinator.showOverlay(mode: .main)
            }

        case .planBlock(let item, let minutes):
            bubblePrimaryButton("Start") {
                coordinator.startPlannedTask(item)
            }
            bubbleSecondaryButton("Focus \(minutes)m", systemImage: "timer") {
                coordinator.startPlannedTask(item, focusMinutes: minutes)
            }
            bubbleSecondaryButton("Skip") {
                coordinator.dismissBubble()
            }
        }
        Spacer(minLength: 0)
    }

    private func bubblePrimaryButton(
        _ title: String,
        systemImage: String? = nil,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 11, weight: .semibold))
                }
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(theme.accent))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func bubbleSecondaryButton(
        _ title: String,
        systemImage: String? = nil,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 11, weight: .medium))
                }
                Text(title)
                    .font(.system(size: 12, weight: .medium))
            }
            .foregroundStyle(.primary)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.primary.opacity(0.09)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct BubbleTailTriangle: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}
