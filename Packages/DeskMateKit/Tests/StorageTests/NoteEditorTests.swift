import Core
import Foundation
import Testing
@testable import Storage

/// "Do → undo → redo" for every note, note tag and link action, and the empty-note rule
/// (plan 005, step 4).
@MainActor
@Suite struct NoteEditorTests {
    let repository: TaskRepository
    let editor: TaskEditor
    let undo: UndoManager
    let clock: TaskEditorTests.TestClock

    init() throws {
        repository = try TaskRepository(AppDatabase.inMemory())
        let clock = TaskEditorTests.TestClock()
        self.clock = clock
        editor = TaskEditor(repository: repository, now: { clock.now }, actionName: { "\($0)" })
        undo = UndoManager()
        undo.groupsByEvent = false
    }

    /// Runs `body` as one undoable user action. Actions that must register nothing are
    /// called without it: an undo group, even an empty one, counts as a step.
    @discardableResult
    func step<T>(_ body: () throws -> T) rethrows -> T {
        clock.advance()
        undo.beginUndoGrouping()
        defer { undo.endUndoGrouping() }
        return try body()
    }

    func makeTask(_ title: String = "Sample task") throws -> TaskItem {
        try #require(try step { try editor.create(title: title, undoManager: undo) })
    }

    /// A note with text, written the way the app does: created empty, typed in, finished.
    func makeNote(_ body: String = "# Meeting notes\nBudget split agreed") throws -> Note {
        let empty = try editor.createNote()
        try step {
            try editor.saveNoteDraft(body, id: empty.id)
            try editor.finishNoteEditing(from: empty, undoManager: undo)
        }
        return try #require(try repository.note(id: empty.id))
    }

    /// Types `body` into a note and ends the typing as one step.
    func type(_ body: String, into note: Note) throws {
        try step {
            try editor.saveNoteDraft(body, id: note.id)
            try editor.finishNoteEditing(from: note, undoManager: undo)
        }
    }

    /// Runs `action` as one step, then checks that undo restores the library from before
    /// and redo the one from after, under the expected action name.
    @discardableResult
    func expectUndoRedo(_ name: String, _ action: () throws -> Void) throws -> TaskLibrary {
        let before = try repository.library()
        try step(action)
        let after = try repository.library()
        #expect(after != before)
        #expect(undo.undoActionName == name)
        undo.undo()
        #expect(try repository.library() == before)
        undo.redo()
        #expect(try repository.library() == after)
        return after
    }

    // MARK: - Creating and typing

    @Test func newNoteIsEmptyAndNotAnUndoStepYet() throws {
        let note = try editor.createNote()
        #expect(note.isBlank)
        #expect(try repository.library().notes == [note])
        #expect(!undo.canUndo)
    }

    @Test func firstTextOfANewNoteIsTheNewNoteStep() throws {
        let empty = try editor.createNote()
        try step {
            try editor.saveNoteDraft("# Plan\nfirst line", id: empty.id)
            try editor.finishNoteEditing(from: empty, undoManager: undo)
        }
        let written = try repository.library()
        #expect(written.notes.map(\.body) == ["# Plan\nfirst line"])
        #expect(undo.undoActionName == "createNote")
        // Undo removes the note altogether, so no empty note is left behind.
        undo.undo()
        #expect(try repository.library() == .empty)
        undo.redo()
        #expect(try repository.library() == written)
        #expect(written.notes.map(\.title) == ["Plan"])
    }

    @Test func typingIsSavedWithoutUndoAndFinishedAsOneStep() throws {
        let note = try makeNote("First text")
        clock.advance()
        try editor.saveNoteDraft("First text, m", id: note.id)
        try editor.saveNoteDraft("First text, more", id: note.id)
        #expect(undo.undoActionName == "createNote", "drafts add no undo step")
        #expect(try repository.note(id: note.id)?.body == "First text, more")

        try step { try editor.finishNoteEditing(from: note, undoManager: undo) }
        #expect(undo.undoActionName == "editNote")
        undo.undo()
        #expect(try repository.note(id: note.id) == note)
        undo.redo()
        #expect(try repository.note(id: note.id)?.body == "First text, more")
    }

