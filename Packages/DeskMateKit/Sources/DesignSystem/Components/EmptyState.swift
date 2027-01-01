import SwiftUI

/// Calm empty state (DESIGN.md §8): one line of explanation and, when one exists,
/// one action. No illustration, no long text.
public struct EmptyState: View {
    private let message: Text
    private let action: Action?

    public struct Action {
        let title: Text
        let perform: () -> Void

        public init(_ title: Text, perform: @escaping () -> Void) {
            self.title = title
            self.perform = perform
        }
    }

    public init(_ message: Text, action: Action? = nil) {
        self.message = message
        self.action = action
    }

    public init(_ messageKey: LocalizedStringKey, action: Action? = nil) {
        self.init(Text(messageKey), action: action)
    }

    public var body: some View {
        VStack(spacing: Spacing.m) {
            message
                .font(Typography.secondary)
                .foregroundStyle(Palette.textSecondary)
                .multilineTextAlignment(.center)
            if let action {
                Button(action: action.perform) { action.title }
            }
        }
        .padding(Spacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

#Preview("Empty — light") {
    EmptyState(Text(verbatim: "No tasks for today"))
        .preferredColorScheme(.light)
}

#Preview("Empty — dark") {
    EmptyState(Text(verbatim: "No tasks for today"))
        .preferredColorScheme(.dark)
}

#Preview("Empty with action") {
    EmptyState(
        Text(verbatim: "No notes yet"),
        action: .init(Text(verbatim: "New note")) {}
    )
}
