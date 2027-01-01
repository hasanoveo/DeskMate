import Foundation

/// A group of tasks shown in the sidebar. A task belongs to at most one project (T1).
public struct Project: Identifiable, Hashable, Sendable {
    public let id: UUID
    /// The display name, cleaned with `ItemName.cleaned`.
    public var name: String
    public let createdAt: Date
    public var updatedAt: Date

    public init(id: UUID = UUID(), name: String, createdAt: Date, updatedAt: Date? = nil) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
        self.updatedAt = updatedAt ?? createdAt
    }

    /// What names are compared by (T3).
    public var nameKey: String { ItemName.key(name) }
}

/// A label a task can have several of (T2). A tag exists only while it is in use (T4).
public struct Tag: Identifiable, Hashable, Sendable {
    public let id: UUID
    /// The display name, cleaned with `ItemName.cleanedTag`.
    public var name: String
    public let createdAt: Date

    public init(id: UUID = UUID(), name: String, createdAt: Date) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
    }

    /// What names are compared by (T3).
    public var nameKey: String { ItemName.key(name) }
}

/// One step of a task's checklist (Q3): a title and whether it is done.
public struct Subtask: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let taskID: UUID
    public var title: String
    /// When the subtask was completed; `nil` while it is open.
    public var completedAt: Date?
    /// Order within the task; new subtasks go last.
    public var position: Int
    public let createdAt: Date

    public init(
        id: UUID = UUID(),
        taskID: UUID,
        title: String,
        completedAt: Date? = nil,
        position: Int,
        createdAt: Date
    ) {
        self.id = id
        self.taskID = taskID
        self.title = title
        self.completedAt = completedAt
        self.position = position
        self.createdAt = createdAt
    }

    public var isCompleted: Bool { completedAt != nil }
}
