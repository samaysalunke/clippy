import ClippyCore
import SwiftUI

/// The current task, shown beside the floating character.
struct NowTaskLabelView: View {
    let text: String
    let theme: ClippyTheme

    @Environment(\.colorScheme) private var colorScheme

    private var shortText: String {
        text.count > 30 ? text.prefix(29).trimmingCharacters(in: .whitespaces) + "…" : text
    }

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(theme.accent)
                .frame(width: 6, height: 6)
            Text(shortText)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.primary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(ClippySurfaceBackground(cornerRadius: 12))
        .clipShape(Capsule())
        .overlay(Capsule().strokeBorder(theme.accent.opacity(0.32), lineWidth: 1))
        .fixedSize()
        .accessibilityLabel("Doing now: \(text)")
    }
}

/// Shown above the input while collecting follow-ups for a meeting that just ended.
struct FollowUpBanner: View {
    let coordinator: WindowCoordinator
    let meeting: UpcomingMeeting

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text("Follow-ups from \(meeting.title)")
                    .font(.system(size: 12.5, weight: .semibold))
                    .lineLimit(1)
                Text(coordinator.followUpsAdded == 0
                    ? "Each line becomes a task"
                    : "\(coordinator.followUpsAdded) added")
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            Button("Done") { coordinator.dismissOverlay(restoreFocus: true) }
                .buttonStyle(.plain)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(coordinator.preferences.theme.readableAccent(for: colorScheme))
                .contentShape(Rectangle())
        }
        .padding(.horizontal, 14)
        .padding(.top, 11)
    }
}

/// The current task and the way into today's plan, above the checklist.
struct TodayStripView: View {
    let coordinator: WindowCoordinator

    @Environment(\.colorScheme) private var colorScheme
    private var accent: Color { coordinator.preferences.theme.accent }
    private var readableAccent: Color { coordinator.preferences.theme.readableAccent(for: colorScheme) }

    private var nextPlanned: (block: PlannedBlock, item: TodoItem)? {
        // The current task already has its own card.
        let open = coordinator.openTaskIDs.subtracting([coordinator.nowTask?.id].compactMap { $0 })
        guard let block = coordinator.todayPlan?.currentOrNext(at: Date(), openTaskIDs: open),
              let item = coordinator.store.items.first(where: { $0.id == block.id }) else { return nil }
        return (block, item)
    }

    var body: some View {
        if coordinator.nowTask != nil || coordinator.todayPlan != nil || coordinator.store.openCount > 1 {
            VStack(alignment: .leading, spacing: 6) {
                if let task = coordinator.nowTask { nowCard(task) }
                if coordinator.todayPlan != nil || coordinator.store.openCount > 1 { planRow }
            }
            .padding(.horizontal, 14)
            .padding(.top, 9)
        }
    }

