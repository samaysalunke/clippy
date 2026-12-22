import AppKit
import ClippyCore
import SwiftUI

struct QueryAnswerCardView: View {
    let coordinator: WindowCoordinator

    @ViewState private var didCopy: Bool = false
    @Environment(\.colorScheme) private var colorScheme
    private var accentColor: Color { coordinator.preferences.theme.accent }
    private var readableAccent: Color { coordinator.preferences.theme.readableAccent(for: colorScheme) }

    var body: some View {
        if let answer = coordinator.activeQueryAnswer {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: 9) {
                    iconBadge(for: answer.icon, isLoading: answer.isLoading)

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(answer.title)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.primary)
                                .lineLimit(2)

                            if answer.isAIResponse {
                                Text("AI")
                                    .font(.system(size: 9.5, weight: .bold))
                                    .foregroundStyle(readableAccent)
                                    .padding(.horizontal, 5.5)
                                    .padding(.vertical, 1.5)
                                    .background(
                                        Capsule().fill(accentColor.opacity(colorScheme == .dark ? 0.24 : 0.14))
                                    )
                            }
                        }

                        if answer.isLoading {
                            Text(answer.detail ?? "Thinking…")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        } else if let detail = answer.detail {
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

                    if let copyText = answer.copyableText, !copyText.isEmpty {
                        Button {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(copyText, forType: .string)
                            didCopy = true
                            Task {
                                try? await Task.sleep(for: .seconds(1.5))
                                didCopy = false
                            }
                        } label: {
                            HStack(spacing: 3.5) {
                                Image(systemName: didCopy ? "checkmark" : "doc.on.doc")
                                    .font(.system(size: 9.5, weight: .semibold))
                                Text(didCopy ? "Copied" : "Copy")
                                    .font(.system(size: 11, weight: .semibold))
                            }
                            .foregroundStyle(readableAccent)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(
                                Capsule().fill(accentColor.opacity(colorScheme == .dark ? 0.22 : 0.12))
                            )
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

                if !answer.suggestedTasks.isEmpty {
                    VStack(alignment: .leading, spacing: 5) {
                        ForEach(answer.suggestedTasks, id: \.self) { task in
                            HStack(spacing: 8) {
                                Text(task)
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(.primary)
                                    .fixedSize(horizontal: false, vertical: true)

                                Spacer(minLength: 4)

                                Button {
                                    coordinator.addSuggestedTasks([task])
                                } label: {
                                    Image(systemName: "plus")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundStyle(readableAccent)
                                        .frame(width: 22, height: 22)
                                        .background(
                                            Circle().fill(accentColor.opacity(colorScheme == .dark ? 0.22 : 0.13))
                                        )
                                        .contentShape(Circle())
                                }
                                .buttonStyle(.plain)
                                .help("Add task")
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(Color.primary.opacity(0.045))
                            )
                        }

                        HStack(spacing: 8) {
                            Button("Add all (\(answer.suggestedTasks.count))") {
                                coordinator.addSuggestedTasks(answer.suggestedTasks)
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4.5)
                            .background(
                                RoundedRectangle(cornerRadius: 7, style: .continuous).fill(accentColor)
                            )
                            .contentShape(Rectangle())

                            Spacer(minLength: 0)
                        }
                        .padding(.top, 2)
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

                if answer.needsAISetup {
                    HStack(spacing: 8) {
                        Button("Open AI Settings") {
                            coordinator.openAISettings()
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

    private func iconBadge(for kind: ClippyQueryAnswer.IconKind, isLoading: Bool) -> some View {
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
            if isLoading {
                ProgressView()
                    .controlSize(.small)
                    .scaleEffect(0.75)
            } else {
                Image(systemName: name)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(readableAccent)
            }
        }
    }
}
