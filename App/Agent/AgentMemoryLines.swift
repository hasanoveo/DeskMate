import Agent
import DesignSystem
import SwiftUI

/// What the agent saved to or deleted from its memory for one answer (plan 011, Q1): one quiet line
/// each, like the change lines. A line opens Settings → Agent. After ⌘Z the
/// lines say "undone".
struct AgentMemoryLines: View {
    let changes: [AgentMemoryChange]
    /// The answer's undo step was undone (and not redone since).
    let undone: Bool
    let onOpenSettings: () -> Void
    @Environment(\.locale) private var locale

    var body: some View {
        ForEach(Array(changes.enumerated()), id: \.offset) { _, change in
            Button(action: onOpenSettings) {
                Label {
                    Text(verbatim: line(change))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                } icon: {
                    Image(systemName: change.kind == .remembered ? "bookmark" : "bookmark.slash")
                }
                .font(Typography.small)
                .foregroundStyle(Palette.textSecondary)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(Text("Open the memory in Settings"))
        }
    }

    private func line(_ change: AgentMemoryChange) -> String {
        let text = switch change.kind {
        case .remembered: string("Remembered “\(change.text)”")
        case .forgot: string("Forgot “\(change.text)”")
        }
        return undone ? text + " · " + string("undone") : text
    }

    private func string(_ resource: LocalizedStringResource) -> String {
        var resource = resource
        resource.locale = locale
        return String(localized: resource)
    }
}
