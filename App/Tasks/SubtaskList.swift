import Core
import DesignSystem
import SwiftUI

/// A task's checklist in the detail (Q3): shown only when there are subtasks or one is
/// being added. No heading. Each step is a circle and an editable title; the field
/// at the end adds the next one (Return adds and stays, Escape or Return on an empty
/// field leaves). Emptying a title removes that step; undo brings it back.
///
/// While a step's title has focus, the Task menu's complete and delete commands act on
/// that step (⌘↩, ⌘⌫), so the checklist works from the keyboard.
struct SubtaskList: View {
    let task: TaskItem
    let store: TaskStore
    /// Set to `.newSubtask` by ⇧⌘C or the "+" menu: opens and focuses the add field.
    @Binding var request: TaskDetailRequest?

    @Environment(\.undoManager) private var undoManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isAdding = false
    @State private var newTitle = ""
    @FocusState private var focus: Focus?

    enum Focus: Hashable {
        case subtask(UUID)
        case new
    }

    var body: some View {
        let subtasks = store.library.subtasks(ofTask: task.id)
        Group {
            if !subtasks.isEmpty || isAdding {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: Spacing.s) {
                            ForEach(subtasks) { subtask in
                                SubtaskRow(subtask: subtask, store: store, focus: $focus)
                            }
                            newSubtaskField
                                .id(Focus.new)
                        }
                    }
                    .frame(maxHeight: Layout.Detail.subtasksMaxHeight)
                    .fixedSize(horizontal: false, vertical: true)
                    .scrollBounceBehavior(.basedOnSize)
                    .onChange(of: subtasks.count) { old, new in
                        // Keep the add field in view while steps are typed one after another.
                        if new > old, focus == .new { proxy.scrollTo(Focus.new) }
                    }
                }
            }
        }
        .onChange(of: request) { _, request in
            guard request == .newSubtask else { return }
            self.request = nil
            isAdding = true
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(50))
                focus = .new
            }
        }
        .onChange(of: focus) { old, new in
            // Leaving the add field with nothing typed closes it when there are no steps.
            if old == .new, new != .new, newTitle.trimmingCharacters(in: .whitespaces).isEmpty {
                isAdding = false
            }
        }
    }

    private var newSubtaskField: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
            Image(systemName: "circle")
                .foregroundStyle(Palette.textTertiary)
                .accessibilityHidden(true)
            TextField(text: $newTitle, prompt: Text("Add Subtask")) { Text("Add Subtask") }
                .textFieldStyle(.plain)
                .font(Typography.body)
                .focused($focus, equals: .new)
                .onSubmit(addSubtask)
                .onExitCommand(perform: finishAdding)
        }
    }

    private func addSubtask() {
        guard !newTitle.trimmingCharacters(in: .whitespaces).isEmpty else { return finishAdding() }
        _ = try? store.editor.addSubtask(title: newTitle, toTask: task.id, undoManager: undoManager)
        newTitle = ""
        focus = .new
    }

    private func finishAdding() {
        newTitle = ""
        isAdding = false
        focus = nil
    }
}

/// One step of the checklist: circle and title. A completed step stays in place, dimmed.
private struct SubtaskRow: View {
    let subtask: Subtask
    let store: TaskStore
    var focus: FocusState<SubtaskList.Focus?>.Binding

    @Environment(\.undoManager) private var undoManager
    @State private var title: String

    init(subtask: Subtask, store: TaskStore, focus: FocusState<SubtaskList.Focus?>.Binding) {
        self.subtask = subtask
        self.store = store
        self.focus = focus
        _title = State(initialValue: subtask.title)
    }

    private var isFocused: Bool { focus.wrappedValue == .subtask(subtask.id) }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
            CompletionCircle(isCompleted: subtask.isCompleted, action: toggle)
            TextField(text: $title, prompt: Text("Subtask")) { Text("Subtask") }
                .textFieldStyle(.plain)
                .font(Typography.body)
                .foregroundStyle(subtask.isCompleted ? Palette.textSecondary : Palette.textPrimary)
                .focused(focus, equals: .subtask(subtask.id))
                .onSubmit(commit)
                .focusedValue(\.focusedSubtask, isFocused ? SubtaskActions(
                    isCompleted: subtask.isCompleted,
                    toggleCompleted: toggle,
                    delete: delete
                ) : nil)
        }
        .onChange(of: isFocused) { wasFocused, focused in
            if wasFocused, !focused { commit() }
        }
        .onDisappear { if isFocused { commit() } }
        // Changes made elsewhere (undo) show up unless the step is being typed in.
        .onChange(of: subtask.title) { _, newTitle in if !isFocused { title = newTitle } }
    }

    private func toggle() {
        try? store.editor.setSubtaskCompleted(!subtask.isCompleted, id: subtask.id, undoManager: undoManager)
    }

    /// Saves the title as one undo step; an empty title removes the step.
    private func commit() {
        guard title != subtask.title else { return }
        try? store.editor.setSubtaskTitle(title, id: subtask.id, undoManager: undoManager)
    }

    private func delete() {
        try? store.editor.deleteSubtask(id: subtask.id, undoManager: undoManager)
    }
}

/// Commands for the checklist step whose title has focus (Task menu).
struct SubtaskActions {
    let isCompleted: Bool
    let toggleCompleted: () -> Void
    let delete: () -> Void
}

extension FocusedValues {
    @Entry var focusedSubtask: SubtaskActions?
}
