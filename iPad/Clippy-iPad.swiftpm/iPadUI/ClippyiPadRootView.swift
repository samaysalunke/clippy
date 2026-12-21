import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

struct ClippyiPadRootView: View {
    let store: TodoStore
    let preferences: AppPreferences
    @Binding var showQuickAdd: Bool
    @Binding var showSettings: Bool

    @State private var draftText: String = ""
    @State private var editingItemID: UUID?
    @State private var editingText: String = ""
    @State private var confirmingClearAll = false
    @State private var isBlinking = false
    @State private var bounceActive = false
    @State private var reactionText: String?
    @FocusState private var isInlineAddFocused: Bool

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme

    private var theme: ClippyTheme { preferences.theme }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottomTrailing) {
                Group {
                    if !store.hasItems {
                        emptyStateView
                    } else {
                        checklistBody
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(uiColor: .systemGroupedBackground))

                // Floating Clippy companion button in bottom-right corner (Slide Over & Full Screen friendly)
                floatingCompanionFAB
                    .padding(.trailing, 20)
                    .padding(.bottom, 20)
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
                            CompanionCharacterView(
                                style: preferences.companionStyle,
                                theme: theme,
                                size: 26,
                                isBlinking: isBlinking,
                                isHappy: reactionText != nil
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
                autoHide: preferences.autoHideOnSubmit,
                onSubmit: { submitDraft() }
            )
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showSettings) {
            iPadAppearanceSettingsSheet(preferences: preferences)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                store.sortCompletedToBottom()
            }
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(4.4))
                guard !Task.isCancelled else { break }
                isBlinking = true
                try? await Task.sleep(for: .milliseconds(130))
                isBlinking = false
            }
        }
    }

    private var checklistBody: some View {
        List {
            Section {
                HStack(spacing: 10) {
                    TextField("Add a task or paste a list…", text: $draftText, axis: .vertical)
                        .focused($isInlineAddFocused)
                        .lineLimit(1...4)
                        .submitLabel(.done)
                        .onSubmit { submitDraft() }

                    Button {
                        submitDraft()
                    } label: {
                        Text(TodoInputParser.parse(draftText).count > 1
                             ? "Add \(TodoInputParser.parse(draftText).count)"
                             : "Add")
                            .font(.subheadline.weight(.semibold).monospacedDigit())
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(
                                Capsule().fill(
                                    TodoInputParser.parse(draftText).isEmpty
                                        ? theme.accent.opacity(0.35)
                                        : theme.accent
                                )
                            )
                    }
                    .buttonStyle(.plain)
                    .disabled(TodoInputParser.parse(draftText).isEmpty)
                }
                .padding(.vertical, 2)
            }

            Section {
                ForEach(store.items) { item in
                    iPadChecklistRow(
                        item: item,
                        accentColor: theme.accent,
                        isEditing: editingItemID == item.id,
                        editingText: editingItemID == item.id ? $editingText : .constant(item.text),
                        onToggle: {
                            let wasCompleted = item.isCompleted
                            store.toggle(item.id)
                            if !wasCompleted {
                                triggerReaction(store.openCount == 0 ? "All done" : "Done")
                            }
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
                }
            } footer: {
                HStack(spacing: 12) {
                if store.completedCount > 0 {
                    Button {
                        confirmingClearAll = false
                        store.clearCompleted()
                    } label: {
                        Text("Clear done (\(store.completedCount))")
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
                .padding(.bottom, 84)
            }
        }
        #if os(iOS)
        .listStyle(.insetGrouped)
        #endif
    }

    private var emptyStateView: some View {
        VStack(spacing: 16) {
            CompanionCharacterView(
                style: preferences.companionStyle,
                theme: theme,
                size: 64,
                isBlinking: isBlinking,
                isLookingUp: true
            )

            VStack(spacing: 6) {
                Text("No tasks yet")
                    .font(.title3.weight(.semibold))
                Text("Tap Clippy below or press ⌘N to jot down a quick list.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 280)
            }

            Button {
                showQuickAdd = true
            } label: {
                Label("Quick Add To-Do", systemImage: "plus")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(theme.accent))
            }
            .padding(.top, 4)
        }
        .padding(24)
    }

    private var floatingCompanionFAB: some View {
        ZStack(alignment: .top) {
            if let reactionText {
                Text(reactionText)
                    .font(.caption2.weight(.bold).monospacedDigit())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(theme.accent))
                    .offset(y: -34)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            Button {
                showQuickAdd = true
            } label: {
                ZStack(alignment: .bottomTrailing) {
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

                        CompanionCharacterView(
                            style: preferences.companionStyle,
                            theme: theme,
                            size: 40,
                            isBlinking: isBlinking,
                            isLookingUp: showQuickAdd,
                            isHappy: reactionText != nil
                        )
                    }

                    Image(systemName: "plus")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 22, height: 22)
                        .background(Circle().fill(theme.accent))
                        .overlay(Circle().strokeBorder(Color(uiColor: .systemBackground), lineWidth: 2))
                        .offset(x: 2, y: 2)
                }
                .scaleEffect(bounceActive ? 1.1 : 1.0)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Quick add to-do")
        }
        .animation(.easeOut(duration: 0.18), value: reactionText)
    }

    private func submitDraft() {
        let added = store.addFromRawInput(draftText)
        guard !added.isEmpty else { return }
        draftText = ""
        triggerReaction("+\(added.count)")
        if preferences.autoHideOnSubmit {
            showQuickAdd = false
            isInlineAddFocused = false
        }
    }

    private func triggerReaction(_ label: String) {
        reactionText = label
        withAnimation(.spring(response: 0.24, dampingFraction: 0.55)) {
            bounceActive = true
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(260))
            withAnimation(.easeOut(duration: 0.18)) {
                bounceActive = false
            }
            try? await Task.sleep(for: .milliseconds(1100))
            reactionText = nil
        }
    }
}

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
            }
        }
        .padding(.vertical, 2)
    }
}

