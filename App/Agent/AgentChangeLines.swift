import Agent
import Core
import DesignSystem
import SwiftUI

/// What the agent changed for one answer (plan 010, Q4, T10): one quiet line per change — an icon,
/// what happened and to what — built from what the database says, never from the model's text. A
/// line opens its item. More than three changes fold into one line that opens them. After ⌘Z the
/// lines say "undone".
struct AgentChangeLines: View {
    let changes: [AgentChange]
    /// The answer's undo step was undone (and not redone since).
    let undone: Bool
    let onOpen: (ItemRef) -> Void
    @Environment(\.locale) private var locale
    @State private var isExpanded = false

    /// Most changes shown one by one; more fold into one line.
    static let unfoldedLimit = 3

    var body: some View {
        if !changes.isEmpty {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                if changes.count > Self.unfoldedLimit {
                    foldLine
                    if isExpanded {
                        lines.padding(.leading, Spacing.l)
                    }
                } else {
                    lines
                }
            }
        }
    }

    private var foldLine: some View {
        Button {
            isExpanded.toggle()
        } label: {
            HStack(spacing: Spacing.xs) {
                Image(systemName: "chevron.right")
                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
                    .imageScale(.small)
                Text(verbatim: withUndone(string("\(changes.count) changes")))
            }
            .font(Typography.small)
            .foregroundStyle(Palette.textSecondary)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(Text(isExpanded ? "Expanded" : "Collapsed"))
    }

    private var lines: some View {
        ForEach(Array(changes.enumerated()), id: \.offset) { _, change in
            Button {
                onOpen(change.item.ref)
            } label: {
                Label {
                    Text(verbatim: withUndone(sentence(change)))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                } icon: {
                    Image(systemName: symbol(change))
                }
                .font(Typography.small)
                .foregroundStyle(Palette.textSecondary)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!canOpen(change))
        }
    }

    /// A deleted item and a creation taken back are gone: there is nothing to open.
    private func canOpen(_ change: AgentChange) -> Bool {
        switch change.kind {
        case .deleted: undone
        case .created: !undone
        default: true
        }
    }

    private func symbol(_ change: AgentChange) -> String {
        switch change.kind {
        case .created: "plus"
        case .changed: "pencil"
        case .completed: "checkmark.circle"
        case .reopened: "arrow.uturn.backward"
        case .linked, .unlinked: "link"
        case .deleted: "trash"
        }
    }

    private func sentence(_ change: AgentChange) -> String {
        let title = change.item.title
        switch change.kind {
        case .created:
            return change.item.ref.taskID != nil ? string("Created task “\(title)”") : string("Created note “\(title)”")
        case .changed(let fields):
            let names = fields.map(fieldName).joined(separator: ", ")
            return string("Changed “\(title)” — \(names)")
        case .completed:
            return string("Completed “\(title)”")
        case .reopened:
            return string("Reopened “\(title)”")
        case .linked(let other):
            return string("Linked “\(title)” ↔ “\(other.title)”")
        case .unlinked(let other):
            return string("Unlinked “\(title)” ↔ “\(other.title)”")
        case .deleted:
            return string("Deleted “\(title)”")
        }
    }

    private func fieldName(_ field: AgentChange.Field) -> String {
        switch field {
        case .title: string("agent.change.title")
        case .deadline: string("agent.change.deadline")
        case .priority: string("agent.change.priority")
        case .project: string("agent.change.project")
        case .tags: string("agent.change.tags")
        case .people: string("agent.change.people")
        case .notes: string("agent.change.notes")
        case .checklist: string("agent.change.checklist")
        case .text: string("agent.change.text")
        }
    }

    private func withUndone(_ text: String) -> String {
        undone ? text + " · " + string("undone") : text
    }

    private func string(_ resource: LocalizedStringResource) -> String {
        var resource = resource
        resource.locale = locale
        return String(localized: resource)
    }
}
