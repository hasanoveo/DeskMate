import Core
import Foundation

/// The one place where tasks, projects, tags, subtasks and notes are changed (T4, T7).
/// The note actions are in `TaskEditor+Notes.swift`.
/// Each action is a list of `DataChange`s written in one transaction; the inverse
/// list is registered with the given `UndoManager`, so undo and redo work the same
/// way for every action.
@MainActor
public final class TaskEditor {
    let repository: TaskRepository
    private let now: @MainActor () -> Date
    private let actionName: @MainActor (TaskAction) -> String

    /// - Parameters:
    ///   - now: The current time; injectable for tests.
    ///   - actionName: Localized name of an action for the Edit menu.
    public init(
        repository: TaskRepository,
        now: @escaping @MainActor () -> Date = { .now },
        actionName: @escaping @MainActor (TaskAction) -> String = { _ in "" }
    ) {
        self.repository = repository
        self.now = now
        self.actionName = actionName
    }

    // MARK: - Tasks

    /// Creates an open task, in a project and with tags when given (a project or tag
    /// view). Returns `nil` when the title is empty after trimming.
    @discardableResult
    public func create(
        title: String,
        deadline: Deadline? = nil,
        priority: TaskPriority = .normal,
        projectID: UUID? = nil,
        tagIDs: [UUID] = [],
        undoManager: UndoManager?
    ) throws -> TaskItem? {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let task = TaskItem(
            title: trimmed,
            deadline: deadline,
            priority: priority,
            projectID: projectID,
            createdAt: timestamp()
        )
        let links = tagIDs.map { DataChange.link(taskID: task.id, tagID: $0) }
        try apply([.insertTask(task)] + links, action: .create, undoManager: undoManager)
        return task
    }

    /// Deletes a task with its subtasks, tag links and note links; tags no longer in use go too (T4).
    /// Undo brings all of it back (T5).
    public func delete(id: UUID, undoManager: UndoManager?) throws {
        guard let task = try repository.task(id: id) else { return }
        var changes = try repository.subtasks(ofTask: id).map(DataChange.deleteSubtask)
        for tagID in try repository.tagIDs(ofTask: id) {
            changes += try unlinkChanges(taskID: id, tagID: tagID)
        }
        // Linked notes stay; only the links go (plan 005, T3).
        changes += try repository.noteIDs(ofTask: id).map { DataChange.unlinkTaskNote(taskID: id, noteID: $0) }
        // People stay; only the links go (plan 029).
        changes += try personUnlinks(ofTask: id)
        changes.append(.deleteTask(task))
        try apply(changes, action: .delete, undoManager: undoManager)
    }

    public func setCompleted(_ completed: Bool, id: UUID, undoManager: UndoManager?) throws {
        try change(id, action: completed ? .complete : .reopen, undoManager: undoManager) { task in
            guard task.isCompleted != completed else { return }
            task.completedAt = completed ? timestamp() : nil
        }
    }

    public func setDeadline(_ deadline: Deadline?, id: UUID, undoManager: UndoManager?) throws {
        try change(id, action: .changeDeadline, undoManager: undoManager) { $0.deadline = deadline }
    }

    public func setPriority(_ priority: TaskPriority, id: UUID, undoManager: UndoManager?) throws {
        try change(id, action: .changePriority, undoManager: undoManager) { $0.priority = priority }
    }

    /// Moves a task into a project, or out of any project with `nil`.
    public func setProject(_ projectID: UUID?, id: UUID, undoManager: UndoManager?) throws {
        try change(id, action: .changeProject, undoManager: undoManager) { $0.projectID = projectID }
    }

    /// Moves a task into the project with this name, creating the project when there is
    /// none (one undo step). Does nothing for an empty name.
    public func setProject(named name: String, id: UUID, undoManager: UndoManager?) throws {
        guard let old = try repository.task(id: id), let (project, created) = try findOrMakeProject(name) else { return }
        var new = old
        new.projectID = project.id
        guard new != old else { return }
        new.updatedAt = timestamp()
        let insert: [DataChange] = created ? [.insertProject(project)] : []
        try apply(insert + [.updateTask(old: old, new: new)], action: .changeProject, undoManager: undoManager)
    }

    // MARK: - Text editing

    /// Saves title text while the user is typing, without an undo step; the text
    /// field has its own undo meanwhile. Call `finishTextEditing` when editing ends.
    /// An empty title is not saved.
    public func saveTitleDraft(_ title: String, id: UUID) throws {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        try change(id, action: .editTitle, undoManager: nil) { $0.title = trimmed }
    }

    /// Saves notes text while the user is typing, without an undo step.
    public func saveNotesDraft(_ notes: String, id: UUID) throws {
        try change(id, action: .editNotes, undoManager: nil) { $0.notes = notes }
    }

