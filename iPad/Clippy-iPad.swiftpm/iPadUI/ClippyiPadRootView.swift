import PhotosUI
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

private enum iPadCompanionReaction: Equatable {
    case none
    case added(Int)
    case completed
    case allDone
    case timerStarted(String)
    case reminderSet
    case timerDone
}

private enum iPadBubblePayload: Equatable, Sendable {
    case timerFinished(label: String, duration: TimeInterval)
    case reminderDue(ReminderItem)
    case dailyWrapUp(tasksCompleted: Int, focusSeconds: TimeInterval)
    case queryAnswer(title: String, detail: String)
}

struct ClippyiPadRootView: View {
    let store: TodoStore
    let reminderStore: ReminderStore
    let dailyStats: DailyStatsStore
    let preferences: AppPreferences
    let customAvatarStore: iPadCustomAvatarStore
    let notificationHelper: iPadNotificationHelper
    let focusTimer: iPadFocusTimerEngine
    @Binding var showQuickAdd: Bool
    @Binding var showSettings: Bool

    @State private var draftText: String = ""
    @State private var editingItemID: UUID?
    @State private var editingText: String = ""
    @State private var confirmingClearAll = false
    @State private var isBlinking = false
    @State private var bounceActive = false
    @State private var reaction: iPadCompanionReaction = .none
    @State private var reactionClearTask: Task<Void, Never>?
    @State private var activeBubble: iPadBubblePayload?
    @State private var isLateNight = ClippyiPadRootView.isLateNightHour()
    @State private var sleepyDrift = false
    @State private var sparkleBurstToken = 0
    @State private var sparkleProgress: CGFloat = 0
    @State private var sparkleVisible = false
    @FocusState private var isInlineAddFocused: Bool

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme

