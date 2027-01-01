import Core
import Foundation
import Testing
@testable import Storage

/// Putting a note into a project, taking it out, and what other actions do to it, with
/// undo and redo (plan 012, step 6).
@MainActor
@Suite struct NoteProjectEditorTests {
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

    @discardableResult
    func step<T>(_ body: () throws -> T) rethrows -> T {
        clock.advance()
        undo.beginUndoGrouping()
        defer { undo.endUndoGrouping() }
        return try body()
    }

    func makeProject(_ name: String = "Sample project") throws -> Project {
        try #require(try step { try editor.createProject(name: name, undoManager: undo) })
    }

    func makeNote(_ body: String = "Sample note", projectID: UUID? = nil) throws -> Note {
        let empty = try editor.createNote(projectID: projectID)
        try step {
            try editor.saveNoteDraft(body, id: empty.id)
            try editor.finishNoteEditing(from: empty, undoManager: undo)
        }
        return try #require(try repository.note(id: empty.id))
    }

    func projectID(ofNote id: UUID) throws -> UUID? {
        try repository.note(id: id)?.projectID
    }

    /// Runs `action` as one step; undo restores the library from before, redo the one after.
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

    // MARK: - Setting the project

    @Test func setChangeAndRemoveTheProject() throws {
        let home = try makeProject("Home")
        let office = try makeProject("Office")
        let note = try makeNote()

        try expectUndoRedo("changeProject") { try editor.setProject(home.id, noteID: note.id, undoManager: undo) }
        #expect(try projectID(ofNote: note.id) == home.id)
        try expectUndoRedo("changeProject") { try editor.setProject(office.id, noteID: note.id, undoManager: undo) }
        #expect(try projectID(ofNote: note.id) == office.id)
        try expectUndoRedo("changeProject") { try editor.setProject(nil, noteID: note.id, undoManager: undo) }
        #expect(try projectID(ofNote: note.id) == nil)
    }

    @Test func theProjectDoesNotMoveTheNotesDate() throws {
        let project = try makeProject()
        let note = try makeNote()
        try step { try editor.setProject(project.id, noteID: note.id, undoManager: undo) }
        let moved = try #require(try repository.note(id: note.id))
        #expect(moved.updatedAt == note.updatedAt)
        #expect(moved.body == note.body)
    }

    @Test func theSameProjectOrAMissingOneChangesNothing() throws {
        let project = try makeProject()
        let note = try makeNote(projectID: project.id)
        let before = try repository.library()
        let name = undo.undoActionName

        try editor.setProject(project.id, noteID: note.id, undoManager: undo)
        try editor.setProject(UUID(), noteID: note.id, undoManager: undo)
        try editor.setProject(named: "sample PROJECT", noteID: note.id, undoManager: undo)
        try editor.setProject(named: "   ", noteID: note.id, undoManager: undo)
        try editor.setProject(project.id, noteID: UUID(), undoManager: undo)

        #expect(try repository.library() == before)
        #expect(undo.undoActionName == name)
    }

    @Test func byNameMakesTheProjectInTheSameStep() throws {
        let note = try makeNote()
        let after = try expectUndoRedo("changeProject") {
            try editor.setProject(named: "New sample project", noteID: note.id, undoManager: undo)
        }
        let project = try #require(after.projects.first { $0.name == "New sample project" })
        #expect(after.note(id: note.id)?.projectID == project.id)
        // One undo took away both the project and the note's place in it.
        undo.undo()
        #expect(try repository.library().projects.isEmpty)
        #expect(try projectID(ofNote: note.id) == nil)
    }

    @Test func byNameUsesAnExistingProject() throws {
        let project = try makeProject("Home")
        let note = try makeNote()
        try step { try editor.setProject(named: "home", noteID: note.id, undoManager: undo) }
        #expect(try projectID(ofNote: note.id) == project.id)
        #expect(try repository.library().projects == [project])
    }

    // MARK: - New notes

    @Test func aNewNoteInAProjectsView() throws {
        let project = try makeProject()
        let note = try editor.createNote(projectID: project.id)
        #expect(note.projectID == project.id)
        #expect(try projectID(ofNote: note.id) == project.id)
        #expect(try editor.createNote(projectID: UUID()).projectID == nil)
    }

    @Test func aNoteCreatedFromATaskGetsTheTasksProject() throws {
        let project = try makeProject()
        let inProject = try #require(try step { try editor.create(title: "In a project", projectID: project.id, undoManager: undo) })
        let loose = try #require(try step { try editor.create(title: "Without a project", undoManager: undo) })

        let first = try #require(try step { try editor.createNote(body: "First", linkedToTask: inProject.id, undoManager: undo) })
        let second = try #require(try step { try editor.createNote(body: "Second", linkedToTask: loose.id, undoManager: undo) })
        #expect(first.projectID == project.id)
        #expect(try projectID(ofNote: first.id) == project.id)
        #expect(second.projectID == nil)
    }

