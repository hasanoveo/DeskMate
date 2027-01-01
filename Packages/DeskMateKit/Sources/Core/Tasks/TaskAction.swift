/// A user action on tasks or notes that can be undone. The app turns it into the
/// localized name shown in the Edit menu ("Undo Delete Task").
public enum TaskAction: Sendable, CaseIterable {
    case create
    case delete
    case complete
    case reopen
    case editTitle
    case editNotes
    case changeDeadline
    case changePriority
    case changeProject
    case createProject
    case renameProject
    case deleteProject
    case addTag
    case removeTag
    case renameTag
    case deleteTag
    case addSubtask
    case completeSubtask
    case reopenSubtask
    case editSubtask
    case deleteSubtask
    // Notes and task ↔ note links (plan 005). Tags on a note use `addTag` / `removeTag`.
    case createNote
    case editNote
    case deleteNote
    /// Several notes deleted at once (plan 024).
    case deleteNotes
    case addLink
    case removeLink
    /// Everything the agent changed in one answer: one undo step (plan 010, T3).
    case agentChanges
    /// What one call of an MCP client such as Claude changed: one undo step (plan 025, Q6).
    case externalChanges
    // People (plan 029).
    /// A person added to or taken off a task or a note.
    case changePeople
    // Several tasks, or tasks and notes, at once (plan 031).
    /// Several tasks deleted at once.
    case deleteTasks
    /// Tasks and notes deleted together.
    case deleteItems
    case completeTasks
    case reopenTasks
    case createPerson
    /// A person's name or mail changed.
    case editPerson
    case deletePerson
}

/// A project or tag name that another project or tag already has (T3).
public struct NameTakenError: Error, Equatable, Sendable {
    public let name: String

    public init(name: String) {
        self.name = name
    }
}
