import ClippyCore
import SwiftUI

struct QuickAddView: View {
    let coordinator: WindowCoordinator

    @ViewState private var inputHeight: CGFloat = 46
    @Environment(\.colorScheme) private var colorScheme

    private var accentColor: Color { coordinator.preferences.theme.accent }
    private var readableAccent: Color { coordinator.preferences.theme.readableAccent(for: colorScheme) }

    private var detectedIntent: ParsedIntent {
        // Follow-ups are always tasks, so "25m focus" isn't mistaken for a timer here.
        coordinator.followUpMeeting == nil
            ? SmartInputParser.parse(coordinator.draftText)
            : .tasks(TodoInputParser.parse(coordinator.draftText))
    }

    private var hasValidInput: Bool {
        switch detectedIntent {
        case .tasks(let items): return !items.isEmpty
        case .timer, .reminder: return true
        case .query(let question): return !question.isEmpty
        }
    }

    private var submitLabel: String {
        switch detectedIntent {
        case .timer(let duration, _):
            return "Start \(FocusTimerSnapshot.formatDurationShort(duration))"
        case .reminder:
            return "Remind"
        case .query:
            return "Ask"
        case .tasks(let items):
            return items.count > 1 ? "Add \(items.count)" : "Add"
        }
    }

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.timeStyle = .short
        f.dateStyle = .none
        return f
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            // Recessed multiline input surface
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(colorScheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.05))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(
                                readableAccent.opacity(colorScheme == .dark ? 0.50 : 0.42),
                                lineWidth: 1
                            )
                    )

                if coordinator.draftText.isEmpty {
                    Text(coordinator.followUpMeeting == nil
                        ? "\"Pay rent friday\", \"25m focus\", \"? today\"…"
                        : "Send notes tomorrow…")
                        .font(.system(size: 13.5))
                        .foregroundStyle(.secondary)
                        .padding(.leading, 12)
                        .padding(.top, 10)
                        .allowsHitTesting(false)
                }

                SubmitTextView(
                    text: Binding(
                        get: { coordinator.draftText },
                        set: { coordinator.draftText = $0 }
                    ),
                    measuredHeight: $inputHeight,
                    focusRequestToken: coordinator.focusRequestToken,
                    caretColor: coordinator.preferences.theme.nsAccent,
                    minHeight: 44,
                    maxHeight: 132,
                    onSubmit: { coordinator.submitDraft() },
                    onDismiss: { coordinator.dismissOverlay(restoreFocus: true) }
                )
                .frame(height: inputHeight)
            }

            // Live Smart-Intent preview chip when Timer or Reminder is detected
            smartIntentChip

            // Action & keyboard hint row
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    keyLegend(
                        key: "↵",
                        label: enterActionLegend
                    )
                    Text("·")
                        .foregroundStyle(.tertiary)
                    keyLegend(key: "⇧↵", label: "New line")
                }

                Spacer(minLength: 4)

                if !coordinator.draftText.isEmpty {
                    Button("Clear") {
                        coordinator.clearDraft()
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
                }

                Button(action: { coordinator.submitDraft() }) {
                    Text(submitLabel)
                        .font(.system(size: 12.5, weight: .semibold).monospacedDigit())
                        .padding(.horizontal, 13)
                        .padding(.vertical, 5.5)
                        .foregroundStyle(hasValidInput ? Color.white : Color.secondary)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(
                                    hasValidInput
                                        ? accentColor
                                        : Color.primary.opacity(colorScheme == .dark ? 0.14 : 0.09)
                                )
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!hasValidInput)
            }

            // Quiet 1-click focus presets when input is empty and no timer is running
            if coordinator.draftText.isEmpty && !coordinator.focusTimer.isActive {
                HStack(spacing: 6) {
                    Image(systemName: "timer")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                    Text("Quick focus:")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)

                    ForEach([15, 25, 45], id: \.self) { mins in
                        Button("\(mins)m") {
                            coordinator.startFocusTimer(duration: TimeInterval(mins * 60), label: "Focus")
                            if coordinator.preferences.autoHideOnSubmit && !coordinator.preferences.isOverlayPinned {
                                coordinator.dismissOverlay(restoreFocus: true)
                            }
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 11, weight: .semibold).monospacedDigit())
                        .foregroundStyle(readableAccent)
                        .padding(.horizontal, 8.5)
                        .padding(.vertical, 3)
                        .background(
                            Capsule().fill(accentColor.opacity(colorScheme == .dark ? 0.22 : 0.12))
                        )
                        .overlay(
                            Capsule().strokeBorder(readableAccent.opacity(0.28), lineWidth: 0.75)
                        )
                        .contentShape(Rectangle())
                    }

                    Spacer(minLength: 0)
                }
                .padding(.top, 1)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    @ViewBuilder
    private var smartIntentChip: some View {
        switch detectedIntent {
        case .timer(let duration, let label):
            HStack(spacing: 6) {
                Image(systemName: "timer")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(readableAccent)
                Text("Timer · \(FocusTimerSnapshot.formatDurationShort(duration)) — \(label)")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Button("Save as task") {
                    coordinator.submitDraft(forceAsTask: true)
                }
                .buttonStyle(.plain)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
                .contentShape(Rectangle())
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(accentColor.opacity(colorScheme == .dark ? 0.18 : 0.10))
            )

        case .reminder(let fireDate, let text):
            HStack(spacing: 6) {
                Image(systemName: "bell.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(readableAccent)
                Text("Remind at \(reminderTimeLabel(fireDate)) — \(text)")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Button("Save as task") {
                    coordinator.submitDraft(forceAsTask: true)
                }
                .buttonStyle(.plain)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
                .contentShape(Rectangle())
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(accentColor.opacity(colorScheme == .dark ? 0.18 : 0.10))
            )

        case .query(let question):
            if question.isEmpty {
                let quickPills = coordinator.preferences.aiModeEnabled
                    ? ["next meeting", "today", "tasks", "polish"]
                    : ClippyQueryEngine.quickSuggestions
                HStack(spacing: 5) {
                    Image(systemName: coordinator.preferences.aiModeEnabled ? "sparkles" : "questionmark.circle.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(readableAccent)
                    ForEach(quickPills, id: \.self) { suggestion in
                        Button(suggestion) {
                            coordinator.runQuery(suggestion)
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(readableAccent)
                        .padding(.horizontal, 7.5)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(accentColor.opacity(colorScheme == .dark ? 0.22 : 0.13)))
                        .contentShape(Capsule())
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(accentColor.opacity(colorScheme == .dark ? 0.16 : 0.08))
                )
            } else {
                let chipInfo = queryPreviewInfo(for: question)
                HStack(spacing: 6) {
                    Image(systemName: chipInfo.icon)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(readableAccent)
                    Text(chipInfo.label)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Button("Save as task") {
                        coordinator.submitDraft(forceAsTask: true)
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .contentShape(Rectangle())
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(accentColor.opacity(colorScheme == .dark ? 0.18 : 0.10))
                )
            }

        case .tasks:
            if let schedule = detectedSchedule {
                scheduleChip(schedule)
            }
        }
    }

    /// Date or repeat found in a single-line task, previewed before saving.
    private var detectedSchedule: TaskScheduleParser.Result? {
        let drafts = TodoInputParser.parseDrafts(coordinator.draftText)
        guard drafts.count == 1 else { return nil }
        let result = TaskScheduleParser.parse(drafts[0].text)
        return result.hasSchedule ? result : nil
    }

    private func scheduleChip(_ schedule: TaskScheduleParser.Result) -> some View {
        let due = schedule.dueDay.map { TaskScheduler.label(for: $0, today: DayKey.make(Date())) }
        let label = [due.map { "Due \($0)" }, schedule.recurrence?.displayName]
            .compactMap { $0 }
            .joined(separator: " · ")
        return HStack(spacing: 6) {
            Image(systemName: schedule.recurrence == nil ? "calendar" : "repeat")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(readableAccent)
            Text("\(label) — \(schedule.text)")
                .font(.system(size: 11.5, weight: .medium))
                .lineLimit(1)
            Spacer(minLength: 4)
            Button("Keep as typed") {
                coordinator.submitDraft(forceAsTask: true)
            }
            .buttonStyle(.plain)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.secondary)
            .contentShape(Rectangle())
            .help("Save without a date")
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(accentColor.opacity(colorScheme == .dark ? 0.18 : 0.10))
        )
    }

    private func reminderTimeLabel(_ date: Date) -> String {
        let time = Self.timeFormatter.string(from: date)
        guard !Calendar.current.isDateInToday(date) else { return time }
        return "\(time) \(TaskScheduler.label(for: DayKey.make(date), today: DayKey.make(Date())))"
    }

    private func queryPreviewInfo(for question: String) -> (icon: String, label: String) {
        if coordinator.preferences.aiModeEnabled {
            let aiKind = AIRequestKind.parse(question)
            let localKind = ClippyQueryEngine.classify(question)
            switch aiKind {
            case .breakDown, .polish, .summarize, .extractTasks:
                return ("sparkles", "AI · \(aiKind.previewLabel)")
            case .ask:
                if localKind == .help {
                    return ("sparkles", "AI · \(aiKind.previewLabel)")
                }
            }
        }
        return ("questionmark.circle.fill", "Ask · \(ClippyQueryEngine.previewLabel(for: question))")
    }

    private var enterActionLegend: String {
        switch detectedIntent {
        case .timer: return "Start timer"
        case .reminder: return "Set reminder"
        case .query: return "Ask Clippy"
        case .tasks:
            return (coordinator.preferences.autoHideOnSubmit && !coordinator.preferences.isOverlayPinned
                && coordinator.followUpMeeting == nil)
                ? "Save & hide"
                : "Add"
        }
    }

    private func keyLegend(key: String, label: String) -> some View {
        HStack(spacing: 3) {
            Text(key)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)
                .padding(.vertical, 1)
                .background(
                    RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                        .fill(Color.primary.opacity(0.08))
                )
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        }
    }
}