    private static let reminderTimeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        formatter.dateStyle = .none
        return formatter
    }()

    private var theme: ClippyTheme { preferences.theme }

    #if canImport(UIKit)
    private var activeCustomAvatarImage: UIImage? {
        preferences.useCustomAvatar ? customAvatarStore.image : nil
    }
    #endif

    private var detectedIntent: ParsedIntent {
        SmartInputParser.parse(draftText)
    }

    private var hasValidDraftInput: Bool {
        switch detectedIntent {
        case .tasks(let items): return !items.isEmpty
        case .timer, .reminder: return true
        case .query(let question): return !question.isEmpty
        }
    }

    private var inlineSubmitLabel: String {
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

    private var isCurrentlySleepy: Bool {
        isLateNight
            && !showQuickAdd
            && !showSettings
            && !focusTimer.isRunning
            && reaction == .none
            && activeBubble == nil
    }

    private var showSleepyHint: Bool {
        isCurrentlySleepy && !focusTimer.isActive
    }

    private var reactionLabel: String? {
        switch reaction {
        case .none: return nil
        case .added(let count): return "+\(count)"
        case .completed: return "Done"
        case .allDone: return "All done"
        case .timerStarted(let duration): return duration
        case .reminderSet: return "Set"
        case .timerDone: return "Time's up"
        }
    }

    private var reactionTint: Color {
        switch reaction {
        case .none, .added, .timerStarted, .reminderSet:
            return theme.accent
        case .completed, .allDone, .timerDone:
            return Color.green
        }
    }

    private static func isLateNightHour(_ date: Date = Date(), calendar: Calendar = .current) -> Bool {
        let hour = calendar.component(.hour, from: date)
        return hour >= 22 || hour < 6
    }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottomTrailing) {
                mainListBody
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(groupedBackgroundColor)

                // Interactive speech bubble + Floating Clippy companion FAB in bottom-right corner
                VStack(alignment: .trailing, spacing: 12) {
                    if let payload = activeBubble {
                        iPadSpeechBubbleView(
                            payload: payload,
                            theme: theme,
                            onDismiss: { dismissBubble() },
                            onTimerAddFive: { label in
                                dismissBubble()
                                startFocusTimer(duration: 5 * 60, label: label)
                            },
                            onReminderDone: { id in
                                completeReminderFromBubble(id)
                            },
                            onReminderSnooze: { id in
                                snoozeReminderFromBubble(id, minutes: 5)
                            }
                        )
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                    }

                    floatingCompanionFAB
                }
                .padding(.trailing, 20)
                .padding(.bottom, focusTimer.isActive ? 28 : 20)
                .animation(.spring(response: 0.30, dampingFraction: 0.82), value: activeBubble)
            }
            .navigationTitle("Clippy")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showSettings = true
                    } label: {
                        HStack(spacing: 8) {
                            companionAvatar(
                                size: 26,
                                isLookingUp: false,
                                isHappy: reaction != .none,
                                isFocused: focusTimer.isRunning,
                                isSleepy: isCurrentlySleepy
                            )
                            if store.openCount > 0 {
                                Text("\(store.openCount) open")
                                    .font(.caption.weight(.semibold).monospacedDigit())
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Capsule().fill(theme.accent))
                            }
                        }
                    }
                    .accessibilityLabel("Customize avatar and color")
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showSettings = true
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                            .font(.body.weight(.medium))
                    }
                    .accessibilityLabel("Appearance and settings")
                }
            }
        }
        .sheet(isPresented: $showQuickAdd) {
            iPadQuickAddSheet(
                draftText: $draftText,
                theme: theme,
                style: preferences.companionStyle,
                customAvatarStore: customAvatarStore,
                useCustomAvatar: preferences.useCustomAvatar,
                isTimerActive: focusTimer.isActive,
                onSubmit: { forceAsTask in
                    submitDraft(forceAsTask: forceAsTask)
                },
                onStartQuickFocus: { minutes in
                    startFocusTimer(duration: TimeInterval(minutes * 60), label: "Focus")
                    if preferences.autoHideOnSubmit {
                        showQuickAdd = false
                        isInlineAddFocused = false
                    }
                }
            )
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showSettings) {
            iPadAppearanceSettingsSheet(
                preferences: preferences,
                customAvatarStore: customAvatarStore,
                dailyStats: dailyStats,
                onPreviewDailyWrapUp: {
                    previewDailyWrapUp()
                }
            )
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
        .onAppear {
            wireFocusTimerCallbacks()
            dailyStats.resetIfNeeded()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                store.resetDailyHabitsIfNeeded()
                store.sortCompletedToBottom()
                dailyStats.resetIfNeeded()
                isLateNight = Self.isLateNightHour()
                focusTimer.refresh()
                pollDueReminders()
                checkDailyWrapUp()
            }
        }
        .task {
            // Subtle eye blink loop (pauses when sleepy)
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(4.4))
                guard !Task.isCancelled else { break }
                guard !isCurrentlySleepy else { continue }
                isBlinking = true
                try? await Task.sleep(for: .milliseconds(130))
                isBlinking = false
            }
        }
        .task {
            // Poll for due reminders every second while in foreground
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { break }
                pollDueReminders()
            }
        }
        .task {
            // Refresh late-night mood & check evening daily wrap-up every minute
            while !Task.isCancelled {
                isLateNight = Self.isLateNightHour()
                checkDailyWrapUp()
                try? await Task.sleep(for: .seconds(60))
            }
        }
        .task(id: showSleepyHint) {
            guard showSleepyHint else {
                sleepyDrift = false
                return
            }
            while !Task.isCancelled {
                withAnimation(.easeInOut(duration: 1.6)) {
                    sleepyDrift.toggle()
                }
                try? await Task.sleep(for: .milliseconds(1600))
            }
        }
    }

    // MARK: - Main List Body

    private var mainListBody: some View {
        List {
            // 1. Inline Smart Input Bar (+ live intent chip + 1-tap quick focus presets)
            Section {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        TextField(
                            "Task, \"25m focus\", or \"in 15m call Alex\"…",
                            text: $draftText,
                            axis: .vertical
                        )
                        .focused($isInlineAddFocused)
                        .lineLimit(1...4)
                        .submitLabel(.done)
                        .onSubmit { submitDraft() }

                        Button {
                            submitDraft()
                        } label: {
                            Text(inlineSubmitLabel)
                                .font(.subheadline.weight(.semibold).monospacedDigit())
                                .foregroundStyle(.white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(
                                    Capsule().fill(
                                        hasValidDraftInput
                                            ? theme.accent
                                            : theme.accent.opacity(0.35)
                                    )
                                )
                        }
                        .buttonStyle(.plain)
                        .disabled(!hasValidDraftInput)
                    }

                    iPadSmartIntentChip(
                        intent: detectedIntent,
                        accentColor: theme.accent,
                        onSaveAsTask: {
                            submitDraft(forceAsTask: true)
                        }
                    )

                    if draftText.isEmpty && !focusTimer.isActive {
                        iPadQuickFocusPresetsRow(accentColor: theme.accent) { minutes in
                            startFocusTimer(duration: TimeInterval(minutes * 60), label: "Focus")
                            isInlineAddFocused = false
                        }
                    }
                }
                .padding(.vertical, 2)
            }

            // 2. Active Focus Timer & Upcoming Reminders (only visible when active/non-empty)
            if focusTimer.isActive || reminderStore.hasUpcoming {
                Section {
                    if let timer = focusTimer.snapshot, timer.isActive {
                        activeFocusTimerRow(timer)
                    }

                    ForEach(reminderStore.upcoming) { reminder in
                        upcomingReminderRow(reminder)
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    deleteReminder(reminder.id)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                    }
                }
            }

            // 3. Checklist Items OR Empty State
            if store.hasItems {
                Section {
                    ForEach(store.visibleItems()) { item in
                        iPadChecklistRow(
                            item: item,
                            accentColor: theme.accent,
                            isEditing: editingItemID == item.id,
                            editingText: editingItemID == item.id ? $editingText : .constant(item.text),
                            onToggle: {
                                toggleTodo(item)
                            },
                            onBeginEdit: {
                                editingItemID = item.id
                                editingText = item.text
                            },
                            onCommitEdit: {
                                let value = editingText
                                editingItemID = nil
                                editingText = ""
                                store.updateText(item.id, text: value)
                            },
                            onCancelEdit: {
                                editingItemID = nil
                                editingText = ""
                            }
                        )
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                store.delete(item.id)
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                        .swipeActions(edge: .leading, allowsFullSwipe: false) {
                            Button {
                                editingItemID = item.id
                                editingText = item.text
                            } label: {
                                Label("Edit", systemImage: "pencil")
                            }
                            .tint(theme.accent)
                        }
                        .contextMenu {
                            Menu("Due", systemImage: "calendar") {
                                let today = DayKey.make(Date())
                                Button("Today") { store.setDueDay(item.id, today) }
                                Button("Tomorrow") { store.setDueDay(item.id, DayKey.adding(days: 1, to: today)) }
                                Button("In a week") { store.setDueDay(item.id, DayKey.adding(days: 7, to: today)) }
                                Button("No date") { store.setDueDay(item.id, nil) }
                            }
                            Menu("Repeat", systemImage: "repeat") {
                                ForEach(TaskRecurrence.allCases) { option in
                                    Button(option.displayName) { store.setRecurrence(item.id, option) }
                                }
                                Button("Off") { store.setRecurrence(item.id, nil) }
                            }
                        }
                    }
                } footer: {
                    HStack(spacing: 12) {
                        if store.clearableCount > 0 {
                            Button {
                                confirmingClearAll = false
                                store.clearCompleted()
                            } label: {
                                Text("Clear done (\(store.clearableCount))")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(theme.accent)
                            }
                        }

                        Spacer()

                        Button {
                            if confirmingClearAll {
                                confirmingClearAll = false
                                store.clearAll()
                            } else {
                                confirmingClearAll = true
                                Task { @MainActor in
                                    try? await Task.sleep(for: .seconds(3.2))
                                    confirmingClearAll = false
                                }
                            }
                        } label: {
                            Text(confirmingClearAll ? "Tap again to clear all" : "Clear all")
                                .font(.footnote.weight(confirmingClearAll ? .semibold : .regular))
                                .foregroundStyle(confirmingClearAll ? .red : .secondary)
                        }
                    }
                    .padding(.top, 6)
                    .padding(.bottom, 120)
                }
            } else {
                Section {
                    emptyTasksPlaceholder
                        .frame(maxWidth: .infinity)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: 20, leading: 16, bottom: 110, trailing: 16))
                }
            }
        }
        #if os(iOS)
        .listStyle(.insetGrouped)
        #endif
    }

    private func activeFocusTimerRow(_ timer: FocusTimerSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: timer.isPaused ? "pause.circle.fill" : "timer")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(theme.accent)

                Text(timer.label)
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Spacer(minLength: 6)

                Text(timer.formattedRemaining)
                    .font(.title3.weight(.bold).monospacedDigit())
                    .foregroundStyle(timer.isPaused ? .secondary : theme.accent)
                    .contentTransition(.numericText())
            }

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(theme.accent.opacity(0.16))
                        .frame(height: 5)
                    Capsule()
                        .fill(theme.accent)
                        .frame(
                            width: max(5, proxy.size.width * timer.remainingFraction),
                            height: 5
                        )
                        .opacity(timer.isPaused ? 0.55 : 1.0)
                        .animation(.linear(duration: 0.45), value: timer.remainingFraction)
                }
            }
            .frame(height: 5)

            HStack(spacing: 8) {
                Button {
                    focusTimer.togglePause()
                } label: {
                    Label(
                        timer.isPaused ? "Resume" : "Pause",
                        systemImage: timer.isPaused ? "play.fill" : "pause.fill"
                    )
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(theme.accent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(theme.accent.opacity(0.13)))
                }
                .buttonStyle(.plain)

                Button {
                    focusTimer.addMinutes(5)
                } label: {
                    Text("+5m")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Color.primary.opacity(0.08)))
                }
                .buttonStyle(.plain)

                Spacer(minLength: 4)

                Button {
                    focusTimer.stop()
                } label: {
                    Label("Stop", systemImage: "stop.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Color.primary.opacity(0.07)))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 4)
    }

    private func upcomingReminderRow(_ reminder: ReminderItem) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "bell.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(theme.accent)

            Text(Self.reminderTimeFormatter.string(from: reminder.fireDate))
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(theme.accent)

            Text("·")
                .foregroundStyle(.tertiary)

            Text(reminder.text)
                .font(.body)
                .foregroundStyle(.primary)
                .lineLimit(2)

            Spacer(minLength: 0)
        }
        .padding(.vertical, 2)
    }

    private var emptyTasksPlaceholder: some View {
        VStack(spacing: 14) {
            companionAvatar(
                size: 64,
                isLookingUp: true,
                isHappy: reaction != .none,
                isFocused: focusTimer.isRunning,
                isSleepy: isCurrentlySleepy
            )

            VStack(spacing: 6) {
                Text("No tasks yet")
                    .font(.title3.weight(.semibold))
                Text("Type above, tap Clippy below, or press ⌘N to add a task, focus timer, or reminder.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 300)
            }

            Button {
                showQuickAdd = true
            } label: {
                Label("Quick Add", systemImage: "plus")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(theme.accent))
            }
            .buttonStyle(.plain)
            .padding(.top, 2)
        }
        .padding(.vertical, 12)
    }

    // MARK: - Floating Clippy Companion FAB

    private var floatingCompanionFAB: some View {
        ZStack {
            // Subtle 0.65s 8-dot radial sparkle burst when completing the last open task
            ZStack {
                ForEach(0..<8, id: \.self) { index in
                    let angle = Double(index) * (.pi / 4.0) + (.pi / 8.0)
                    let radius: CGFloat = 32 + 15 * sparkleProgress
                    let dotSize: CGFloat = index.isMultiple(of: 2) ? 5.2 : 3.8
                    let dotColor: Color = index.isMultiple(of: 2)
                        ? theme.accent
                        : Color(red: 0.96, green: 0.76, blue: 0.22)

                    Circle()
                        .fill(dotColor)
                        .frame(width: dotSize, height: dotSize)
                        .scaleEffect(1.0 - 0.35 * sparkleProgress)
                        .offset(
                            x: CGFloat(cos(angle)) * radius,
                            y: CGFloat(sin(angle)) * radius
                        )
                }
            }
            .opacity(sparkleVisible ? max(0, 1.0 - Double(sparkleProgress)) : 0)
            .allowsHitTesting(false)

            // Soft floating "z" hint during late-night sleepy mode when idle
            if showSleepyHint {
                Text("z")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(theme.accent.opacity(colorScheme == .dark ? 0.85 : 0.75))
                    .offset(x: 24, y: sleepyDrift ? -43 : -39)
                    .opacity(sleepyDrift ? 0.82 : 0.36)
                    .transition(.opacity)
                    .allowsHitTesting(false)
            }

            // Reaction pill above FAB (suppressed while interactive speech bubble is open)
            if let label = reactionLabel, activeBubble == nil {
                Text(label)
                    .font(.caption2.weight(.bold).monospacedDigit())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(reactionTint))
                    .offset(y: -46)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .allowsHitTesting(false)
            }

            Button {
                showQuickAdd = true
            } label: {
                ZStack(alignment: focusTimer.isActive ? .topTrailing : .bottomTrailing) {
                    ZStack {
                        Circle()
                            .fill(.ultraThinMaterial)
                            .frame(width: 66, height: 66)
                            .overlay(
                                Circle()
                                    .strokeBorder(theme.accent.opacity(0.45), lineWidth: 1.5)
                            )
                            .shadow(
                                color: Color.black.opacity(colorScheme == .dark ? 0.45 : 0.18),
                                radius: 10,
                                x: 0,
                                y: 5
                            )

                        // Live circular Focus Timer progress ring around FAB
                        if let timer = focusTimer.snapshot, timer.isActive {
                            Circle()
                                .stroke(theme.accent.opacity(0.18), lineWidth: 3.8)
                                .frame(width: 72, height: 72)

                            Circle()
                                .trim(from: 0, to: timer.remainingFraction)
                                .stroke(
                                    theme.accent,
                                    style: StrokeStyle(lineWidth: 3.8, lineCap: .round)
                                )
                                .rotationEffect(.degrees(-90))
                                .frame(width: 72, height: 72)
                                .opacity(timer.isPaused ? 0.55 : 1.0)
                                .animation(.linear(duration: 0.45), value: timer.remainingFraction)
                        }

                        companionAvatar(
                            size: fabAvatarSize,
                            isLookingUp: showQuickAdd,
                            isHappy: reaction != .none,
                            isFocused: focusTimer.isRunning,
                            isSleepy: isCurrentlySleepy
                        )
                        .offset(y: bounceActive ? -3 : 0)
                    }

                    Image(systemName: "plus")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 22, height: 22)
                        .background(Circle().fill(theme.accent))
                        .overlay(Circle().strokeBorder(systemBackgroundColor, lineWidth: 2))
                        .offset(x: 2, y: focusTimer.isActive ? -2 : 2)
                }
                .scaleEffect(bounceActive ? 1.09 : 1.0)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(fabAccessibilityLabel)

            // Compact tabular Focus Timer countdown pill directly below FAB when active
            if let timer = focusTimer.snapshot, timer.isActive {
                Text(timer.isPaused ? "⏸ \(timer.formattedRemaining)" : timer.formattedRemaining)
                    .font(.caption2.weight(.bold).monospacedDigit())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        Capsule()
                            .fill(timer.isPaused ? Color.secondary : theme.accent)
                    )
                    .overlay(
                        Capsule()
                            .strokeBorder(systemBackgroundColor, lineWidth: 1.5)
                    )
                    .offset(y: 41)
                    .transition(.opacity.combined(with: .scale(scale: 0.85)))
                    .allowsHitTesting(false)
            }
        }
        .animation(.easeOut(duration: 0.18), value: reaction)
        .animation(.easeOut(duration: 0.22), value: showSleepyHint)
    }

    private var fabAvatarSize: CGFloat {
        #if canImport(UIKit)
        return activeCustomAvatarImage != nil ? 56 : 40
        #else
        return 40
        #endif
    }

    private var fabAccessibilityLabel: String {
        if let timer = focusTimer.snapshot, timer.isActive {
            return "Quick add. Focus timer \(timer.formattedRemaining) remaining."
        }
        return "Quick add to-do, \(store.openCount) open tasks"
    }

    @ViewBuilder
    private func companionAvatar(
        size: CGFloat,
        isLookingUp: Bool,
        isHappy: Bool,
        isFocused: Bool,
        isSleepy: Bool
    ) -> some View {
        #if canImport(UIKit)
        CompanionCharacterView(
            style: preferences.companionStyle,
            theme: theme,
            size: size,
            isBlinking: isBlinking,
            isLookingUp: isLookingUp,
            isHappy: isHappy,
            isFocused: isFocused,
            isSleepy: isSleepy,
            customImage: activeCustomAvatarImage
        )
        #else
        CompanionCharacterView(
            style: preferences.companionStyle,
            theme: theme,
            size: size,
            isBlinking: isBlinking,
            isLookingUp: isLookingUp,
            isHappy: isHappy,
            isFocused: isFocused,
            isSleepy: isSleepy
        )
        #endif
    }

    // MARK: - Actions & Engine Wiring

    private func wireFocusTimerCallbacks() {
        focusTimer.onCompleted = { label, duration in
            dailyStats.recordFocusSession(duration: duration)
            triggerReaction(.timerDone)
            showBubble(.timerFinished(label: label, duration: duration))
            triggerNotificationHaptic(.success)
        }
    }

    private func submitDraft(forceAsTask: Bool = false) {
        let raw = draftText
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        if !forceAsTask {
            switch SmartInputParser.parse(raw) {
            case .timer(let duration, let label):
                draftText = ""
                startFocusTimer(duration: duration, label: label)
                if preferences.autoHideOnSubmit {
                    showQuickAdd = false
                    isInlineAddFocused = false
                }
                return

            case .reminder(let fireDate, let text):
                draftText = ""
                scheduleReminder(text: text, fireDate: fireDate)
                if preferences.autoHideOnSubmit {
                    showQuickAdd = false
                    isInlineAddFocused = false
                }
                return

            case .query(let question):
                guard !question.isEmpty else { return }
                draftText = ""
                dailyStats.resetIfNeeded()
                let due = store.dueCounts()
                let answer = ClippyQueryEngine.answer(
                    question: question,
                    calendarAuthorized: false,
                    meetings: [],
                    openTasksCount: store.openCount,
                    completedTodayCount: dailyStats.stats.tasksCompleted,
                    focusSecondsToday: dailyStats.stats.focusSeconds,
                    overdueCount: due.overdue,
                    dueTodayCount: due.today
                )
                let detail = answer.needsCalendarPermission
                    ? "Calendar Q&A is available on Mac. On iPad try \"? tasks\"!"
                    : (answer.detail ?? "Ask Clippy with ? tasks")
                showQuickAdd = false
                isInlineAddFocused = false
                showBubble(.queryAnswer(title: answer.title, detail: detail))
                return

            case .tasks:
                break
            }
        }

        let added = store.addFromRawInput(raw, detectsSchedule: !forceAsTask)
        guard !added.isEmpty else { return }
        draftText = ""
        triggerReaction(.added(added.count))
        if preferences.autoHideOnSubmit {
            showQuickAdd = false
            isInlineAddFocused = false
        }
    }

    private func startFocusTimer(duration: TimeInterval, label: String = "Focus") {
        focusTimer.start(duration: duration, label: label)
        triggerReaction(.timerStarted(FocusTimerSnapshot.formatDurationShort(duration)))
    }

    private func scheduleReminder(text: String, fireDate: Date) {
        let item = reminderStore.add(text: text, fireDate: fireDate)
        notificationHelper.scheduleReminderNotification(item: item)
        triggerReaction(.reminderSet)
    }

    private func deleteReminder(_ id: UUID) {
        notificationHelper.cancelReminderNotification(id: id)
        reminderStore.delete(id)
    }

    private func completeReminderFromBubble(_ id: UUID) {
        notificationHelper.cancelReminderNotification(id: id)
        reminderStore.delete(id)
        dismissBubble()
        triggerReaction(.completed)
    }

    private func snoozeReminderFromBubble(_ id: UUID, minutes: Int = 5) {
        reminderStore.snooze(id, minutes: minutes)
        if let updated = reminderStore.items.first(where: { $0.id == id }) {
            notificationHelper.scheduleReminderNotification(item: updated)
        }
        dismissBubble()
        triggerReaction(.reminderSet)
    }

    private func toggleTodo(_ item: TodoItem) {
        let wasCompleted = item.isCompleted
        store.toggle(item.id)
        if wasCompleted {
            dailyStats.recordTaskReopened(completedAt: item.completedAt)
        } else {
            dailyStats.recordTaskCompleted()
            if store.openCount == 0 && store.hasItems {
                triggerReaction(.allDone)
                triggerNotificationHaptic(.success)
            } else {
                triggerReaction(.completed)
            }
        }
    }

    private func pollDueReminders() {
        let due = reminderStore.dueItems(at: Date())
        guard !due.isEmpty else { return }
        for item in due {
            reminderStore.markFired(item.id)
            notificationHelper.cancelReminderNotification(id: item.id)
            showBubble(.reminderDue(item))
            triggerNotificationHaptic(.warning)
        }
    }

    private func checkDailyWrapUp(now: Date = Date()) {
        dailyStats.resetIfNeeded(now: now)
        guard preferences.dailyWrapUpEnabled else { return }
        let hour = Calendar.current.component(.hour, from: now)
        guard hour >= preferences.dailyWrapUpHour else { return }
        guard dailyStats.hasActivityToday else { return }
        guard preferences.lastWrapUpDateKey != dailyStats.todayKey else { return }
        guard !showQuickAdd, !showSettings, activeBubble == nil else { return }

        preferences.lastWrapUpDateKey = dailyStats.todayKey
        showBubble(
            .dailyWrapUp(
                tasksCompleted: dailyStats.stats.tasksCompleted,
                focusSeconds: dailyStats.stats.focusSeconds
            )
        )
    }

    private func previewDailyWrapUp() {
        dailyStats.resetIfNeeded()
        let tasks = dailyStats.hasActivityToday ? dailyStats.stats.tasksCompleted : 4
        let focus = dailyStats.hasActivityToday ? dailyStats.stats.focusSeconds : 50 * 60
        showSettings = false
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(220))
            showBubble(.dailyWrapUp(tasksCompleted: tasks, focusSeconds: focus))
        }
    }

    private func showBubble(_ payload: iPadBubblePayload) {
        withAnimation(.spring(response: 0.30, dampingFraction: 0.82)) {
            activeBubble = payload
        }
    }

    private func dismissBubble() {
        withAnimation(.easeOut(duration: 0.18)) {
            activeBubble = nil
        }
    }

    private func triggerReaction(_ newReaction: iPadCompanionReaction) {
        reactionClearTask?.cancel()
        reaction = newReaction

        withAnimation(.spring(response: 0.24, dampingFraction: 0.55)) {
            bounceActive = true
        }

        if newReaction == .allDone {
            triggerSparkleBurst()
        }

        reactionClearTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(260))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.18)) {
                bounceActive = false
            }
            try? await Task.sleep(for: .milliseconds(1350))
            guard !Task.isCancelled else { return }
            reaction = .none
        }
    }

    private func triggerSparkleBurst() {
        sparkleBurstToken += 1
        let burstID = sparkleBurstToken
        var resetTx = Transaction()
        resetTx.disablesAnimations = true
        withTransaction(resetTx) {
            sparkleProgress = 0
            sparkleVisible = true
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(16))
            guard sparkleBurstToken == burstID else { return }
            withAnimation(.easeOut(duration: 0.65)) {
                sparkleProgress = 1
            }
            try? await Task.sleep(for: .milliseconds(670))
            guard sparkleBurstToken == burstID else { return }
            sparkleVisible = false
            sparkleProgress = 0
        }
    }

    private func triggerNotificationHaptic(_ kind: HapticKind) {
        #if canImport(UIKit)
        let generator = UINotificationFeedbackGenerator()
        switch kind {
        case .success:
            generator.notificationOccurred(.success)
        case .warning:
            generator.notificationOccurred(.warning)
        }
        #endif
    }

    private enum HapticKind {
        case success
        case warning
    }

    private var groupedBackgroundColor: Color {
        #if canImport(UIKit)
        Color(uiColor: .systemGroupedBackground)
        #else
        Color.clear
        #endif
    }

    private var systemBackgroundColor: Color {
        #if canImport(UIKit)
        Color(uiColor: .systemBackground)
        #else
        Color.white
        #endif
    }
}

