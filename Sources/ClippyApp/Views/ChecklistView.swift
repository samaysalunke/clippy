import ClippyCore
import SwiftUI
import UniformTypeIdentifiers

struct ChecklistView: View {
    let coordinator: WindowCoordinator

    @ViewState private var editingItemID: UUID?
    @ViewState private var editingText: String = ""
    @ViewState private var confirmingClearAll: Bool = false
    @ViewState private var confirmResetTask: Task<Void, Never>?
    @ViewState private var draggedItemID: UUID?
    @Environment(\.colorScheme) private var colorScheme

    private var accentColor: Color { coordinator.preferences.theme.accent }
    private var readableAccent: Color { coordinator.preferences.theme.readableAccent(for: colorScheme) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if coordinator.store.items.count > 6 {
                ScrollView(.vertical) {
                    rowsStack
                }
                .frame(height: 280)
            } else {
                rowsStack
            }

            Divider()
                .opacity(0.45)

            footerBar
        }
        .onChange(of: coordinator.isEditingTask) { _, isEditing in
            if !isEditing && editingItemID != nil {
                editingItemID = nil
                editingText = ""
            }
        }
        .onDisappear {
            confirmResetTask?.cancel()
            confirmingClearAll = false
            draggedItemID = nil
        }
    }

    private var rowsStack: some View {
        VStack(spacing: 3) {
            ForEach(coordinator.store.items) { item in
                ChecklistRowView(
                    item: item,
                    accentColor: accentColor,
                    readableAccent: readableAccent,
                    isEditing: editingItemID == item.id,
                    isDragging: draggedItemID == item.id,
                    editingText: editingItemID == item.id ? $editingText : .constant(item.text),
                    onToggle: { coordinator.toggleTodo(item.id) },
                    onToggleStar: { coordinator.toggleTodoStar(item.id) },
                    onToggleDailyHabit: { coordinator.toggleTodoDailyHabit(item.id) },
                    onStartFocus: { coordinator.startFocusOnTodo(item) },
                    onRemind: { minutes in coordinator.remindTodo(item, inMinutes: minutes) },
                    onStartEditing: { beginEditing(item) },
                    onCommitEditing: { commitEditing(item.id) },
                    onCancelEditing: { cancelEditing() },
                    onDelete: {
                        if editingItemID == item.id {
                            cancelEditing()
                        }
                        coordinator.deleteTodo(item.id)
                    }
                )
                .onDrag {
                    draggedItemID = item.id
                    return NSItemProvider(object: item.id.uuidString as NSString)
                }
                .onDrop(
                    of: [.text],
                    delegate: ChecklistRowDropDelegate(
                        targetItemID: item.id,
                        draggedItemID: $draggedItemID,
                        onMove: { fromId, toId in
                            withAnimation(.easeInOut(duration: 0.16)) {
                                coordinator.moveTodo(fromId: fromId, toId: toId)
                            }
                        }
                    )
                )
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
    }

    private var footerBar: some View {
        HStack(spacing: 8) {
            Text(footerSummary)
                .font(.system(size: 11.5).monospacedDigit())
                .foregroundStyle(.secondary)

            if coordinator.store.canUndo {
                Button {
                    confirmingClearAll = false
                    coordinator.undoTodoChange()
                } label: {
                    HStack(spacing: 3.5) {
                        Image(systemName: "arrow.uturn.backward")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text("Undo")
                            .font(.system(size: 11.5, weight: .semibold))
                    }
                    .foregroundStyle(readableAccent)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(accentColor.opacity(colorScheme == .dark ? 0.20 : 0.11))
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(coordinator.store.lastUndoActionLabel ?? "Undo last change")
            }

            Spacer(minLength: 4)

            if coordinator.store.completedCount > 0 {
                Button("Clear done (\(coordinator.store.completedCount))") {
                    confirmingClearAll = false
                    coordinator.clearCompletedTodos()
                }
                .buttonStyle(.plain)
                .font(.system(size: 12, weight: .semibold).monospacedDigit())
                .foregroundStyle(readableAccent)
                .padding(.horizontal, 9)
                .padding(.vertical, 4.5)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(accentColor.opacity(colorScheme == .dark ? 0.22 : 0.12))
                )
                .contentShape(Rectangle())
            }

            // 2-click inline confirmation prevents accidental loss of open tasks
            Button {
                if confirmingClearAll {
                    confirmResetTask?.cancel()
                    confirmingClearAll = false
                    cancelEditing()
                    coordinator.clearAllTodos()
                } else {
                    confirmingClearAll = true
                    confirmResetTask?.cancel()
                    confirmResetTask = Task { @MainActor in
                        try? await Task.sleep(for: .seconds(3.2))
                        guard !Task.isCancelled else { return }
                        confirmingClearAll = false
                    }
                }
            } label: {
                Text(confirmingClearAll ? "Confirm clear?" : "Clear all")
                    .font(.system(size: 12, weight: confirmingClearAll ? .semibold : .medium))
                    .foregroundStyle(confirmingClearAll ? .white : .secondary)
                    .padding(.horizontal, confirmingClearAll ? 9 : 7)
                    .padding(.vertical, 4.5)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(confirmingClearAll ? Color.red.opacity(0.88) : .clear)
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .animation(.easeOut(duration: 0.14), value: confirmingClearAll)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }

    private var footerSummary: String {
        let open = coordinator.store.openCount
        let done = coordinator.store.completedCount
        if done == 0 {
            return open == 1 ? "1 task" : "\(open) tasks"
        }
        return "\(open) open · \(done) done"
    }

    private func beginEditing(_ item: TodoItem) {
        confirmingClearAll = false
        editingItemID = item.id
        editingText = item.text
        coordinator.isEditingTask = true
    }

    private func commitEditing(_ id: UUID) {
        let candidate = editingText
        editingItemID = nil
        editingText = ""
        coordinator.isEditingTask = false
        coordinator.updateTodoText(id, text: candidate)
    }

    private func cancelEditing() {
        editingItemID = nil
        editingText = ""
        coordinator.isEditingTask = false
    }
}

private struct ChecklistRowDropDelegate: DropDelegate {
    let targetItemID: UUID
    @Binding var draggedItemID: UUID?
    let onMove: (UUID, UUID) -> Void

    func dropEntered(info: DropInfo) {
        guard let fromId = draggedItemID, fromId != targetItemID else { return }
        onMove(fromId, targetItemID)
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        draggedItemID = nil
        return true
    }
}

private struct ChecklistRowView: View {
    let item: TodoItem
    let accentColor: Color
    let readableAccent: Color
    let isEditing: Bool
    let isDragging: Bool
    @Binding var editingText: String
    let onToggle: () -> Void
    let onToggleStar: () -> Void
    let onToggleDailyHabit: () -> Void
    let onStartFocus: () -> Void
    let onRemind: (Int) -> Void
    let onStartEditing: () -> Void
    let onCommitEditing: () -> Void
    let onCancelEditing: () -> Void
    let onDelete: () -> Void

    @ViewState private var isHovered = false
    @ViewState private var isCheckboxHovered = false
    @ViewState private var showingRemindPopover = false
    @FocusState private var isEditFieldFocused: Bool
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            Button(action: onToggle) {
                ZStack {
                    Circle()
                        .fill(
                            item.isCompleted
                                ? accentColor
                                : Color.primary.opacity(isCheckboxHovered ? 0.14 : 0.01)
                        )
                        .overlay(
                            Circle()
                                .strokeBorder(
                                    item.isCompleted
                                        ? accentColor
                                        : (isCheckboxHovered ? accentColor : Color.primary.opacity(colorScheme == .dark ? 0.42 : 0.34)),
                                    lineWidth: 1.75
                                )
                        )
                        .frame(width: 20, height: 20)

                    if item.isCompleted {
                        Image(systemName: "checkmark")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(.white)
                            .transition(.scale.combined(with: .opacity))
                    } else if isCheckboxHovered {
                        Image(systemName: "checkmark")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(readableAccent.opacity(0.75))
                    }
                }
                .frame(width: 30, height: 30)
                .contentShape(Rectangle())
                .animation(.spring(response: 0.22, dampingFraction: 0.72), value: item.isCompleted)
            }
            .buttonStyle(.plain)
            .onHover { hovering in
                isCheckboxHovered = hovering
            }
            .accessibilityLabel(item.isCompleted ? "Mark incomplete" : "Mark complete")

            if isEditing {
                TextField("Task", text: $editingText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 14))
                    .focused($isEditFieldFocused)
                    .onSubmit { onCommitEditing() }
                    .onExitCommand { onCancelEditing() }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color.primary.opacity(0.08))
                    )
                    .onAppear {
                        isEditFieldFocused = true
                    }
            } else {
                HStack(alignment: .center, spacing: 6) {
                    if item.isStarred {
                        Button(action: onToggleStar) {
                            Image(systemName: "star.fill")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(readableAccent)
                        }
                        .buttonStyle(.plain)
                        .help("Unstar task")
                    }

                    Text(item.text)
                        .font(.system(size: 14))
                        .foregroundStyle(item.isCompleted ? .secondary : .primary)
                        .strikethrough(item.isCompleted, color: .secondary.opacity(0.85))
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)

                    if item.isDailyHabit {
                        HStack(spacing: 2.5) {
                            Image(systemName: "repeat")
                                .font(.system(size: 9.5, weight: .semibold))
                            Text("Daily")
                                .font(.system(size: 10, weight: .semibold))
                        }
                        .foregroundStyle(readableAccent)
                        .padding(.horizontal, 5.5)
                        .padding(.vertical, 2)
                        .background(
                            Capsule()
                                .fill(accentColor.opacity(colorScheme == .dark ? 0.20 : 0.11))
                        )
                        .fixedSize()
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 4)
                .contentShape(Rectangle())
                .onTapGesture(count: 2) {
                    onStartEditing()
                }
                .help("Double-click to edit")
            }

            if (isHovered || showingRemindPopover) && !isEditing {
                HStack(spacing: 2) {
                    Button(action: onToggleStar) {
                        Image(systemName: item.isStarred ? "star.fill" : "star")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(item.isStarred ? readableAccent : .secondary)
                            .frame(width: 22, height: 22)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(item.isStarred ? "Unstar task" : "Star priority task")

                    if !item.isCompleted {
                        Button(action: onStartFocus) {
                            Image(systemName: "timer")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(.secondary)
                                .frame(width: 22, height: 22)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("Focus 25m on this task")

                        Button {
                            showingRemindPopover.toggle()
                        } label: {
                            Image(systemName: "bell")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(showingRemindPopover ? readableAccent : .secondary)
                                .frame(width: 22, height: 22)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("Remind me later")
                        .popover(isPresented: $showingRemindPopover, arrowEdge: .bottom) {
                            HStack(spacing: 4) {
                                remindChoiceButton(title: "15m", minutes: 15)
                                remindChoiceButton(title: "30m", minutes: 30)
                                remindChoiceButton(title: "1h", minutes: 60)
                            }
                            .padding(6)
                        }
                    }

                    Button(action: onToggleDailyHabit) {
                        Image(systemName: "repeat")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(item.isDailyHabit ? readableAccent : .secondary)
                            .frame(width: 22, height: 22)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(item.isDailyHabit ? "Stop repeating daily" : "Repeat daily")

                    Button(action: onStartEditing) {
                        Image(systemName: "pencil")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.secondary)
                            .frame(width: 22, height: 22)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Edit task")

                    Button(action: onDelete) {
                        Image(systemName: "trash")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.secondary)
                            .frame(width: 22, height: 22)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Delete task")
                }
                .transition(.opacity)
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .opacity(isDragging ? 0.5 : 1.0)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(isHovered ? Color.primary.opacity(0.06) : .clear)
        )
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) {
                isHovered = hovering
            }
        }
    }

    private func remindChoiceButton(title: String, minutes: Int) -> some View {
        Button {
            showingRemindPopover = false
            onRemind(minutes)
        } label: {
            Text(title)
                .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                .foregroundStyle(readableAccent)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(accentColor.opacity(colorScheme == .dark ? 0.22 : 0.12))
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