    @Test func finishingWithoutAChangeAddsNoStep() throws {
        let note = try makeNote()
        try editor.finishNoteEditing(from: note, undoManager: undo)
        #expect(undo.undoActionName == "createNote")
        try editor.saveNoteDraft(note.body, id: note.id)
        #expect(try repository.note(id: note.id) == note)
    }

    // Plan 006, T15: text typed and taken back is not an undo step.

    @Test func textTypedAndTakenBackAddsNoStepAndKeepsTheNotesPlace() throws {
        let first = try makeNote("First note")
        let second = try makeNote("Second note")
        #expect(try repository.library().sortedNotes.map(\.id) == [second.id, first.id])
        clock.advance()
        try editor.saveNoteDraft("First note, more", id: first.id)
        clock.advance()
        try editor.saveNoteDraft("First note", id: first.id)
        #expect(try repository.library().sortedNotes.map(\.id) == [first.id, second.id])
        // Outside an undo group: registering anything here would raise an exception.
        try editor.finishNoteEditing(from: first, undoManager: undo)
        #expect(try repository.note(id: first.id) == first)
        #expect(try repository.library().sortedNotes.map(\.id) == [second.id, first.id])
        #expect(undo.undoActionName == "createNote")
    }

    @Test func leavingANoteWhoseTextWasTakenBackAddsNoStep() throws {
        let note = try makeNote("Kept text")
        clock.advance()
        try editor.saveNoteDraft("Kept text and more", id: note.id)
        clock.advance()
        try editor.saveNoteDraft("Kept text", id: note.id)
        #expect(try editor.leaveNote(id: note.id, editedFrom: note, undoManager: undo) == false)
        #expect(try repository.note(id: note.id) == note)
        #expect(undo.undoActionName == "createNote")
    }

    @Test func newNoteTypedInAndEmptiedAgainGoesSilently() throws {
        let note = try editor.createNote()
        clock.advance()
        try editor.saveNoteDraft("a", id: note.id)
        clock.advance()
        try editor.saveNoteDraft("", id: note.id)
        #expect(try editor.leaveNote(id: note.id, editedFrom: note, undoManager: undo))
        #expect(try repository.note(id: note.id) == nil)
        #expect(!undo.canUndo)
    }

    @Test func onlyTextChangesMoveTheDate() throws {
        let note = try makeNote()
        let task = try makeTask()
        try step { try editor.addTag(named: "meeting", toNote: note.id, undoManager: undo) }
        try step { try editor.link(taskID: task.id, noteID: note.id, undoManager: undo) }
        #expect(try repository.note(id: note.id)?.updatedAt == note.updatedAt)

        try type("Changed", into: note)
        let changed = try #require(try repository.note(id: note.id))
        #expect(changed.updatedAt > note.updatedAt)
        #expect(changed.createdAt == note.createdAt)
    }

    // MARK: - Deleting

    @Test func deleteNoteComesBackWithItsTagsAndLinks() throws {
        let note = try makeNote()
        let task = try makeTask()
        try step { try editor.addTag(named: "meeting", toNote: note.id, undoManager: undo) }
        try step { try editor.link(taskID: task.id, noteID: note.id, undoManager: undo) }

        let after = try expectUndoRedo("deleteNote") {
            try editor.deleteNote(id: note.id, undoManager: undo)
        }
        #expect(after.notes.isEmpty)
        #expect(after.tags.isEmpty, "the tag was only on this note")
        #expect(after.noteIDsByTask.isEmpty)
        #expect(after.tasks.map(\.id) == [task.id])

        undo.undo()
        let restored = try repository.library()
        #expect(restored.notes == [note])
        #expect(restored.tags.map(\.name) == ["meeting"])
        #expect(restored.tagIDsByNote[note.id]?.count == 1)
        #expect(restored.noteIDsByTask == [task.id: [note.id]])
    }

    @Test func deletingAMissingNoteDoesNothing() throws {
        try editor.deleteNote(id: UUID(), undoManager: undo)
        #expect(!undo.canUndo)
    }

    // MARK: - Tags

