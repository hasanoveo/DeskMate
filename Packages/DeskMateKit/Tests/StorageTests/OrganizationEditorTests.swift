import Core
import Foundation
import Testing
@testable import Storage

/// "Do → undo → redo" for every project, tag and subtask action (plan 003, step 3).
@MainActor
@Suite struct OrganizationEditorTests {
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

    /// Runs `body` as one undoable user action.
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

    // MARK: - Projects

    @Test func createProjectCleansTheNameAndUndoes() throws {
        var project: Project?
        let after = try expectUndoRedo("createProject") {
            project = try editor.createProject(name: "  Quarterly   report ", undoManager: undo)
        }
        #expect(project?.name == "Quarterly report")
        #expect(after.projects == [try #require(project)])
    }

    @Test func createProjectWithAnExistingNameReturnsIt() throws {
        let existing = try #require(try step { try editor.createProject(name: "Rüblük", undoManager: undo) })
        let again = try editor.createProject(name: "rubluk", undoManager: undo) // no change, no undo step
        #expect(again == existing)
        #expect(try repository.library().projects == [existing])
        #expect(try editor.createProject(name: "  ", undoManager: undo) == nil)
    }

    @Test func renameProject() throws {
        let project = try #require(try step { try editor.createProject(name: "Home", undoManager: undo) })
        let after = try expectUndoRedo("renameProject") {
            try editor.renameProject(id: project.id, to: "House", undoManager: undo)
        }
        #expect(after.projects.first?.name == "House")
        // Changing only the case of its own name is allowed.
        try step { try editor.renameProject(id: project.id, to: "HOUSE", undoManager: undo) }
        #expect(try repository.project(id: project.id)?.name == "HOUSE")
    }

