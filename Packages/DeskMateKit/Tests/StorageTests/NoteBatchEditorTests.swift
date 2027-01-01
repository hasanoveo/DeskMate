import Core
import Foundation
import Testing
@testable import Storage

/// Deleting, moving and tagging several notes at once: one undo step each (plan 024, step 2).
@MainActor
@Suite struct NoteBatchEditorTests {
    let base: NoteProjectEditorTests

    init() throws {
        base = try NoteProjectEditorTests()
    }

    var editor: TaskEditor { base.editor }
    var repository: TaskRepository { base.repository }
    var undo: UndoManager { base.undo }

    // MARK: - Deleting

    @Test func deletingSeveralNotesIsOneStepThatBringsEverythingBack() throws {
        let project = try base.makeProject()
        let first = try base.makeNote("First", projectID: project.id)
        let second = try base.makeNote("Second")
        let kept = try base.makeNote("Kept")
        let task = try #require(try base.step { try editor.create(title: "Sample task", undoManager: undo) })
        let shared = try #require(try base.step { try editor.addTag(named: "shared", toNote: first.id, undoManager: undo) })
        try base.step { try editor.addTag(id: shared.id, toNote: second.id, undoManager: undo) }
        let keptTag = try #require(try base.step { try editor.addTag(named: "kept", toNote: first.id, undoManager: undo) })
        try base.step { try editor.addTag(id: keptTag.id, toTask: task.id, undoManager: undo) }
        try base.step { try editor.link(taskID: task.id, noteID: first.id, undoManager: undo) }
        // Linked to each other and to a note that stays.
        try base.step { try editor.link(noteID: first.id, toNote: second.id, undoManager: undo) }
        try base.step { try editor.link(noteID: second.id, toNote: kept.id, undoManager: undo) }

        let after = try base.expectUndoRedo("deleteNotes") {
            try editor.deleteNotes(ids: [first.id, second.id], undoManager: undo)
        }
        #expect(after.notes.map(\.id) == [kept.id])
        // A tag left on nothing goes; one still on a task stays.
        #expect(after.tags.map(\.id) == [keptTag.id])
        #expect(after.noteIDs(linkedToNote: kept.id).isEmpty)
        #expect(after.noteIDsByTask[task.id, default: []].isEmpty)
        // The project stays.
        #expect(after.projects == [project])
    }

    @Test func oneNoteIsTheSingleDelete() throws {
        let note = try base.makeNote()
        try base.expectUndoRedo("deleteNote") {
            try editor.deleteNotes(ids: [note.id, note.id, UUID()], undoManager: undo)
        }
    }

    @Test func noNotesChangeNothing() throws {
        _ = try base.makeNote()
        let before = try repository.library()
        let name = undo.undoActionName
        try editor.deleteNotes(ids: [], undoManager: undo)
        try editor.deleteNotes(ids: [UUID(), UUID()], undoManager: undo)
        #expect(try repository.library() == before)
        #expect(undo.undoActionName == name)
    }

    // MARK: - Project

    @Test func movingSeveralNotesIsOneStep() throws {
        let home = try base.makeProject("Home")
        let office = try base.makeProject("Office")
        let first = try base.makeNote("First")
        let second = try base.makeNote("Second", projectID: office.id)
        let already = try base.makeNote("Already", projectID: home.id)

        let after = try base.expectUndoRedo("changeProject") {
            try editor.setProject(home.id, noteIDs: [first.id, second.id, already.id], undoManager: undo)
        }
        #expect(Set(after.notes(inProject: home.id).map(\.id)) == [first.id, second.id, already.id])
        // The notes keep their dates.
        #expect(after.note(id: first.id)?.updatedAt == first.updatedAt)

        try base.expectUndoRedo("changeProject") {
            try editor.setProject(nil, noteIDs: [first.id, second.id], undoManager: undo)
        }
        #expect(try base.projectID(ofNote: first.id) == nil)
        #expect(try base.projectID(ofNote: already.id) == home.id)
    }

    @Test func movingByNameMakesTheProjectInTheSameStep() throws {
        let first = try base.makeNote("First")
        let second = try base.makeNote("Second")
        let after = try base.expectUndoRedo("changeProject") {
            try editor.setProject(named: "New sample project", noteIDs: [first.id, second.id], undoManager: undo)
        }
        let project = try #require(after.projects.first)
        #expect(Set(after.notes(inProject: project.id).map(\.id)) == [first.id, second.id])
    }

    @Test func movingWhereTheyAreOrToAMissingProjectChangesNothing() throws {
        let project = try base.makeProject()
        let first = try base.makeNote("First", projectID: project.id)
        let second = try base.makeNote("Second")
        let before = try repository.library()
        let name = undo.undoActionName

        try editor.setProject(project.id, noteIDs: [first.id], undoManager: undo)
        try editor.setProject(UUID(), noteIDs: [first.id, second.id], undoManager: undo)
        try editor.setProject(nil, noteIDs: [second.id, UUID()], undoManager: undo)
        try editor.setProject(named: "  ", noteIDs: [second.id], undoManager: undo)

        #expect(try repository.library() == before)
        #expect(undo.undoActionName == name)
    }

    // MARK: - Tag

    @Test func taggingSeveralNotesIsOneStep() throws {
        let first = try base.makeNote("First")
        let second = try base.makeNote("Second")
        let tag = try #require(try base.step { try editor.addTag(named: "sample", toNote: second.id, undoManager: undo) })

        let after = try base.expectUndoRedo("addTag") {
            try editor.addTag(id: tag.id, toNotes: [first.id, second.id, UUID()], undoManager: undo)
        }
        #expect(Set(after.notes(withTag: tag.id).map(\.id)) == [first.id, second.id])

        // All tagged already, or a missing tag: nothing.
        let name = undo.undoActionName
        try editor.addTag(id: tag.id, toNotes: [first.id, second.id], undoManager: undo)
        try editor.addTag(id: UUID(), toNotes: [first.id], undoManager: undo)
        #expect(try repository.library() == after)
        #expect(undo.undoActionName == name)
    }
}
