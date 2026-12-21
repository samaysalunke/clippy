import ClippyCore
import SwiftUI

struct QueryAnswerCardView: View {
    let coordinator: WindowCoordinator

    @Environment(\.colorScheme) private var colorScheme
    private var accentColor: Color { coordinator.preferences.theme.accent }
    private var readableAccent: Color { coordinator.preferences.theme.readableAccent(for: colorScheme) }

    var body: some View {
        if let answer = coordinator.activeQueryAnswer {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: 9) {
                    iconBadge(for: answer.icon)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(answer.title)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(2)

                        if let detail = answer.detail {
                            Text(detail)
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }

                    Spacer(minLength: 4)

                    if let primary = answer.primaryMeeting, primary.joinURL != nil {
                        Button {
                            coordinator.joinMeeting(primary)
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "video.fill")
                                    .font(.system(size: 10, weight: .semibold))
                                Text("Join")
                                    .font(.system(size: 11.5, weight: .semibold))
                            }
                            .foregroundStyle(.white)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4.5)
                            .background(Capsule().fill(accentColor))
                            .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }

                    Button {
                        coordinator.dismissQueryAnswer()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 20, height: 20)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Dismiss answer")
                }

                if !answer.meetingRows.isEmpty {
                    VStack(spacing: 4) {
                        ForEach(answer.meetingRows) { row in
                            HStack(spacing: 8) {
                                Text(row.timeLabel)
                                    .font(.system(size: 11, weight: .semibold).monospacedDigit())
                                    .foregroundStyle(readableAccent)
                                    .frame(minWidth: 56, alignment: .leading)

                                Text(row.title)
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)

                                Spacer(minLength: 4)

                                if row.meeting.joinURL != nil {
                                    Button("Join") {
                                        coordinator.joinMeeting(row.meeting)
                                    }
                                    .buttonStyle(.plain)
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Capsule().fill(accentColor))
                                    .contentShape(Capsule())
                                }
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(Color.primary.opacity(0.045))
                            )
                        }
                    }
                }

                if answer.needsCalendarPermission {
                    HStack(spacing: 8) {
                        Button(coordinator.calendarWhispers.authorizationActionTitle) {
                            coordinator.enableCalendarAndRetryQuery()
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4.5)
                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(accentColor))
                        .contentShape(Rectangle())

                        Spacer(minLength: 0)
                    }
                }

                if !answer.suggestions.isEmpty {
                    HStack(spacing: 6) {
                        ForEach(answer.suggestions, id: \.self) { suggestion in
                            Button("? \(suggestion)") {
                                coordinator.runQuery(suggestion)
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(readableAccent)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3.5)
                            .background(Capsule().fill(accentColor.opacity(colorScheme == .dark ? 0.22 : 0.12)))
                            .contentShape(Capsule())
                        }
                        Spacer(minLength: 0)
                    }
                }

                if let footnote = answer.footnote {
                    Text(footnote)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(accentColor.opacity(colorScheme == .dark ? 0.16 : 0.08))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(readableAccent.opacity(0.32), lineWidth: 1)
            )
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
        }
    }

    private func iconBadge(for kind: ClippyQueryAnswer.IconKind) -> some View {
        let name: String = switch kind {
        case .calendar: "calendar"
        case .clock: "clock.fill"
        case .checkmark: "checkmark.circle.fill"
        case .spark: "questionmark.circle.fill"
        case .permission: "lock.shield.fill"
        }

        return ZStack {
            Circle()
                .fill(accentColor.opacity(colorScheme == .dark ? 0.24 : 0.16))
                .frame(width: 26, height: 26)
            Image(systemName: name)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(readableAccent)
        }
    }
}
