import Core
import Foundation
import GRDB
import Testing
@testable import Storage

/// A note's project in the database: the v7 migration, writing and reading it, and what
/// happens when the project goes (plan 012, step 5).
@Suite struct NoteProjectTests {
    static let created = Date(timeIntervalSince1970: 1_795_687_200)
    /// Every migration before this plan's: the schema an older build of the app knows.
    static let plan010Migrations = Migration.all.filter { $0.identifier != "v7-add-note-project" }

    func note(_ body: String = "Sample note", project: Project? = nil) -> Note {
        Note(body: body, createdAt: Self.created, projectID: project?.id)
    }

    func project(_ name: String = "Sample project") -> Project {
        Project(name: name, createdAt: Self.created)
    }

    @Test func freshDatabaseHasTheColumnAndIndex() throws {
        let database = try AppDatabase.inMemory()
        #expect(try database.appliedMigrations().contains("v7-add-note-project"))
        let (columns, indexes) = try database.writer.read { db in
            (try db.columns(in: "note").map(\.name), try db.indexes(on: "note").map(\.name))
        }
        #expect(columns.contains("projectId"))
        #expect(indexes.contains("note_on_projectId"))
    }

    @Test func plan010DatabaseIsUpgradedAndItsNotesHaveNoProject() throws {
        let queue = try DatabaseQueue()
        let old = try AppDatabase(queue, migrations: Self.plan010Migrations)
        let project = project()
        // Written the way the older build writes a note: without the new column.
        try TaskRepository(old).apply([.insertProject(project)])
        try queue.write { db in
            try db.execute(
                sql: "INSERT INTO note (id, body, createdAt, updatedAt) VALUES (?, 'Old note', 0, 0)",
                arguments: [UUID().uuidString]
            )
        }

        let upgraded = try AppDatabase(queue)
        #expect(try upgraded.appliedMigrations() == Migration.all.map(\.identifier))
        let library = try TaskRepository(upgraded).library()
        #expect(library.notes.map(\.body) == ["Old note"])
        #expect(library.notes.first?.projectID == nil)
        #expect(library.projects == [project])
    }

    @Test func projectIsWrittenAndRead() throws {
        let repository = TaskRepository(try AppDatabase.inMemory())
        let project = project()
        let inProject = note("In a project", project: project)
        let loose = note("Without a project")
        try repository.apply([.insertProject(project), .insertNote(inProject), .insertNote(loose)])

        var library = try repository.library()
        #expect(library.note(id: inProject.id)?.projectID == project.id)
        #expect(library.note(id: loose.id)?.projectID == nil)

        var moved = inProject
        moved.projectID = nil
        try repository.apply([.updateNote(old: inProject, new: moved)])
        library = try repository.library()
        #expect(library.note(id: inProject.id)?.projectID == nil)
    }

    @Test func deletingTheProjectRowLeavesItsNotesWithoutOne() throws {
        let database = try AppDatabase.inMemory()
        let repository = TaskRepository(database)
        let project = project()
        let note = note(project: project)
        try repository.apply([.insertProject(project), .insertNote(note)])

        try database.writer.write { db in
            try db.execute(sql: "DELETE FROM project WHERE id = ?", arguments: [project.id.uuidString])
        }
        let library = try repository.library()
        #expect(library.note(id: note.id)?.projectID == nil)
        #expect(library.note(id: note.id)?.body == note.body)
    }

    /// An older build opens a v7 database with its own, shorter migration list (the user
    /// goes back to an earlier version). It opens, and its writes keep the note's project.
    @Test func olderBuildOpensAV7DatabaseAndKeepsTheProject() throws {
        let queue = try DatabaseQueue()
        let current = try AppDatabase(queue)
        let project = project()
        let note = note("Text", project: project)
        try TaskRepository(current).apply([.insertProject(project), .insertNote(note)])

        let older = try AppDatabase(queue, migrations: Self.plan010Migrations)
        #expect(try older.appliedMigrations() == Migration.all.map(\.identifier))
        // The older build's record has no projectId: an update writes only its own columns.
        try queue.write { db in
            var record = Plan010NoteRecord(id: note.id.uuidString, body: "Edited in the older build", createdAt: 0, updatedAt: 1)
            try record.update(db)
            record = Plan010NoteRecord(id: UUID().uuidString, body: "New in the older build", createdAt: 0, updatedAt: 0)
            try record.insert(db)
        }

        let library = try TaskRepository(try AppDatabase(queue)).library()
        #expect(library.note(id: note.id)?.body == "Edited in the older build")
        #expect(library.note(id: note.id)?.projectID == project.id)
        #expect(library.notes.first { $0.body == "New in the older build" }?.projectID == nil)
    }
}

/// The note row as the app wrote it before plan 012.
private struct Plan010NoteRecord: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "note"
    var id: String
    var body: String
    var createdAt: Int64
    var updatedAt: Int64
}