// MARK: - Smart Input Chip & Quick Focus Presets

private struct iPadSmartIntentChip: View {
    let intent: ParsedIntent
    let accentColor: Color
    let onSaveAsTask: () -> Void

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        formatter.dateStyle = .none
        return formatter
    }()

    var body: some View {
        switch intent {
        case .timer(let duration, let label):
            chipBody(
                icon: "timer",
                text: "Timer · \(FocusTimerSnapshot.formatDurationShort(duration)) — \(label)"
            )

        case .reminder(let fireDate, let text):
            chipBody(
                icon: "bell.fill",
                text: "Remind at \(Self.timeFormatter.string(from: fireDate)) — \(text)"
            )

        case .query(let question):
            chipBody(
                icon: "questionmark.circle.fill",
                text: question.isEmpty
                    ? "Ask Clippy · try \"? tasks\""
                    : "Ask · \(ClippyQueryEngine.previewLabel(for: question))"
            )

        case .tasks:
            EmptyView()
        }
    }

    private func chipBody(icon: String, text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.caption.weight(.semibold))
                .foregroundStyle(accentColor)

            Text(text)
                .font(.caption.weight(.medium))
                .foregroundStyle(.primary)
                .lineLimit(1)

            Spacer(minLength: 4)

            Button("Save as task") {
                onSaveAsTask()
            }
            .buttonStyle(.plain)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(accentColor.opacity(0.11))
        )
    }
}

