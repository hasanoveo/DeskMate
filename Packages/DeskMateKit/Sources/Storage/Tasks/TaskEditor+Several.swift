import Core
import Foundation

/// Several tasks — or, in a project's or tag's view, tasks and notes — changed at once (plan 031).
/// Each action is one undo step, like the notes' own (plan 024). Missing ids are skipped; an
/// action that changes nothing makes no undo step.
extension TaskEditor {
    // MARK: - Deleting

    /// Deletes several tasks and notes with their subtasks, tag, link and people links in one
    /// undo step; a tag left on nothing else goes too. Linked items that stay keep only losing the
    /// links. One task alone is `delete(id:)` and notes alone are `deleteNotes(ids:)` — the same
    /// step and name.
    public func deleteItems(taskIDs: [UUID], noteIDs: [UUID], undoManager: UndoManager?) throws {
        let tasks = try taskIDs.uniqued().compactMap { try repository.task(id: $0) }
        let notes = try noteIDs.uniqued().compactMap { try repository.note(id: $0) }
        if tasks.isEmpty { return try deleteNotes(ids: notes.map(\.id), undoManager: undoManager) }
        if tasks.count == 1, notes.isEmpty { return try delete(id: tasks[0].id, undoManager: undoManager) }

        let deletedTasks = Set(tasks.map(\.id))
        let deletedNotes = Set(notes.map(\.id))
        var changes: [DataChange] = []
        var tagIDs: [UUID] = []
        func noteTag(_ tagID: UUID) { if !tagIDs.contains(tagID) { tagIDs.append(tagID) } }

        for task in tasks {
            changes += try repository.subtasks(ofTask: task.id).map(DataChange.deleteSubtask)
            for tagID in try repository.tagIDs(ofTask: task.id) {
                changes.append(.unlink(taskID: task.id, tagID: tagID))
                noteTag(tagID)
            }
            // Every link of a deleted task goes here — also to a deleted note, so that one is not
            // removed twice below.
            changes += try repository.noteIDs(ofTask: task.id).map { .unlinkTaskNote(taskID: task.id, noteID: $0) }
            changes += try personUnlinks(ofTask: task.id)
        }
        for note in notes {
            for tagID in try repository.tagIDs(ofNote: note.id) {
                changes.append(.unlinkNoteTag(noteID: note.id, tagID: tagID))
                noteTag(tagID)
            }
            changes += try repository.taskIDs(ofNote: note.id)
                .filter { !deletedTasks.contains($0) }
                .map { .unlinkTaskNote(taskID: $0, noteID: note.id) }
            for otherID in try repository.noteIDs(linkedToNote: note.id)
            where !deletedNotes.contains(otherID) || note.id.uuidString < otherID.uuidString {
                changes.append(.unlinkNotes(noteID: note.id, otherID: otherID))
            }
            changes += try personUnlinks(ofNote: note.id)
        }
        for tagID in tagIDs {
            guard try Set(repository.taskIDs(withTag: tagID)).isSubset(of: deletedTasks),
                  try Set(repository.noteIDs(withTag: tagID)).isSubset(of: deletedNotes),
                  let tag = try repository.tag(id: tagID) else { continue }
            changes.append(.deleteTag(tag))
        }
        changes += tasks.map(DataChange.deleteTask) + notes.map(DataChange.deleteNote)
        try apply(changes, action: notes.isEmpty ? .deleteTasks : .deleteItems, undoManager: undoManager)
    }

    // MARK: - Tasks only

    /// Completes or reopens several tasks in one undo step; those already so are left as they are.
    public func setCompleted(_ completed: Bool, taskIDs: [UUID], undoManager: UndoManager?) throws {
        let stamp = timestamp()
        try changeTasks(taskIDs, action: completed ? .completeTasks : .reopenTasks, undoManager: undoManager) { task in
            guard task.isCompleted != completed else { return }
            task.completedAt = completed ? stamp : nil
        }
    }

    /// Gives several tasks the same deadline, or takes it off all of them with `nil`.
    public func setDeadline(_ deadline: Deadline?, taskIDs: [UUID], undoManager: UndoManager?) throws {
        try changeTasks(taskIDs, action: .changeDeadline, undoManager: undoManager) { $0.deadline = deadline }
    }

    /// Gives several tasks the same priority.
    public func setPriority(_ priority: TaskPriority, taskIDs: [UUID], undoManager: UndoManager?) throws {
        try changeTasks(taskIDs, action: .changePriority, undoManager: undoManager) { $0.priority = priority }
    }

    /// Adds an existing person to several tasks in one undo step; tasks that have them already
    /// are left as they are.
    public func addPerson(id personID: UUID, toTasks taskIDs: [UUID], undoManager: UndoManager?) throws {
        guard try repository.person(id: personID) != nil else { return }
        let stamp = timestamp()
        let changes = try taskIDs.uniqued()
            .filter { id in
                try repository.task(id: id) != nil
                    && !repository.personLinks(ofTask: id).contains { $0.personID == personID }
            }
            .map { DataChange.linkTaskPerson(taskID: $0, personID: personID, at: stamp) }
        guard !changes.isEmpty else { return }
        try apply(changes, action: .changePeople, undoManager: undoManager)
    }

