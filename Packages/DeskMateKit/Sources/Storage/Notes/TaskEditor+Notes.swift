import Core
import Foundation

/// Note actions (plan 005): the same change lists, transaction and undo as for tasks (T4).
extension TaskEditor {
    // MARK: - Notes

    /// Creates an empty note for the user to type in, in a project when given (a project's
    /// view, plan 012). Nothing is registered for undo yet: the first text typed becomes the
    /// "New Note" step (see `finishNoteEditing`), and a note left empty is removed again by
    /// `leaveNote` — a project does not keep it (T4).
    @discardableResult
    public func createNote(projectID: UUID? = nil) throws -> Note {
        let project = try projectID.flatMap { try repository.project(id: $0) }
        let note = Note(createdAt: timestamp(), projectID: project?.id)
        try repository.apply([.insertNote(note)])
        return note
    }

    /// Creates a note with this text and links it to a task, in one undo step (the link
    /// picker's "Create", T14). The note goes into the task's project (plan 012, T3).
    /// Returns `nil` for an empty text or a missing task.
    @discardableResult
    public func createNote(body: String, linkedToTask taskID: UUID, undoManager: UndoManager?) throws -> Note? {
        let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let task = try repository.task(id: taskID) else { return nil }
        let note = Note(body: trimmed, createdAt: timestamp(), projectID: task.projectID)
        try apply(
            [.insertNote(note), .linkTaskNote(taskID: taskID, noteID: note.id)],
            action: .createNote,
            undoManager: undoManager
        )
        return note
    }

    /// Creates a note with this text and links it to another note, in one undo step (the link
    /// picker's "Create", plan 023). The new note goes into the other note's project. Returns
    /// `nil` for an empty text or a missing note.
    @discardableResult
    public func createNote(body: String, linkedToNote otherID: UUID, undoManager: UndoManager?) throws -> Note? {
        let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let other = try repository.note(id: otherID) else { return nil }
        let note = Note(body: trimmed, createdAt: timestamp(), projectID: other.projectID)
        try apply(
            [.insertNote(note), .linkNotes(noteID: note.id, otherID: otherID)],
            action: .createNote,
            undoManager: undoManager
        )
        return note
    }

    /// Saves a note's text while the user is typing, without an undo step (T6); the text
    /// view has its own undo meanwhile. Only a change of text moves `updatedAt` (Q9).
    public func saveNoteDraft(_ body: String, id: UUID) throws {
        guard let old = try repository.note(id: id), old.body != body else { return }
        var new = old
        new.body = body
        // Spaces typed into an empty note are not text yet: it still "never had text" (T7).
        if !(old.isBlank && new.isBlank) { new.updatedAt = timestamp() }
        try repository.apply([.updateNote(old: old, new: new)])
    }

    /// Registers everything typed since `original` as one undo step (T6). The first text
    /// of a new note is the "New Note" step: undoing it removes the note. Does nothing
    /// when the text did not change — also when it was typed and taken back again: the
    /// note then gets its date back, so it keeps its place in the list.
    /// Only the text and its date go back: a project set meanwhile (a menu command) is its
    /// own undo step and stays (plan 012).
    public func finishNoteEditing(from original: Note, undoManager: UndoManager?) throws {
        guard let current = try repository.note(id: original.id), current != original else { return }
        let textBefore = current.withText(of: original)
        if current.body == original.body {
            if textBefore != current { try repository.apply([.updateNote(old: current, new: textBefore)]) }
            return
        }
        guard !(current.isBlank && original.isBlank) else { return }
        if original.neverHadText, try !isUsed(noteID: original.id) {
            register([.deleteNote(current)], action: .createNote, undoManager: undoManager)
        } else {
            register([.updateNote(old: current, new: textBefore)], action: .editNote, undoManager: undoManager)
        }
    }