private struct iPadQuickFocusPresetsRow: View {
    let accentColor: Color
    let onSelectMinutes: (Int) -> Void

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "timer")
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)

            Text("Quick focus:")
                .font(.caption)
                .foregroundStyle(.secondary)

            ForEach([15, 25, 45], id: \.self) { minutes in
                Button("\(minutes)m") {
                    onSelectMinutes(minutes)
                }
                .buttonStyle(.plain)
                .font(.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(accentColor)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Capsule().fill(accentColor.opacity(0.12)))
            }

            Spacer(minLength: 0)
        }
    }
}

// MARK: - In-App Interactive Speech Bubble

private struct iPadSpeechBubbleView: View {
    let payload: iPadBubblePayload
    let theme: ClippyTheme
    let onDismiss: () -> Void
    let onTimerAddFive: (String) -> Void
    let onReminderDone: (UUID) -> Void
    let onReminderSnooze: (UUID) -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .trailing, spacing: 0) {
            VStack(alignment: .leading, spacing: 11) {
                HStack(alignment: .top, spacing: 10) {
                    ZStack {
                        Circle()
                            .fill(theme.accent.opacity(0.16))
                            .frame(width: 32, height: 32)
                        Image(systemName: iconName)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(theme.accent)
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        Text(titleText)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(2)

                        Text(subtitleText)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }

                    Spacer(minLength: 4)

                    Button(action: onDismiss) {
                        Image(systemName: "xmark")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.secondary)
                            .frame(width: 24, height: 24)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Dismiss")
                }

                HStack(spacing: 8) {
                    actionButtons
                    Spacer(minLength: 0)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: 280, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(.ultraThinMaterial)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(theme.accent.opacity(0.45), lineWidth: 1.2)
            )
            .shadow(
                color: Color.black.opacity(colorScheme == .dark ? 0.42 : 0.16),
                radius: 12,
                x: 0,
                y: 6
            )

            iPadBubbleTailTriangle()
                .fill(colorScheme == .dark ? Color(white: 0.20) : Color(white: 0.94))
                .frame(width: 14, height: 7)
                .padding(.trailing, 26)
        }
    }

    private var iconName: String {
        switch payload {
        case .timerFinished: return "timer"
        case .reminderDue: return "bell.badge.fill"
        case .dailyWrapUp: return "sparkles"
        case .queryAnswer: return "questionmark.circle.fill"
        }
    }

    private var titleText: String {
        switch payload {
        case .timerFinished(let label, _):
            return "\(label) finished!"
        case .reminderDue(let item):
            return item.text
        case .dailyWrapUp:
            return "Nice work today!"
        case .queryAnswer(let title, _):
            return title
        }
    }

    private var subtitleText: String {
        switch payload {
        case .timerFinished(_, let duration):
            return "\(FocusTimerSnapshot.formatDurationShort(duration)) focus session complete"
        case .reminderDue:
            return "Reminder · Just now"
        case .dailyWrapUp(let tasksCompleted, let focusSeconds):
            return DailyStatsStore.formatSummary(
                tasksCompleted: tasksCompleted,
                focusSeconds: focusSeconds
            )
        case .queryAnswer(_, let detail):
            return detail
        }
    }

    @ViewBuilder
    private var actionButtons: some View {
        switch payload {
        case .timerFinished(let label, _):
            primaryBubbleButton("Done", action: onDismiss)
            secondaryBubbleButton("+5m more") {
                onTimerAddFive(label)
            }

        case .reminderDue(let item):
            primaryBubbleButton("Done") {
                onReminderDone(item.id)
            }
            secondaryBubbleButton("Snooze 5m") {
                onReminderSnooze(item.id)
            }

        case .dailyWrapUp:
            primaryBubbleButton("Done", action: onDismiss)

        case .queryAnswer:
            primaryBubbleButton("Got it", action: onDismiss)
        }
    }

    private func primaryBubbleButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 13)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(theme.accent)
                )
        }
        .buttonStyle(.plain)
    }

    private func secondaryBubbleButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(.medium))
                .foregroundStyle(.primary)
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.primary.opacity(0.09))
                )
        }
        .buttonStyle(.plain)
    }
}

