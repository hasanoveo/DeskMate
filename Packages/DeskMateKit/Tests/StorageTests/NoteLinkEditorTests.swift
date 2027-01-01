import Core
import Foundation
import Testing
@testable import Storage

/// Note ↔ note links through the editor: do → undo → redo, deleting, the empty-note rule and
/// the picker's "Create" (plan 023, A2–A3).
extension NoteEditorTests {
    @Test func notesAreLinkedAndUnlinkedFromEitherSide() throws {
        let budget = try makeNote("Budget")
        let meeting = try makeNote("Meeting")
        let linked = try expectUndoRedo("addLink") {
            try editor.link(noteID: budget.id, toNote: meeting.id, undoManager: undo)
        }
        #expect(linked.notes(linkedToNote: budget.id) == [meeting])
        #expect(linked.notes(linkedToNote: meeting.id) == [budget])
        #expect(linked.hasLinks(note: budget.id))

        // Linking again (in either order), to itself or to a note that is gone changes nothing.
        try editor.link(noteID: meeting.id, toNote: budget.id, undoManager: undo)
        try editor.link(noteID: budget.id, toNote: budget.id, undoManager: undo)
        try editor.link(noteID: budget.id, toNote: UUID(), undoManager: undo)
        #expect(undo.undoActionName == "addLink")
        #expect(try repository.library() == linked)

        // The link is removed from the other note's side.
        let unlinked = try expectUndoRedo("removeLink") {
            try editor.unlink(noteID: meeting.id, fromNote: budget.id, undoManager: undo)
        }
        #expect(unlinked.noteIDsByNote.isEmpty)
        #expect(Set(unlinked.notes) == [budget, meeting])
        try editor.unlink(noteID: meeting.id, fromNote: budget.id, undoManager: undo)
        #expect(undo.undoActionName == "removeLink")
    }

    @Test func aLinkDoesNotMoveTheNotesInTheList() throws {
        let old = try makeNote("Old")
        let recent = try makeNote("Recent")
        try step { try editor.link(noteID: old.id, toNote: recent.id, undoManager: undo) }
        let library = try repository.library()
        #expect(library.sortedNotes.map(\.body) == ["Recent", "Old"])
        #expect(library.note(id: old.id)?.updatedAt == old.updatedAt)
    }

    @Test func linkedNotesComeMostRecentFirst() throws {
        let hub = try makeNote("Hub")
        let first = try makeNote("First")
        let second = try makeNote("Second")
        try step { try editor.link(noteID: hub.id, toNote: first.id, undoManager: undo) }
        try step { try editor.link(noteID: second.id, toNote: hub.id, undoManager: undo) }
        #expect(try repository.library().notes(linkedToNote: hub.id).map(\.body) == ["Second", "First"])
    }

    @Test func aDeletedNoteComesBackWithItsNoteLinks() throws {
        let hub = try makeNote("Hub")
        let first = try makeNote("First")
        let second = try makeNote("Second")
        try step { try editor.link(noteID: hub.id, toNote: first.id, undoManager: undo) }
        try step { try editor.link(noteID: second.id, toNote: hub.id, undoManager: undo) }
        let before = try repository.library()

        try step { try editor.deleteNote(id: hub.id, undoManager: undo) }
        let after = try repository.library()
        #expect(after.noteIDsByNote.isEmpty)
        #expect(Set(after.notes.map(\.body)) == ["First", "Second"])

        undo.undo()
        #expect(try repository.library() == before)
        undo.redo()
        #expect(try repository.library() == after)
    }

    @Test func anEmptyNoteLinkedToANoteStays() throws {
        let other = try makeNote("Other")
        let empty = try editor.createNote()
        try step { try editor.link(noteID: empty.id, toNote: other.id, undoManager: undo) }
        #expect(try editor.leaveNote(id: empty.id, editedFrom: nil, undoManager: undo) == false)
        #expect(try editor.discardBlankNotes() == 0)
        #expect(try repository.note(id: empty.id) != nil)

        // Without the link it is an empty note like any other.
        try step { try editor.unlink(noteID: empty.id, fromNote: other.id, undoManager: undo) }
        #expect(try editor.discardBlankNotes() == 1)
        #expect(try repository.note(id: empty.id) == nil)
    }

    @Test func createNoteLinkedToANoteIsOneStepAndTakesItsProject() throws {
        let project = try #require(try step { try editor.createProject(name: "Reports", undoManager: undo) })
        let source = try makeNote("Source")
        try step { try editor.setProject(project.id, noteID: source.id, undoManager: undo) }
        let before = try repository.library()

        let created = try #require(try step {
            try editor.createNote(body: "  Follow-up  ", linkedToNote: source.id, undoManager: undo)
        })
        #expect(created.body == "Follow-up")
        #expect(created.projectID == project.id)
        #expect(undo.undoActionName == "createNote")
        #expect(try repository.library().notes(linkedToNote: source.id) == [created])

        undo.undo()
        #expect(try repository.library() == before)

        // An empty text or a missing note creates nothing.
        #expect(try editor.createNote(body: "  ", linkedToNote: source.id, undoManager: undo) == nil)
        #expect(try editor.createNote(body: "Text", linkedToNote: UUID(), undoManager: undo) == nil)
        #expect(try repository.library() == before)
    }
}
