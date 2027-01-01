import Core
import Foundation
import Testing
@testable import Storage

@MainActor
@Suite struct TaskEditorTests {
    let repository: TaskRepository
    let editor: TaskEditor
    let undo: UndoManager
    let clock: TestClock

    @MainActor final class TestClock {
        var now = Date(timeIntervalSince1970: 1_795_687_200.123_456)
        func advance() { now = now.addingTimeInterval(60) }
    }

    init() throws {
        repository = try TaskRepository(AppDatabase.inMemory())
        let clock = TestClock()
        self.clock = clock
        editor = TaskEditor(repository: repository, now: { clock.now }, actionName: { "\($0)" })
        undo = UndoManager()
        undo.groupsByEvent = false
    }

    /// Runs `body` as one undoable user action.
    func step(_ body: () throws -> Void) rethrows {
        clock.advance()
        undo.beginUndoGrouping()
        defer { undo.endUndoGrouping() }
        try body()
    }

    func makeTask(_ title: String = "Sample task") throws -> TaskItem {
        var task: TaskItem?
        try step { task = try editor.create(title: title, undoManager: undo) }
        return try #require(task)
    }

    /// Asserts that undo brings back `before`, and redo brings back `after`.
    func expectUndoRedo(before: [TaskItem], after: [TaskItem], name: String) throws {
        #expect(try repository.allTasks() == after)
        #expect(undo.undoActionName == name)
        undo.undo()
        #expect(try repository.allTasks() == before)
        undo.redo()
        #expect(try repository.allTasks() == after)
    }

    @Test func createTrimsAndUndoes() throws {
        let task = try makeTask("  Sample task \n")
        #expect(task.title == "Sample task")
        #expect(try repository.task(id: task.id) == task)
        try expectUndoRedo(before: [], after: [task], name: "create")
    }

    @Test func emptyTitleCreatesNothing() throws {
        // Outside an undo group: registering anything here would raise an exception.
        #expect(try editor.create(title: "  \n", undoManager: undo) == nil)
        #expect(try repository.allTasks().isEmpty)
        #expect(!undo.canUndo)
    }

    @Test func createKeepsDeadlineAndPriority() throws {
        let deadline = Deadline(day: LocalDay(year: 2026, month: 11, day: 26)!)
        var task: TaskItem?
        try step { task = try editor.create(title: "Today task", deadline: deadline, priority: .high, undoManager: undo) }
        #expect(task?.deadline == deadline)
        #expect(task?.priority == .high)
    }

    @Test func deleteRestoresTheSameTask() throws {
        let task = try makeTask()
        try step { try editor.delete(id: task.id, undoManager: undo) }
        try expectUndoRedo(before: [task], after: [], name: "delete")
    }

    @Test func completeAndReopen() throws {
        let task = try makeTask()
        try step { try editor.setCompleted(true, id: task.id, undoManager: undo) }
        let completed = try #require(try repository.task(id: task.id))
        #expect(completed.completedAt == clock.now.roundedToMilliseconds)
        try expectUndoRedo(before: [task], after: [completed], name: "complete")

        try step { try editor.setCompleted(false, id: task.id, undoManager: undo) }
        let reopened = try #require(try repository.task(id: task.id))
        #expect(!reopened.isCompleted)
        try expectUndoRedo(before: [completed], after: [reopened], name: "reopen")
    }

    @Test func completingTwiceDoesNothing() throws {
        let task = try makeTask()
        try step { try editor.setCompleted(true, id: task.id, undoManager: undo) }
        let completed = try repository.task(id: task.id)
        try editor.setCompleted(true, id: task.id, undoManager: undo) // no change, no undo step
        #expect(try repository.task(id: task.id) == completed)
        #expect(undo.undoActionName == "complete")
    }

    @Test func deadlineAndPriorityChanges() throws {
        let task = try makeTask()
        let deadline = Deadline(day: LocalDay(year: 2026, month: 11, day: 27)!, time: TimeOfDay(hour: 15))

        try step { try editor.setDeadline(deadline, id: task.id, undoManager: undo) }
        let withDeadline = try #require(try repository.task(id: task.id))
        #expect(withDeadline.deadline == deadline)
        #expect(withDeadline.updatedAt > task.updatedAt)
        try expectUndoRedo(before: [task], after: [withDeadline], name: "changeDeadline")

        try step { try editor.setPriority(.high, id: task.id, undoManager: undo) }
        let high = try #require(try repository.task(id: task.id))
        try expectUndoRedo(before: [withDeadline], after: [high], name: "changePriority")
    }

