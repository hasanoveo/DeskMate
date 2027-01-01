import Core
import Foundation

/// What one of the agent's writes did, as the panel shows it (plan 010, T10). Built by the app from
/// the library before and after the write — never from what the model says.
public struct AgentChange: Hashable, Sendable {
    public enum Kind: Hashable, Sendable {
        case created
        case changed([Field])
        case completed
        case reopened
        /// A link to this other item was made.
        case linked(AgentItem)
        /// A link to this other item was removed.
        case unlinked(AgentItem)
        case deleted
    }

    /// A part of a task or a note that changed.
    public enum Field: String, Hashable, Sendable, CaseIterable {
        case title, deadline, priority, project, tags, people, notes, checklist, text
    }

    public let kind: Kind
    public let item: AgentItem

    public init(_ kind: Kind, _ item: AgentItem) {
        self.kind = kind
        self.item = item
    }

    /// The changes between two states of the same task: what differs, and completion apart.
    static func task(from old: TaskItem, to new: TaskItem, before: TaskLibrary, after: TaskLibrary) -> [AgentChange] {
        let item = AgentItem(ref: .task(new.id), title: new.title)
        var fields: [Field] = []
        if old.title != new.title { fields.append(.title) }
        if old.deadline != new.deadline { fields.append(.deadline) }
        if old.priority != new.priority { fields.append(.priority) }
        if old.projectID != new.projectID { fields.append(.project) }
        if before.tagIDsByTask[old.id] ?? [] != after.tagIDsByTask[new.id] ?? [] { fields.append(.tags) }
        if before.personIDsByTask[old.id] ?? [] != after.personIDsByTask[new.id] ?? [] { fields.append(.people) }
        if old.notes != new.notes { fields.append(.notes) }
        let steps = { (library: TaskLibrary) in library.subtasks(ofTask: old.id).map { [$0.title, "\($0.isCompleted)"] } }
        if steps(before) != steps(after) { fields.append(.checklist) }
        var changes: [AgentChange] = []
        if !fields.isEmpty { changes.append(AgentChange(.changed(fields), item)) }
        if old.isCompleted != new.isCompleted { changes.append(AgentChange(new.isCompleted ? .completed : .reopened, item)) }
        return changes
    }

    /// The changes between two states of the same note.
    static func note(from old: Note, to new: Note, before: TaskLibrary, after: TaskLibrary) -> [AgentChange] {
        var fields: [Field] = []
        if old.body != new.body { fields.append(.text) }
        if old.projectID != new.projectID { fields.append(.project) }
        if before.tagIDsByNote[old.id] ?? [] != after.tagIDsByNote[new.id] ?? [] { fields.append(.tags) }
        if before.personIDsByNote[old.id] ?? [] != after.personIDsByNote[new.id] ?? [] { fields.append(.people) }
        return fields.isEmpty ? [] : [AgentChange(.changed(fields), AgentItem(ref: .note(new.id), title: new.title))]
    }
}
