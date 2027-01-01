import Foundation
import GRDB
import Testing
@testable import Storage

@Suite struct AppDatabaseTests {
    /// A sample schema change, standing in for real migrations in these tests.
    static let sample = Migration("sample-v1") { db in
        try db.create(table: "sample") { table in
            table.autoIncrementedPrimaryKey("id")
            table.column("title", .text).notNull()
        }
    }

    static let sampleNext = Migration("sample-v2") { db in
        try db.alter(table: "sample") { table in
            table.add(column: "done", .boolean).notNull().defaults(to: false)
        }
    }

    @Test func inMemoryDatabaseOpensWithShippedMigrations() throws {
        let database = try AppDatabase.inMemory()
        #expect(try database.appliedMigrations() == Migration.all.map(\.identifier))
    }

    @Test func migrationsApplyAndCreateTheSchema() throws {
        let database = try AppDatabase.inMemory(migrations: [Self.sample])
        #expect(try database.appliedMigrations() == ["sample-v1"])
        let exists = try database.writer.read { db in try db.tableExists("sample") }
        #expect(exists)
    }

    @Test func runningMigrationsAgainIsHarmless() throws {
        let queue = try DatabaseQueue()
        _ = try AppDatabase(queue, migrations: [Self.sample])
        try queue.write { db in try db.execute(sql: "INSERT INTO sample (title) VALUES ('kept')") }

        // Same migrations again, then a newer list on the same database.
        _ = try AppDatabase(queue, migrations: [Self.sample])
        let database = try AppDatabase(queue, migrations: [Self.sample, Self.sampleNext])

        #expect(try database.appliedMigrations() == ["sample-v1", "sample-v2"])
        let rows = try queue.read { db in try Row.fetchAll(db, sql: "SELECT title, done FROM sample") }
        #expect(rows.count == 1)
        #expect(rows.first?["title"] == "kept")
        #expect(rows.first?["done"] == false)
    }

    @Test func onDiskDatabaseIsCreatedAndReopened() throws {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "deskmate-tests-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "nested/DeskMate.sqlite")

        _ = try AppDatabase.onDisk(at: url, migrations: [Self.sample])
        #expect(FileManager.default.fileExists(atPath: url.path))

        let reopened = try AppDatabase.onDisk(at: url, migrations: [Self.sample])
        #expect(try reopened.appliedMigrations() == ["sample-v1"])
    }

    @Test func defaultLocationIsInApplicationSupport() throws {
        let url = try DatabaseLocation.defaultURL()
        #expect(url.lastPathComponent == "DeskMate.sqlite")
        #expect(url.deletingLastPathComponent().lastPathComponent == "DeskMate")
        #expect(url.path.contains("/Library/Application Support/"))
    }
}