    /// Call when the user leaves a note: another one is selected, the view changes or the
    /// window closes. Ends the typing that began at `original` (when the text view was
    /// still focused) and applies the empty-note rule (T7): a note without text, tags and
    /// links is deleted — silently when it never had text, otherwise as an undoable delete
    /// that brings back the text it had. Returns whether the note was deleted.
    @discardableResult
    public func leaveNote(id: UUID, editedFrom original: Note?, undoManager: UndoManager?) throws -> Bool {
        guard var current = try repository.note(id: id) else { return false }
        if let original, current.body == original.body, current.withText(of: original) != current {
            // Typed and taken back: the text and its date are as they were when the typing
            // began; a project set meanwhile stays.
            let restored = current.withText(of: original)
            try repository.apply([.updateNote(old: current, new: restored)])
            current = restored
        }
        guard current.isBlank, try !isUsed(noteID: id) else {
            if let original { try finishNoteEditing(from: original, undoManager: undoManager) }
            return false
        }
        try repository.apply([.deleteNote(current)])
        if let original, !original.isBlank {
            // Emptied just now: one undo step back to the text it had.
            register([.insertNote(current.withText(of: original))], action: .deleteNote, undoManager: undoManager)
        } else if !current.neverHadText {
            // Emptied earlier; that edit is its own undo step before this one.
            register([.insertNote(current)], action: .deleteNote, undoManager: undoManager)
        }
        return true
    }

    /// Removes the notes without text, tags and links that were left behind, for example
    /// when the app quit with a new note open (T7). Not undoable. Returns how many went.
    @discardableResult
    public func discardBlankNotes() throws -> Int {
        let library = try repository.library()
        let linked = Set(library.noteIDsByTask.values.joined())
        let blank = library.notes.filter {
            $0.isBlank && library.tagIDsByNote[$0.id] == nil && !linked.contains($0.id)
                && library.noteIDs(linkedToNote: $0.id).isEmpty && library.personIDsByNote[$0.id] == nil
        }
        try repository.apply(blank.map(DataChange.deleteNote))
        return blank.count
    }

    /// Deletes a note with its tag, task and note links; tags no longer in use go too (T2).
    /// Undo brings all of it back.
    public func deleteNote(id: UUID, undoManager: UndoManager?) throws {
        guard let note = try repository.note(id: id) else { return }
        var changes: [DataChange] = []
        for tagID in try repository.tagIDs(ofNote: id) {
            changes += try unlinkChanges(noteID: id, tagID: tagID)
        }
        changes += try repository.taskIDs(ofNote: id).map { DataChange.unlinkTaskNote(taskID: $0, noteID: id) }
        changes += try repository.noteIDs(linkedToNote: id).map { DataChange.unlinkNotes(noteID: id, otherID: $0) }
        changes += try personUnlinks(ofNote: id)
        changes.append(.deleteNote(note))
        try apply(changes, action: .deleteNote, undoManager: undoManager)
    }

    // MARK: - Several notes at once (plan 024)

    /// Deletes several notes with their tag, task and note links in one undo step; a tag left on
    /// nothing else goes too. One note is `deleteNote(id:)` — the same step and name.
    public func deleteNotes(ids: [UUID], undoManager: UndoManager?) throws {
        let notes = try ids.uniqued().compactMap { try repository.note(id: $0) }
        guard notes.count > 1 else {
            if let note = notes.first { try deleteNote(id: note.id, undoManager: undoManager) }
            return
        }
        let deleted = Set(notes.map(\.id))
        var changes: [DataChange] = []
        var tagIDs: [UUID] = []
        for note in notes {
            for tagID in try repository.tagIDs(ofNote: note.id) {
                changes.append(.unlinkNoteTag(noteID: note.id, tagID: tagID))
                if !tagIDs.contains(tagID) { tagIDs.append(tagID) }
            }
            changes += try repository.taskIDs(ofNote: note.id).map { .unlinkTaskNote(taskID: $0, noteID: note.id) }
            // A link between two deleted notes is removed once.
            for otherID in try repository.noteIDs(linkedToNote: note.id)
            where !deleted.contains(otherID) || note.id.uuidString < otherID.uuidString {
                changes.append(.unlinkNotes(noteID: note.id, otherID: otherID))
            }
            changes += try personUnlinks(ofNote: note.id)
        }
        for tagID in tagIDs {
            guard try Set(repository.noteIDs(withTag: tagID)).isSubset(of: deleted),
                  try repository.taskIDs(withTag: tagID).isEmpty,
                  let tag = try repository.tag(id: tagID) else { continue }
            changes.append(.deleteTag(tag))
        }
        changes += notes.map(DataChange.deleteNote)
        try apply(changes, action: .deleteNotes, undoManager: undoManager)
    }

    /// Moves several notes into a project, or out of any project with `nil`, in one undo step.
    /// Notes already there are left as they are; nothing happens when none moves or the
    /// project does not exist.
    public func setProject(_ projectID: UUID?, noteIDs: [UUID], undoManager: UndoManager?) throws {
        if let projectID, try repository.project(id: projectID) == nil { return }
        let changes = try projectChanges(projectID, noteIDs: noteIDs)
        guard !changes.isEmpty else { return }
        try apply(changes, action: .changeProject, undoManager: undoManager)
    }

