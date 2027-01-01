import Agent
import Core
import DesignSystem
import SwiftUI

/// One quiet line above an answer saying what the agent looked at (plan 009, Q5): "Read 3 tasks and
/// 1 note". It opens to the items, and each item opens in the window.
struct AgentActivityLine: View {
    let activities: [AgentActivity]
    let onOpen: (ItemRef) -> Void
    @Environment(\.locale) private var locale
    @State private var isExpanded = false

    var body: some View {
        if let summary {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Button {
                    isExpanded.toggle()
                } label: {
                    HStack(spacing: Spacing.xs) {
                        if !items.isEmpty {
                            Image(systemName: "chevron.right")
                                .rotationEffect(.degrees(isExpanded ? 90 : 0))
                                .imageScale(.small)
                        }
                        Text(verbatim: summary)
                    }
                    .font(Typography.small)
                    .foregroundStyle(Palette.textSecondary)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(items.isEmpty)
                .accessibilityValue(Text(isExpanded ? "Expanded" : "Collapsed"))
                if isExpanded {
                    ForEach(items, id: \.ref) { item in
                        Button {
                            onOpen(item.ref)
                        } label: {
                            Label {
                                Text(verbatim: item.title).lineLimit(1)
                            } icon: {
                                Image(systemName: item.ref.taskID != nil ? "checkmark.circle" : "note.text")
                            }
                            .font(Typography.small)
                            .foregroundStyle(Palette.textPrimary)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .padding(.leading, Spacing.l)
                    }
                }
            }
        }
    }

    /// Every task and note the tools returned, each once, in the order they came.
    private var items: [AgentItem] {
        var seen = Set<ItemRef>()
        return activities.filter { !$0.failed }.flatMap(\.items).filter { seen.insert($0.ref).inserted }
    }

    /// What the line says; `nil` when nothing was looked at.
    private var summary: String? {
        let tasks = items.filter { $0.ref.taskID != nil }.count
        let notes = items.count - tasks
        if tasks > 0 || notes > 0 {
            let parts = [
                tasks > 0 ? string("\(tasks) tasks") : nil,
                notes > 0 ? string("\(notes) notes") : nil,
            ].compactMap { $0 }
            let what = parts.count == 2 ? string("\(parts[0]) and \(parts[1])") : parts[0]
            return string("Read \(what)")
        }
        let succeeded = activities.filter { !$0.failed }
        if let search = succeeded.last(where: { $0.tool == .search }), let query = search.query {
            return string("Searched “\(query)” — nothing found")
        }
        if succeeded.contains(where: { $0.tool == .listProjectsAndTags }) {
            return string("Read the projects and tags")
        }
        return nil
    }

    private func string(_ resource: LocalizedStringResource) -> String {
        var resource = resource
        resource.locale = locale
        return String(localized: resource)
    }
}