    @Test func renameProjectToATakenNameChangesNothing() throws {
        let home = try #require(try step { try editor.createProject(name: "Home", undoManager: undo) })
        _ = try step { try editor.createProject(name: "Zəng", undoManager: undo) }
        let before = try repository.library()
        #expect(throws: NameTakenError(name: "Zəng")) {
            try editor.renameProject(id: home.id, to: "zeng", undoManager: undo)
        }
        #expect(try repository.library() == before)
        #expect(undo.undoActionName == "createProject")
    }

    @Test func setProjectAndMoveOut() throws {
        let task = try makeTask()
        let project = try #require(try step { try editor.createProject(name: "Home", undoManager: undo) })
        let after = try expectUndoRedo("changeProject") {
            try editor.setProject(project.id, id: task.id, undoManager: undo)
        }
        #expect(after.tasks.first?.projectID == project.id)
        let out = try expectUndoRedo("changeProject") { try editor.setProject(nil, id: task.id, undoManager: undo) }
        #expect(out.tasks.first?.projectID == nil)
    }

    @Test func setProjectByNameCreatesItInOneStep() throws {
        let task = try makeTask()
        let after = try expectUndoRedo("changeProject") {
            try editor.setProject(named: "New place", id: task.id, undoManager: undo)
        }
        #expect(after.projects.map(\.name) == ["New place"])
        #expect(after.tasks.first?.projectID == after.projects.first?.id)
        // An existing name is reused.
        let other = try makeTask("Other")
        try step { try editor.setProject(named: "new PLACE", id: other.id, undoManager: undo) }
        #expect(try repository.library().projects.count == 1)
    }

    @Test func deleteProjectKeepsItsTasksAndUndoRestoresThem() throws {
        let project = try #require(try step { try editor.createProject(name: "Home", undoManager: undo) })
        let first = try makeTask("First")
        let second = try makeTask("Second")
        try step { try editor.setProject(project.id, id: first.id, undoManager: undo) }
        try step { try editor.setProject(project.id, id: second.id, undoManager: undo) }

        let after = try expectUndoRedo("deleteProject") { try editor.deleteProject(id: project.id, undoManager: undo) }
        #expect(after.projects.isEmpty)
        #expect(after.tasks.count == 2)
        #expect(after.tasks.allSatisfy { $0.projectID == nil })
    }

    // MARK: - Tags

    @Test func addTagByNameCreatesItAndRemovingTheLastUseDeletesIt() throws {
        let task = try makeTask()
        var tag: Tag?
        let added = try expectUndoRedo("addTag") {
            tag = try editor.addTag(named: "#finance", toTask: task.id, undoManager: undo)
        }
        let finance = try #require(tag)
        #expect(finance.name == "finance")
        #expect(added.tagIDsByTask[task.id] == [finance.id])

        let removed = try expectUndoRedo("removeTag") {
            try editor.removeTag(id: finance.id, fromTask: task.id, undoManager: undo)
        }
        #expect(removed.tags.isEmpty) // T4
        #expect(removed.tagIDsByTask.isEmpty)
    }

    @Test func tagStillInUseIsKept() throws {
        let first = try makeTask("First")
        let second = try makeTask("Second")
        let tag = try #require(try step { try editor.addTag(named: "zəng", toTask: first.id, undoManager: undo) })
        // The same folded name reuses the tag.
        let reused = try step { try editor.addTag(named: "ZENG", toTask: second.id, undoManager: undo) }
        #expect(reused == tag)

        try step { try editor.removeTag(id: tag.id, fromTask: first.id, undoManager: undo) }
        let library = try repository.library()
        #expect(library.tags == [tag])
        #expect(library.tagIDsByTask == [second.id: [tag.id]])
    }

    @Test func addingATagTwiceOrAnEmptyNameDoesNothing() throws {
        let task = try makeTask()
        let tag = try #require(try step { try editor.addTag(named: "a", toTask: task.id, undoManager: undo) })
        try editor.addTag(id: tag.id, toTask: task.id, undoManager: undo) // no undo step
        #expect(try editor.addTag(named: " # ", toTask: task.id, undoManager: undo) == nil)
        #expect(undo.undoActionName == "addTag")
        undo.undo()
        #expect(try repository.library().tags.isEmpty)
    }

    @Test func renameAndDeleteTag() throws {
        let first = try makeTask("First")
        let second = try makeTask("Second")
        let tag = try #require(try step { try editor.addTag(named: "call", toTask: first.id, undoManager: undo) })
        try step { try editor.addTag(id: tag.id, toTask: second.id, undoManager: undo) }
        _ = try step { try editor.addTag(named: "other", toTask: second.id, undoManager: undo) }

        let renamed = try expectUndoRedo("renameTag") { try editor.renameTag(id: tag.id, to: "#phone", undoManager: undo) }
        #expect(renamed.tags.first { $0.id == tag.id }?.name == "phone")
        #expect(throws: NameTakenError(name: "other")) { try editor.renameTag(id: tag.id, to: "Other", undoManager: undo) }

        let deleted = try expectUndoRedo("deleteTag") { try editor.deleteTag(id: tag.id, undoManager: undo) }
        #expect(deleted.tags.map(\.name) == ["other"])
        #expect(deleted.tagIDsByTask[first.id] == nil)
        #expect(deleted.tagIDsByTask[second.id]?.count == 1)
    }

    @Test func createInAProjectWithATag() throws {
        let project = try #require(try step { try editor.createProject(name: "Home", undoManager: undo) })
        let host = try makeTask("Host")
        let tag = try #require(try step { try editor.addTag(named: "call", toTask: host.id, undoManager: undo) })
        var task: TaskItem?
        let after = try expectUndoRedo("create") {
            task = try editor.create(title: "In view", projectID: project.id, tagIDs: [tag.id], undoManager: undo)
        }
        let created = try #require(task)
        #expect(created.projectID == project.id)
        #expect(after.tagIDsByTask[created.id] == [tag.id])
    }

    // MARK: - Subtasks

    @Test func subtasksAreAddedInOrder() throws {
        let task = try makeTask()
        let after = try expectUndoRedo("addSubtask") {
            try editor.addSubtask(title: " First ", toTask: task.id, undoManager: undo)
        }
        #expect(after.subtasksByTask[task.id]?.map(\.title) == ["First"])
        try step { try editor.addSubtask(title: "Second", toTask: task.id, undoManager: undo) }
        try step { try editor.addSubtask(title: "Third", toTask: task.id, undoManager: undo) }
        let subtasks = try repository.subtasks(ofTask: task.id)
        #expect(subtasks.map(\.title) == ["First", "Second", "Third"])
        #expect(subtasks.map(\.position) == [0, 1, 2])
        #expect(try editor.addSubtask(title: "  ", toTask: task.id, undoManager: undo) == nil)
    }

    @Test func completeRenameAndDeleteSubtask() throws {
        let task = try makeTask()
        let subtask = try #require(try step { try editor.addSubtask(title: "Step", toTask: task.id, undoManager: undo) })

        let done = try expectUndoRedo("completeSubtask") {
            try editor.setSubtaskCompleted(true, id: subtask.id, undoManager: undo)
        }
        #expect(done.subtasksByTask[task.id]?.first?.isCompleted == true)
        try expectUndoRedo("reopenSubtask") { try editor.setSubtaskCompleted(false, id: subtask.id, undoManager: undo) }

        let renamed = try expectUndoRedo("editSubtask") {
            try editor.setSubtaskTitle("Better step", id: subtask.id, undoManager: undo)
        }
        #expect(renamed.subtasksByTask[task.id]?.first?.title == "Better step")

        let emptied = try expectUndoRedo("deleteSubtask") { try editor.setSubtaskTitle("  ", id: subtask.id, undoManager: undo) }
        #expect(emptied.subtasksByTask.isEmpty)
    }

    @Test func completingATaskLeavesItsSubtasksAlone() throws {
        let task = try makeTask()
        try step { try editor.addSubtask(title: "Open step", toTask: task.id, undoManager: undo) }
        try step { try editor.setCompleted(true, id: task.id, undoManager: undo) }
        #expect(try repository.subtasks(ofTask: task.id).first?.isCompleted == false)
    }

    // MARK: - Deleting a task (T5)

    @Test func deletingATaskBringsEverythingBackOnUndo() throws {
        let project = try #require(try step { try editor.createProject(name: "Home", undoManager: undo) })
        let task = try makeTask()
        let other = try makeTask("Other")
        try step { try editor.setProject(project.id, id: task.id, undoManager: undo) }
        let only = try #require(try step { try editor.addTag(named: "only here", toTask: task.id, undoManager: undo) })
        let shared = try #require(try step { try editor.addTag(named: "shared", toTask: task.id, undoManager: undo) })
        try step { try editor.addTag(id: shared.id, toTask: other.id, undoManager: undo) }
        try step { try editor.addSubtask(title: "One", toTask: task.id, undoManager: undo) }
        try step { try editor.addSubtask(title: "Two", toTask: task.id, undoManager: undo) }

        let after = try expectUndoRedo("delete") { try editor.delete(id: task.id, undoManager: undo) }
        #expect(after.tasks.map(\.id) == [other.id])
        #expect(after.tags.map(\.id) == [shared.id]) // the tag only this task had is gone (T4)
        #expect(after.subtasksByTask.isEmpty)
        #expect(after.projects == [project])
        #expect(!after.tags.contains { $0.id == only.id })
    }

    @Test func fullUndoChainReturnsToEmpty() throws {
        let task = try makeTask()
        try step { try editor.setProject(named: "Home", id: task.id, undoManager: undo) }
        _ = try step { try editor.addTag(named: "call", toTask: task.id, undoManager: undo) }
        try step { try editor.addSubtask(title: "Step", toTask: task.id, undoManager: undo) }
        try step { try editor.delete(id: task.id, undoManager: undo) }
        while undo.canUndo { undo.undo() }
        #expect(try repository.library() == .empty)
        while undo.canRedo { undo.redo() }
        let library = try repository.library()
        #expect(library.tasks.isEmpty)
        #expect(library.projects.map(\.name) == ["Home"])
        #expect(library.tags.isEmpty)
    }

    @Test func actionsOnMissingItemsAreIgnored() throws {
        // Outside an undo group: registering anything here would raise an exception.
        try editor.renameProject(id: UUID(), to: "x", undoManager: undo)
        try editor.deleteProject(id: UUID(), undoManager: undo)
        try editor.setProject(named: "x", id: UUID(), undoManager: undo)
        #expect(try editor.addTag(named: "x", toTask: UUID(), undoManager: undo) == nil)
        try editor.removeTag(id: UUID(), fromTask: UUID(), undoManager: undo)
        try editor.deleteTag(id: UUID(), undoManager: undo)
        #expect(try editor.addSubtask(title: "x", toTask: UUID(), undoManager: undo) == nil)
        try editor.setSubtaskCompleted(true, id: UUID(), undoManager: undo)
        try editor.setSubtaskTitle("x", id: UUID(), undoManager: undo)
        try editor.deleteSubtask(id: UUID(), undoManager: undo)
        #expect(!undo.canUndo)
    }
}
