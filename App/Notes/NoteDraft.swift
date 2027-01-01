import Core
import Foundation
import Storage

/// The open note's text while the user works on it. It outlives the editor view, which
/// is rebuilt when the window gets narrow or wide, so nothing typed is lost; and it is
/// what the main window asks to save before it leaves the note (T6, T7).
@MainActor
@Observable
final class NoteDraft {
    let noteID: UUID
    /// The text in the editor. A long text arrives after a pause in typing (plan 019); `save()`
    /// takes what is still in the editor first.
    var text: String
    /// The note's editor, while it is on screen.
    @ObservationIgnored weak var editor: MarkdownEditorHandle?
    /// Where the note was being read (plan 019): kept here too, so an editor made again (a
    /// narrow window) finds it before the database has it.
    @ObservationIgnored private var place: MarkdownReadingPlace?
    @ObservationIgnored private var didLoadPlace = false

    /// The text as it was last stored.
    @ObservationIgnored private var savedText: String
    /// The note as it was when the editor got the keyboard: the undo step goes back to it.
    @ObservationIgnored private var editStart: Note?
    @ObservationIgnored private let store: TaskStore

    init(note: Note, store: TaskStore) {
        noteID = note.id
        text = note.body
        savedText = note.body
        self.store = store
    }

    private var isEditing: Bool { editStart != nil }

    /// Where the note was being read, if it was before (plan 019).
    func readingPlace() -> MarkdownReadingPlace? {
        if !didLoadPlace {
            didLoadPlace = true
            if let stored = try? store.readingPositions.position(of: noteID) {
                place = MarkdownReadingPlace(top: stored.top, cursor: stored.cursor)
            }
        }
        return place
    }

    /// The editor reports where the note is being read: kept for the next time it is opened.
    func keepReadingPlace(_ newPlace: MarkdownReadingPlace) {
        didLoadPlace = true
        guard newPlace != place else { return }
        place = newPlace
        try? store.readingPositions.save(NoteReadingPosition(noteID: noteID, top: newPlace.top, cursor: newPlace.cursor, updatedAt: .now))
    }

    /// The editor got the keyboard.
    func beginEditing() {
        if editStart == nil { editStart = store.storedNote(id: noteID) }
    }

    /// Stores what was typed, without an undo step.
    func save() {
        editor?.flushText()
        guard text != savedText else { return }
        try? store.editor.saveNoteDraft(text, id: noteID)
        savedText = text
    }

    /// The editor lost the keyboard: everything typed becomes one undo step.
    func endEditing(undoManager: UndoManager?) {
        save()
        guard let start = editStart else { return }
        editStart = nil
        try? store.editor.finishNoteEditing(from: start, undoManager: undoManager)
    }

    /// The user leaves the note: ends the typing and removes the note when it is empty (T7).
    func leave(undoManager: UndoManager?) {
        save()
        let start = editStart
        editStart = nil
        _ = try? store.editor.leaveNote(id: noteID, editedFrom: start, undoManager: undoManager)
    }

    /// The stored text changed elsewhere (undo, redo): show it, unless something typed
    /// here is not stored yet — that stays and is stored next.
    func storedTextChanged(to body: String) {
        guard body != savedText else { return }
        let hasUnsavedTyping = text != savedText || editor?.hasPendingText == true
        savedText = body
        guard !hasUnsavedTyping else { return }
        text = body
        // Typing goes on from the new text: the next undo step goes back to it.
        if isEditing { editStart = store.storedNote(id: noteID) }
    }
}