    @Test func addTagToNoteCreatesOrReusesTheTag() throws {
        let note = try makeNote()
        let task = try makeTask()
        let onTask = try #require(try step { try editor.addTag(named: "Zəng", toTask: task.id, undoManager: undo) })

        var onNote: Tag?
        let after = try expectUndoRedo("addTag") {
            onNote = try editor.addTag(named: " #zeng ", toNote: note.id, undoManager: undo)
        }
        #expect(onNote == onTask, "the folded name finds the task's tag")
        #expect(after.tags == [onTask])
        #expect(after.tagIDsByNote == [note.id: [onTask.id]])

        try expectUndoRedo("addTag") {
            _ = try editor.addTag(named: "ideya", toNote: note.id, undoManager: undo)
        }
        #expect(try repository.library().tags.map(\.name).sorted() == ["Zəng", "ideya"])

        // Adding it again changes nothing.
        try editor.addTag(id: onTask.id, toNote: note.id, undoManager: undo)
        #expect(undo.undoActionName == "addTag")
        #expect(try repository.tagIDs(ofNote: note.id).count == 2)
    }

    @Test func tagLivesWhileATaskOrANoteHasIt() throws {
        let note = try makeNote()
        let task = try makeTask()
        let tag = try #require(try step { try editor.addTag(named: "meeting", toTask: task.id, undoManager: undo) })
        try step { try editor.addTag(id: tag.id, toNote: note.id, undoManager: undo) }

        // Off the task: the note still has it.
        let offTask = try expectUndoRedo("removeTag") {
            try editor.removeTag(id: tag.id, fromTask: task.id, undoManager: undo)
        }
        #expect(offTask.tags == [tag])
        #expect(offTask.tagIDsByNote == [note.id: [tag.id]])

        // Off the note too: nothing uses it, so it goes in the same step and comes back with undo.
        let offNote = try expectUndoRedo("removeTag") {
            try editor.removeTag(id: tag.id, fromNote: note.id, undoManager: undo)
        }
        #expect(offNote.tags.isEmpty)
        undo.undo()
        #expect(try repository.library().tags == [tag])
        #expect(try repository.tagIDs(ofNote: note.id) == [tag.id])
    }

    @Test func tagStaysOnTheTaskWhenItLeavesTheNote() throws {
        let note = try makeNote()
        let task = try makeTask()
        let tag = try #require(try step { try editor.addTag(named: "meeting", toNote: note.id, undoManager: undo) })
        try step { try editor.addTag(id: tag.id, toTask: task.id, undoManager: undo) }

        let after = try expectUndoRedo("removeTag") {
            try editor.removeTag(id: tag.id, fromNote: note.id, undoManager: undo)
        }
        #expect(after.tags == [tag])
        #expect(after.tagIDsByTask == [task.id: [tag.id]])
        #expect(after.tagIDsByNote.isEmpty)
    }

    @Test func deletingTheTaskKeepsATagTheNoteStillHas() throws {
        let note = try makeNote()
        let task = try makeTask()
        let tag = try #require(try step { try editor.addTag(named: "meeting", toTask: task.id, undoManager: undo) })
        try step { try editor.addTag(id: tag.id, toNote: note.id, undoManager: undo) }

        let withoutTask = try expectUndoRedo("delete") { try editor.delete(id: task.id, undoManager: undo) }
        #expect(withoutTask.tags == [tag])

        let withoutNote = try expectUndoRedo("deleteNote") { try editor.deleteNote(id: note.id, undoManager: undo) }
        #expect(withoutNote.tags.isEmpty)
    }

    @Test func deleteTagTakesItOffNotesToo() throws {
        let note = try makeNote()
        let task = try makeTask()
        let tag = try #require(try step { try editor.addTag(named: "meeting", toTask: task.id, undoManager: undo) })
        try step { try editor.addTag(id: tag.id, toNote: note.id, undoManager: undo) }

        let after = try expectUndoRedo("deleteTag") { try editor.deleteTag(id: tag.id, undoManager: undo) }
        #expect(after.tags.isEmpty)
        #expect(after.tagIDsByTask.isEmpty)
        #expect(after.tagIDsByNote.isEmpty)
        #expect(after.notes == [note])
        undo.undo()
        #expect(try repository.library().tagIDsByNote == [note.id: [tag.id]])
        #expect(try repository.library().tagIDsByTask == [task.id: [tag.id]])
    }

    @Test func renamingATagRenamesItForNotes() throws {
        let note = try makeNote()
        let tag = try #require(try step { try editor.addTag(named: "meeting", toNote: note.id, undoManager: undo) })
        try expectUndoRedo("renameTag") { try editor.renameTag(id: tag.id, to: "görüş", undoManager: undo) }
        let library = try repository.library()
        #expect(library.tags(ofNote: note.id, locale: Locale(identifier: "az")).map(\.name) == ["görüş"])
    }

