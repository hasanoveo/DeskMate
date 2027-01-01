import Core
import Foundation

/// One primitive write. Every change carries the full row it inserts, replaces or
/// removes, so its inverse needs no further reads. An action (delete a task, remove a
/// tag) is a list of these, written in one transaction; undoing it writes the
/// inverse list.
public enum DataChange: Hashable, Sendable {
    case insertTask(TaskItem)
    case updateTask(old: TaskItem, new: TaskItem)
    case deleteTask(TaskItem)
    case insertProject(Project)
    case updateProject(old: Project, new: Project)
    case deleteProject(Project)
    case insertTag(Tag)
    case updateTag(old: Tag, new: Tag)
    case deleteTag(Tag)
    case link(taskID: UUID, tagID: UUID)
    case unlink(taskID: UUID, tagID: UUID)
    case insertSubtask(Subtask)
    case updateSubtask(old: Subtask, new: Subtask)
    case deleteSubtask(Subtask)
    // Notes (plan 005): a note, its tags, its links to tasks.
    case insertNote(Note)
    case updateNote(old: Note, new: Note)
    case deleteNote(Note)
    case linkNoteTag(noteID: UUID, tagID: UUID)
    case unlinkNoteTag(noteID: UUID, tagID: UUID)
    case linkTaskNote(taskID: UUID, noteID: UUID)
    case unlinkTaskNote(taskID: UUID, noteID: UUID)
    /// Links two notes (plan 023). The link has no direction: the order of the ids does not matter.
    case linkNotes(noteID: UUID, otherID: UUID)
    case unlinkNotes(noteID: UUID, otherID: UUID)
    /// Locks or unlocks a note (plan 015). Only this change writes the lock.
    case setNoteLock(noteID: UUID, locked: Bool)
    // People (plan 029): a person and their links to tasks and notes. A link carries when it
    // was made, so undoing its removal puts back the same "recently used" order.
    case insertPerson(Person)
    case updatePerson(old: Person, new: Person)
    case deletePerson(Person)
    case linkTaskPerson(taskID: UUID, personID: UUID, at: Date)
    case unlinkTaskPerson(taskID: UUID, personID: UUID, at: Date)
    case linkNotePerson(noteID: UUID, personID: UUID, at: Date)
    case unlinkNotePerson(noteID: UUID, personID: UUID, at: Date)

    public var inverse: DataChange {
        switch self {
        case let .insertTask(task): .deleteTask(task)
        case let .updateTask(old, new): .updateTask(old: new, new: old)
        case let .deleteTask(task): .insertTask(task)
        case let .insertProject(project): .deleteProject(project)
        case let .updateProject(old, new): .updateProject(old: new, new: old)
        case let .deleteProject(project): .insertProject(project)
        case let .insertTag(tag): .deleteTag(tag)
        case let .updateTag(old, new): .updateTag(old: new, new: old)
        case let .deleteTag(tag): .insertTag(tag)
        case let .link(taskID, tagID): .unlink(taskID: taskID, tagID: tagID)
        case let .unlink(taskID, tagID): .link(taskID: taskID, tagID: tagID)
        case let .insertSubtask(subtask): .deleteSubtask(subtask)
        case let .updateSubtask(old, new): .updateSubtask(old: new, new: old)
        case let .deleteSubtask(subtask): .insertSubtask(subtask)
        case let .insertNote(note): .deleteNote(note)
        case let .updateNote(old, new): .updateNote(old: new, new: old)
        case let .deleteNote(note): .insertNote(note)
        case let .linkNoteTag(noteID, tagID): .unlinkNoteTag(noteID: noteID, tagID: tagID)
        case let .unlinkNoteTag(noteID, tagID): .linkNoteTag(noteID: noteID, tagID: tagID)
        case let .linkTaskNote(taskID, noteID): .unlinkTaskNote(taskID: taskID, noteID: noteID)
        case let .unlinkTaskNote(taskID, noteID): .linkTaskNote(taskID: taskID, noteID: noteID)
        case let .linkNotes(noteID, otherID): .unlinkNotes(noteID: noteID, otherID: otherID)
        case let .unlinkNotes(noteID, otherID): .linkNotes(noteID: noteID, otherID: otherID)
        case let .setNoteLock(noteID, locked): .setNoteLock(noteID: noteID, locked: !locked)
        case let .insertPerson(person): .deletePerson(person)
        case let .updatePerson(old, new): .updatePerson(old: new, new: old)
        case let .deletePerson(person): .insertPerson(person)
        case let .linkTaskPerson(taskID, personID, date): .unlinkTaskPerson(taskID: taskID, personID: personID, at: date)
        case let .unlinkTaskPerson(taskID, personID, date): .linkTaskPerson(taskID: taskID, personID: personID, at: date)
        case let .linkNotePerson(noteID, personID, date): .unlinkNotePerson(noteID: noteID, personID: personID, at: date)
        case let .unlinkNotePerson(noteID, personID, date): .linkNotePerson(noteID: noteID, personID: personID, at: date)
        }
    }
}

extension Array where Element == DataChange {
    /// The changes that undo these: each one reversed, last first.
    public var inverse: [DataChange] { reversed().map(\.inverse) }
}
