import Core
import Foundation
import Testing
@testable import Storage

/// Plan 010, T3: everything the agent changes in one answer is one undo step.
@MainActor
@Suite struct UndoBatchTests {
    let repository: TaskRepository
    let editor: TaskEditor
    let undo: UndoManager

    init() throws {
        repository = try TaskRepository(AppDatabase.inMemory())
        editor = TaskEditor(repository: repository, actionName: { "\($0)" })
        undo = UndoManager()
        undo.groupsByEvent = false
    }

    /// One step on the window's undo manager (the app's window groups by event).
    func userStep(_ body: () throws -> Void) rethrows {
        undo.beginUndoGrouping()
        defer { undo.endUndoGrouping() }
        try body()
    }

    /// Everything in the database that an answer can change.
    func state() throws -> TaskLibrary {
        try repository.library()
    }

    @Test func severalActionsAreOneStep() throws {
        var kept: TaskItem?
        try userStep { kept = try editor.create(title: "Kept task", undoManager: undo) }
        let other = try #require(try editor.create(title: "Old task", undoManager: nil))
        let before = try state()

        let batch = UndoBatch()
        let task = try #require(try editor.create(title: "Sample report", undoManager: batch.recorder))
        let deadline = Deadline(day: LocalDay(year: 2026, month: 12, day: 1)!, time: TimeOfDay(hour: 15))
        try editor.setDeadline(deadline, id: task.id, undoManager: batch.recorder)
        try editor.addTag(named: "work", toTask: task.id, undoManager: batch.recorder)
        try editor.addSubtask(title: "First step", toTask: task.id, undoManager: batch.recorder)
        try editor.createNote(body: "Sample note", linkedToTask: task.id, undoManager: batch.recorder)
        try editor.setCompleted(true, id: try #require(kept).id, undoManager: batch.recorder)
        try editor.delete(id: other.id, undoManager: batch.recorder)
        let after = try state()
        #expect(after != before)

        var changes: [Bool] = []
        userStep { batch.register(on: undo, actionName: "agentChanges") { changes.append($0) } }
        #expect(undo.undoActionName == "agentChanges")

        undo.undo()
        #expect(try state() == before)
        #expect(undo.undoActionName == "create") // the user's own step is next, untouched
        #expect(undo.redoActionName == "agentChanges")
        undo.redo()
        #expect(try state() == after)
        undo.undo()
        #expect(try state() == before)
        #expect(changes == [true, false, true])
    }

    @Test func emptyBatchRegistersNothing() throws {
        let batch = UndoBatch()
        #expect(batch.isEmpty)
        // Outside an undo group: registering anything here would raise an exception.
        batch.register(on: undo, actionName: "agentChanges")
        #expect(!undo.canUndo)
    }

    @Test func unchangedActionsLeaveTheBatchEmpty() throws {
        let task = try #require(try editor.create(title: "Sample task", undoManager: nil))
        let batch = UndoBatch()
        try editor.setCompleted(false, id: task.id, undoManager: batch.recorder) // already open
        #expect(batch.isEmpty)
    }

    @Test func userStepsMeanwhileStaySeparate() throws {
        let batch = UndoBatch()
        let agentTask = try #require(try editor.create(title: "Agent task", undoManager: batch.recorder))
        var userTask: TaskItem?
        try userStep { userTask = try editor.create(title: "User task", undoManager: undo) }
        userStep { batch.register(on: undo, actionName: "agentChanges") }

        undo.undo() // the agent's answer
        #expect(try repository.task(id: agentTask.id) == nil)
        #expect(try repository.task(id: try #require(userTask).id) != nil)
        undo.undo() // the user's task
        #expect(try repository.allTasks().isEmpty)
    }

    @Test func withoutAnUndoManagerTheChangesStay() throws {
        let batch = UndoBatch()
        try editor.create(title: "Sample task", undoManager: batch.recorder)
        batch.register(on: nil, actionName: "agentChanges")
        #expect(try repository.allTasks().count == 1)
    }

    /// The app lets go of the batch when the answer ends; the undo step must still work.
    @Test func theStepOutlivesTheBatchReference() throws {
        weak var released: UndoBatch?
        do {
            let batch = UndoBatch()
            released = batch
            try editor.create(title: "Sample task", undoManager: batch.recorder)
            userStep { batch.register(on: undo, actionName: "agentChanges") }
        }
        #expect(released != nil) // kept by the step
        undo.undo()
        #expect(try repository.allTasks().isEmpty)
        undo.redo()
        #expect(try repository.allTasks().count == 1)
    }
}
