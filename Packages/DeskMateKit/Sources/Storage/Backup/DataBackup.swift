import Core
import Foundation
import GRDB

/// A backup: the whole database as one file, where the user wants it (plan 006, T9).
public enum DataBackup {
    /// Writes a consistent copy of `database` — everything stored, also what has not left
    /// the write-ahead log yet — to `url`, replacing a file that is already there.
    ///
    /// The copy is made in `workingDirectory` first and only then put at `url`: SQLite wants
    /// to create helper files next to a database it writes, which App Sandbox does not allow
    /// beside a file the user picked, and a backup must never be left half-written.
    public static func write(
        _ database: AppDatabase,
        to url: URL,
        workingDirectory: URL = FileManager.default.temporaryDirectory
    ) throws {
        let files = FileManager.default
        let folder = workingDirectory.appending(path: "Backup-\(UUID().uuidString)", directoryHint: .isDirectory)
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: folder) }

        let copy = folder.appending(path: "backup.sqlite", directoryHint: .notDirectory)
        try database.writer.vacuum(into: copy.path)
        try removeChats(from: copy)
        try FileDelivery.place(copy, at: url)
    }

    /// Conversations with the agent stay out of backups (plan 011): they are kept only for their
    /// retention, and a backup is kept for good. The copy is compacted again, so nothing of them is left.
    static func removeChats(from copy: URL) throws {
        let queue = try DatabaseQueue(path: copy.path, configuration: AppDatabase.configuration)
        defer { try? queue.close() }
        try queue.writeWithoutTransaction { db in
            guard try db.tableExists(ChatRecord.databaseTableName) else { return }
            try db.execute(sql: "DELETE FROM \(ChatTurnRecord.databaseTableName)")
            try db.execute(sql: "DELETE FROM \(ChatRecord.databaseTableName)")
            try db.execute(sql: "VACUUM")
        }
    }
}

extension DatabaseLocation {
    static let safetyFolderName = "Safety"
    static let safetyFileName = "before-restore.sqlite"

    /// Where the copy of the data from before the last restore is kept (T10): next to the
    /// database, `Application Support/DeskMate/Safety/before-restore.sqlite`.
    public static func safetyCopyURL(fileManager: FileManager = .default) throws -> URL {
        try defaultURL(fileManager: fileManager)
            .deletingLastPathComponent()
            .appending(path: safetyFolderName, directoryHint: .isDirectory)
            .appending(path: safetyFileName, directoryHint: .notDirectory)
    }
}
