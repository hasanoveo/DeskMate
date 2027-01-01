import Core
import Foundation
import GRDB
import Testing
@testable import Storage

@Suite struct TaskRepositoryTests {
    static let created = Date(timeIntervalSince1970: 1_795_687_200)

    func sampleTask(_ title: String = "Sample task", offset: TimeInterval = 0) -> TaskItem {
        TaskItem(
            title: title,
            notes: "Some *notes*",
            deadline: Deadline(day: LocalDay(year: 2026, month: 11, day: 27)!, time: TimeOfDay(hour: 15)),
            priority: .high,
            createdAt: Self.created.addingTimeInterval(offset)
        )
    }

    @Test func migrationCreatesTheTaskTable() throws {
        let database = try AppDatabase.inMemory()
        #expect(try database.appliedMigrations().first == "v1-create-task")
        let exists = try database.writer.read { db in try db.tableExists("task") }
        #expect(exists)
    }

    @Test func migrationUpgradesADatabaseWithoutTables() throws {
        // A Plan 001 database: migration mechanism in place, no tables yet.
        let queue = try DatabaseQueue()
        _ = try AppDatabase(queue, migrations: [])
        let upgraded = try AppDatabase(queue)
        #expect(try upgraded.appliedMigrations() == Migration.all.map(\.identifier))

        // Opening again is harmless and keeps the data.
        try TaskRepository(upgraded).insert(sampleTask())
        let reopened = try AppDatabase(queue)
        #expect(try TaskRepository(reopened).allTasks().count == 1)
    }

    @Test func insertedTaskReadsBackUnchanged() throws {
        let repository = try TaskRepository(AppDatabase.inMemory())
        let task = sampleTask()
        try repository.insert(task)
        #expect(try repository.task(id: task.id) == task)
    }

    @Test func taskWithoutDeadlineRoundTrips() throws {
        let repository = try TaskRepository(AppDatabase.inMemory())
        let task = TaskItem(title: "No deadline", createdAt: Self.created)
        try repository.insert(task)
        #expect(try repository.task(id: task.id) == task)
    }

    @Test func updateReplacesTheStoredTask() throws {
        let repository = try TaskRepository(AppDatabase.inMemory())
        var task = sampleTask()
        try repository.insert(task)

        task.title = "Renamed"
        task.deadline = nil
        task.priority = .normal
        task.completedAt = Self.created.addingTimeInterval(3600)
        task.updatedAt = Self.created.addingTimeInterval(3600)
        try repository.update(task)

        #expect(try repository.task(id: task.id) == task)
    }

    @Test func updatingAMissingTaskThrows() throws {
        let repository = try TaskRepository(AppDatabase.inMemory())
        #expect(throws: (any Error).self) { try repository.update(sampleTask()) }
    }

    @Test func deleteReturnsTheTaskAndRestoreKeepsItsId() throws {
        let repository = try TaskRepository(AppDatabase.inMemory())
        let task = sampleTask()
        try repository.insert(task)

        let deleted = try repository.delete(id: task.id)
        #expect(deleted == task)
        #expect(try repository.task(id: task.id) == nil)
        #expect(try repository.delete(id: task.id) == nil)

        try repository.insert(try #require(deleted))
        #expect(try repository.task(id: task.id) == task)
    }

    @Test func timestampsRoundTripAtMillisecondPrecision() throws {
        let repository = try TaskRepository(AppDatabase.inMemory())
        let odd = Date(timeIntervalSince1970: 1_795_687_200.123_456).roundedToMilliseconds
        let task = TaskItem(title: "Precise", completedAt: odd, createdAt: odd)
        try repository.insert(task)
        #expect(try repository.task(id: task.id) == task)
    }

    @Test func allTasksAreOldestFirst() throws {
        let repository = try TaskRepository(AppDatabase.inMemory())
        try repository.insert(sampleTask("Second", offset: 60))
        try repository.insert(sampleTask("First", offset: 0))
        #expect(try repository.allTasks().map(\.title) == ["First", "Second"])
    }

    @Test(arguments: [
        "UPDATE task SET priority = 2",
        "UPDATE task SET dueDate = '27.11.2026'",
        "UPDATE task SET dueTime = '3pm'",
        "UPDATE task SET dueDate = NULL",
    ])
    func checksRejectBadValues(_ sql: String) throws {
        let database = try AppDatabase.inMemory()
        try TaskRepository(database).insert(sampleTask())
        #expect(throws: DatabaseError.self) {
            try database.writer.write { db in try db.execute(sql: sql) }
        }
    }
}
