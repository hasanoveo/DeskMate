import Core
import Foundation
import GRDB

/// Where a note was being read (plan 019): the character at the top of the view and the cursor,
/// as UTF-16 offsets in its text. Kept apart from the note — it is not a change of the note: no
/// undo step, no new date, and the library the views watch does not read it.
public struct NoteReadingPosition: Hashable, Sendable {
    public let noteID: UUID
    /// The first character of the line at the top of the view.
    public var top: Int
    /// The cursor, when the note's text had the keyboard.
    public var cursor: Int?
    public var updatedAt: Date

    public init(noteID: UUID, top: Int, cursor: Int?, updatedAt: Date) {
        self.noteID = noteID
        self.top = top
        self.cursor = cursor
        self.updatedAt = updatedAt
    }
}

/// Reads and writes reading positions. One row per note; deleting the note deletes it.
public struct NoteReadingPositions: Sendable {
    private let writer: any DatabaseWriter

    public init(_ database: AppDatabase) {
        writer = database.writer
    }

    public func position(of noteID: UUID) throws -> NoteReadingPosition? {
        try writer.read { db in try NoteReadingPositionRecord.fetchOne(db, key: noteID.uuidString)?.position }
    }

    /// Keeps `position` in place of the note's earlier one. A note that is gone keeps none.
    public func save(_ position: NoteReadingPosition) throws {
        try writer.write { db in
            guard try NoteRecord.exists(db, key: position.noteID.uuidString) else { return }
            try NoteReadingPositionRecord(position).save(db)
        }
    }
}

struct NoteReadingPositionRecord: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "note_reading_position"

    var noteId: String
    var top: Int
    var cursor: Int?
    var updatedAt: Int64

    init(_ position: NoteReadingPosition) {
        noteId = position.noteID.uuidString
        top = max(position.top, 0)
        cursor = position.cursor.map { max($0, 0) }
        updatedAt = position.updatedAt.millisecondsSince1970
    }

    var position: NoteReadingPosition? {
        guard let id = UUID(uuidString: noteId) else { return nil }
        return NoteReadingPosition(noteID: id, top: top, cursor: cursor, updatedAt: Date(millisecondsSince1970: updatedAt))
    }
}

extension Migration {
    /// Where each note was being read (plan 019, step 7). Deleting the note removes it.
    static let addNoteReadingPosition = Migration("v10-add-note-reading-position") { db in
        try db.create(table: NoteReadingPositionRecord.databaseTableName) { table in
            table.primaryKey("noteId", .text)
                .references(NoteRecord.databaseTableName, onDelete: .cascade)
            table.column("top", .integer).notNull()
            table.column("cursor", .integer)
            table.column("updatedAt", .datetime).notNull()
        }
    }
}
