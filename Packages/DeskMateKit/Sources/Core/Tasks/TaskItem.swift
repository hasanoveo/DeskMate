import Foundation

/// How important a task is. Only `high` is shown in the interface (DESIGN.md §3).
public enum TaskPriority: Int, CaseIterable, Comparable, Sendable {
    case normal = 0
    case high = 1

    public static func < (lhs: TaskPriority, rhs: TaskPriority) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

/// One task. Named `TaskItem` so it does not clash with Swift's `Task` (T3).
public struct TaskItem: Identifiable, Hashable, Sendable {
    public let id: UUID
    public var title: String
    /// Markdown text; empty when there are no notes.
    public var notes: String
    public var deadline: Deadline?
    public var priority: TaskPriority
    /// The project the task belongs to, if any (T1).
    public var projectID: UUID?
    /// When the task was completed; `nil` while it is open.
    public var completedAt: Date?
    public let createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        title: String,
        notes: String = "",
        deadline: Deadline? = nil,
        priority: TaskPriority = .normal,
        projectID: UUID? = nil,
        completedAt: Date? = nil,
        createdAt: Date,
        updatedAt: Date? = nil
    ) {
        self.id = id
        self.title = title
        self.notes = notes
        self.deadline = deadline
        self.priority = priority
        self.projectID = projectID
        self.completedAt = completedAt
        self.createdAt = createdAt
        self.updatedAt = updatedAt ?? createdAt
    }

    public var isCompleted: Bool { completedAt != nil }
}