private struct iPadBubbleTailTriangle: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

// MARK: - Checklist Row

private struct iPadChecklistRow: View {
    let item: TodoItem
    let accentColor: Color
    let isEditing: Bool
    @Binding var editingText: String
    let onToggle: () -> Void
    let onBeginEdit: () -> Void
    let onCommitEdit: () -> Void
    let onCancelEdit: () -> Void

    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onToggle) {
                ZStack {
                    Circle()
                        .fill(item.isCompleted ? accentColor : Color.primary.opacity(0.01))
                        .overlay(
                            Circle()
                                .strokeBorder(
                                    item.isCompleted ? accentColor : Color.secondary.opacity(0.55),
                                    lineWidth: 2
                                )
                        )
                        .frame(width: 24, height: 24)

                    if item.isCompleted {
                        Image(systemName: "checkmark")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.white)
                    }
                }
                .frame(width: 36, height: 36)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isEditing {
                TextField("Task", text: $editingText)
                    .focused($isFocused)
                    .submitLabel(.done)
                    .onSubmit { onCommitEdit() }
                    .onAppear { isFocused = true }

                Button("Cancel") { onCancelEdit() }
                    .buttonStyle(.plain)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                Text(item.text)
                    .font(.body)
                    .foregroundStyle(item.isCompleted ? .secondary : .primary)
                    .strikethrough(item.isCompleted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) {
                        onBeginEdit()
                    }

                if let scheduleLabel {
                    Label(scheduleLabel, systemImage: item.recurrence == nil ? "calendar" : "repeat")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(isOverdue ? Color.red : accentColor)
                        .fixedSize()
                }
            }
        }
        .padding(.vertical, 2)
    }

    private var isOverdue: Bool { item.isOverdue(today: DayKey.make(Date())) }

    private var scheduleLabel: String? {
        let due = item.isCompleted
            ? nil
            : item.dueDay.map { TaskScheduler.label(for: $0, today: DayKey.make(Date())) }
        return due ?? item.recurrence?.displayName
    }
}