    private func nowCard(_ task: TodoItem) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text("Doing now")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(readableAccent)
                Text(task.text)
                    .font(.system(size: 13.5, weight: .semibold))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            if !coordinator.focusTimer.isActive {
                iconButton("timer", "Focus 25m on this task") { coordinator.startFocusOnTodo(task) }
            }
            iconButton("checkmark", "Mark done") { coordinator.finishNowTask() }
            iconButton("xmark", "Stop doing this now") { coordinator.setNowTask(nil) }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(accent.opacity(colorScheme == .dark ? 0.16 : 0.10))
        )
    }

    private var planRow: some View {
        Button { coordinator.openPlanner() } label: {
            HStack(spacing: 6) {
                Image(systemName: "calendar.day.timeline.left")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(readableAccent)
                if let next = nextPlanned {
                    let isUnderWay = next.block.start <= Date()
                    Text("\(isUnderWay ? "Planned now" : ClockLabel.text(next.block.start)) · \(next.item.text)")
                        .lineLimit(1)
                } else {
                    Text(coordinator.todayPlan == nil ? "Plan my day" : "Today's plan")
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .font(.system(size: 12, weight: .medium).monospacedDigit())
            .padding(.vertical, 3)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Plan my day (⌘P)")
    }

    private func iconButton(_ name: String, _ help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(readableAccent)
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(help)
    }
}

/// Suggested or accepted tasks laid out between today's meetings.
struct PlanDayView: View {
    let coordinator: WindowCoordinator

    @Environment(\.colorScheme) private var colorScheme
    private var accent: Color { coordinator.preferences.theme.accent }
    private var readableAccent: Color { coordinator.preferences.theme.readableAccent(for: colorScheme) }
    private var isDraft: Bool { coordinator.planDraft != nil }

    private enum Row: Identifiable {
        case task(PlannedBlock, TodoItem)
        case meeting(UpcomingMeeting)

        var id: String {
            switch self {
            case .task(let block, _): return block.id.uuidString
            case .meeting(let meeting): return meeting.id
            }
        }

        var start: Date {
            switch self {
            case .task(let block, _): return block.start
            case .meeting(let meeting): return meeting.startDate
            }
        }
    }

    private var taskRows: [Row] {
        let blocks = coordinator.planDraft?.blocks ?? coordinator.todayPlan?.blocks ?? []
        return blocks.compactMap { block in
            coordinator.store.items.first { $0.id == block.id }.map { .task(block, $0) }
        }
    }

    private var unplacedTitles: [String] {
        (coordinator.planDraft?.unplacedIDs ?? []).compactMap { id in
            coordinator.store.items.first { $0.id == id }?.text
        }
    }

    private var endLabel: String {
        let hour = coordinator.preferences.dailyWrapUpHour
        return Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: Date()).map(ClockLabel.text) ?? ""
    }

    var body: some View {
        let tasks = taskRows
        let rows = (tasks + coordinator.planMeetings.map { Row.meeting($0) }).sorted { $0.start < $1.start }

        VStack(alignment: .leading, spacing: 10) {
            if tasks.isEmpty {
                Text(emptyMessage)
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if rows.count > 9 {
                ScrollView { rowStack(rows) }.frame(height: 340)
            } else {
                rowStack(rows)
            }

            if !tasks.isEmpty && !unplacedTitles.isEmpty {
                Text("Won't fit before \(endLabel): \(unplacedTitles.joined(separator: ", "))")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if isDraft && !coordinator.calendarWhispers.hasCalendarAccess {
                HStack(spacing: 6) {
                    Text("Meetings aren't included yet.")
                        .foregroundStyle(.secondary)
                    Button("Connect calendar") { coordinator.connectCalendarForPlan() }
                        .buttonStyle(.plain)
                        .foregroundStyle(readableAccent)
                }
                .font(.system(size: 11.5, weight: .medium))
            }

            actions(hasTasks: !tasks.isEmpty)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }

    private var emptyMessage: String {
        if coordinator.store.openCount == 0 { return "Nothing to plan. Add a task first." }
        if !unplacedTitles.isEmpty { return "No free time left before \(endLabel), your wrap-up time." }
        return "Nothing needs doing today. Tasks due later stay out of the plan."
    }

    private func rowStack(_ rows: [Row]) -> some View {
        VStack(spacing: 4) {
            ForEach(rows) { row in
                HStack(spacing: 10) {
                    Text(ClockLabel.text(row.start))
                        .font(.system(size: 11.5).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 58, alignment: .trailing)
                    switch row {
                    case .task(let block, let item): taskRow(block, item)
                    case .meeting(let meeting): meetingRow(meeting)
                    }
                }
            }
        }
    }

    private func taskRow(_ block: PlannedBlock, _ item: TodoItem) -> some View {
        HStack(spacing: 6) {
            Text(item.text)
                .font(.system(size: 13, weight: .medium))
                .strikethrough(item.isCompleted)
                .foregroundStyle(item.isCompleted ? .secondary : .primary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            if isDraft {
                Button("\(block.minutes)m") { coordinator.cyclePlanMinutes(item.id) }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .semibold).monospacedDigit())
                    .foregroundStyle(readableAccent)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(accent.opacity(0.16)))
                    .contentShape(Capsule())
                    .help("Change how long this takes")
                Button { coordinator.removeFromPlanDraft(item.id) } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 20, height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Leave out of today's plan")
                .accessibilityLabel("Leave out of today's plan")
            } else {
                Text("\(block.minutes)m")
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(accent.opacity(colorScheme == .dark ? 0.16 : 0.10))
        )
    }

    private func meetingRow(_ meeting: UpcomingMeeting) -> some View {
        HStack(spacing: 6) {
            Image(systemName: meeting.joinURL == nil ? "calendar" : "video")
                .font(.system(size: 10.5, weight: .medium))
            Text(meeting.title)
                .font(.system(size: 12.5))
                .lineLimit(1)
            Spacer(minLength: 4)
            Text("until \(ClockLabel.text(meeting.endDate))")
                .font(.system(size: 11).monospacedDigit())
        }
        .foregroundStyle(.secondary)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
    }

    private func actions(hasTasks: Bool) -> some View {
        HStack(spacing: 8) {
            if isDraft {
                if hasTasks {
                    Text("Ends at \(endLabel), your wrap-up time")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 4)
                    Button("Use this plan") { coordinator.acceptPlan() }
                        .buttonStyle(.plain)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 5.5)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(accent))
                        .contentShape(Rectangle())
                }
            } else {
                Button("Clear plan") { coordinator.clearPlan() }
                    .foregroundStyle(.secondary)
                Spacer(minLength: 4)
                Button("Replan from now") { coordinator.suggestPlan() }
                    .foregroundStyle(readableAccent)
            }
        }
        .buttonStyle(.plain)
        .font(.system(size: 12, weight: .semibold))
    }
}

@MainActor
enum ClockLabel {
    private static let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        formatter.dateStyle = .none
        return formatter
    }()

    static func text(_ date: Date) -> String { formatter.string(from: date) }
}
