import Foundation

/// What a task's row shows under its title in a given view (plan 012, T12, DESIGN.md §3):
/// the date part, the project, the checklist count and the note mark — only those with a
/// value. A row with none of them has no second line.
public struct TaskRowParts: Hashable, Sendable {
    /// Which date the row shows.
    public enum DatePart: Hashable, Sendable {
        /// The deadline in words ("tomorrow 15:00", "3 days overdue").
        case deadline
        /// Only the deadline's time: the day is the group heading (Upcoming). A deadline
        /// without a time shows nothing.
        case timeOnly
        /// The day the task was completed (Completed).
        case completedDay
    }

    public let date: DatePart
    /// Whether the project's name is shown; not in the project's own view.
    public let showsProject: Bool

    public init(date: DatePart, showsProject: Bool) {
        self.date = date
        self.showsProject = showsProject
    }

    /// The parts for the rows of `view`.
    public static func `for`(_ view: TaskView) -> TaskRowParts {
        switch view {
        case .today, .all, .tag: TaskRowParts(date: .deadline, showsProject: true)
        case .upcoming: TaskRowParts(date: .timeOnly, showsProject: true)
        case .completed: TaskRowParts(date: .completedDay, showsProject: true)
        case .project: TaskRowParts(date: .deadline, showsProject: false)
        }
    }

    /// Whether this task has a value for the date part.
    public func hasDate(_ task: TaskItem) -> Bool {
        switch date {
        case .deadline: task.deadline != nil
        case .timeOnly: task.deadline?.time != nil
        case .completedDay: task.completedAt != nil
        }
    }

    /// Whether the row of `task` has a second line.
    public func hasSecondLine(_ task: TaskItem, hasSubtasks: Bool, hasNotes: Bool) -> Bool {
        hasDate(task) || (showsProject && task.projectID != nil) || hasSubtasks || hasNotes
    }
}
