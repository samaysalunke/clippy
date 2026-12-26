import AppKit
import ClippyCore
import Foundation
import Observation
import SwiftUI
import UniformTypeIdentifiers

public enum OverlayMode: Equatable, Sendable {
    case main
    case settings
    case insights
    case plan
}

public enum SettingsTab: String, CaseIterable, Identifiable, Sendable {
    case appearance = "Appearance"
    case general = "General"
    case ai = "AI"
    case data = "Data"
    public var id: String { rawValue }
}

public enum CompanionReaction: Equatable, Sendable {
    case none
    case added(Int)
    case completed
    case allDone
    case timerStarted(String)
    case reminderSet
    case timerDone
}

@MainActor
@Observable
public final class WindowCoordinator: NSObject, NSWindowDelegate {
    public static let summonNotificationName = Notification.Name("com.samaysalunke.clippy.summon")

    public let store: TodoStore
    public let reminderStore: ReminderStore
    public let dailyStats: DailyStatsStore
    public let customAvatarStore: CustomAvatarStore
    public let preferences: AppPreferences
    public let launchAtLogin: LaunchAtLoginManager
    public let hotKeyManager: HotKeyManager
    public let updateManager: UpdateManager
    public let focusTimer: FocusTimerEngine
    public let calendarWhispers: CalendarWhisperManager
    public let notifications: NotificationManager
    public let aiClient: AIClient

    public private(set) var isOverlayVisible: Bool = false
    public var overlayMode: OverlayMode = .main
    public var selectedSettingsTab: SettingsTab = .appearance
    /// Preserved across tab switches and accidental dismissals; cleared only on submit or explicit clear.
    public var draftText: String = ""
    public private(set) var focusRequestToken: Int = 0
    public var isRecordingShortcut: Bool = false
    public var isEditingTask: Bool = false
    public var isPresentingFilePicker: Bool = false
    public var hotKeyErrorMessage: String?
    public var checklistFilter: TaskFilter = .all
    public var checklistSearch: String = ""
    public private(set) var dataStatusMessage: String?
    public private(set) var reaction: CompanionReaction = .none
    public private(set) var reactionToken: Int = 0
    public private(set) var activeBubble: ClippyBubblePayload?
    public private(set) var activeQueryAnswer: ClippyQueryAnswer?
    /// Set while the user is typing follow-ups for a meeting that just ended.
    public private(set) var followUpMeeting: UpcomingMeeting?
    public private(set) var followUpsAdded: Int = 0
    /// Suggested plan being reviewed. Nil while an accepted plan is shown.
    public private(set) var planDraft: DayPlanDraft?
    public private(set) var planMeetings: [UpcomingMeeting] = []
    public private(set) var planMinutes: [UUID: Int] = [:]
    private var planTaskIDs: [UUID] = []

    public var activeCustomAvatarImage: NSImage? {
        preferences.useCustomAvatar ? customAvatarStore.image : nil
    }

    public var onStatusBarNeedsRefresh: (@MainActor () -> Void)?

    private var companionPanel: CompanionPanel?
    private var overlayPanel: OverlayPanel?
    private var overlayHostingView: NSHostingView<OverlayRootView>?
    private var bubblePanel: SpeechBubblePanel?
    private var bubbleHostingView: NSHostingView<SpeechBubbleView>?
    private var nowLabelPanel: SpeechBubblePanel?
    private var nowLabelHostingView: NSHostingView<NowTaskLabelView>?
    @ObservationIgnored private var nowClock = NowTaskClock()
    private var currentAnchorEdge: OverlayAnchorEdge = .bottom
    private var currentMeasuredOverlayHeight: CGFloat = 220
    private var previousApp: NSRunningApplication?
    private var lastDismissTimestamp: CFAbsoluteTime = 0
    private var reactionClearTask: Task<Void, Never>?
    private var reminderPollTask: Task<Void, Never>?
    private var dailyWrapUpTask: Task<Void, Never>?
    private var aiQueryTask: Task<Void, Never>?
    private var screenObserver: NSObjectProtocol?
    private var distributedSummonObserver: NSObjectProtocol?

    private var companionWindowSize: CGSize { preferences.companionSize.windowSize }
    private let overlayWidth: CGFloat = 384

    public init(
        store: TodoStore,
        reminderStore: ReminderStore,
        dailyStats: DailyStatsStore,
        customAvatarStore: CustomAvatarStore,
        preferences: AppPreferences,
        launchAtLogin: LaunchAtLoginManager,
        hotKeyManager: HotKeyManager,
        updateManager: UpdateManager,
        focusTimer: FocusTimerEngine,
        calendarWhispers: CalendarWhisperManager,
        notifications: NotificationManager,
        aiClient: AIClient
    ) {
        self.store = store
        self.reminderStore = reminderStore
        self.dailyStats = dailyStats
        self.customAvatarStore = customAvatarStore
        self.preferences = preferences
        self.launchAtLogin = launchAtLogin
        self.hotKeyManager = hotKeyManager
        self.updateManager = updateManager
        self.focusTimer = focusTimer
        self.calendarWhispers = calendarWhispers
        self.notifications = notifications
        self.aiClient = aiClient
        super.init()
    }

    public func start() {
        // People updating from an earlier version already know their way around.
        let isFirstRun = !preferences.hasCompletedOnboarding
            && !store.hasItems
            && preferences.lastUpdateCheckDate == nil
            && preferences.companionOrigin == nil
        if !isFirstRun { preferences.hasCompletedOnboarding = true }

        setupCompanionPanel()
        setupOverlayPanel()
        setupSpeechBubblePanel()
        observeNowLabel()
        registerConfiguredHotKey()
        observeSystemEvents()
        wireFocusAndTimeEngines()
        updateManager.startBackgroundChecks()

        if preferences.isCompanionVisible {
            companionPanel?.orderFrontRegardless()
        }
        onStatusBarNeedsRefresh?()
        if isFirstRun { showOverlay(mode: .main) }
    }

    public func finishOnboarding() {
        preferences.hasCompletedOnboarding = true
        requestInputFocus()
        scheduleOverlaySizeSync()
    }

