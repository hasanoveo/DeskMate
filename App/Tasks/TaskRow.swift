import Core
import DesignSystem
import SwiftUI

/// One task in a list (DESIGN.md §3, plan 012 Q5): circle · (high priority mark) · title;
/// under the title, only the parts with a value — deadline · project · checklist count ·
/// note mark. A task with none of them has one line.
struct TaskRow: View {
    let task: TaskItem
    /// What this view shows under the title (T12).
    let parts: TaskRowParts
    /// The name of the task's project, when it has one.
    var projectName: String? = nil
    /// Checklist progress ("2/5"); `nil` when the task has no subtasks.
    var progress: SubtaskProgress? = nil
    /// Whether a note is linked to the task: a small mark at the end (Q10).
    var hasNotes = false
    let formatting: LocalizedFormatting
    let rules: TaskViewRules
    let now: Date
    /// Selected rows draw on the accent color, so status colors give way to the selection style.
    var isSelected = false
    /// Whether the title is being edited in place.
    var isRenaming = false
    /// Called when in-place editing ends: the new title, or `nil` when cancelled.
    var onRename: (String?) -> Void = { _ in }
    let onToggleCompleted: () -> Void

    var body: some View {
        ListRow(title: title, leading: {
            CompletionCircle(isCompleted: task.isCompleted, action: onToggleCompleted)
        }, details: hasDetails ? details : nil)
        // Only the first line turns into the field; the second line stays where it is.
        .overlay(alignment: .topLeading) {
            if isRenaming {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
                    CompletionCircle(isCompleted: task.isCompleted, action: onToggleCompleted)
                    InlineNameField(text: task.title, placeholder: Text("Title"), onFinish: { onRename($0); return nil })
                }
                .padding(.vertical, Spacing.xs)
            }
        }
        .accessibilityAction(named: Text(task.isCompleted ? "Mark as Not Completed" : "Mark as Completed"), onToggleCompleted)
        // Rows are separated by spacing, not lines (DESIGN.md §9).
        .listRowSeparator(.hidden)
    }

    private var hasDetails: Bool {
        parts.hasSecondLine(task, hasSubtasks: progress != nil, hasNotes: hasNotes)
    }

    private var title: Text {
        // While renaming, the field draws the title; the row keeps its height underneath.
        let plain = Text(verbatim: task.title)
            .foregroundStyle(isRenaming ? Color.clear : task.isCompleted ? Palette.textSecondary : Palette.textPrimary)
        guard task.priority == .high, !task.isCompleted, !isRenaming else { return plain }
        let mark = Text(Image(systemName: "exclamationmark"))
            .foregroundStyle(Palette.textSecondary)
            .accessibilityLabel(Text("High priority"))
        return Text("\(mark) \(plain)")
    }

    private var details: some View {
        ListRowDetails {
            dateText
                .fixedSize()
            if parts.showsProject, let projectName {
                Label {
                    Text(verbatim: projectName)
                } icon: {
                    Image(systemName: "folder")
                }
                .labelStyle(.titleAndIcon)
                .truncationMode(.tail)
                // The project's name is the part that gives way in a narrow column.
                .listRowDetailShortenable()
                .accessibilityLabel(Text("Project: \(projectName)"))
            }
            if let progress {
                Label {
                    Text(verbatim: "\(progress.done)/\(progress.total)")
                } icon: {
                    Image(systemName: "checklist")
                }
                .labelStyle(.titleAndIcon)
                .fixedSize()
                .accessibilityLabel(Text("\(progress.done) of \(progress.total) subtasks done"))
            }
            if hasNotes {
                Image(systemName: "note.text")
                    .accessibilityLabel(Text("Has a note"))
            }
        }
    }

    @ViewBuilder private var dateText: some View {
        switch parts.date {
        case .deadline:
            if let deadline = task.deadline {
                Text(verbatim: formatting.deadline(deadline, now: now))
                    .foregroundStyle(color(for: deadline))
            }
        case .timeOnly:
            if let deadline = task.deadline, let time = deadline.time {
                Text(verbatim: formatting.time(time))
                    .foregroundStyle(color(for: deadline))
            }
        case .completedDay:
            if let completedAt = task.completedAt {
                Text(verbatim: formatting.completedDay(completedAt, now: now))
            }
        }
    }

    private func color(for deadline: Deadline) -> Color {
        if isSelected { return Palette.textSecondary }
        return switch rules.status(of: deadline, now: now) {
        case .overdue: Palette.statusOverdue
        case .today: Palette.statusToday
        case .later: Palette.textSecondary
        }
    }
}

/// A task row's identity in the list: macOS `List` keeps a row's height from when it was
/// made, so a row that gains or loses its second line must be made anew (T11).
struct TaskRowID: Hashable, Sendable {
    let id: UUID
    let hasSecondLine: Bool
}

/// A task with its row identity, for `ForEach`.
struct TaskRowEntry: Identifiable {
    let id: TaskRowID
    let task: TaskItem
}

/// The completion circle at the start of a row: empty while open, filled when done.
struct CompletionCircle: View {
    let isCompleted: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: isCompleted ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(isCompleted ? Palette.statusDone : Palette.textTertiary)
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(isCompleted ? "Mark as Not Completed" : "Mark as Completed"))
    }
}
