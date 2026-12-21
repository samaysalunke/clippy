import SwiftUI

@main
struct ClippyiPadApp: App {
    @State private var store = TodoStore()
    @State private var preferences = AppPreferences()
    @State private var showQuickAdd = false
    @State private var showSettings = false

    var body: some Scene {
        WindowGroup {
            ClippyiPadRootView(
                store: store,
                preferences: preferences,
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