    /// Moves several notes into the project with this name, creating the project when there is
    /// none, in one undo step. Does nothing for an empty name.
    public func setProject(named name: String, noteIDs: [UUID], undoManager: UndoManager?) throws {
        guard let (project, created) = try findOrMakeProject(name) else { return }
        let changes = try projectChanges(project.id, noteIDs: noteIDs)
        guard !changes.isEmpty else { return }
        let insert: [DataChange] = created ? [.insertProject(project)] : []
        try apply(insert + changes, action: .changeProject, undoManager: undoManager)
    }

    /// Adds an existing tag to several notes in one undo step; notes that have it already are
    /// left as they are.
    public func addTag(id tagID: UUID, toNotes noteIDs: [UUID], undoManager: UndoManager?) throws {
        guard try repository.tag(id: tagID) != nil else { return }
        let tagged = try Set(repository.noteIDs(withTag: tagID))
        let changes = try noteIDs.uniqued()
            .filter { try !tagged.contains($0) && repository.note(id: $0) != nil }
            .map { DataChange.linkNoteTag(noteID: $0, tagID: tagID) }
        guard !changes.isEmpty else { return }
        try apply(changes, action: .addTag, undoManager: undoManager)
    }

    private func projectChanges(_ projectID: UUID?, noteIDs: [UUID]) throws -> [DataChange] {
        try noteIDs.uniqued().compactMap { id in
            guard let old = try repository.note(id: id), old.projectID != projectID else { return nil }
            var new = old
            new.projectID = projectID
            return .updateNote(old: old, new: new)
        }
    }

    // MARK: - Project of a note (plan 012)

    /// Moves a note into a project, or out of any project with `nil` (T3). The note keeps
    /// its date and place in the list (T2). Nothing happens — and no undo step is made —
    /// when the note is already there or the project does not exist.
    public func setProject(_ projectID: UUID?, noteID: UUID, undoManager: UndoManager?) throws {
        guard let old = try repository.note(id: noteID) else { return }
        if let projectID, try repository.project(id: projectID) == nil { return }
        var new = old
        new.projectID = projectID
        guard new != old else { return }
        try apply([.updateNote(old: old, new: new)], action: .changeProject, undoManager: undoManager)
    }

    /// Moves a note into the project with this name, creating the project when there is
    /// none (one undo step). Does nothing for an empty name.
    public func setProject(named name: String, noteID: UUID, undoManager: UndoManager?) throws {
        guard let old = try repository.note(id: noteID), let (project, created) = try findOrMakeProject(name) else { return }
        var new = old
        new.projectID = project.id
        guard new != old else { return }
        let insert: [DataChange] = created ? [.insertProject(project)] : []
        try apply(insert + [.updateNote(old: old, new: new)], action: .changeProject, undoManager: undoManager)
    }

    // MARK: - Lock (plan 015)

    /// Locks or unlocks a note. Not an undo step (Q1): ⌘Z must never take a lock away without
    /// Touch ID or the password — the app asks for those before unlocking. A note without text
    /// is not locked. Nothing happens when the note is already so.
    public func setLocked(_ locked: Bool, noteID: UUID) throws {
        guard let note = try repository.note(id: noteID), note.isLocked != locked else { return }
        if locked, note.isBlank { return }
        try repository.apply([.setNoteLock(noteID: noteID, locked: locked)])
    }

    // MARK: - Tags on notes

    /// Adds the tag with this name to a note, creating the tag when there is none
    /// (one undo step). Returns the tag; `nil` for an empty name.
    @discardableResult
    public func addTag(named name: String, toNote noteID: UUID, undoManager: UndoManager?) throws -> Tag? {
        guard let cleaned = ItemName.cleanedTag(name), try repository.note(id: noteID) != nil else { return nil }
        if let existing = try repository.tag(nameKey: ItemName.key(cleaned)) {
            try addTag(id: existing.id, toNote: noteID, undoManager: undoManager)
            return existing
        }
        let tag = Tag(name: cleaned, createdAt: timestamp())
        try apply([.insertTag(tag), .linkNoteTag(noteID: noteID, tagID: tag.id)], action: .addTag, undoManager: undoManager)
        return tag
    }

