import Core
import Foundation
import Testing
@testable import Storage

/// Plan 010, step 8: the editor actions the agent writes with; each is one undo step.
@MainActor
@Suite struct TaskEditorAgentTests {
    let repository: TaskRepository
    let editor: TaskEditor
    let undo: UndoManager

    init() throws {
        repository = try TaskRepository(AppDatabase.inMemory())
        editor = TaskEditor(repository: repository, actionName: { "\($0)" })
        undo = UndoManager()
        undo.groupsByEvent = false
    }

    func step(_ body: () throws -> Void) rethrows {
        undo.beginUndoGrouping()
        defer { undo.endUndoGrouping() }
        try body()
    }

    @Test func setsATitleAndAddsToNotes() throws {
        let task = try #require(try editor.create(title: "Sample task", undoManager: nil))
        try step { try editor.setTitle("  New title ", id: task.id, undoManager: undo) }
        #expect(try repository.task(id: task.id)?.title == "New title")
        #expect(undo.undoActionName == "editTitle")
        try editor.setTitle("   ", id: task.id, undoManager: undo) // nothing to register
        try step { try editor.appendToNotes("- first", ofTask: task.id, undoManager: undo) }
        try step { try editor.appendToNotes("- second\n", ofTask: task.id, undoManager: undo) }
        #expect(try repository.task(id: task.id)?.notes == "- first\n\n- second")
        undo.undo()
        #expect(try repository.task(id: task.id)?.notes == "- first")
        undo.undo()
        undo.undo()
        #expect(try repository.task(id: task.id) == task)
    }

    @Test func createsANoteAndAddsToIt() throws {
        var note: Note?
        try step { note = try editor.createNote(body: " Sample note\nline ", undoManager: undo) }
        let created = try #require(note)
        #expect(created.body == "Sample note\nline")
        #expect(undo.undoActionName == "createNote")
        try step { try editor.appendToNote("More", id: created.id, undoManager: undo) }
        #expect(try repository.note(id: created.id)?.body == "Sample note\nline\n\nMore")
        #expect(undo.undoActionName == "editNote")
        undo.undo()
        #expect(try repository.note(id: created.id)?.body == "Sample note\nline")
        undo.undo()
        #expect(try repository.note(id: created.id) == nil)
        #expect(try editor.createNote(body: "  ", undoManager: nil) == nil)
    }

    /// Plan 021: notes and a note's text replaced whole, each as one undo step.
    @Test func replacesNotesAndANotesText() throws {
        let task = try #require(try editor.create(title: "Sample task", undoManager: nil))
        try editor.appendToNotes("Old text", ofTask: task.id, undoManager: nil)
        try step { try editor.replaceNotes(" New text\n- point ", ofTask: task.id, undoManager: undo) }
        #expect(try repository.task(id: task.id)?.notes == "New text\n- point")
        #expect(undo.undoActionName == "editNotes")
        try step { try editor.replaceNotes("  ", ofTask: task.id, undoManager: undo) }
        #expect(try repository.task(id: task.id)?.notes == "")
        undo.undo()
        #expect(try repository.task(id: task.id)?.notes == "New text\n- point")
        undo.undo()
        #expect(try repository.task(id: task.id)?.notes == "Old text")

        let note = try #require(try editor.createNote(body: "Sample note\nold line", undoManager: nil))
        try step { try editor.replaceNoteText("Better title\nnew line\n", id: note.id, undoManager: undo) }
        #expect(try repository.note(id: note.id)?.body == "Better title\nnew line")
        #expect(undo.undoActionName == "editNote")
        try editor.replaceNoteText("   ", id: note.id, undoManager: undo) // a note keeps a title
        #expect(try repository.note(id: note.id)?.body == "Better title\nnew line")
        undo.undo()
        #expect(try repository.note(id: note.id)?.body == "Sample note\nold line")
    }
}