    // MARK: - Links

    @Test func linkAndUnlinkAreSeenFromBothSides() throws {
        let note = try makeNote()
        let task = try makeTask()
        let linked = try expectUndoRedo("addLink") {
            try editor.link(taskID: task.id, noteID: note.id, undoManager: undo)
        }
        #expect(linked.notes(ofTask: task.id) == [note])
        #expect(linked.tasks(ofNote: note.id).map(\.id) == [task.id])

        // Linking again, or with something that is gone, changes nothing.
        try editor.link(taskID: task.id, noteID: note.id, undoManager: undo)
        try editor.link(taskID: UUID(), noteID: note.id, undoManager: undo)
        try editor.link(taskID: task.id, noteID: UUID(), undoManager: undo)
        #expect(undo.undoActionName == "addLink")
        #expect(try repository.library() == linked)

        let unlinked = try expectUndoRedo("removeLink") {
            try editor.unlink(taskID: task.id, noteID: note.id, undoManager: undo)
        }
        #expect(unlinked.noteIDsByTask.isEmpty)
        #expect(unlinked.notes == [note])
        #expect(unlinked.tasks.map(\.id) == [task.id])
        try editor.unlink(taskID: task.id, noteID: note.id, undoManager: undo)
        #expect(undo.undoActionName == "removeLink")
    }

    @Test func aNoteCanHaveSeveralTasksAndATaskSeveralNotes() throws {
        let minutes = try makeNote("Minutes")
        let draft = try makeNote("Draft")
        let first = try makeTask("First")
        let second = try makeTask("Second")
        try step { try editor.link(taskID: first.id, noteID: minutes.id, undoManager: undo) }
        try step { try editor.link(taskID: first.id, noteID: draft.id, undoManager: undo) }
        try step { try editor.link(taskID: second.id, noteID: minutes.id, undoManager: undo) }
        let library = try repository.library()
        #expect(Set(library.notes(ofTask: first.id).map(\.id)) == [minutes.id, draft.id])
        #expect(library.tasks(ofNote: minutes.id).map(\.title) == ["First", "Second"])
    }

    @Test func createNoteLinkedToATaskIsOneStep() throws {
        let task = try makeTask()
        var note: Note?
        let after = try expectUndoRedo("createNote") {
            note = try editor.createNote(body: "  Call summary \n", linkedToTask: task.id, undoManager: undo)
        }
        let created = try #require(note)
        #expect(created.body == "Call summary")
        #expect(after.notes == [created])
        #expect(after.noteIDsByTask == [task.id: [created.id]])

        #expect(try editor.createNote(body: "  \n", linkedToTask: task.id, undoManager: undo) == nil)
        #expect(try editor.createNote(body: "Text", linkedToTask: UUID(), undoManager: undo) == nil)
        #expect(try repository.library() == after)
    }

    @Test func deletedTaskComesBackWithItsLinks() throws {
        let note = try makeNote()
        let task = try makeTask()
        try step { try editor.link(taskID: task.id, noteID: note.id, undoManager: undo) }

        let after = try expectUndoRedo("delete") { try editor.delete(id: task.id, undoManager: undo) }
        #expect(after.tasks.isEmpty)
        #expect(after.noteIDsByTask.isEmpty)
        #expect(after.notes == [note], "the note stays")
        undo.undo()
        #expect(try repository.library().noteIDsByTask == [task.id: [note.id]])
    }

    // MARK: - The empty-note rule

    @Test func newNoteLeftEmptyGoesSilently() throws {
        let note = try editor.createNote()
        #expect(try editor.leaveNote(id: note.id, editedFrom: note, undoManager: undo))
        #expect(try repository.library().notes.isEmpty)
        #expect(!undo.canUndo, "nothing to undo: it never had text")
    }

    @Test func newNoteWithOnlySpacesGoesSilentlyToo() throws {
        let note = try editor.createNote()
        clock.advance()
        try editor.saveNoteDraft("  \n ", id: note.id)
        #expect(try editor.leaveNote(id: note.id, editedFrom: note, undoManager: undo))
        #expect(try repository.library().notes.isEmpty)
        #expect(!undo.canUndo)

        // The same when the text view lost focus before the note was left.
        let second = try editor.createNote()
        clock.advance()
        try editor.saveNoteDraft(" ", id: second.id)
        try editor.finishNoteEditing(from: second, undoManager: undo)
        #expect(try editor.leaveNote(id: second.id, editedFrom: nil, undoManager: undo))
        #expect(!undo.canUndo)
    }