// MARK: - Quick Add Sheet (with Smart Input & Focus Presets)

private struct iPadQuickAddSheet: View {
    @Binding var draftText: String
    let theme: ClippyTheme
    let style: CompanionStyle
    let customAvatarStore: iPadCustomAvatarStore
    let useCustomAvatar: Bool
    let isTimerActive: Bool
    let onSubmit: (_ forceAsTask: Bool) -> Void
    let onStartQuickFocus: (_ minutes: Int) -> Void

    @Environment(\.dismiss) private var dismiss
    @FocusState private var isInputFocused: Bool

    #if canImport(UIKit)
    private var activeCustomImage: UIImage? {
        useCustomAvatar ? customAvatarStore.image : nil
    }
    #endif

    private var detectedIntent: ParsedIntent {
        SmartInputParser.parse(draftText)
    }

    private var hasValidInput: Bool {
        switch detectedIntent {
        case .tasks(let items): return !items.isEmpty
        case .timer, .reminder: return true
        case .query(let question): return !question.isEmpty
        }
    }

    private var submitTitle: String {
        switch detectedIntent {
        case .timer(let duration, _):
            return "Start \(FocusTimerSnapshot.formatDurationShort(duration))"
        case .reminder:
            return "Remind"
        case .query:
            return "Ask"
        case .tasks(let items):
            return items.count > 1 ? "Add \(items.count) items" : "Save"
        }
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    #if canImport(UIKit)
                    CompanionCharacterView(
                        style: style,
                        theme: theme,
                        size: 32,
                        isLookingUp: true,
                        customImage: activeCustomImage
                    )
                    #else
                    CompanionCharacterView(
                        style: style,
                        theme: theme,
                        size: 32,
                        isLookingUp: true
                    )
                    #endif
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Quick Add")
                            .font(.headline)
                        Text("Tasks, \"25m focus\", or \"remind 4pm call Alex\" — one item per line for lists.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                ZStack(alignment: .topLeading) {
                    TextEditor(text: $draftText)
                        .focused($isInputFocused)
                        .font(.body)
                        .scrollContentBackground(.hidden)
                        .padding(10)
                        .frame(minHeight: 120)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(secondarySystemBackgroundColor)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(theme.accent.opacity(0.45), lineWidth: 1.2)
                        )

                    if draftText.isEmpty {
                        Text("Task, \"25m focus\", or \"in 15m check oven\"…")
                            .font(.body)
                            .foregroundStyle(.secondary.opacity(0.75))
                            .padding(.horizontal, 16)
                            .padding(.vertical, 18)
                            .allowsHitTesting(false)
                    }
                }

