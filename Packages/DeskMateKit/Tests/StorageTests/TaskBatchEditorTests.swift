import Core
import Foundation
import Testing
@testable import Storage

/// Several tasks — and tasks with notes — changed at once: one undo step each (plan 031, step A1).
@MainActor
@Suite struct TaskBatchEditorTests {
    let base: NoteProjectEditorTests

    init() throws {
        base = try NoteProjectEditorTests()
    }

    var editor: TaskEditor { base.editor }
    var repository: TaskRepository { base.repository }
    var undo: UndoManager { base.undo }

    func makeTask(_ title: String = "Sample task") throws -> TaskItem {
        try #require(try base.step { try editor.create(title: title, undoManager: undo) })
    }

    /// Runs `body` and expects that nothing changed and no undo step was made.
    func expectNothing(_ body: () throws -> Void) throws {
        let before = try repository.library()
        let name = undo.undoActionName
        try body()
        #expect(try repository.library() == before)
        #expect(undo.undoActionName == name)
    }

    // MARK: - Deleting

    @Test func deletingSeveralTasksIsOneStepThatBringsEverythingBack() throws {
        let first = try makeTask("First")
        let second = try makeTask("Second")
        let kept = try makeTask("Kept")
        let note = try base.makeNote()
        try base.step { _ = try editor.addSubtask(title: "Sample subtask", toTask: first.id, undoManager: undo) }
        let only = try #require(try base.step { try editor.addTag(named: "only", toTask: first.id, undoManager: undo) })
        try base.step { try editor.addTag(id: only.id, toTask: second.id, undoManager: undo) }
        let shared = try #require(try base.step { try editor.addTag(named: "shared", toTask: second.id, undoManager: undo) })
        try base.step { try editor.addTag(id: shared.id, toTask: kept.id, undoManager: undo) }
        try base.step { try editor.link(taskID: first.id, noteID: note.id, undoManager: undo) }
        try base.step { _ = try editor.addPerson(named: "Sample Person", toTask: first.id, undoManager: undo) }

        let after = try base.expectUndoRedo("deleteTasks") {
            try editor.deleteItems(taskIDs: [first.id, second.id, UUID()], noteIDs: [], undoManager: undo)
        }
        #expect(after.tasks.map(\.id) == [kept.id])
        // A tag left on nothing goes; one still on a task stays. The note and the person stay.
        #expect(after.tags.map(\.id) == [shared.id])
        #expect(after.notes.map(\.id) == [note.id])
        #expect(after.people.count == 1)
        #expect(after.subtasksByTask.isEmpty)
    }

    @Test func deletingTasksAndNotesTogetherRemovesTheirLinkOnce() throws {
        let task = try makeTask()
        let other = try makeTask("Other")
        let note = try base.makeNote()
        let kept = try base.makeNote("Kept")
        try base.step { try editor.link(taskID: task.id, noteID: note.id, undoManager: undo) }
        try base.step { try editor.link(taskID: other.id, noteID: note.id, undoManager: undo) }
        try base.step { try editor.link(noteID: note.id, toNote: kept.id, undoManager: undo) }
        let tag = try #require(try base.step { try editor.addTag(named: "sample", toTask: task.id, undoManager: undo) })
        try base.step { try editor.addTag(id: tag.id, toNote: note.id, undoManager: undo) }

        let after = try base.expectUndoRedo("deleteItems") {
            try editor.deleteItems(taskIDs: [task.id], noteIDs: [note.id], undoManager: undo)
        }
        #expect(after.tasks.map(\.id) == [other.id])
        #expect(after.notes.map(\.id) == [kept.id])
        #expect(after.tags.isEmpty)
        #expect(after.noteIDsByTask[other.id, default: []].isEmpty)
        #expect(after.noteIDs(linkedToNote: kept.id).isEmpty)
    }

    @Test func oneTaskOrOnlyNotesAreTheSingleDeletes() throws {
        let task = try makeTask()
        let first = try base.makeNote("First")
        let second = try base.makeNote("Second")
        try base.expectUndoRedo("delete") {
            try editor.deleteItems(taskIDs: [task.id, task.id], noteIDs: [UUID()], undoManager: undo)
        }
        try base.expectUndoRedo("deleteNotes") {
            try editor.deleteItems(taskIDs: [UUID()], noteIDs: [first.id, second.id], undoManager: undo)
        }
        try expectNothing { try editor.deleteItems(taskIDs: [], noteIDs: [UUID()], undoManager: undo) }
    }

    // MARK: - Tasks only

    @Test func completingAndReopeningSeveralTasks() throws {
        let first = try makeTask("First")
        let second = try makeTask("Second")
        try base.step { try editor.setCompleted(true, id: second.id, undoManager: undo) }
        let completedAt = try #require(try repository.task(id: second.id)?.completedAt)

        let after = try base.expectUndoRedo("completeTasks") {
            try editor.setCompleted(true, taskIDs: [first.id, second.id], undoManager: undo)
        }
        #expect(after.tasks.allSatisfy { $0.isCompleted })
        // One done already keeps its time.
        #expect(after.task(id: second.id)?.completedAt == completedAt)

        try base.step { try editor.setCompleted(true, taskIDs: [first.id, second.id], undoManager: undo) }
        let reopened = try base.expectUndoRedo("reopenTasks") {
            try editor.setCompleted(false, taskIDs: [first.id, second.id], undoManager: undo)
        }
        #expect(!reopened.tasks.contains { $0.isCompleted })
        try expectNothing { try editor.setCompleted(false, taskIDs: [first.id, UUID()], undoManager: undo) }
    }

