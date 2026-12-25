import ClippyCore
import SwiftUI

/// Last seven days of finished tasks and focus time, plus the current streak.
struct InsightsView: View {
    let coordinator: WindowCoordinator

    private enum Metric: String, CaseIterable {
        case tasks = "Tasks"
        case focus = "Focus"
    }

    @ViewState private var metric: Metric = .tasks
    @Environment(\.colorScheme) private var colorScheme

    private var accent: Color { coordinator.preferences.theme.accent }
    private var days: [DailyStats] { coordinator.dailyStats.recentDays(7) }

    var body: some View {
        let days = days
        let streak = coordinator.dailyStats.currentStreak()

        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                tile("\(streak)", "day streak")
                tile("\(days.reduce(0) { $0 + $1.tasksCompleted })", "tasks, 7 days")
                tile(focusLabel(days.reduce(0) { $0 + $1.focusSeconds }), "focus, 7 days")
            }

            HStack {
                Text(metric == .tasks ? "Tasks finished" : "Focus time")
                    .font(.system(size: 12.5, weight: .medium))
                Spacer()
                Picker("Metric", selection: $metric) {
                    ForEach(Metric.allCases, id: \.self) { Text($0.rawValue) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .controlSize(.small)
                .fixedSize()
            }

            chart(days)

            if days.allSatisfy({ !$0.hasActivity }) {
                Text("Check off a task or finish a focus timer and it will show up here.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .onAppear { coordinator.dailyStats.resetIfNeeded() }
    }

    private func tile(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.system(size: 20, weight: .semibold).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.primary.opacity(0.055)))
        .accessibilityElement(children: .combine)
    }

    private func chart(_ days: [DailyStats]) -> some View {
        let values = days.map { metric == .tasks ? Double($0.tasksCompleted) : $0.focusSeconds }
        let peak = max(values.max() ?? 0, 1)

        return HStack(alignment: .bottom, spacing: 8) {
            ForEach(Array(days.enumerated()), id: \.element.dateKey) { index, day in
                let value = values[index]
                let isToday = index == days.count - 1
                VStack(spacing: 4) {
                    Text(value > 0 ? valueLabel(value) : " ")
                        .font(.system(size: 10, weight: .medium).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(value > 0 ? accent : Color.primary.opacity(0.10))
                        .frame(height: value > 0 ? max(6, 84 * value / peak) : 3)
                    Text(isToday ? "Today" : weekdayLabel(day.dateKey))
                        .font(.system(size: 10.5, weight: isToday ? .semibold : .regular))
                        .foregroundStyle(isToday ? .primary : .secondary)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(isToday ? "Today" : weekdayLabel(day.dateKey)): \(value > 0 ? valueLabel(value) : "none")")
            }
        }
        .frame(height: 118, alignment: .bottom)
    }

    private func valueLabel(_ value: Double) -> String {
        metric == .tasks ? "\(Int(value))" : focusLabel(value)
    }

    private func focusLabel(_ seconds: TimeInterval) -> String {
        seconds > 0 ? FocusTimerSnapshot.formatDurationShort(seconds) : "0m"
    }

    private func weekdayLabel(_ key: String) -> String {
        let symbols = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
        return symbols[DayKey.weekday(key) - 1]
    }
}