                iPadSmartIntentChip(
                    intent: detectedIntent,
                    accentColor: theme.accent,
                    onSaveAsTask: {
                        onSubmit(true)
                    }
                )

                if draftText.isEmpty && !isTimerActive {
                    iPadQuickFocusPresetsRow(accentColor: theme.accent) { minutes in
                        onStartQuickFocus(minutes)
                    }
                }

                HStack {
                    if !draftText.isEmpty {
                        Button("Clear") {
                            draftText = ""
                        }
                        .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Button {
                        onSubmit(false)
                    } label: {
                        Text(submitTitle)
                            .font(.body.weight(.semibold).monospacedDigit())
                            .foregroundStyle(.white)
                            .padding(.horizontal, 20)
                            .padding(.vertical, 10)
                            .background(
                                Capsule()
                                    .fill(hasValidInput ? theme.accent : theme.accent.opacity(0.35))
                            )
                    }
                    .disabled(!hasValidInput)
                    .keyboardShortcut(.return, modifiers: [.command])
                }

                Spacer(minLength: 0)
            }
            .padding(20)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") { dismiss() }
                }
            }
            .onAppear {
                isInputFocused = true
            }
        }
    }

    private var secondarySystemBackgroundColor: Color {
        #if canImport(UIKit)
        Color(uiColor: .secondarySystemBackground)
        #else
        Color.gray.opacity(0.12)
        #endif
    }
}

// MARK: - Appearance & Settings Sheet

private struct iPadAppearanceSettingsSheet: View {
    let preferences: AppPreferences
    let customAvatarStore: iPadCustomAvatarStore
    let dailyStats: DailyStatsStore
    let onPreviewDailyWrapUp: () -> Void

    @State private var selectedPhotoItem: PhotosPickerItem?
    @Environment(\.dismiss) private var dismiss