    @Test func deadlineAndPriorityForSeveralTasks() throws {
        let first = try makeTask("First")
        let second = try makeTask("Second")
        let deadline = Deadline(day: try #require(LocalDay(year: 2027, month: 1, day: 15)))

        let dated = try base.expectUndoRedo("changeDeadline") {
            try editor.setDeadline(deadline, taskIDs: [first.id, second.id], undoManager: undo)
        }
        #expect(dated.tasks.allSatisfy { $0.deadline == deadline })
        try base.step { try editor.setDeadline(deadline, taskIDs: [first.id, second.id], undoManager: undo) }
        try expectNothing { try editor.setDeadline(deadline, taskIDs: [first.id, second.id], undoManager: undo) }
        let cleared = try base.expectUndoRedo("changeDeadline") {
            try editor.setDeadline(nil, taskIDs: [first.id, second.id], undoManager: undo)
        }
        #expect(cleared.tasks.allSatisfy { $0.deadline == nil })

        let high = try base.expectUndoRedo("changePriority") {
            try editor.setPriority(.high, taskIDs: [first.id, second.id], undoManager: undo)
        }
        #expect(high.tasks.allSatisfy { $0.priority == .high })
    }

    @Test func addingAPersonToSeveralTasks() throws {
        let first = try makeTask("First")
        let second = try makeTask("Second")
        let person = try #require(try base.step { try editor.addPerson(named: "Sample Person", toTask: second.id, undoManager: undo) })

        let after = try base.expectUndoRedo("changePeople") {
            try editor.addPerson(id: person.id, toTasks: [first.id, second.id, UUID()], undoManager: undo)
        }
        #expect(after.personIDsByTask[first.id] == [person.id])
        #expect(after.personIDsByTask[second.id] == [person.id])
        try expectNothing { try editor.addPerson(id: person.id, toTasks: [first.id, second.id], undoManager: undo) }

        // A new name makes the person in the same step; a known one in another case is reused.
        let named = try base.expectUndoRedo("changePeople") {
            try editor.addPerson(named: "New Sample", toTasks: [first.id, second.id], undoManager: undo)
        }
        #expect(named.people.count == 2)
        try base.step { _ = try editor.addPerson(named: "New Sample", toTasks: [first.id, second.id], undoManager: undo) }
        try expectNothing { _ = try editor.addPerson(named: "new sample", toTasks: [first.id], undoManager: undo) }
        try expectNothing { _ = try editor.addPerson(named: "Another", toTasks: [UUID()], undoManager: undo) }
    }

    // MARK: - Tasks and notes

    @Test func movingTasksAndNotesIntoAProject() throws {
        let project = try base.makeProject()
        let task = try makeTask()
        let note = try base.makeNote()

        let after = try base.expectUndoRedo("changeProject") {
            try editor.setProject(project.id, taskIDs: [task.id], noteIDs: [note.id], undoManager: undo)
        }
        #expect(after.task(id: task.id)?.projectID == project.id)
        #expect(after.note(id: note.id)?.projectID == project.id)
        #expect(after.note(id: note.id)?.updatedAt == note.updatedAt)
        try base.step { try editor.setProject(project.id, taskIDs: [task.id], noteIDs: [note.id], undoManager: undo) }
        try expectNothing { try editor.setProject(project.id, taskIDs: [task.id], noteIDs: [note.id], undoManager: undo) }
        try expectNothing { try editor.setProject(UUID(), taskIDs: [task.id], undoManager: undo) }

        let out = try base.expectUndoRedo("changeProject") {
            try editor.setProject(nil, taskIDs: [task.id], noteIDs: [note.id], undoManager: undo)
        }
        #expect(out.task(id: task.id)?.projectID == nil)

        let named = try base.expectUndoRedo("changeProject") {
            try editor.setProject(named: "New sample project", taskIDs: [task.id], undoManager: undo)
        }
        #expect(named.projects.count == 2)
    }

    @Test func taggingTasksAndNotes() throws {
        let first = try makeTask("First")
        let second = try makeTask("Second")
        let note = try base.makeNote()
        let tag = try #require(try base.step { try editor.addTag(named: "sample", toTask: second.id, undoManager: undo) })

        let after = try base.expectUndoRedo("addTag") {
            try editor.addTag(id: tag.id, toTasks: [first.id, second.id], notes: [note.id], undoManager: undo)
        }
        #expect(after.tagIDsByTask[first.id] == [tag.id])
        #expect(after.tagIDsByTask[second.id] == [tag.id])
        #expect(after.notes(withTag: tag.id).map(\.id) == [note.id])
        try expectNothing { try editor.addTag(id: tag.id, toTasks: [first.id], notes: [note.id], undoManager: undo) }

        let named = try base.expectUndoRedo("addTag") {
            try editor.addTag(named: "other", toTasks: [first.id], notes: [note.id], undoManager: undo)
        }
        #expect(named.tags.count == 2)
        try expectNothing { _ = try editor.addTag(named: "missing", toTasks: [UUID()], undoManager: undo) }
    }
}
