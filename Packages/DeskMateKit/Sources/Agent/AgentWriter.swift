import Core
import Foundation

/// One change the agent asks for, already checked against the library by its tool (plan 010, T2):
/// ids exist and are of the right kind, the project exists, the deadline is read.
public enum AgentEdit: Hashable, Sendable {
    case createTask(NewTask)
    case updateTask(id: UUID, TaskChanges)
    case createNote(NewNote)
    case updateNote(id: UUID, NoteChanges)
    /// Links a task and a note (`linked: true`) or removes their link.
    case link(taskID: UUID, noteID: UUID, linked: Bool)
    /// Links two notes (`linked: true`) or removes their link (plan 023); the order of the ids
    /// does not matter.
    case linkNotes(noteID: UUID, otherID: UUID, linked: Bool)
    /// Deletes tasks (with their subtasks and links) and notes, as the app does (D-019, D-033).
    /// Only after the user confirmed it (T7).
    case delete(taskIDs: [UUID], noteIDs: [UUID])
}

/// A note to create; its first line is its title (D-050).
public struct NewNote: Hashable, Sendable {
    public var text: String
    /// Tag names, cleaned; a tag that does not exist yet is created.
    public var tagNames: [String]
    /// Names of people, cleaned; a person who does not exist yet is created (plan 030, R2).
    public var personNames: [String]
    /// A task to link the note to.
    public var taskID: UUID?
    /// An existing project. Without one, a note linked to a task goes into the task's project
    /// (plan 012, T3, T9).
    public var projectID: UUID?

    public init(text: String, tagNames: [String] = [], personNames: [String] = [], taskID: UUID? = nil, projectID: UUID? = nil) {
        self.text = text
        self.tagNames = tagNames
        self.personNames = personNames
        self.taskID = taskID
        self.projectID = projectID
    }
}

/// What to change in a note: its text replaced whole or added to (plan 021), never both.
public struct NoteChanges: Hashable, Sendable {
    /// The note's new text, replacing the old one; its first line is the title. Never blank.
    public var text: String?
    /// Text added at the end, as a new paragraph (`AgentText.appending`).
    public var appendText: String?
    public var addTagNames: [String] = []
    /// Tags the note has.
    public var removeTagIDs: [UUID] = []
    /// Names of people, cleaned; a person who does not exist yet is created (plan 030).
    public var addPersonNames: [String] = []
    /// People the note has.
    public var removePersonIDs: [UUID] = []
    /// An existing project, or out of its project (plan 012, T9).
    public var project: TaskChanges.Value<UUID>?

    public init() {}
}

/// A task to create.
public struct NewTask: Hashable, Sendable {
    public var title: String
    public var deadline: Deadline?
    public var priority: TaskPriority
    public var projectID: UUID?
    /// Tag names, cleaned; a tag that does not exist yet is created.
    public var tagNames: [String]
    /// Names of people, cleaned; a person who does not exist yet is created (plan 030, R2).
    public var personNames: [String]
    public var notes: String
    /// Subtask titles, in order.
    public var checklist: [String]

    public init(
        title: String,
        deadline: Deadline? = nil,
        priority: TaskPriority = .normal,
        projectID: UUID? = nil,
        tagNames: [String] = [],
        personNames: [String] = [],
        notes: String = "",
        checklist: [String] = []
    ) {
        self.title = title
        self.deadline = deadline
        self.priority = priority
        self.projectID = projectID
        self.tagNames = tagNames
        self.personNames = personNames
        self.notes = notes
        self.checklist = checklist
    }
}

/// What to change in a task; `nil` and empty lists leave a field as it is.
public struct TaskChanges: Hashable, Sendable {
    public enum Value<Wrapped: Hashable & Sendable>: Hashable, Sendable {
        case set(Wrapped)
        case remove
    }

    public var title: String?
    public var deadline: Value<Deadline>?
    public var priority: TaskPriority?
    public var project: Value<UUID>?
    /// Tag names, cleaned; a tag that does not exist yet is created.
    public var addTagNames: [String] = []
    /// Tags the task has.
    public var removeTagIDs: [UUID] = []
    /// Names of people, cleaned; a person who does not exist yet is created (plan 030).
    public var addPersonNames: [String] = []
    /// People the task has.
    public var removePersonIDs: [UUID] = []
    public var completed: Bool?
    /// The task's new notes, replacing the old ones whole (plan 021); never given with `appendNotes`.
    public var notes: String?
    /// Text added at the end of the task's notes, as a new paragraph (`AgentText.appending`).
    public var appendNotes: String?
    /// Subtask titles added at the end of the checklist.
    public var addChecklist: [String] = []
    /// Subtasks of this task.
    public var check: [UUID] = []
    public var uncheck: [UUID] = []

    public init() {}
}

/// Where the agent's changes are written (plan 010, T2). The app writes through `TaskEditor`, with all
/// the changes of one answer as one undo step (T3); tests and the model check write to a library in
/// memory.
public protocol AgentWriter: AnyObject, Sendable {
    /// Writes `edit` at once. Returns the id of a created task or note.
    @MainActor func perform(_ edit: AgentEdit) throws -> UUID?

    /// Ends one answer: what was written since the last call becomes one undo step. `onUndo` is
    /// called with `true` when the step is undone and `false` when it is redone.
    @MainActor func finishAnswer(onUndo: @escaping @MainActor (_ undone: Bool) -> Void)

    /// Whether the user is typing in this item's text right now (plan 010, T22). The agent leaves
    /// such an item alone: a write under the user's typing would mix the two in one undo step.
    @MainActor func isBeingEdited(_ item: ItemRef) -> Bool
}

public extension AgentWriter {
    @MainActor func isBeingEdited(_ item: ItemRef) -> Bool { false }
}

/// Text rules shared by every writer.
public enum AgentText {
    /// `addition` after `text` as a new paragraph; just `addition` when `text` is blank.
    public static func appending(_ addition: String, to text: String) -> String {
        NoteText.appendingParagraph(addition, to: text)
    }
}
