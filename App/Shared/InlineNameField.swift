import DesignSystem
import SwiftUI

/// A name edited in place in a list or sidebar row: Return saves, Escape cancels,
/// clicking elsewhere saves.
///
/// `onFinish` gets the typed text, or `nil` when cancelled, and returns a problem to
/// show (a name another project already has) or `nil` when the edit is done. With a
/// problem, Return keeps the field open with one line under it; clicking elsewhere
/// cancels the edit.
struct InlineNameField: View {
    let placeholder: Text
    let onFinish: (String?) -> LocalizedStringKey?
    @State private var text: String
    @State private var problem: LocalizedStringKey?
    @State private var isDone = false
    @FocusState private var isFocused: Bool

    init(text: String = "", placeholder: Text, onFinish: @escaping (String?) -> LocalizedStringKey?) {
        self.placeholder = placeholder
        self.onFinish = onFinish
        _text = State(initialValue: text)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            TextField(text: $text, prompt: placeholder) { placeholder }
                .textFieldStyle(.plain)
                .font(Typography.body)
                .focused($isFocused)
                .onSubmit { submit() }
                .onExitCommand { finish(nil) }
                .onChange(of: text) { problem = nil }
            if let problem {
                Text(problem)
                    .font(Typography.small)
                    .foregroundStyle(Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .task {
            // Focus once the field is in the window; focusing during the same update is ignored.
            try? await Task.sleep(for: .milliseconds(50))
            isFocused = true
        }
        .onChange(of: isFocused) { wasFocused, focused in
            guard wasFocused, !focused, !isDone else { return }
            // Clicking elsewhere: keep a valid edit, drop one that has a problem.
            if onFinish(text) != nil { finish(nil) } else { isDone = true }
        }
    }

    private func submit() {
        guard !isDone else { return }
        if let problem = onFinish(text) {
            self.problem = problem
            isFocused = true
        } else {
            isDone = true
        }
    }

    private func finish(_ value: String?) {
        guard !isDone else { return }
        isDone = true
        _ = onFinish(value)
    }
}