    /// Registers everything typed since `original` as one undo step.
    /// Does nothing when the text did not change — also when it was typed and taken back
    /// again: the drafts saved meanwhile moved `updatedAt`, which is then put back.
    public func finishTextEditing(from original: TaskItem, action: TaskAction, undoManager: UndoManager?) throws {
        guard let current = try repository.task(id: original.id), current != original else { return }
        let textIsUnchanged = action == .editTitle ? current.title == original.title : current.notes == original.notes
        if textIsUnchanged {
            // Anything else that changed meanwhile (a menu command) is its own undo step
            // and stays as it is.
            var restored = current
            restored.updatedAt = original.updatedAt
            if restored == original { try repository.apply([.updateTask(old: current, new: original)]) }
            return
        }
        register([.updateTask(old: current, new: original)], action: action, undoManager: undoManager)
    }

    // MARK: - Projects

    /// Creates a project. When a project with the same name key exists (T3), returns it
    /// unchanged instead; `nil` for an empty name.
    @discardableResult
    public func createProject(name: String, undoManager: UndoManager?) throws -> Project? {
        guard let (project, created) = try findOrMakeProject(name) else { return nil }
        if created {
            try apply([.insertProject(project)], action: .createProject, undoManager: undoManager)
        }
        return project
    }

    /// Renames a project. An empty name changes nothing; a name another project has
    /// throws `NameTakenError` and changes nothing.
    public func renameProject(id: UUID, to name: String, undoManager: UndoManager?) throws {
        guard let cleaned = ItemName.cleaned(name), let old = try repository.project(id: id) else { return }
        if let other = try repository.project(nameKey: ItemName.key(cleaned)), other.id != id {
            throw NameTakenError(name: other.name)
        }
        var new = old
        new.name = cleaned
        guard new != old else { return }
        new.updatedAt = timestamp()
        try apply([.updateProject(old: old, new: new)], action: .renameProject, undoManager: undoManager)
    }

    /// Deletes a project; its tasks and notes stay, without a project (Q4; plan 012, T3).
    /// Undo brings the project back with all of them in it.
    public func deleteProject(id: UUID, undoManager: UndoManager?) throws {
        guard let project = try repository.project(id: id) else { return }
        var changes: [DataChange] = []
        for taskID in try repository.taskIDs(inProject: id) {
            guard let old = try repository.task(id: taskID) else { continue }
            var new = old
            new.projectID = nil
            changes.append(.updateTask(old: old, new: new))
        }
        for noteID in try repository.noteIDs(inProject: id) {
            guard let old = try repository.note(id: noteID) else { continue }
            var new = old
            new.projectID = nil
            changes.append(.updateNote(old: old, new: new))
        }
        changes.append(.deleteProject(project))
        try apply(changes, action: .deleteProject, undoManager: undoManager)
    }

    // MARK: - Tags

    /// Adds the tag with this name to a task, creating the tag when there is none
    /// (one undo step). Returns the tag; `nil` for an empty name.
    @discardableResult
    public func addTag(named name: String, toTask taskID: UUID, undoManager: UndoManager?) throws -> Tag? {
        guard let cleaned = ItemName.cleanedTag(name), try repository.task(id: taskID) != nil else { return nil }
        if let existing = try repository.tag(nameKey: ItemName.key(cleaned)) {
            try addTag(id: existing.id, toTask: taskID, undoManager: undoManager)
            return existing
        }
        let tag = Tag(name: cleaned, createdAt: timestamp())
        try apply([.insertTag(tag), .link(taskID: taskID, tagID: tag.id)], action: .addTag, undoManager: undoManager)
        return tag
    }

    /// Adds an existing tag to a task; nothing happens when the task has it already.
    public func addTag(id tagID: UUID, toTask taskID: UUID, undoManager: UndoManager?) throws {
        guard try repository.task(id: taskID) != nil, try repository.tag(id: tagID) != nil,
              try !repository.tagIDs(ofTask: taskID).contains(tagID) else { return }
        try apply([.link(taskID: taskID, tagID: tagID)], action: .addTag, undoManager: undoManager)
    }

    /// Removes a tag from a task. A tag no longer on any task is deleted in the same step (T4).
    public func removeTag(id tagID: UUID, fromTask taskID: UUID, undoManager: UndoManager?) throws {
        guard try repository.tagIDs(ofTask: taskID).contains(tagID) else { return }
        try apply(try unlinkChanges(taskID: taskID, tagID: tagID), action: .removeTag, undoManager: undoManager)
    }

    /// Renames a tag. An empty name changes nothing; a name another tag has throws
    /// `NameTakenError` and changes nothing.
    public func renameTag(id: UUID, to name: String, undoManager: UndoManager?) throws {
        guard let cleaned = ItemName.cleanedTag(name), let old = try repository.tag(id: id) else { return }
        if let other = try repository.tag(nameKey: ItemName.key(cleaned)), other.id != id {
            throw NameTakenError(name: other.name)
        }
        var new = old
        new.name = cleaned
        guard new != old else { return }
        try apply([.updateTag(old: old, new: new)], action: .renameTag, undoManager: undoManager)
    }