    @Test func typedTextIsOneUndoStep() throws {
        let task = try makeTask("Draft")
        try step {
            try editor.saveTitleDraft("Draft 1", id: task.id)
            try editor.saveTitleDraft("Draft title", id: task.id)
            try editor.saveTitleDraft("   ", id: task.id) // empty title is not saved
            try editor.finishTextEditing(from: task, action: .editTitle, undoManager: undo)
        }
        let edited = try #require(try repository.task(id: task.id))
        #expect(edited.title == "Draft title")
        try expectUndoRedo(before: [task], after: [edited], name: "editTitle")
    }

    @Test func notesDraftAndUnchangedTextRegistersNothing() throws {
        let task = try makeTask()
        try editor.finishTextEditing(from: task, action: .editNotes, undoManager: undo) // no change
        #expect(undo.undoActionName == "create")

        try step {
            try editor.saveNotesDraft("Line one\n- item", id: task.id)
            try editor.finishTextEditing(from: task, action: .editNotes, undoManager: undo)
        }
        #expect(try repository.task(id: task.id)?.notes == "Line one\n- item")
        undo.undo()
        #expect(try repository.task(id: task.id)?.notes == "")
    }

    // Plan 006, T15: text typed and taken back is not an undo step.

    @Test func notesTypedAndTakenBackAddNoStepAndKeepTheDate() throws {
        let task = try makeTask()
        clock.advance()
        try editor.saveNotesDraft("Something", id: task.id)
        clock.advance()
        try editor.saveNotesDraft("", id: task.id)
        #expect(try repository.task(id: task.id)?.updatedAt != task.updatedAt)
        // Outside an undo group: registering anything here would raise an exception.
        try editor.finishTextEditing(from: task, action: .editNotes, undoManager: undo)
        #expect(try repository.task(id: task.id) == task)
        #expect(undo.undoActionName == "create")
    }

    @Test func titleTypedAndTakenBackAddsNoStepAndKeepsTheDate() throws {
        let task = try makeTask("Draft")
        clock.advance()
        try editor.saveTitleDraft("Draft title", id: task.id)
        clock.advance()
        try editor.saveTitleDraft("Draft", id: task.id)
        try editor.finishTextEditing(from: task, action: .editTitle, undoManager: undo)
        #expect(try repository.task(id: task.id) == task)
        #expect(undo.undoActionName == "create")
    }

    @Test func aCommandUsedWhileTypingStaysWhenTheTextIsTakenBack() throws {
        let task = try makeTask()
        clock.advance()
        try editor.saveNotesDraft("Something", id: task.id)
        try step { try editor.setPriority(.high, id: task.id, undoManager: undo) }
        clock.advance()
        try editor.saveNotesDraft("", id: task.id)
        try editor.finishTextEditing(from: task, action: .editNotes, undoManager: undo)
        let stored = try #require(try repository.task(id: task.id))
        #expect(stored.priority == .high)
        #expect(stored.notes == "")
        #expect(undo.undoActionName == "changePriority")
    }

    @Test func undoChainReturnsToEmpty() throws {
        let task = try makeTask()
        try step { try editor.setPriority(.high, id: task.id, undoManager: undo) }
        try step { try editor.setCompleted(true, id: task.id, undoManager: undo) }
        try step { try editor.delete(id: task.id, undoManager: undo) }
        while undo.canUndo { undo.undo() }
        #expect(try repository.allTasks().isEmpty)
        while undo.canRedo { undo.redo() }
        #expect(try repository.allTasks().isEmpty)
    }

    @Test func actionsOnMissingTasksAreIgnored() throws {
        // Outside an undo group: registering anything here would raise an exception.
        try editor.delete(id: UUID(), undoManager: undo)
        try editor.setCompleted(true, id: UUID(), undoManager: undo)
        #expect(!undo.canUndo)
    }
}