private struct iPadQuickAddSheet: View {
    @Binding var draftText: String
    let theme: ClippyTheme
    let style: CompanionStyle
    let autoHide: Bool
    let onSubmit: () -> Void

    @Environment(\.dismiss) private var dismiss
    @FocusState private var isInputFocused: Bool

    private var parsedCount: Int {
        TodoInputParser.parse(draftText).count
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    CompanionCharacterView(style: style, theme: theme, size: 30, isLookingUp: true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Quick Add")
                            .font(.headline)
                        Text("One item per line — bullets & numbers are cleaned automatically.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                TextEditor(text: $draftText)
                    .focused($isInputFocused)
                    .font(.body)
                    .scrollContentBackground(.hidden)
                    .padding(12)
                    .frame(minHeight: 130)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Color(uiColor: .secondarySystemBackground))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(theme.accent.opacity(0.45), lineWidth: 1.2)
                    )

                HStack {
                    if !draftText.isEmpty {
                        Button("Clear") {
                            draftText = ""
                        }
                        .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Button {
                        onSubmit()
                    } label: {
                        Text(parsedCount > 1 ? "Add \(parsedCount) items" : "Save")
                            .font(.body.weight(.semibold).monospacedDigit())
                            .foregroundStyle(.white)
                            .padding(.horizontal, 20)
                            .padding(.vertical, 10)
                            .background(
                                Capsule()
                                    .fill(parsedCount > 0 ? theme.accent : theme.accent.opacity(0.35))
                            )
                    }
                    .disabled(parsedCount == 0)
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
}

private struct iPadAppearanceSettingsSheet: View {
    let preferences: AppPreferences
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
                            let selected = preferences.companionStyle == style
                            Button {
                                preferences.companionStyle = style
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
                                        .fill(selected ? preferences.theme.accent.opacity(0.14) : Color(uiColor: .secondarySystemBackground))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .strokeBorder(selected ? preferences.theme.accent : .clear, lineWidth: 1.5)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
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
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 4)
                }

                Section("Behavior") {
                    Toggle("Auto-close Quick Add after saving", isOn: Binding(
                        get: { preferences.autoHideOnSubmit },
                        set: { preferences.autoHideOnSubmit = $0 }
                    ))
                }

                Section("iPad Keyboard & Multitasking") {
                    LabeledContent("Quick Add", value: "⌘N")
                    LabeledContent("Save in Quick Add", value: "⌘↵")
                    LabeledContent("Refresh (Clear Checked)", value: "⇧⌘R")
                    LabeledContent("Settings", value: "⌘,")
                    Text("Tip: Drag Clippy from your iPad Dock into Slide Over to float it alongside any app.")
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
        }
    }
}
