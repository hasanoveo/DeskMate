import Agent
import DesignSystem
import SwiftUI

/// What the agent wants to delete, asked inside the panel before anything happens (plan 010, Q5,
/// T7): "Delete 3 tasks?", their names, Cancel and Delete. Return deletes, Escape cancels; the message
/// field waits meanwhile.
struct AgentConfirmationView: View {
    let confirmation: AgentConfirmation
    let onConfirm: () -> Void
    let onDecline: () -> Void
    @Environment(\.locale) private var locale

    /// Most names listed; the rest are counted.
    static let namesLimit = 5

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text(verbatim: title)
                .font(Typography.body)
                .foregroundStyle(Palette.textPrimary)
            Text(verbatim: names)
                .font(Typography.secondary)
                .foregroundStyle(Palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: Spacing.s) {
                Spacer(minLength: 0)
                Button("Cancel", action: onDecline)
                    .keyboardShortcut(.cancelAction)
                Button(role: .destructive, action: onConfirm) {
                    Text("Delete")
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(Spacing.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.quietFill, in: RoundedRectangle(cornerRadius: Radius.large))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: title))
        .onAppear { AccessibilityNotification.Announcement(title).post() }
    }

    /// "Delete 3 tasks?", "Delete 1 note?", "Delete 2 tasks and 1 note?".
    private var title: String {
        let tasks = confirmation.items.filter { $0.ref.taskID != nil }.count
        let notes = confirmation.items.count - tasks
        let parts = [
            tasks > 0 ? string("\(tasks) tasks") : nil,
            notes > 0 ? string("\(notes) notes") : nil,
        ].compactMap { $0 }
        let what = parts.count == 2 ? string("\(parts[0]) and \(parts[1])") : parts.first ?? ""
        return string("Delete \(what)?")
    }

    /// "“Report” · “Meeting” · “Call”", and "and 2 more" after five.
    private var names: String {
        let shown = confirmation.items.prefix(Self.namesLimit).map { "“\($0.title)”" }.joined(separator: " · ")
        let more = confirmation.items.count - Self.namesLimit
        return more > 0 ? shown + " " + string("and \(more) more") : shown
    }

    private func string(_ resource: LocalizedStringResource) -> String {
        var resource = resource
        resource.locale = locale
        return String(localized: resource)
    }
}