    public func teardown() {
        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
        }
        if let distributedSummonObserver {
            DistributedNotificationCenter.default().removeObserver(distributedSummonObserver)
        }
        reactionClearTask?.cancel()
        reminderPollTask?.cancel()
        dailyWrapUpTask?.cancel()
        aiQueryTask?.cancel()
        focusTimer.stop()
        calendarWhispers.stop()
        updateManager.stopBackgroundChecks()
        hotKeyManager.unregisterAll()
    }

    // MARK: - Overlay Lifecycle

    public func toggleOverlay(
        preferredMode: OverlayMode = .main,
        ignoreDebounce: Bool = false,
        switchIfVisible: Bool = false
    ) {
        if !ignoreDebounce && !isOverlayVisible {
            let elapsed = CFAbsoluteTimeGetCurrent() - lastDismissTimestamp
            if elapsed < 0.22 {
                return
            }
        }

        if isOverlayVisible {
            if switchIfVisible && overlayMode != preferredMode {
                switchOverlayMode(to: preferredMode)
            } else {
                dismissOverlay(restoreFocus: true)
            }
        } else {
            showOverlay(mode: preferredMode)
        }
    }

    public func showOverlay(mode: OverlayMode = .main) {
        guard let overlayPanel else { return }

        // Keep speech bubble out of the way while the main overlay is open
        dismissBubble()
        followUpMeeting = nil
        nowClock.restart()

        store.resetDailyHabitsIfNeeded()
        store.sortCompletedToBottom()
        overlayMode = mode
        isEditingTask = false
        resetChecklistFilter()
        dataStatusMessage = nil

        if let frontmost = NSWorkspace.shared.frontmostApplication,
           frontmost.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            previousApp = frontmost
        }

        let targetScreen = resolveTargetScreen()
        let visibleFrame = targetScreen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let anchorCompanionFrame: CGRect? = preferences.isCompanionVisible ? companionPanel?.frame : nil

        let initialSize = CGSize(width: overlayWidth, height: currentMeasuredOverlayHeight)
        let placement = PanelPlacement.overlayPlacement(
            size: initialSize,
            anchoredTo: anchorCompanionFrame,
            in: visibleFrame
        )
        currentAnchorEdge = placement.anchorEdge

        overlayPanel.setFrame(placement.frame, display: true)
        overlayPanel.alphaValue = 0
        isOverlayVisible = true

        NSApp.activate()
        overlayPanel.makeKeyAndOrderFront(nil)

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.14
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            overlayPanel.animator().alphaValue = 1
        }

        if mode == .main {
            requestInputFocus()
        }
        scheduleOverlaySizeSync()
    }

    public func dismissOverlay(restoreFocus: Bool) {
        guard isOverlayVisible, let overlayPanel else { return }

        if isRecordingShortcut {
            endShortcutRecording()
        }
        isEditingTask = false
        isOverlayVisible = false
        aiQueryTask?.cancel()
        activeQueryAnswer = nil
        followUpMeeting = nil
        lastDismissTimestamp = CFAbsoluteTimeGetCurrent()

        overlayPanel.orderOut(nil)

        if restoreFocus, let previousApp, !previousApp.isTerminated {
            previousApp.activate()
        }
        previousApp = nil
    }

    public func switchOverlayMode(to mode: OverlayMode) {
        if isRecordingShortcut && mode != .settings {
            endShortcutRecording()
        }
        isEditingTask = false
        dataStatusMessage = nil
        if mode != .main {
            activeQueryAnswer = nil
        }
        overlayMode = mode
        if mode == .main {
            requestInputFocus()
        }
        scheduleOverlaySizeSync()
    }

    public func requestInputFocus() {
        focusRequestToken += 1
    }

    // MARK: - Dynamic Resize & Header Dragging

    public func updateOverlayContentHeight(_ measuredHeight: CGFloat) {
        let clampedHeight = min(max(ceil(measuredHeight), 156), 680)
        currentMeasuredOverlayHeight = clampedHeight

        guard isOverlayVisible, let overlayPanel else { return }
        guard abs(overlayPanel.frame.height - clampedHeight) >= 1.5 else { return }

        let screen = overlayPanel.screen ?? resolveTargetScreen()
        let visibleFrame = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

        let resized = PanelPlacement.resizedOverlayFrame(
            currentFrame: overlayPanel.frame,
            newSize: CGSize(width: overlayWidth, height: clampedHeight),
            anchorEdge: currentAnchorEdge,
            in: visibleFrame
        )
        overlayPanel.setFrame(resized, display: true, animate: false)
    }

    public func scheduleOverlaySizeSync() {
        DispatchQueue.main.async { [weak self] in
            guard let self, let hostingView = self.overlayHostingView else { return }
            hostingView.layoutSubtreeIfNeeded()
            let fitting = hostingView.fittingSize
            if fitting.height > 80 {
                self.updateOverlayContentHeight(fitting.height)
            }
        }
    }

    public func startHeaderDrag(with event: NSEvent) {
        overlayPanel?.performDrag(with: event)
    }

    // MARK: - Task, Timer & Reminder Actions

    public func submitDraft(forceAsTask: Bool = false) {
        let raw = draftText
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        if !forceAsTask && followUpMeeting == nil {
            switch SmartInputParser.parse(raw) {
            case .timer(let duration, let label):
                draftText = ""
                startFocusTimer(duration: duration, label: label)
                if preferences.autoHideOnSubmit && !preferences.isOverlayPinned {
                    dismissOverlay(restoreFocus: true)
                } else {
                    requestInputFocus()
                    scheduleOverlaySizeSync()
                }
                return

            case .reminder(let fireDate, let text):
                draftText = ""
                scheduleReminder(text: text, fireDate: fireDate)
                if preferences.autoHideOnSubmit && !preferences.isOverlayPinned {
                    dismissOverlay(restoreFocus: true)
                } else {
                    requestInputFocus()
                    scheduleOverlaySizeSync()
                }
                return

            case .query(let question):
                guard !question.isEmpty else { return }
                runQuery(question)
                return

            case .tasks:
                break
            }
        }

        let added = store.addFromRawInput(raw, detectsSchedule: !forceAsTask)
        guard !added.isEmpty else { return }
        resetChecklistFilter()
        preferences.hasCompletedOnboarding = true

        draftText = ""
        triggerReaction(.added(added.count))
        onStatusBarNeedsRefresh?()
        if followUpMeeting != nil { followUpsAdded += added.count }

        if preferences.autoHideOnSubmit && !preferences.isOverlayPinned && followUpMeeting == nil {
            dismissOverlay(restoreFocus: true)
        } else {
            requestInputFocus()
            scheduleOverlaySizeSync()
        }
    }

    public func startFocusTimer(duration: TimeInterval, label: String = "Focus") {
        focusTimer.start(duration: duration, label: label)
        triggerReaction(.timerStarted(FocusTimerSnapshot.formatDurationShort(duration)))
        onStatusBarNeedsRefresh?()
        scheduleOverlaySizeSync()
    }

    public func stopFocusTimer() {
        focusTimer.stop()
        onStatusBarNeedsRefresh?()
        scheduleOverlaySizeSync()
    }

    public func scheduleReminder(text: String, fireDate: Date) {
        reminderStore.add(text: text, fireDate: fireDate)
        triggerReaction(.reminderSet)
        onStatusBarNeedsRefresh?()
        scheduleOverlaySizeSync()
    }

    public func deleteReminder(_ id: UUID) {
        reminderStore.delete(id)
        scheduleOverlaySizeSync()
    }

    public func completeReminderFromBubble(_ id: UUID) {
        reminderStore.delete(id)
        dismissBubble()
        triggerReaction(.completed)
        scheduleOverlaySizeSync()
    }

    public func snoozeReminderFromBubble(_ id: UUID, minutes: Int = 5) {
        reminderStore.snooze(id, minutes: minutes)
        dismissBubble()
        triggerReaction(.reminderSet)
        scheduleOverlaySizeSync()
    }

    public func showBubble(_ payload: ClippyBubblePayload) {
        activeBubble = payload
        guard let bubblePanel, let bubbleHostingView else { return }

        // Defer one runloop tick so SwiftUI renders the new payload before measuring fittingSize
        DispatchQueue.main.async { [weak self] in
            guard let self, self.activeBubble == payload else { return }
            bubbleHostingView.layoutSubtreeIfNeeded()
            let fitting = bubbleHostingView.fittingSize
            let size = CGSize(
                width: max(300, ceil(fitting.width)),
                height: max(108, ceil(fitting.height))
            )

            let screen = self.resolveTargetScreen()
            let visibleFrame = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
            let anchor: CGRect? = self.preferences.isCompanionVisible ? self.companionPanel?.frame : nil
            let placement = PanelPlacement.overlayPlacement(size: size, anchoredTo: anchor, in: visibleFrame)

            bubblePanel.setFrame(placement.frame, display: true)
            bubblePanel.alphaValue = 0
            bubblePanel.orderFrontRegardless()

            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.18
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                bubblePanel.animator().alphaValue = 1
            }
        }
    }

    public func dismissBubble() {
        activeBubble = nil
        bubblePanel?.orderOut(nil)
    }

    public func joinMeeting(_ meeting: UpcomingMeeting) {
        if let url = meeting.joinURL {
            NSWorkspace.shared.open(url)
        }
        // User already joined — suppress any remaining stages (like "At start") for this event.
        calendarWhispers.muteEvent(meeting.id)
        dismissBubble()
    }

    public func muteMeetingReminders(_ meetingID: String) {
        calendarWhispers.muteEvent(meetingID)
        calendarWhispers.skipFollowUp(meetingID)
        dismissBubble()
    }

    public func addMeetingFollowUp(_ meeting: UpcomingMeeting) {
        let text = MeetingFlowFormatter.followUpTaskText(for: meeting)
        // Meeting titles are kept word for word, even ones ending in a day name.
        if !store.addFromRawInput(text, detectsSchedule: false).isEmpty {
            triggerReaction(.added(1))
            onStatusBarNeedsRefresh?()
        }
        dismissBubble()
        scheduleOverlaySizeSync()
    }

    public func openFromMorningKickoff() {
        dismissBubble()
        showOverlay(mode: .main)
    }

    public func previewMorningKickoff() {
        let todayMeetings = calendarWhispers.fetchTodayMeetings()
        let due = store.dueCounts()
        let content = MeetingFlowFormatter.buildMorningKickoff(
            todayMeetings: todayMeetings,
            openTasksCount: store.openCount,
            overdueCount: due.overdue,
            dueTodayCount: due.today
        ) ?? MorningKickoffContent(
            title: "Good morning!",
            detail: "3 meetings today (first: Design Sync at 10:30 AM) · 4 open tasks"
        )
        if isOverlayVisible {
            dismissOverlay(restoreFocus: false)
        }
        notifications.playChime(.dailyWrapUp)
        showBubble(.morningKickoff(title: content.title, detail: content.detail))
    }

    // MARK: - After a meeting

    public func beginFollowUps(for meeting: UpcomingMeeting) {
        showOverlay(mode: .main)
        followUpsAdded = 0
        followUpMeeting = meeting
        scheduleOverlaySizeSync()
    }

    private func checkMeetingFollowUp() {
        guard preferences.afterMeetingPromptEnabled,
              let meeting = calendarWhispers.nextFollowUpPrompt(canPrompt: canShowPrompt) else { return }
        showBubble(.meetingEnded(meeting))
        if !preferences.isCompanionVisible {
            notifications.postSystemNotification(
                title: "\(meeting.title) ended", body: "Any follow-ups? Open Clippy to add them."
            )
        }
    }

    /// Unprompted bubbles never cover something the user hasn't dealt with yet.
    private var canShowPrompt: Bool { !isOverlayVisible && activeBubble == nil }

    // MARK: - One thing now

    public var nowTask: TodoItem? {
        guard let id = preferences.nowTaskID else { return nil }
        return store.items.first { $0.id == id && !$0.isCompleted }
    }

    public func setNowTask(_ id: UUID?) {
        preferences.nowTaskID = id
        nowClock.restart()
        scheduleOverlaySizeSync()
    }

    public func keepGoingFromBubble() {
        nowClock.restart()
        dismissBubble()
    }

    public func finishNowTask() {
        dismissBubble()
        guard let nowTask else { return }
        toggleTodo(nowTask.id)
        scheduleOverlaySizeSync()
    }

    private func checkInOnNowTask(now: Date = Date()) {
        guard preferences.nowCheckInsEnabled, let task = nowTask else {
            nowClock.restart()
            return
        }
        let anyInput = CGEventType(rawValue: ~0)!
        let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput)
        let isPaused = idle > 5 * 60 || focusTimer.isRunning || calendarWhispers.isInMeeting
        guard nowClock.tick(at: now, isPaused: isPaused, canPrompt: canShowPrompt) else { return }
        showBubble(.nowCheckIn(task))
        if !preferences.isCompanionVisible {
            notifications.postSystemNotification(title: "Still on this?", body: task.text)
        }
    }

    // MARK: - Plan my day

    /// The accepted plan, if it was made today.
    public var todayPlan: DayPlan? {
        preferences.dayPlan.flatMap { $0.dayKey == DayKey.make(Date()) ? $0 : nil }
    }

    public var openTaskIDs: Set<UUID> {
        Set(store.items.filter { !$0.isCompleted }.map(\.id))
    }

    public func openPlanner() {
        dismissBubble()
        planMeetings = calendarWhispers.fetchTodayMeetings()
        if todayPlan == nil { suggestPlan() } else { planDraft = nil }
        if isOverlayVisible {
            switchOverlayMode(to: .plan)
        } else {
            showOverlay(mode: .plan)
        }
    }

    /// Starts a fresh suggestion from the current time. An accepted plan stays until the new one is used.
    public func suggestPlan() {
        planMeetings = calendarWhispers.fetchTodayMeetings()
        planMinutes = [:]
        planTaskIDs = DayPlanner.candidates(
            from: store.items, nowTaskID: nowTask?.id, today: DayKey.make(Date())
        ).map(\.id)
        refreshPlanDraft()
    }

    private func refreshPlanDraft() {
        let tasks = planTaskIDs.compactMap { id in store.items.first { $0.id == id && !$0.isCompleted } }
        planDraft = DayPlanner.draft(
            tasks: tasks,
            meetings: planMeetings,
            minutes: planMinutes,
            dayEndHour: preferences.dailyWrapUpHour,
            now: Date()
        )
        scheduleOverlaySizeSync()
    }

    public func cyclePlanMinutes(_ id: UUID) {
        let choices = DayPlanner.minuteChoices
        let current = planMinutes[id] ?? DayPlanner.defaultMinutes
        let index = choices.firstIndex(of: current) ?? 0
        planMinutes[id] = choices[(index + 1) % choices.count]
        refreshPlanDraft()
    }

    public func removeFromPlanDraft(_ id: UUID) {
        planTaskIDs.removeAll { $0 == id }
        refreshPlanDraft()
    }

    public func acceptPlan(now: Date = Date()) {
        guard let blocks = planDraft?.blocks, let first = blocks.first else { return }
        var plan = DayPlan(dayKey: DayKey.make(now), blocks: blocks)
        if first.start.timeIntervalSince(now) <= 5 * 60 {
            plan.markAnnounced(first.id)
            setNowTask(first.id)
        }
        preferences.dayPlan = plan
        planDraft = nil
        triggerReaction(.reminderSet)
        switchOverlayMode(to: .main)
    }

    public func clearPlan() {
        preferences.dayPlan = nil
        planDraft = nil
        switchOverlayMode(to: .main)
    }

    public func connectCalendarForPlan() {
        calendarWhispers.promptOrOpenSystemSettings { [weak self] in
            self?.suggestPlan()
        }
    }

    public func startPlannedTask(_ item: TodoItem, focusMinutes: Int? = nil) {
        dismissBubble()
        setNowTask(item.id)
        if let focusMinutes {
            startFocusTimer(duration: TimeInterval(focusMinutes * 60), label: item.text)
        }
    }

    private func checkPlan(now: Date = Date()) {
        guard var plan = todayPlan,
              let block = plan.blockToAnnounce(at: now, openTaskIDs: openTaskIDs),
              let item = store.items.first(where: { $0.id == block.id }) else { return }
        let isAlreadyOnIt = nowTask?.id == item.id
        guard isAlreadyOnIt || (canShowPrompt && !calendarWhispers.isInMeeting) else { return }
        plan.markAnnounced(item.id)
        preferences.dayPlan = plan
        guard !isAlreadyOnIt else { return }
        notifications.playChime(.reminderDue)
        showBubble(.planBlock(item, minutes: block.minutes))
        if !preferences.isCompanionVisible {
            notifications.postSystemNotification(title: "Next on your plan", body: item.text)
        }
    }

    public func runQuery(_ question: String) {
        aiQueryTask?.cancel()
        let now = Date()
        dailyStats.resetIfNeeded(now: now)

        // Route explicit AI commands or general questions to AI Mode when opted in
        if preferences.aiModeEnabled {
            let localKind = ClippyQueryEngine.classify(question, now: now)
            let aiKind = AIRequestKind.parse(question)
            let shouldUseAI: Bool = switch aiKind {
            case .breakDown, .polish, .summarize, .extractTasks:
                true
            case .ask:
                localKind == .help
            }

            if shouldUseAI {
                let clipboardText: String? = aiKind.usesClipboardWhenInlineTextMissing
                    ? NSPasteboard.general.string(forType: .string)
                    : nil

                activeQueryAnswer = ClippyQueryAnswer(
                    queryText: question,
                    icon: .spark,
                    title: "Thinking…",
                    detail: "\(aiClient.activeProvider.displayName) · \(aiKind.previewLabel)",
                    isLoading: true,
                    isAIResponse: true
                )
                draftText = ""
                requestInputFocus()
                scheduleOverlaySizeSync()

                aiQueryTask = Task { @MainActor [weak self] in
                    guard let self else { return }
                    let response = await self.aiClient.answer(
                        question: question,
                        clipboardText: clipboardText
                    )
                    guard !Task.isCancelled else { return }
                    self.activeQueryAnswer = response
                    self.scheduleOverlaySizeSync()
                }
                return
            }
        }

        let needsCalendar = ClippyQueryEngine.requiresCalendar(for: question, now: now)
        let authorized = calendarWhispers.hasCalendarAccess
        let meetings = (needsCalendar && authorized)
            ? calendarWhispers.fetchUpcomingMeetings(daysAhead: 14)
            : []

        let due = store.dueCounts(now: now)
        activeQueryAnswer = ClippyQueryEngine.answer(
            question: question,
            calendarAuthorized: authorized,
            meetings: meetings,
            openTasksCount: store.openCount,
            completedTodayCount: dailyStats.stats.tasksCompleted,
            focusSecondsToday: dailyStats.stats.focusSeconds,
            overdueCount: due.overdue,
            dueTodayCount: due.today,
            now: now
        )
        draftText = ""
        requestInputFocus()
        scheduleOverlaySizeSync()
    }

    public func dismissQueryAnswer() {
        aiQueryTask?.cancel()
        activeQueryAnswer = nil
        scheduleOverlaySizeSync()
    }

    public func addSuggestedTasks(_ tasks: [String]) {
        var addedCount = 0
        for task in tasks {
            if store.addItem(task) != nil {
                addedCount += 1
            }
        }
        guard addedCount > 0 else { return }
        triggerReaction(.added(addedCount))
        onStatusBarNeedsRefresh?()
        scheduleOverlaySizeSync()
    }

    public func openAISettings() {
        selectedSettingsTab = .ai
        if isOverlayVisible {
            switchOverlayMode(to: .settings)
        } else {
            showOverlay(mode: .settings)
        }
    }

    public func enableCalendarAndRetryQuery() {
        let pendingQuestion = activeQueryAnswer?.queryText ?? "next meeting"
        calendarWhispers.promptOrOpenSystemSettings { [weak self] in
            self?.runQuery(pendingQuestion)
        }
    }

    public func clearDraft() {
        draftText = ""
        requestInputFocus()
    }

    public func toggleTodo(_ id: UUID) {
        guard let existing = store.items.first(where: { $0.id == id }) else { return }
        let wasCompleted = existing.isCompleted
        store.toggle(id)
        if !wasCompleted, preferences.nowTaskID == id { setNowTask(nil) }
        onStatusBarNeedsRefresh?()

        if wasCompleted {
            dailyStats.recordTaskReopened(completedAt: existing.completedAt)
        } else {
            dailyStats.recordTaskCompleted()
            if store.openCount == 0 && store.hasItems {
                triggerReaction(.allDone)
            } else {
                triggerReaction(.completed)
            }
        }
    }

    public func deleteTodo(_ id: UUID) {
        store.delete(id)
        onStatusBarNeedsRefresh?()
        scheduleOverlaySizeSync()
    }

    public func updateTodoText(_ id: UUID, text: String) {
        store.updateText(id, text: text)
        scheduleOverlaySizeSync()
    }

    public func clearCompletedTodos() {
        store.clearCompleted()
        onStatusBarNeedsRefresh?()
        scheduleOverlaySizeSync()
    }

    public func clearAllTodos() {
        store.clearAll()
        onStatusBarNeedsRefresh?()
        scheduleOverlaySizeSync()
    }

    public func toggleTodoStar(_ id: UUID) {
        store.toggleStar(id)
        scheduleOverlaySizeSync()
    }

    public func toggleTodoDailyHabit(_ id: UUID) {
        store.toggleDailyHabit(id)
        scheduleOverlaySizeSync()
    }

    public func setTodoDueDay(_ id: UUID, _ dueDay: String?) {
        store.setDueDay(id, dueDay)
        scheduleOverlaySizeSync()
    }

    public func setTodoRecurrence(_ id: UUID, _ recurrence: TaskRecurrence?) {
        store.setRecurrence(id, recurrence)
        scheduleOverlaySizeSync()
    }

    public func resetChecklistFilter() {
        checklistFilter = .all
        checklistSearch = ""
    }

    public func moveTodo(fromId: UUID, toId: UUID) {
        store.move(fromId: fromId, toId: toId)
    }

    public func undoTodoChange() {
        guard store.undo() else { return }
        onStatusBarNeedsRefresh?()
        scheduleOverlaySizeSync()
    }

    public func startFocusOnTodo(_ item: TodoItem) {
        startFocusTimer(duration: 25 * 60, label: item.text)
    }

    public func remindTodo(_ item: TodoItem, inMinutes minutes: Int) {
        let fireDate = Date().addingTimeInterval(TimeInterval(max(1, minutes) * 60))
        scheduleReminder(text: item.text, fireDate: fireDate)
    }

    // MARK: - Data

    public func exportBackup() {
        let panel = NSSavePanel()
        panel.title = "Export Clippy Backup"
        panel.nameFieldStringValue = "Clippy Backup \(DayKey.make(Date())).json"
        panel.allowedContentTypes = [.json]
        guard let url = runFilePanel(panel) else { return }
        do {
            let backup = ClippyBackup(
                tasks: store.items, reminders: reminderStore.items, history: dailyStats.history
            )
            try backup.encoded().write(to: url, options: .atomic)
            dataStatusMessage = "Saved \(url.lastPathComponent)."
        } catch {
            dataStatusMessage = "Couldn't save the backup: \(error.localizedDescription)"
        }
        scheduleOverlaySizeSync()
    }

    public func importBackup() {
        let panel = NSOpenPanel()
        panel.title = "Import Clippy Backup"
        panel.prompt = "Import"
        panel.allowedContentTypes = [.json]
        guard let url = runFilePanel(panel) else { return }
        do {
            let backup = try ClippyBackup.decode(Data(contentsOf: url))
            let tasks = store.merge(backup.tasks)
            let reminders = reminderStore.merge(backup.reminders)
            dailyStats.merge(backup.history)
            dataStatusMessage = "Added \(tasks) \(tasks == 1 ? "task" : "tasks") and "
                + "\(reminders) \(reminders == 1 ? "reminder" : "reminders")."
            onStatusBarNeedsRefresh?()
        } catch {
            dataStatusMessage = error.localizedDescription
        }
        scheduleOverlaySizeSync()
    }

    public func copyChecklistAsMarkdown() {
        guard store.hasItems else {
            dataStatusMessage = "Your checklist is empty."
            scheduleOverlaySizeSync()
            return
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(ClippyBackup.markdown(for: store.items), forType: .string)
        dataStatusMessage = "Copied to the clipboard."
        scheduleOverlaySizeSync()
    }

    public func revealDataFolder() {
        let folder = store.storageURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        NSWorkspace.shared.open(folder)
    }

    /// Runs a file panel without the overlay closing underneath it.
    private func runFilePanel(_ panel: NSSavePanel) -> URL? {
        guard !isPresentingFilePicker else { return nil }
        isPresentingFilePicker = true
        defer { isPresentingFilePicker = false }
        NSApp.activate()
        let response = panel.runModal()
        if isOverlayVisible, let overlayPanel {
            NSApp.activate()
            overlayPanel.makeKeyAndOrderFront(nil)
        }
        return response == .OK ? panel.url : nil
    }

    // MARK: - Companion & Preferences

    public func setCompanionVisible(_ visible: Bool) {
        preferences.isCompanionVisible = visible
        if visible {
            reclampCompanionToVisibleScreen()
            companionPanel?.orderFrontRegardless()
        } else {
            companionPanel?.orderOut(nil)
        }
        onStatusBarNeedsRefresh?()
    }

    public func setCompanionStyle(_ style: CompanionStyle) {
        preferences.companionStyle = style
        preferences.useCustomAvatar = false
        onStatusBarNeedsRefresh?()
    }

    /// Resizes the floating character around its center so it stays where the user put it.
    public func setCompanionSize(_ size: CompanionSize) {
        guard preferences.companionSize != size else { return }
        preferences.companionSize = size
        guard let companionPanel else { return }
        let newSize = companionWindowSize
        let origin = CGPoint(
            x: companionPanel.frame.midX - newSize.width / 2,
            y: companionPanel.frame.midY - newSize.height / 2
        )
        companionPanel.setFrame(NSRect(origin: origin, size: newSize), display: true)
        reclampCompanionToVisibleScreen()
    }

    public func selectCustomAvatar() {
        guard customAvatarStore.hasImage else { return }
        preferences.useCustomAvatar = true
        onStatusBarNeedsRefresh?()
    }

    public func presentCustomAvatarPicker() {
        guard !isPresentingFilePicker else { return }
        isPresentingFilePicker = true

        let panel = NSOpenPanel()
        panel.title = "Choose Custom Avatar"
        panel.prompt = "Choose"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.png, .jpeg, .heic, .webP, .gif]

        NSApp.activate()
        let response = panel.runModal()
        if response == .OK, let url = panel.url {
            if customAvatarStore.saveImage(from: url) {
                preferences.useCustomAvatar = true
                onStatusBarNeedsRefresh?()
                scheduleOverlaySizeSync()
            }
        }

        if isOverlayVisible, let overlayPanel {
            NSApp.activate()
            overlayPanel.makeKeyAndOrderFront(nil)
        }
        isPresentingFilePicker = false
    }

    public func removeCustomAvatar() {
        customAvatarStore.removeImage()
        preferences.useCustomAvatar = false
        onStatusBarNeedsRefresh?()
        scheduleOverlaySizeSync()
    }

    public func previewDailyWrapUp() {
        dailyStats.resetIfNeeded()
        let tasks = dailyStats.hasActivityToday ? dailyStats.stats.tasksCompleted : 4
        let focus = dailyStats.hasActivityToday ? dailyStats.stats.focusSeconds : 50 * 60
        if isOverlayVisible {
            dismissOverlay(restoreFocus: false)
        }
        notifications.playChime(.dailyWrapUp)
        showBubble(.dailyWrapUp(tasksCompleted: tasks, focusSeconds: focus))
    }

    public func setTheme(_ theme: ClippyTheme) {
        preferences.theme = theme
        onStatusBarNeedsRefresh?()
    }

    public func togglePin() {
        preferences.isOverlayPinned.toggle()
    }

    public func beginShortcutRecording() {
        guard !isRecordingShortcut else { return }
        hotKeyErrorMessage = nil
        isRecordingShortcut = true
        hotKeyManager.suspend()
    }

    public func endShortcutRecording() {
        guard isRecordingShortcut else { return }
        isRecordingShortcut = false
        _ = hotKeyManager.resume()
    }

    @discardableResult
    public func applyNewHotKey(_ spec: HotKeySpec) -> Bool {
        isRecordingShortcut = false
        _ = hotKeyManager.resume()

        let previousSpec = preferences.hotKey
        switch hotKeyManager.register(spec: spec) {
        case .success:
            preferences.hotKey = spec
            hotKeyErrorMessage = nil
            onStatusBarNeedsRefresh?()
            return true
        case .failure(let error):
            hotKeyErrorMessage = error.localizedDescription
            _ = hotKeyManager.register(spec: previousSpec)
            return false
        }
    }

    public func resetHotKeyToDefault() {
        _ = applyNewHotKey(.default)
    }

    // MARK: - NSWindowDelegate

    public func windowDidResignKey(_ notification: Notification) {
        guard isOverlayVisible else { return }
        guard !preferences.isOverlayPinned, !isRecordingShortcut, !isPresentingFilePicker else { return }

        // Avoid closing right before CompanionPanel's click handler runs, which would cause a close-then-reopen bounce.
        if preferences.isCompanionVisible,
           let companionFrame = companionPanel?.frame,
           companionFrame.contains(NSEvent.mouseLocation) {
            return
        }

        dismissOverlay(restoreFocus: false)
    }

    // MARK: - Private Setup

    private func setupCompanionPanel() {
        let initialOrigin = computeInitialCompanionOrigin()
        let panel = CompanionPanel(
            contentRect: NSRect(origin: initialOrigin, size: companionWindowSize)
        )

        let rootView = CompanionBadgeView(coordinator: self)
        let hostingView = NSHostingView(rootView: rootView)
        hostingView.frame = NSRect(origin: .zero, size: companionWindowSize)
        hostingView.autoresizingMask = [.width, .height]
        panel.contentView = hostingView

        panel.onClick = { [weak self] in
            self?.toggleOverlay(preferredMode: .main, ignoreDebounce: true)
        }
        panel.onDragEnded = { [weak self] droppedOrigin in
            self?.handleCompanionDragEnded(droppedOrigin)
        }
        panel.contextMenuProvider = { [weak self] in
            self?.makeCompanionContextMenu() ?? NSMenu()
        }

        self.companionPanel = panel
    }

    private func setupOverlayPanel() {
        let initialRect = NSRect(x: 0, y: 0, width: overlayWidth, height: currentMeasuredOverlayHeight)
        let panel = OverlayPanel(contentRect: initialRect)
        panel.delegate = self

        let rootView = OverlayRootView(coordinator: self)
        let hostingView = NSHostingView(rootView: rootView)
        hostingView.frame = NSRect(origin: .zero, size: initialRect.size)
        hostingView.autoresizingMask = [.width, .height]
        panel.contentView = hostingView
        self.overlayHostingView = hostingView

        panel.onEscapePressed = { [weak self] in
            self?.handleEscapeKey()
        }
        panel.onKeyEquivalent = { [weak self] event in
            self?.handleOverlayKeyEquivalent(event) ?? false
        }

        self.overlayPanel = panel
    }

    private func setupSpeechBubblePanel() {
        let initialRect = NSRect(x: 0, y: 0, width: 300, height: 112)
        let panel = SpeechBubblePanel(contentRect: initialRect)
        let rootView = SpeechBubbleView(coordinator: self)
        let hostingView = NSHostingView(rootView: rootView)
        hostingView.frame = NSRect(origin: .zero, size: initialRect.size)
        hostingView.autoresizingMask = [.width, .height]
        panel.contentView = hostingView
        self.bubblePanel = panel
        self.bubbleHostingView = hostingView
    }

    private func wireFocusAndTimeEngines() {
        focusTimer.onTick = { [weak self] in
            self?.onStatusBarNeedsRefresh?()
        }
        focusTimer.onCompleted = { [weak self] label, duration in
            guard let self else { return }
            self.dailyStats.recordFocusSession(duration: duration)
            self.nowClock.restart()
            self.triggerReaction(.timerDone)
            self.notifications.playChime(.timerComplete)
            self.showBubble(.timerFinished(label: label, duration: duration))
            if !self.preferences.isCompanionVisible {
                self.notifications.postSystemNotification(
                    title: "\(label) finished!",
                    body: "\(FocusTimerSnapshot.formatDurationShort(duration)) focus session complete."
                )
            }
            self.onStatusBarNeedsRefresh?()
            self.scheduleOverlaySizeSync()
        }

        calendarWhispers.onMeetingWhisper = { [weak self] trigger in
            guard let self else { return }
            let meeting = trigger.meeting
            let stage = trigger.stage
            self.notifications.playChime(stage == .startingNow ? .meetingStarting : .meetingWhisper)
            self.showBubble(.meetingWhisper(meeting, stage: stage))
            if !self.preferences.isCompanionVisible {
                let stageNote = meeting.stageSubtitle(for: stage)
                let body: String
                if stage == .startingNow, meeting.joinURL != nil {
                    body = "Starting now — open Clippy to join."
                } else if meeting.joinURL != nil {
                    body = "\(stageNote) · Join link ready in Clippy."
                } else {
                    body = stageNote
                }
                self.notifications.postSystemNotification(
                    title: meeting.title,
                    body: body
                )
            }
            self.scheduleOverlaySizeSync()
        }
        calendarWhispers.onStateChanged = { [weak self] in
            self?.onStatusBarNeedsRefresh?()
            self?.scheduleOverlaySizeSync()
            self?.checkMeetingFollowUp()
        }
        calendarWhispers.startIfEnabled()

        reminderPollTask?.cancel()
        reminderPollTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, let self else { break }
                let due = self.reminderStore.dueItems(at: Date())
                for item in due {
                    self.reminderStore.markFired(item.id)
                    self.notifications.playChime(.reminderDue)
                    self.showBubble(.reminderDue(item))
                    if !self.preferences.isCompanionVisible {
                        self.notifications.postSystemNotification(
                            title: "Clippy Reminder",
                            body: item.text
                        )
                    }
                    self.scheduleOverlaySizeSync()
                }
            }
        }

        dailyWrapUpTask?.cancel()
        dailyWrapUpTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                guard !Task.isCancelled, let self else { break }
                self.store.resetDailyHabitsIfNeeded()
                self.checkMorningKickoff()
                self.checkPlan()
                self.checkInOnNowTask()
                self.checkDailyWrapUp()
            }
        }
    }

    private func checkMorningKickoff(now: Date = Date()) {
        dailyStats.resetIfNeeded(now: now)
        guard preferences.morningKickoffEnabled else { return }
        let hour = Calendar.current.component(.hour, from: now)
        guard hour >= preferences.morningKickoffHour && hour < 12 else { return }
        guard preferences.lastMorningKickoffDateKey != dailyStats.todayKey else { return }
        guard !isOverlayVisible, activeBubble == nil else { return }

        let todayMeetings = calendarWhispers.fetchTodayMeetings(now: now)
        let due = store.dueCounts(now: now)
        guard let content = MeetingFlowFormatter.buildMorningKickoff(
            todayMeetings: todayMeetings,
            openTasksCount: store.openCount,
            overdueCount: due.overdue,
            dueTodayCount: due.today,
            now: now
        ) else {
            return
        }

        preferences.lastMorningKickoffDateKey = dailyStats.todayKey
        notifications.playChime(.dailyWrapUp)
        showBubble(.morningKickoff(title: content.title, detail: content.detail))
        if !preferences.isCompanionVisible {
            notifications.postSystemNotification(title: content.title, body: content.detail)
        }
    }

    private func checkDailyWrapUp(now: Date = Date()) {
        dailyStats.resetIfNeeded(now: now)
        guard preferences.dailyWrapUpEnabled else { return }
        let hour = Calendar.current.component(.hour, from: now)
        guard hour >= preferences.dailyWrapUpHour else { return }
        guard dailyStats.hasActivityToday else { return }
        guard preferences.lastWrapUpDateKey != dailyStats.todayKey else { return }
        guard !isOverlayVisible, activeBubble == nil else { return }

        preferences.lastWrapUpDateKey = dailyStats.todayKey
        notifications.playChime(.dailyWrapUp)
        showBubble(
            .dailyWrapUp(
                tasksCompleted: dailyStats.stats.tasksCompleted,
                focusSeconds: dailyStats.stats.focusSeconds
            )
        )
        if !preferences.isCompanionVisible {
            notifications.postSystemNotification(
                title: "Nice work today!",
                body: dailyStats.summaryText()
            )
        }
    }

    private func registerConfiguredHotKey() {
        hotKeyManager.onHotKeyPressed = { [weak self] in
            self?.toggleOverlay(preferredMode: .main, ignoreDebounce: true)
        }

        switch hotKeyManager.register(spec: preferences.hotKey) {
        case .success:
            hotKeyErrorMessage = nil
        case .failure(let error):
            hotKeyErrorMessage = error.localizedDescription
        }
    }

    private func observeSystemEvents() {
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.reclampCompanionToVisibleScreen()
            }
        }

        distributedSummonObserver = DistributedNotificationCenter.default().addObserver(
            forName: Self.summonNotificationName,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.showOverlay(mode: .main)
            }
        }
    }

    private func handleEscapeKey() {
        if isRecordingShortcut {
            endShortcutRecording()
            return
        }
        if isEditingTask {
            isEditingTask = false
            return
        }
        if overlayMode != .main {
            switchOverlayMode(to: .main)
            return
        }
        dismissOverlay(restoreFocus: true)
    }

    private func handleOverlayKeyEquivalent(_ event: NSEvent) -> Bool {
        guard !isRecordingShortcut else { return false }

        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        guard flags == .command, let chars = event.charactersIgnoringModifiers?.lowercased() else {
            return false
        }

        switch chars {
        case "l", "n":
            switchOverlayMode(to: .main)
            return true
        case ",":
            switchOverlayMode(to: overlayMode == .settings ? .main : .settings)
            return true
        case "p":
            if overlayMode == .plan { switchOverlayMode(to: .main) } else { openPlanner() }
            return true
        case "i":
            switchOverlayMode(to: overlayMode == .insights ? .main : .insights)
            return true
        case "z":
            if overlayMode == .main && !isEditingTask && draftText.isEmpty && store.canUndo {
                undoTodoChange()
                return true
            }
            return false
        default:
            return false
        }
    }

    private func handleCompanionDragEnded(_ droppedOrigin: CGPoint) {
        guard let companionPanel else { return }
        let center = CGPoint(
            x: droppedOrigin.x + companionWindowSize.width / 2,
            y: droppedOrigin.y + companionWindowSize.height / 2
        )
        let screen = NSScreen.screens.first(where: { $0.frame.contains(center) })
            ?? companionPanel.screen
            ?? NSScreen.main
        let visibleFrame = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let clamped = PanelPlacement.clampCompanionOrigin(
            droppedOrigin,
            companionSize: companionWindowSize,
            in: visibleFrame
        )
        companionPanel.setFrameOrigin(clamped)
        preferences.companionOrigin = clamped
        updateNowLabel()

        if isOverlayVisible, let overlayPanel {
            let placement = PanelPlacement.overlayPlacement(
                size: overlayPanel.frame.size,
                anchoredTo: companionPanel.frame,
                in: visibleFrame
            )
            currentAnchorEdge = placement.anchorEdge
            overlayPanel.setFrame(placement.frame, display: true)
        }
    }

    private func computeInitialCompanionOrigin() -> CGPoint {
        if let saved = preferences.companionOrigin {
            let center = CGPoint(
                x: saved.x + companionWindowSize.width / 2,
                y: saved.y + companionWindowSize.height / 2
            )
            if let screen = NSScreen.screens.first(where: { $0.frame.contains(center) }) {
                return PanelPlacement.clampCompanionOrigin(
                    saved,
                    companionSize: companionWindowSize,
                    in: screen.visibleFrame
                )
            }
        }
        let visibleFrame = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        return PanelPlacement.defaultCompanionOrigin(in: visibleFrame, companionSize: companionWindowSize)
    }

    private func reclampCompanionToVisibleScreen() {
        guard let companionPanel else { return }
        let center = CGPoint(
            x: companionPanel.frame.midX,
            y: companionPanel.frame.midY
        )
        let screen = NSScreen.screens.first(where: { $0.frame.contains(center) }) ?? NSScreen.main
        let visibleFrame = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let clamped = PanelPlacement.clampCompanionOrigin(
            companionPanel.frame.origin,
            companionSize: companionWindowSize,
            in: visibleFrame
        )
        companionPanel.setFrameOrigin(clamped)
        preferences.companionOrigin = clamped
        updateNowLabel()
    }

    // MARK: - Current task label

    private var nowLabelText: String? {
        guard preferences.isCompanionVisible, preferences.showsNowTaskLabel, !isOverlayVisible else { return nil }
        return nowTask?.text
    }

    private func observeNowLabel() {
        withObservationTracking {
            _ = (nowLabelText, preferences.companionSize, preferences.theme)
        } onChange: { [weak self] in
            Task { @MainActor in self?.observeNowLabel() }
        }
        updateNowLabel()
    }

    private func updateNowLabel() {
        guard let companionPanel else { return }
        guard let text = nowLabelText else {
            if let nowLabelPanel {
                companionPanel.removeChildWindow(nowLabelPanel)
                nowLabelPanel.orderOut(nil)
            }
            return
        }

        let view = NowTaskLabelView(text: text, theme: preferences.theme)
        let hostingView: NSHostingView<NowTaskLabelView>
        let panel: SpeechBubblePanel
        if let existingView = nowLabelHostingView, let existingPanel = nowLabelPanel {
            hostingView = existingView
            panel = existingPanel
            hostingView.rootView = view
        } else {
            hostingView = NSHostingView(rootView: view)
            panel = SpeechBubblePanel(contentRect: .zero)
            panel.contentView = hostingView
            // Clicks pass straight through so the label never gets in the way.
            panel.ignoresMouseEvents = true
            nowLabelHostingView = hostingView
            nowLabelPanel = panel
        }

        let center = CGPoint(x: companionPanel.frame.midX, y: companionPanel.frame.midY)
        let screen = NSScreen.screens.first(where: { $0.frame.contains(center) }) ?? NSScreen.main
        panel.setFrame(
            PanelPlacement.nowLabelFrame(
                size: hostingView.fittingSize,
                companionFrame: companionPanel.frame,
                companionDiameter: preferences.companionSize.diameter,
                in: screen?.visibleFrame ?? companionPanel.frame
            ),
            display: true
        )
        // As a child window it follows the character while it's dragged.
        if panel.parent == nil { companionPanel.addChildWindow(panel, ordered: .above) }
    }

    private func resolveTargetScreen() -> NSScreen? {
        if preferences.isCompanionVisible, let companionPanel {
            let center = CGPoint(x: companionPanel.frame.midX, y: companionPanel.frame.midY)
            if let match = NSScreen.screens.first(where: { $0.frame.contains(center) }) {
                return match
            }
            if let screen = companionPanel.screen {
                return screen
            }
        }
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main
    }

    private func triggerReaction(_ newReaction: CompanionReaction) {
        reactionClearTask?.cancel()
        reaction = newReaction
        reactionToken += 1

        reactionClearTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(1400))
            guard !Task.isCancelled else { return }
            self?.reaction = .none
        }
    }

    private func makeCompanionContextMenu() -> NSMenu {
        let menu = NSMenu()

        let openTitle = store.openCount > 0
            ? "Open Clippy (\(store.openCount) open) · \(preferences.hotKey.displayString)"
            : "Open Clippy · \(preferences.hotKey.displayString)"
        let openItem = NSMenuItem(
            title: openTitle,
            action: #selector(contextOpenMain),
            keyEquivalent: ""
        )
        openItem.target = self
        menu.addItem(openItem)

        if let timer = focusTimer.snapshot, timer.isActive {
            let pauseTitle = timer.isPaused
                ? "Resume \(timer.label) (\(timer.formattedRemaining))"
                : "Pause \(timer.label) (\(timer.formattedRemaining))"
            let pauseItem = NSMenuItem(
                title: pauseTitle,
                action: #selector(contextToggleFocusTimer),
                keyEquivalent: ""
            )
            pauseItem.target = self
            menu.addItem(pauseItem)

            let stopItem = NSMenuItem(
                title: "Stop Focus Timer",
                action: #selector(contextStopFocusTimer),
                keyEquivalent: ""
            )
            stopItem.target = self
            menu.addItem(stopItem)
        } else {
            let focus25 = NSMenuItem(
                title: "Start 25m Focus Timer",
                action: #selector(contextStartFocus25),
                keyEquivalent: ""
            )
            focus25.target = self
            menu.addItem(focus25)
        }

        if let nowTask {
            let finishItem = NSMenuItem(
                title: "Finish \"\(nowTask.text.prefix(40))\"", action: #selector(contextFinishNowTask), keyEquivalent: ""
            )
            finishItem.target = self
            menu.addItem(finishItem)
        }
        let planItem = NSMenuItem(title: "Plan My Day…", action: #selector(contextPlanDay), keyEquivalent: "")
        planItem.target = self
        menu.addItem(planItem)

        menu.addItem(.separator())

        let avatarMenuItem = NSMenuItem(title: "Avatar", action: nil, keyEquivalent: "")
        let avatarSubmenu = NSMenu()
        for style in CompanionStyle.allCases {
            let item = NSMenuItem(
                title: style.displayName,
                action: #selector(contextSelectStyle(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.representedObject = style.rawValue
            item.state = (!preferences.useCustomAvatar && preferences.companionStyle == style) ? .on : .off
            avatarSubmenu.addItem(item)
        }
        if customAvatarStore.hasImage {
            avatarSubmenu.addItem(.separator())
            let customItem = NSMenuItem(
                title: "Custom Photo",
                action: #selector(contextSelectCustomAvatar),
                keyEquivalent: ""
            )
            customItem.target = self
            customItem.state = preferences.useCustomAvatar ? .on : .off
            avatarSubmenu.addItem(customItem)
        }
        avatarMenuItem.submenu = avatarSubmenu
        menu.addItem(avatarMenuItem)

        let sizeMenuItem = NSMenuItem(title: "Size", action: nil, keyEquivalent: "")
        let sizeSubmenu = NSMenu()
        for size in CompanionSize.allCases {
            let item = NSMenuItem(
                title: size.displayName,
                action: #selector(contextSelectSize(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.representedObject = size.rawValue
            item.state = preferences.companionSize == size ? .on : .off
            sizeSubmenu.addItem(item)
        }
        sizeMenuItem.submenu = sizeSubmenu
        menu.addItem(sizeMenuItem)

        let colorMenuItem = NSMenuItem(title: "Color", action: nil, keyEquivalent: "")
        let colorSubmenu = NSMenu()
        for theme in ClippyTheme.allCases {
            let item = NSMenuItem(
                title: theme.displayName,
                action: #selector(contextSelectTheme(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.representedObject = theme.rawValue
            item.image = theme.menuSwatchImage()
            item.state = preferences.theme == theme ? .on : .off
            colorSubmenu.addItem(item)
        }
        colorMenuItem.submenu = colorSubmenu
        menu.addItem(colorMenuItem)

        menu.addItem(.separator())

        let hideItem = NSMenuItem(
            title: "Hide Hovering Widget",
            action: #selector(contextHideCompanion),
            keyEquivalent: ""
        )
        hideItem.target = self
        menu.addItem(hideItem)

        let settingsItem = NSMenuItem(
            title: "Settings…",
            action: #selector(contextOpenSettings),
            keyEquivalent: ""
        )
        settingsItem.target = self
        menu.addItem(settingsItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(
            title: "Quit Clippy",
            action: #selector(contextQuit),
            keyEquivalent: ""
        )
        quitItem.target = self
        menu.addItem(quitItem)

        return menu
    }

    @objc private func contextOpenMain() {
        showOverlay(mode: .main)
    }

    @objc private func contextFinishNowTask() {
        finishNowTask()
    }

    @objc private func contextPlanDay() {
        openPlanner()
    }

    @objc private func contextStartFocus25() {
        startFocusTimer(duration: 25 * 60, label: "Focus")
    }

    @objc private func contextToggleFocusTimer() {
        focusTimer.togglePause()
        onStatusBarNeedsRefresh?()
    }

    @objc private func contextStopFocusTimer() {
        stopFocusTimer()
    }

    @objc private func contextSelectStyle(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let style = CompanionStyle(rawValue: raw) else {
            return
        }
        setCompanionStyle(style)
    }

    @objc private func contextSelectSize(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let size = CompanionSize(rawValue: raw) else {
            return
        }
        setCompanionSize(size)
    }

    @objc private func contextSelectCustomAvatar() {
        selectCustomAvatar()
    }

    @objc private func contextSelectTheme(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let theme = ClippyTheme(rawValue: raw) else {
            return
        }
        setTheme(theme)
    }

    @objc private func contextHideCompanion() {
        setCompanionVisible(false)
    }

    @objc private func contextOpenSettings() {
        showOverlay(mode: .settings)
    }

    @objc private func contextQuit() {
        NSApp.terminate(nil)
    }
}