    @Test func leavingANoteWithTextKeepsItAndFinishesTheTyping() throws {
        let note = try makeNote("Text")
        clock.advance()
        try editor.saveNoteDraft("Text and more", id: note.id)
        #expect(try step { try editor.leaveNote(id: note.id, editedFrom: note, undoManager: undo) } == false)
        #expect(undo.undoActionName == "editNote")
        undo.undo()
        #expect(try repository.note(id: note.id) == note)
    }

    @Test func emptiedNoteIsDeletedAndOneUndoBringsBackItsText() throws {
        let note = try makeNote("# Budget\nnumbers")
        clock.advance()
        try editor.saveNoteDraft("", id: note.id)
        #expect(try step { try editor.leaveNote(id: note.id, editedFrom: note, undoManager: undo) })
        #expect(try repository.library().notes.isEmpty)
        #expect(undo.undoActionName == "deleteNote")

        undo.undo()
        #expect(try repository.library().notes == [note], "back with the text it had")
        undo.redo()
        #expect(try repository.library().notes.isEmpty)
    }

    @Test func noteEmptiedEarlierIsDeletedAsAnUndoableStep() throws {
        let note = try makeNote("Text")
        // Emptied, then the text view lost focus (its own step), then the note was left.
        try type("", into: note)
        #expect(try step { try editor.leaveNote(id: note.id, editedFrom: nil, undoManager: undo) })
        #expect(try repository.library().notes.isEmpty)
        undo.undo()
        #expect(try repository.library().notes.map(\.body) == [""])
        undo.undo()
        #expect(try repository.library().notes == [note])
    }

    @Test func emptyNoteWithATagOrALinkStays() throws {
        let tagged = try editor.createNote()
        try step { try editor.addTag(named: "ideya", toNote: tagged.id, undoManager: undo) }
        #expect(try editor.leaveNote(id: tagged.id, editedFrom: tagged, undoManager: undo) == false)

        let task = try makeTask()
        let linked = try editor.createNote()
        try step { try editor.link(taskID: task.id, noteID: linked.id, undoManager: undo) }
        #expect(try editor.leaveNote(id: linked.id, editedFrom: nil, undoManager: undo) == false)

        #expect(Set(try repository.library().notes.map(\.id)) == [tagged.id, linked.id])
    }

    @Test func firstTextOfATaggedEmptyNoteIsAnEditStep() throws {
        let note = try editor.createNote()
        try step { try editor.addTag(named: "ideya", toNote: note.id, undoManager: undo) }
        try type("Now with text", into: note)
        #expect(undo.undoActionName == "editNote")
        undo.undo()
        // The note and its tag are still there; only the text went back.
        #expect(try repository.library().notes.map(\.body) == [""])
        #expect(try repository.tagIDs(ofNote: note.id).count == 1)
    }

    @Test func leavingAMissingNoteDoesNothing() throws {
        #expect(try editor.leaveNote(id: UUID(), editedFrom: nil, undoManager: undo) == false)
        #expect(!undo.canUndo)
    }

    @Test func blankNotesLeftBehindAreDiscardedAtLaunch() throws {
        let kept = try makeNote("Text")
        let task = try makeTask()
        let blank = try editor.createNote()
        let blankTagged = try editor.createNote()
        try step { try editor.addTag(named: "ideya", toNote: blankTagged.id, undoManager: undo) }
        let blankLinked = try editor.createNote()
        try step { try editor.link(taskID: task.id, noteID: blankLinked.id, undoManager: undo) }
        let spaces = try editor.createNote()
        try editor.saveNoteDraft(" \n\t", id: spaces.id)

        #expect(try editor.discardBlankNotes() == 2)
        #expect(Set(try repository.library().notes.map(\.id)) == [kept.id, blankTagged.id, blankLinked.id])
        #expect(!Set(try repository.library().notes.map(\.id)).contains(blank.id))
        #expect(try editor.discardBlankNotes() == 0)
    }
}
