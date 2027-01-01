import Core
import Foundation
import GRDB
import Testing
@testable import Storage

typealias Tag = Core.Tag

@Suite struct OrganizationRepositoryTests {
    static let created = Date(timeIntervalSince1970: 1_795_687_200)

    func task(_ title: String = "Sample task", project: Project? = nil) -> TaskItem {
        TaskItem(title: title, projectID: project?.id, createdAt: Self.created)
    }

    func project(_ name: String = "Quarterly report") -> Project {
        Project(name: name, createdAt: Self.created)
    }

    func tag(_ name: String = "finance") -> Tag {
        Tag(name: name, createdAt: Self.created)
    }

    func subtask(of task: TaskItem, _ title: String, position: Int) -> Subtask {
        Subtask(taskID: task.id, title: title, position: position, createdAt: Self.created)
    }

    @Test func migrationsAreAppliedInOrder() throws {
        let database = try AppDatabase.inMemory()
        #expect(try database.appliedMigrations() == [
            "v1-create-task", "v2-create-project", "v3-create-tag", "v4-create-subtask", "v5-create-search-index",
            "v6-create-notes", "v7-add-note-project", "v8-add-note-lock", "v9-add-attachments",
            "v10-add-note-reading-position", "v11-add-agent-memory", "v12-add-agent-chats",
            "v13-create-note-link", "v14-add-people",
        ])
        let tables = try database.writer.read { db in
            try ["project", "tag", "task_tag", "subtask"].map { try db.tableExists($0) }
        }
        #expect(tables == [true, true, true, true])
    }

    @Test func plan002DatabaseWithTasksIsUpgraded() throws {
        // A Plan 002 database: only the task table, with a task in it.
        let queue = try DatabaseQueue()
        _ = try AppDatabase(queue, migrations: [.createTask])
        let id = UUID()
        try queue.write { db in
            try db.execute(
                sql: """
                INSERT INTO task (id, title, notes, dueDate, dueTime, priority, completedAt, createdAt, updatedAt)
                VALUES (?, 'Old task', 'notes', '2026-11-27', '15:00', 1, NULL, 1795687200000, 1795687200000)
                """,
                arguments: [id.uuidString]
            )
        }

        let upgraded = try AppDatabase(queue)
        #expect(try upgraded.appliedMigrations() == Migration.all.map(\.identifier))
        let old = try #require(try TaskRepository(upgraded).task(id: id))
        #expect(old.title == "Old task")
        #expect(old.projectID == nil)
        #expect(old.deadline?.time == TimeOfDay(hour: 15))

        // Opening again is harmless.
        let reopened = try AppDatabase(queue)
        #expect(try TaskRepository(reopened).allTasks().count == 1)
    }

    @Test func libraryReadsEverythingBack() throws {
        let repository = try TaskRepository(AppDatabase.inMemory())
        let project = project()
        let tag = tag()
        let task = task(project: project)
        let first = subtask(of: task, "First", position: 0)
        let second = subtask(of: task, "Second", position: 1)
        try repository.apply([
            .insertProject(project), .insertTag(tag), .insertTask(task), .link(taskID: task.id, tagID: tag.id),
            .insertSubtask(second), .insertSubtask(first),
        ])

        let library = try repository.library()
        #expect(library.tasks == [task])
        #expect(library.projects == [project])
        #expect(library.tags == [tag])
        #expect(library.tagIDsByTask == [task.id: [tag.id]])
        #expect(library.subtasksByTask == [task.id: [first, second]])
        #expect(try repository.project(nameKey: "quarterly report") == project)
        #expect(try repository.tag(nameKey: ItemName.key("Finance")) == tag)
        #expect(try repository.taskIDs(inProject: project.id) == [task.id])
        #expect(try repository.taskIDs(withTag: tag.id) == [task.id])
        #expect(try repository.tagIDs(ofTask: task.id) == [tag.id])
        #expect(try repository.subtasks(ofTask: task.id) == [first, second])
    }

    @Test func applyingAChangeAndItsInverseRestoresTheState() throws {
        let repository = try TaskRepository(AppDatabase.inMemory())
        let project = project()
        let tag = tag()
        let task = task(project: project)
        let setup: [DataChange] = [.insertProject(project), .insertTag(tag), .insertTask(task)]
        try repository.apply(setup)
        let before = try repository.library()

        var renamed = project
        renamed.name = "Renamed"
        let changes: [DataChange] = [
            .link(taskID: task.id, tagID: tag.id),
            .insertSubtask(subtask(of: task, "Step", position: 0)),
            .updateProject(old: project, new: renamed),
        ]
        try repository.apply(changes)
        #expect(try repository.library() != before)
        try repository.apply(changes.inverse)
        #expect(try repository.library() == before)
    }

    @Test func failedChangeListWritesNothing() throws {
        let repository = try TaskRepository(AppDatabase.inMemory())
        let task = task()
        try repository.insert(task)
        let before = try repository.library()
        // The second change fails (same project twice), so the first is not kept either.
        let project = project()
        #expect(throws: DatabaseError.self) {
            try repository.apply([.insertProject(project), .insertProject(project)])
        }
        #expect(try repository.library() == before)
    }

    @Test func deletingAProjectKeepsItsTasks() throws {
        let database = try AppDatabase.inMemory()
        let repository = TaskRepository(database)
        let project = project()
        let task = task(project: project)
        try repository.apply([.insertProject(project), .insertTask(task)])

        try repository.apply([.deleteProject(project)])
        #expect(try repository.task(id: task.id)?.projectID == nil)
    }

    @Test func deletingATaskRemovesItsLinksAndSubtasks() throws {
        let repository = try TaskRepository(AppDatabase.inMemory())
        let tag = tag()
        let task = task()
        try repository.apply([
            .insertTag(tag), .insertTask(task), .link(taskID: task.id, tagID: tag.id),
            .insertSubtask(subtask(of: task, "Step", position: 0)),
        ])

        try repository.delete(id: task.id)
        let library = try repository.library()
        #expect(library.tagIDsByTask.isEmpty)
        #expect(library.subtasksByTask.isEmpty)
        #expect(library.tags == [tag])
    }

    @Test func deletingATagRemovesItsLinks() throws {
        let repository = try TaskRepository(AppDatabase.inMemory())
        let tag = tag()
        let task = task()
        try repository.apply([.insertTag(tag), .insertTask(task), .link(taskID: task.id, tagID: tag.id)])
        try repository.apply([.deleteTag(tag)])
        #expect(try repository.tagIDs(ofTask: task.id).isEmpty)
    }

    @Test func namesWithTheSameKeyAreRejected() throws {
        let repository = try TaskRepository(AppDatabase.inMemory())
        try repository.apply([.insertProject(project("Zəng")), .insertTag(tag("Zəng"))])
        #expect(throws: DatabaseError.self) { try repository.apply([.insertProject(project("zeng"))]) }
        #expect(throws: DatabaseError.self) { try repository.apply([.insertTag(tag(" ZENG "))]) }
    }

    @Test(arguments: [
        "UPDATE project SET name = '  '",
        "UPDATE project SET nameKey = ''",
        "UPDATE tag SET name = ''",
        "UPDATE task SET projectId = 'missing'",
        "INSERT INTO task_tag (taskId, tagId) VALUES ('missing', 'missing')",
        "UPDATE subtask SET taskId = 'missing'",
        "UPDATE subtask SET position = NULL",
    ])
    func checksRejectBadValues(_ sql: String) throws {
        let database = try AppDatabase.inMemory()
        let repository = TaskRepository(database)
        let project = project()
        let task = task(project: project)
        try repository.apply([
            .insertProject(project), .insertTag(tag()), .insertTask(task),
            .insertSubtask(subtask(of: task, "Step", position: 0)),
        ])
        #expect(throws: DatabaseError.self) {
            try database.writer.write { db in try db.execute(sql: sql) }
        }
    }

    @Test func libraryUpdatesDeliverChanges() async throws {
        let repository = try TaskRepository(AppDatabase.inMemory())
        var iterator = repository.libraryUpdates().makeAsyncIterator()

        #expect(try await iterator.next() == .empty)
        let tag = tag()
        let task = task()
        try repository.apply([.insertTag(tag), .insertTask(task), .link(taskID: task.id, tagID: tag.id)])
        let library = try #require(try await iterator.next())
        #expect(library.tagIDsByTask == [task.id: [tag.id]])
        try repository.apply([.unlink(taskID: task.id, tagID: tag.id)])
        #expect(try await iterator.next()?.tagIDsByTask.isEmpty == true)
    }
}