    /// Adds the person with this name to several tasks, creating them when there is none, in one
    /// undo step. Returns the person; `nil` for an empty name or when no task exists.
    @discardableResult
    public func addPerson(named name: String, toTasks taskIDs: [UUID], undoManager: UndoManager?) throws -> Person? {
        let ids = try taskIDs.uniqued().filter { try repository.task(id: $0) != nil }
        guard !ids.isEmpty, let cleaned = ItemName.cleaned(name) else { return nil }
        if let existing = try repository.person(nameKey: ItemName.key(cleaned)) {
            try addPerson(id: existing.id, toTasks: ids, undoManager: undoManager)
            return existing
        }
        let stamp = timestamp()
        let person = Person(name: cleaned, createdAt: stamp)
        let links = ids.map { DataChange.linkTaskPerson(taskID: $0, personID: person.id, at: stamp) }
        try apply([.insertPerson(person)] + links, action: .changePeople, undoManager: undoManager)
        return person
    }

    // MARK: - Tasks and notes

    /// Moves several tasks and notes into a project, or out of any project with `nil`, in one undo
    /// step. Those already there are left as they are; nothing happens when the project does not
    /// exist. Notes keep their dates (plan 012, T2).
    public func setProject(_ projectID: UUID?, taskIDs: [UUID], noteIDs: [UUID] = [], undoManager: UndoManager?) throws {
        if let projectID, try repository.project(id: projectID) == nil { return }
        let changes = try projectChanges(projectID, taskIDs: taskIDs, noteIDs: noteIDs)
        guard !changes.isEmpty else { return }
        try apply(changes, action: .changeProject, undoManager: undoManager)
    }

    /// Moves several tasks and notes into the project with this name, creating the project when
    /// there is none, in one undo step. Does nothing for an empty name.
    public func setProject(named name: String, taskIDs: [UUID], noteIDs: [UUID] = [], undoManager: UndoManager?) throws {
        guard let (project, created) = try findOrMakeProject(name) else { return }
        let changes = try projectChanges(project.id, taskIDs: taskIDs, noteIDs: noteIDs)
        guard !changes.isEmpty else { return }
        let insert: [DataChange] = created ? [.insertProject(project)] : []
        try apply(insert + changes, action: .changeProject, undoManager: undoManager)
    }

    /// Adds an existing tag to several tasks and notes in one undo step; those that have it
    /// already are left as they are.
    public func addTag(id tagID: UUID, toTasks taskIDs: [UUID], notes noteIDs: [UUID] = [], undoManager: UndoManager?) throws {
        guard try repository.tag(id: tagID) != nil else { return }
        let changes = try tagChanges(tagID, taskIDs: taskIDs, noteIDs: noteIDs)
        guard !changes.isEmpty else { return }
        try apply(changes, action: .addTag, undoManager: undoManager)
    }

    /// Adds the tag with this name to several tasks and notes, creating the tag when there is
    /// none, in one undo step. Returns the tag; `nil` for an empty name or when nothing exists.
    @discardableResult
    public func addTag(named name: String, toTasks taskIDs: [UUID], notes noteIDs: [UUID] = [], undoManager: UndoManager?) throws -> Tag? {
        guard let cleaned = ItemName.cleanedTag(name) else { return nil }
        if let existing = try repository.tag(nameKey: ItemName.key(cleaned)) {
            try addTag(id: existing.id, toTasks: taskIDs, notes: noteIDs, undoManager: undoManager)
            return existing
        }
        let tag = Tag(name: cleaned, createdAt: timestamp())
        let changes = try tagChanges(tag.id, taskIDs: taskIDs, noteIDs: noteIDs)
        guard !changes.isEmpty else { return nil }
        try apply([.insertTag(tag)] + changes, action: .addTag, undoManager: undoManager)
        return tag
    }

    // MARK: - Internals

    private func changeTasks(
        _ ids: [UUID],
        action: TaskAction,
        undoManager: UndoManager?,
        _ mutate: (inout TaskItem) -> Void
    ) throws {
        let stamp = timestamp()
        let changes: [DataChange] = try ids.uniqued().compactMap { id in
            guard let old = try repository.task(id: id) else { return nil }
            var new = old
            mutate(&new)
            guard new != old else { return nil }
            new.updatedAt = stamp
            return .updateTask(old: old, new: new)
        }
        guard !changes.isEmpty else { return }
        try apply(changes, action: action, undoManager: undoManager)
    }

    private func projectChanges(_ projectID: UUID?, taskIDs: [UUID], noteIDs: [UUID]) throws -> [DataChange] {
        let stamp = timestamp()
        let tasks: [DataChange] = try taskIDs.uniqued().compactMap { id in
            guard let old = try repository.task(id: id), old.projectID != projectID else { return nil }
            var new = old
            new.projectID = projectID
            new.updatedAt = stamp
            return .updateTask(old: old, new: new)
        }
        let notes: [DataChange] = try noteIDs.uniqued().compactMap { id in
            guard let old = try repository.note(id: id), old.projectID != projectID else { return nil }
            var new = old
            new.projectID = projectID
            return .updateNote(old: old, new: new)
        }
        return tasks + notes
    }

    private func tagChanges(_ tagID: UUID, taskIDs: [UUID], noteIDs: [UUID]) throws -> [DataChange] {
        let taggedTasks = try Set(repository.taskIDs(withTag: tagID))
        let taggedNotes = try Set(repository.noteIDs(withTag: tagID))
        let tasks = try taskIDs.uniqued()
            .filter { try !taggedTasks.contains($0) && repository.task(id: $0) != nil }
            .map { DataChange.link(taskID: $0, tagID: tagID) }
        let notes = try noteIDs.uniqued()
            .filter { try !taggedNotes.contains($0) && repository.note(id: $0) != nil }
            .map { DataChange.linkNoteTag(noteID: $0, tagID: tagID) }
        return tasks + notes
    }
}
