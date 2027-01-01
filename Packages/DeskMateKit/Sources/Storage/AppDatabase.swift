import Foundation
import GRDB

/// The app's local SQLite database (D-010). Opening it brings the schema up to date.
public final class AppDatabase: Sendable {
    /// Read/write access for repositories.
    public let writer: any DatabaseWriter

    /// Opens `writer` and applies every migration that has not run yet.
    /// Migrations that already ran are skipped, so opening is safe to repeat.
    public init(_ writer: any DatabaseWriter, migrations: [Migration] = Migration.all) throws {
        self.writer = writer
        try Self.migrator(for: migrations).migrate(writer)
    }

    /// A database that lives only in memory. For tests and previews.
    public static func inMemory(migrations: [Migration] = Migration.all) throws -> AppDatabase {
        try AppDatabase(DatabaseQueue(configuration: configuration), migrations: migrations)
    }

    /// The database file at `url`, created on first use.
    public static func onDisk(at url: URL, migrations: [Migration] = Migration.all) throws -> AppDatabase {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        return try AppDatabase(DatabasePool(path: url.path, configuration: configuration), migrations: migrations)
    }

    /// Every connection overwrites what is deleted (plan 011, Q8): a deleted conversation or memory
    /// does not stay readable in the file's free pages.
    public static var configuration: Configuration {
        var configuration = Configuration()
        configuration.prepareDatabase { db in
            try db.execute(sql: "PRAGMA secure_delete = ON")
        }
        return configuration
    }

    /// Identifiers of the migrations applied so far, in order ("v10" after "v9").
    public func appliedMigrations() throws -> [String] {
        try writer.read { db in try Self.migrator(for: []).appliedIdentifiers(db) }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    static func migrator(for migrations: [Migration]) -> DatabaseMigrator {
        var migrator = DatabaseMigrator()
        for migration in migrations {
            migrator.registerMigration(migration.identifier, migrate: migration.apply)
        }
        return migrator
    }
}