    private let avatarColumns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section("Avatar") {
                    LazyVGrid(columns: avatarColumns, spacing: 10) {
                        ForEach(CompanionStyle.allCases) { style in
                            let selected = !preferences.useCustomAvatar
                                && preferences.companionStyle == style
                            Button {
                                preferences.companionStyle = style
                                preferences.useCustomAvatar = false
                            } label: {
                                VStack(spacing: 6) {
                                    CompanionCharacterView(
                                        style: style,
                                        theme: preferences.theme,
                                        size: 32
                                    )
                                    Text(style.displayName)
                                        .font(.caption.weight(selected ? .semibold : .medium))
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .foregroundStyle(selected ? preferences.theme.accent : .primary)
                                .background(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(
                                            selected
                                                ? preferences.theme.accent.opacity(0.14)
                                                : secondarySystemBackgroundColor
                                        )
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .strokeBorder(
                                            selected ? preferences.theme.accent : .clear,
                                            lineWidth: 1.5
                                        )
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)

                    customPhotoRow
                }

                Section("Color — \(preferences.theme.displayName)") {
                    HStack(spacing: 14) {
                        ForEach(ClippyTheme.allCases) { option in
                            let selected = preferences.theme == option
                            Button {
                                preferences.theme = option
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
                                        .frame(width: 30, height: 30)

                                    if selected {
                                        Circle()
                                            .strokeBorder(.white, lineWidth: 2.2)
                                            .frame(width: 24, height: 24)
                                        Circle()
                                            .strokeBorder(option.accent, lineWidth: 2)
                                            .frame(width: 36, height: 36)
                                    }
                                }
                                .frame(width: 38, height: 38)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(option.displayName) color")
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 4)
                }

                Section("Daily Wrap-Up") {
                    Toggle("Daily wrap-up", isOn: Binding(
                        get: { preferences.dailyWrapUpEnabled },
                        set: { preferences.dailyWrapUpEnabled = $0 }
                    ))

                    if preferences.dailyWrapUpEnabled {
                        Picker("Evening time", selection: Binding(
                            get: { preferences.dailyWrapUpHour },
                            set: { preferences.dailyWrapUpHour = $0 }
                        )) {
                            ForEach(12...23, id: \.self) { hour in
                                Text(Self.formatHourLabel(hour)).tag(hour)
                            }
                        }
                    }

                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Today so far")
                                .font(.subheadline.weight(.medium))
                            Text(dailyStats.summaryText())
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Spacer(minLength: 8)

                        Button("Preview") {
                            onPreviewDailyWrapUp()
                        }
                        .buttonStyle(.plain)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(preferences.theme.accent)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(
                            Capsule().fill(preferences.theme.accent.opacity(0.13))
                        )
                    }
                }

                Section("Behavior") {
                    Toggle("Auto-close Quick Add after saving", isOn: Binding(
                        get: { preferences.autoHideOnSubmit },
                        set: { preferences.autoHideOnSubmit = $0 }
                    ))

                    Toggle("Notification sounds", isOn: Binding(
                        get: { preferences.soundEffectsEnabled },
                        set: { preferences.soundEffectsEnabled = $0 }
                    ))
                }

                Section("iPad Keyboard & Multitasking") {
                    LabeledContent("Quick Add", value: "⌘N")
                    LabeledContent("Save in Quick Add", value: "⌘↵")
                    LabeledContent("Refresh (Clear Checked)", value: "⇧⌘R")
                    LabeledContent("Settings", value: "⌘,")
                    Text("Tip: Drag Clippy from your iPad Dock into Slide Over to float it alongside any app. Type \"25m focus\" or \"remind 4pm call Alex\" for instant timers and reminders.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Customize Clippy")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
            .onChange(of: selectedPhotoItem) { _, newItem in
                guard let newItem else { return }
                Task { @MainActor in
                    if let data = try? await newItem.loadTransferable(type: Data.self),
                       customAvatarStore.saveImage(data: data) {
                        preferences.useCustomAvatar = true
                    }
                    selectedPhotoItem = nil
                }
            }
        }
    }

    private var customPhotoRow: some View {
        let isCustomActive = preferences.useCustomAvatar && customAvatarStore.hasImage

        return HStack(spacing: 10) {
            Button {
                if customAvatarStore.hasImage {
                    preferences.useCustomAvatar = true
                }
            } label: {
                HStack(spacing: 10) {
                    #if canImport(UIKit)
                    if let image = customAvatarStore.image {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 28, height: 28)
                            .clipShape(Circle())
                    } else {
                        Image(systemName: "photo.circle")
                            .font(.title3)
                            .foregroundStyle(.secondary)
                            .frame(width: 28, height: 28)
                    }
                    #else
                    Image(systemName: "photo.circle")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                        .frame(width: 28, height: 28)
                    #endif

                    Text("Custom photo")
                        .font(.subheadline.weight(isCustomActive ? .semibold : .medium))
                        .foregroundStyle(isCustomActive ? preferences.theme.accent : .primary)
                }
            }
            .buttonStyle(.plain)

            Spacer(minLength: 4)

            PhotosPicker(
                selection: $selectedPhotoItem,
                matching: .images
            ) {
                Text(customAvatarStore.hasImage ? "Change" : "Choose…")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(preferences.theme.accent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        Capsule().fill(preferences.theme.accent.opacity(0.13))
                    )
            }
            .buttonStyle(.plain)

            if customAvatarStore.hasImage {
                Button("Remove") {
                    customAvatarStore.removeImage()
                    preferences.useCustomAvatar = false
                }
                .buttonStyle(.plain)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(
                    Capsule().fill(Color.primary.opacity(0.07))
                )
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(isCustomActive ? preferences.theme.accent.opacity(0.12) : secondarySystemBackgroundColor)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(isCustomActive ? preferences.theme.accent : .clear, lineWidth: 1.5)
        )
    }

    private var secondarySystemBackgroundColor: Color {
        #if canImport(UIKit)
        Color(uiColor: .secondarySystemBackground)
        #else
        Color.gray.opacity(0.12)
        #endif
    }

    private static func formatHourLabel(_ hour: Int) -> String {
        if hour == 12 { return "12:00 PM" }
        return "\(hour - 12):00 PM"
    }
}
