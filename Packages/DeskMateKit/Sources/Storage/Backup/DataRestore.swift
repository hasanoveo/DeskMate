import Core
import Foundation
import GRDB

/// Why a file picked for a restore cannot be used, in terms the user is told (plan 006).
public enum BackupProblem: Error, Equatable, Sendable {
    /// Not a database at all, or not this app's.
    case notABackup
    /// Made by a newer version of the app: it has changes this version does not know.
    case newerVersion
    /// A backup that does not pass SQLite's own checks.
    case damaged
}

/// Replacing all data with a backup (plan 006, T10), in two stages: `inspect` looks at the
/// chosen file and changes nothing; `restore` runs only after the user has agreed.
public enum DataRestore {
    /// A backup that was looked at and can be restored: a private copy of the chosen
    /// file, already brought up to the current schema.
    public struct Candidate: Sendable {
        public let taskCount: Int
        public let noteCount: Int
        /// The working folder of this candidate and the copy inside it.
        let folder: URL
        let copy: URL

        /// Removes the private copy. Call when the candidate is restored or given up.
        public func discard() {
            try? FileManager.default.removeItem(at: folder)
        }
    }

    /// Checks the file at `url` and prepares it for a restore. The file itself is only
    /// read: all work happens on a copy in `workingDirectory` — App Sandbox gives access
    /// to the chosen file alone, and an older backup is migrated in the copy.
    /// Throws a `BackupProblem` when the file is not a usable backup.
    public static func inspect(
        _ url: URL,
        workingDirectory: URL = FileManager.default.temporaryDirectory,
        migrations: [Migration] = Migration.all
    ) throws -> Candidate {
        let files = FileManager.default
        let folder = workingDirectory.appending(path: "Restore-\(UUID().uuidString)", directoryHint: .isDirectory)
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        do {
            let copy = folder.appending(path: "backup.sqlite", directoryHint: .notDirectory)
            try files.copyItem(at: url, to: copy)
            guard try hasSQLiteHeader(copy) else { throw BackupProblem.notABackup }
            do {
                let counts = try check(copy, migrations: migrations)
                return Candidate(taskCount: counts.tasks, noteCount: counts.notes, folder: folder, copy: copy)
            } catch is DatabaseError {
                // It claims to be a database and SQLite cannot read it.
                throw BackupProblem.damaged
            }
        } catch {
            try? files.removeItem(at: folder)
            throw error
        }
    }

    /// Replaces everything in `database` with the candidate's data, in one transaction:
    /// when anything fails, the database stays exactly as it was. The search index is
    /// built again from the restored rows, so it follows this version's rules (D-040).
    ///
    /// - Parameter safetyURL: Where a copy of the current data is written first, so a
    ///   restore done by mistake can be taken back; `nil` skips the copy.
    public static func restore(
        _ candidate: Candidate,
        into database: AppDatabase,
        safetyCopyAt safetyURL: URL?,
        workingDirectory: URL = FileManager.default.temporaryDirectory
    ) throws {
        if let safetyURL {
            try FileManager.default.createDirectory(at: safetyURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try DataBackup.write(database, to: safetyURL, workingDirectory: workingDirectory)
        }
        // A database cannot be attached inside a transaction; the replacement itself is one.
        try database.writer.writeWithoutTransaction { db in
            try db.execute(sql: "ATTACH DATABASE ? AS restored", arguments: [candidate.copy.path])
            defer { try? db.execute(sql: "DETACH DATABASE restored") }
            try db.inTransaction {
                for table in tables.reversed() {
                    try db.execute(sql: "DELETE FROM main.\"\(table)\"")
                }
                for table in tables {
                    let columns = try db.columns(in: table).map { "\"\($0.name)\"" }.joined(separator: ", ")
                    try db.execute(sql: "INSERT INTO main.\"\(table)\" (\(columns)) SELECT \(columns) FROM restored.\"\(table)\"")
                }
                try SearchIndex.rebuild(in: db)
                return .commit
            }
        }
    }

    /// Every table with the user's data, parents before the tables that point to them.
    static let tables: [String] = [
        ProjectRecord.databaseTableName,
        TagRecord.databaseTableName,
        TaskRecord.databaseTableName,
        NoteRecord.databaseTableName,
        NoteReadingPositionRecord.databaseTableName,
        SubtaskRecord.databaseTableName,
        TaskTagRecord.databaseTableName,
        NoteTagRecord.databaseTableName,
        TaskNoteRecord.databaseTableName,
        NoteLinkRecord.databaseTableName,
        // People and their links (plan 029).
        PersonRecord.databaseTableName,
        TaskPersonRecord.databaseTableName,
        NotePersonRecord.databaseTableName,
        AttachmentRecord.databaseTableName,
        LinkPreviewRecord.databaseTableName,
        AgentMemoryRecord.databaseTableName,
    ]

    // MARK: - Checks

    /// Every SQLite database file starts with these 16 bytes.
    private static let sqliteHeader = Data("SQLite format 3\u{0}".utf8)

    private static func hasSQLiteHeader(_ url: URL) throws -> Bool {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        return try handle.read(upToCount: sqliteHeader.count) == sqliteHeader
    }

    /// Checks the copy, migrates it when it is older, and counts what it holds.
    private static func check(_ copy: URL, migrations: [Migration]) throws -> (tasks: Int, notes: Int) {
        let queue = try DatabaseQueue(path: copy.path)
        defer { try? queue.close() }
        try queue.read { db in
            guard try String.fetchAll(db, sql: "PRAGMA integrity_check") == ["ok"] else { throw BackupProblem.damaged }
            guard try db.tableExists("grdb_migrations") else { throw BackupProblem.notABackup }
            let applied = Set(try String.fetchAll(db, sql: "SELECT identifier FROM grdb_migrations"))
            let known = migrations.map(\.identifier)
            guard let first = known.first, applied.contains(first) else { throw BackupProblem.notABackup }
            guard applied.isSubset(of: known) else { throw BackupProblem.newerVersion }
            guard try Row.fetchOne(db, sql: "PRAGMA foreign_key_check") == nil else { throw BackupProblem.damaged }
        }
        // An older backup is brought up to date here, in the copy.
        _ = try AppDatabase(queue, migrations: migrations)
        return try queue.read { db in
            (
                try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM \(TaskRecord.databaseTableName)") ?? 0,
                try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM \(NoteRecord.databaseTableName)") ?? 0
            )
        }
    }
}