    @Test func linkingAndMovingTheTaskLeaveTheNotesProjectAlone() throws {
        let home = try makeProject("Home")
        let office = try makeProject("Office")
        let task = try #require(try step { try editor.create(title: "Sample task", projectID: home.id, undoManager: undo) })
        let note = try makeNote()

        try step { try editor.link(taskID: task.id, noteID: note.id, undoManager: undo) }
        #expect(try projectID(ofNote: note.id) == nil)
        try step { try editor.setProject(office.id, noteID: note.id, undoManager: undo) }
        try step { try editor.setProject(home.id, id: task.id, undoManager: undo) }
        try step { try editor.setProject(nil, id: task.id, undoManager: undo) }
        #expect(try projectID(ofNote: note.id) == office.id)
    }

    // MARK: - Deleting the project

    @Test func deletingAProjectKeepsItsTasksAndNotesWithoutIt() throws {
        let project = try makeProject()
        let task = try #require(try step { try editor.create(title: "Sample task", projectID: project.id, undoManager: undo) })
        let first = try makeNote("First", projectID: project.id)
        let second = try makeNote("Second", projectID: project.id)
        let other = try makeNote("Elsewhere")

        let after = try expectUndoRedo("deleteProject") { try editor.deleteProject(id: project.id, undoManager: undo) }
        #expect(after.projects.isEmpty)
        #expect(after.task(id: task.id)?.projectID == nil)
        #expect(after.note(id: first.id)?.projectID == nil)
        #expect(after.note(id: second.id)?.projectID == nil)
        #expect(after.note(id: other.id) == other)
        // One undo brings the project back with its task and both notes in it.
        undo.undo()
        let back = try repository.library()
        let backInProject = Set(back.notes(inProject: project.id).map(\.id))
        #expect(backInProject == [first.id, second.id])
        #expect(back.task(id: task.id)?.projectID == project.id)
    }

    // MARK: - Empty notes (T4)

    @Test func anEmptyNoteInAProjectIsStillRemovedWhenLeft() throws {
        let project = try makeProject()
        let note = try editor.createNote(projectID: project.id)
        #expect(try editor.leaveNote(id: note.id, editedFrom: note, undoManager: undo))
        #expect(try repository.note(id: note.id) == nil)
    }

    @Test func leftoverEmptyNotesInAProjectAreDiscarded() throws {
        let project = try makeProject()
        _ = try editor.createNote(projectID: project.id)
        let kept = try makeNote("Kept", projectID: project.id)
        #expect(try editor.discardBlankNotes() == 1)
        #expect(try repository.library().notes.map(\.id) == [kept.id])
    }

    // MARK: - Typing while the project changes

    /// A project set from the menu while the text view still has the note keeps its place
    /// when the typing ends, and is its own undo step.
    @Test func endingTheTypingKeepsAProjectSetMeanwhile() throws {
        let project = try makeProject()
        let note = try makeNote("First text")
        clock.advance()
        try editor.saveNoteDraft("First text, more", id: note.id)
        try step { try editor.setProject(project.id, noteID: note.id, undoManager: undo) }
        try step { try editor.finishNoteEditing(from: note, undoManager: undo) }
        #expect(try projectID(ofNote: note.id) == project.id)

        undo.undo()
        let afterUndo = try #require(try repository.note(id: note.id))
        #expect(afterUndo.body == "First text")
        #expect(afterUndo.projectID == project.id)
    }

    @Test func typedAndTakenBackKeepsAProjectSetMeanwhile() throws {
        let project = try makeProject()
        let note = try makeNote("First text")
        clock.advance()
        try editor.saveNoteDraft("First text, more", id: note.id)
        try step { try editor.setProject(project.id, noteID: note.id, undoManager: undo) }
        try editor.saveNoteDraft("First text", id: note.id)

        #expect(try !editor.leaveNote(id: note.id, editedFrom: note, undoManager: undo))
        let left = try #require(try repository.note(id: note.id))
        #expect(left.projectID == project.id)
        #expect(left.updatedAt == note.updatedAt)
    }

    // MARK: - Agent answers

    @Test func insideAnAnswerTheNotesProjectIsPartOfTheOneStep() throws {
        let note = try makeNote()
        let before = try repository.library()
        let batch = UndoBatch()
        try editor.setProject(named: "Agent project", noteID: note.id, undoManager: batch.recorder)
        let task = try #require(try editor.create(title: "Agent task", undoManager: batch.recorder))
        try editor.createNote(body: "Agent note", linkedToTask: task.id, undoManager: batch.recorder)
        let after = try repository.library()
        #expect(after.note(id: note.id)?.projectID != nil)

        step { batch.register(on: undo, actionName: "agent") }
        undo.undo()
        #expect(try repository.library() == before)
        undo.redo()
        #expect(try repository.library() == after)
    }
}