    /// Deletes a tag and takes it off every task and note.
    public func deleteTag(id: UUID, undoManager: UndoManager?) throws {
        guard let tag = try repository.tag(id: id) else { return }
        let unlinks = try repository.taskIDs(withTag: id).map { DataChange.unlink(taskID: $0, tagID: id) }
            + repository.noteIDs(withTag: id).map { DataChange.unlinkNoteTag(noteID: $0, tagID: id) }
        try apply(unlinks + [.deleteTag(tag)], action: .deleteTag, undoManager: undoManager)
    }

    // MARK: - Subtasks

    /// Adds a subtask at the end of a task's checklist. Returns `nil` for an empty title.
    @discardableResult
    public func addSubtask(title: String, toTask taskID: UUID, undoManager: UndoManager?) throws -> Subtask? {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, try repository.task(id: taskID) != nil else { return nil }
        let position = (try repository.subtasks(ofTask: taskID).map(\.position).max() ?? -1) + 1
        let subtask = Subtask(taskID: taskID, title: trimmed, position: position, createdAt: timestamp())
        try apply([.insertSubtask(subtask)], action: .addSubtask, undoManager: undoManager)
        return subtask
    }

    public func setSubtaskCompleted(_ completed: Bool, id: UUID, undoManager: UndoManager?) throws {
        guard let old = try repository.subtask(id: id), old.isCompleted != completed else { return }
        var new = old
        new.completedAt = completed ? timestamp() : nil
        try apply(
            [.updateSubtask(old: old, new: new)],
            action: completed ? .completeSubtask : .reopenSubtask,
            undoManager: undoManager
        )
    }

    /// Changes a subtask's title. An empty title deletes the subtask (DESIGN: emptying
    /// the field removes it; undo brings it back).
    public func setSubtaskTitle(_ title: String, id: UUID, undoManager: UndoManager?) throws {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return try deleteSubtask(id: id, undoManager: undoManager) }
        guard let old = try repository.subtask(id: id), old.title != trimmed else { return }
        var new = old
        new.title = trimmed
        try apply([.updateSubtask(old: old, new: new)], action: .editSubtask, undoManager: undoManager)
    }

    public func deleteSubtask(id: UUID, undoManager: UndoManager?) throws {
        guard let subtask = try repository.subtask(id: id) else { return }
        try apply([.deleteSubtask(subtask)], action: .deleteSubtask, undoManager: undoManager)
    }

    // MARK: - Internals

    /// The project with this name, or a new one to insert (`created`); `nil` for an empty name.
    func findOrMakeProject(_ name: String) throws -> (Project, created: Bool)? {
        guard let cleaned = ItemName.cleaned(name) else { return nil }
        if let existing = try repository.project(nameKey: ItemName.key(cleaned)) {
            return (existing, false)
        }
        return (Project(name: cleaned, createdAt: timestamp()), true)
    }

    /// Unlinks a tag from a task, and deletes the tag when nothing else uses it: a tag lives
    /// while it is on a task or a note (T4; plan 005, T2).
    func unlinkChanges(taskID: UUID, tagID: UUID) throws -> [DataChange] {
        var changes: [DataChange] = [.unlink(taskID: taskID, tagID: tagID)]
        if try repository.taskIDs(withTag: tagID) == [taskID], try repository.noteIDs(withTag: tagID).isEmpty,
           let tag = try repository.tag(id: tagID) {
            changes.append(.deleteTag(tag))
        }
        return changes
    }

    func change(
        _ id: UUID,
        action: TaskAction,
        undoManager: UndoManager?,
        _ mutate: (inout TaskItem) -> Void
    ) throws {
        guard let old = try repository.task(id: id) else { return }
        var new = old
        mutate(&new)
        guard new != old else { return }
        new.updatedAt = timestamp()
        try apply([.updateTask(old: old, new: new)], action: action, undoManager: undoManager)
    }

    func apply(_ changes: [DataChange], action: TaskAction, undoManager: UndoManager?) throws {
        try repository.apply(changes)
        register(changes.inverse, action: action, undoManager: undoManager)
    }

    /// Registers `inverse` for undo. Running it registers its own inverse, which gives redo.
    func register(_ inverse: [DataChange], action: TaskAction, undoManager: UndoManager?) {
        guard let undoManager else { return }
        undoManager.registerUndo(withTarget: self) { editor in
            MainActor.assumeIsolated {
                // The undo stack is last-in, first-out, so the stored state matches; if the
                // write still fails there is nothing sensible to retry.
                try? editor.apply(inverse, action: action, undoManager: undoManager)
            }
        }
        undoManager.setActionName(actionName(action))
    }

    /// The current time at the stored millisecond precision, so a row read
    /// back from the database equals the one that was written.
    func timestamp() -> Date {
        now().roundedToMilliseconds
    }
}
