import SwiftUI

@main
struct ClippyiPadApp: App {
    @State private var store: TodoStore
    @State private var reminderStore: ReminderStore
    @State private var dailyStats: DailyStatsStore
    @State private var preferences: AppPreferences
    @State private var customAvatarStore: iPadCustomAvatarStore
    @State private var notificationHelper: iPadNotificationHelper
    @State private var focusTimer: iPadFocusTimerEngine
    @State private var showQuickAdd = false
    @State private var showSettings = false

    init() {
        let prefs = AppPreferences()
        let notifier = iPadNotificationHelper(preferences: prefs)
        let timer = iPadFocusTimerEngine(notificationHelper: notifier)

        _store = State(initialValue: TodoStore())
        _reminderStore = State(initialValue: ReminderStore())
        _dailyStats = State(initialValue: DailyStatsStore())
        _preferences = State(initialValue: prefs)
        _customAvatarStore = State(initialValue: iPadCustomAvatarStore())
        _notificationHelper = State(initialValue: notifier)
        _focusTimer = State(initialValue: timer)
    }

    var body: some Scene {
        WindowGroup {
            ClippyiPadRootView(
                store: store,
                reminderStore: reminderStore,
                dailyStats: dailyStats,
                preferences: preferences,
                customAvatarStore: customAvatarStore,
                notificationHelper: notificationHelper,
                focusTimer: focusTimer,
                showQuickAdd: $showQuickAdd,
                showSettings: $showSettings
            )
            .tint(preferences.theme.accent)
        }
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Quick Add To-Do") {
                    showQuickAdd = true
                }
                .keyboardShortcut("n", modifiers: [.command])

                Button("Refresh Checklist (Clear Checked)") {
                    store.clearCompleted()
                }
                .keyboardShortcut("r", modifiers: [.command, .shift])
                .disabled(store.completedCount == 0)

                Button("Customize Avatar & Color") {
                    showSettings = true
                }
                .keyboardShortcut(",", modifiers: [.command])
            }
        }
    }
}
