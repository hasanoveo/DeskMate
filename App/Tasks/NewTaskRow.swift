import DesignSystem
import SwiftUI

/// The row where a new task is typed (DESIGN.md §3 "Quick add"): no form, no dialog.
/// Return creates the task and leaves an empty row for the next one; Escape, or Return
/// on an empty row, closes it. Moving focus away keeps what was typed as a task.
struct NewTaskRow: View {
    let onCreate: (String) -> Void
    /// The row closes; `byKeyboard` is true for Escape or Return on an empty row, false
    /// when focus moved elsewhere (a click).
    let onFinish: (_ byKeyboard: Bool) -> Void

    @State private var title = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        // Same layout as `ListRow`, so the new row lines up with the task rows.
        HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
            Image(systemName: "circle")
                .foregroundStyle(Palette.textTertiary)
                .accessibilityHidden(true)
            TextField(text: $title, prompt: Text("New Task")) {
                Text("New Task")
            }
            .textFieldStyle(.plain)
            .font(Typography.body)
            .focused($isFocused)
            .onSubmit(submit)
            .onExitCommand { onFinish(true) }
        }
        .padding(.vertical, Spacing.xs)
        .task {
            // Focus once the field is in the window; focusing during the same update is ignored.
            try? await Task.sleep(for: .milliseconds(50))
            isFocused = true
        }
        .onChange(of: isFocused) { wasFocused, focused in
            guard wasFocused, !focused else { return }
            if !trimmed.isEmpty { onCreate(trimmed) }
            onFinish(false)
        }
    }

    private var trimmed: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func submit() {
        guard !trimmed.isEmpty else { return onFinish(true) }
        onCreate(trimmed)
        title = ""
        isFocused = true
    }
}
