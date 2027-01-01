import Core
import Foundation

/// Actions the agent needs that the app's own views do by typing (plan 010): a title set at once,
/// text added at the end of a task's notes or a note, a note created with its text, and a task's
/// notes or a note's text replaced whole (plan 021). Each is one undo step, like every other action.
extension TaskEditor {
    /// Sets a task's title. An empty title changes nothing.
    public func setTitle(_ title: String, id: UUID, undoManager: UndoManager?) throws {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        try change(id, action: .editTitle, undoManager: undoManager) { $0.title = trimmed }
    }

    /// Adds `text` at the end of a task's notes, as a new paragraph.
    public func appendToNotes(_ text: String, ofTask id: UUID, undoManager: UndoManager?) throws {
        try change(id, action: .editNotes, undoManager: undoManager) { task in
            task.notes = NoteText.appendingParagraph(text, to: task.notes)
        }
    }

    /// Replaces a task's notes with `text` (plan 021); a blank text empties them.
    public func replaceNotes(_ text: String, ofTask id: UUID, undoManager: UndoManager?) throws {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        try change(id, action: .editNotes, undoManager: undoManager) { $0.notes = trimmed }
    }

    /// Creates a note with this text. Returns `nil` for an empty text.
    @discardableResult
    public func createNote(body: String, undoManager: UndoManager?) throws -> Note? {
        let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let note = Note(body: trimmed, createdAt: timestamp())
        try apply([.insertNote(note)], action: .createNote, undoManager: undoManager)
        return note
    }

    /// Adds `text` at the end of a note, as a new paragraph.
    public func appendToNote(_ text: String, id: UUID, undoManager: UndoManager?) throws {
        guard let old = try repository.note(id: id) else { return }
        var new = old
        new.body = NoteText.appendingParagraph(text, to: old.body)
        guard new != old else { return }
        new.updatedAt = timestamp()
        try apply([.updateNote(old: old, new: new)], action: .editNote, undoManager: undoManager)
    }

    /// Replaces a note's text with `text` (plan 021); its first line is the title. A blank text
    /// changes nothing: a note always has a title.
    public func replaceNoteText(_ text: String, id: UUID, undoManager: UndoManager?) throws {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let old = try repository.note(id: id) else { return }
        var new = old
        new.body = trimmed
        guard new != old else { return }
        new.updatedAt = timestamp()
        try apply([.updateNote(old: old, new: new)], action: .editNote, undoManager: undoManager)
    }
}