    /// Adds an existing tag to a note; nothing happens when the note has it already.
    public func addTag(id tagID: UUID, toNote noteID: UUID, undoManager: UndoManager?) throws {
        guard try repository.note(id: noteID) != nil, try repository.tag(id: tagID) != nil,
              try !repository.tagIDs(ofNote: noteID).contains(tagID) else { return }
        try apply([.linkNoteTag(noteID: noteID, tagID: tagID)], action: .addTag, undoManager: undoManager)
    }

    /// Removes a tag from a note. A tag no longer on any task or note is deleted in the same step (T2).
    public func removeTag(id tagID: UUID, fromNote noteID: UUID, undoManager: UndoManager?) throws {
        guard try repository.tagIDs(ofNote: noteID).contains(tagID) else { return }
        try apply(try unlinkChanges(noteID: noteID, tagID: tagID), action: .removeTag, undoManager: undoManager)
    }

    // MARK: - Task ↔ note links

    /// Links a task and a note (T3); nothing happens when they are linked already or one is missing.
    public func link(taskID: UUID, noteID: UUID, undoManager: UndoManager?) throws {
        guard try repository.task(id: taskID) != nil, try repository.note(id: noteID) != nil,
              try !repository.noteIDs(ofTask: taskID).contains(noteID) else { return }
        try apply([.linkTaskNote(taskID: taskID, noteID: noteID)], action: .addLink, undoManager: undoManager)
    }

    /// Removes the link between a task and a note; both stay.
    public func unlink(taskID: UUID, noteID: UUID, undoManager: UndoManager?) throws {
        guard try repository.noteIDs(ofTask: taskID).contains(noteID) else { return }
        try apply([.unlinkTaskNote(taskID: taskID, noteID: noteID)], action: .removeLink, undoManager: undoManager)
    }

    // MARK: - Note ↔ note links (plan 023)

    /// Links two notes; nothing happens when they are linked already, one is missing or both
    /// are the same note. The link has no direction: either note may come first.
    public func link(noteID: UUID, toNote otherID: UUID, undoManager: UndoManager?) throws {
        guard noteID != otherID, try repository.note(id: noteID) != nil, try repository.note(id: otherID) != nil,
              try !repository.noteIDs(linkedToNote: noteID).contains(otherID) else { return }
        try apply([.linkNotes(noteID: noteID, otherID: otherID)], action: .addLink, undoManager: undoManager)
    }

    /// Removes the link between two notes; both stay.
    public func unlink(noteID: UUID, fromNote otherID: UUID, undoManager: UndoManager?) throws {
        guard try repository.noteIDs(linkedToNote: noteID).contains(otherID) else { return }
        try apply([.unlinkNotes(noteID: noteID, otherID: otherID)], action: .removeLink, undoManager: undoManager)
    }

    // MARK: - Internals

    /// Whether a note has a tag, a linked task or a linked note: such a note is kept even
    /// without text (T7; plan 023).
    private func isUsed(noteID: UUID) throws -> Bool {
        try !repository.tagIDs(ofNote: noteID).isEmpty || !repository.taskIDs(ofNote: noteID).isEmpty
            || !repository.noteIDs(linkedToNote: noteID).isEmpty || !repository.personLinks(ofNote: noteID).isEmpty
    }

    /// Unlinks a tag from a note, and deletes the tag when nothing else uses it (T2).
    private func unlinkChanges(noteID: UUID, tagID: UUID) throws -> [DataChange] {
        var changes: [DataChange] = [.unlinkNoteTag(noteID: noteID, tagID: tagID)]
        if try repository.noteIDs(withTag: tagID) == [noteID], try repository.taskIDs(withTag: tagID).isEmpty,
           let tag = try repository.tag(id: tagID) {
            changes.append(.deleteTag(tag))
        }
        return changes
    }
}

extension Array where Element: Hashable {
    /// The elements in their order, each once.
    func uniqued() -> [Element] {
        var seen = Set<Element>()
        return filter { seen.insert($0).inserted }
    }
}

extension Note {
    /// A note created empty whose text was never saved: `updatedAt` only moves when the
    /// text changes (Q9), so it still equals `createdAt`.
    var neverHadText: Bool { isBlank && updatedAt == createdAt }

    /// This note with the text and text date of `other`; everything else as it is now.
    func withText(of other: Note) -> Note {
        var note = self
        note.body = other.body
        note.updatedAt = other.updatedAt
        return note
    }
}
