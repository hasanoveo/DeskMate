import Core
import Foundation
import GRDB

/// Database row for a `Note`.
struct NoteRecord: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "note"

    var id: String
    var body: String
    var createdAt: Int64
    var updatedAt: Int64
    /// Added in `v7-add-note-project`.
    var projectId: String?
    /// Added in `v8-add-note-lock`.
    var isLocked: Bool

    /// The columns an `updateNote` change writes: the lock is changed only by `setNoteLock`, so
    /// undoing an older edit never takes a lock away (plan 015).
    static let editableColumns = ["body", "updatedAt", "projectId"]

    init(_ note: Note) {
        id = note.id.uuidString
        body = note.body
        createdAt = note.createdAt.millisecondsSince1970
        updatedAt = note.updatedAt.millisecondsSince1970
        projectId = note.projectID?.uuidString
        isLocked = note.isLocked
    }

    var note: Note? {
        guard let uuid = UUID(uuidString: id) else { return nil }
        return Note(
            id: uuid,
            body: body,
            createdAt: Date(millisecondsSince1970: createdAt),
            updatedAt: Date(millisecondsSince1970: updatedAt),
            projectID: projectId.flatMap(UUID.init(uuidString:)),
            isLocked: isLocked
        )
    }
}

/// One note ↔ tag link (T2).
struct NoteTagRecord: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "note_tag"

    var noteId: String
    var tagId: String

    init(noteID: UUID, tagID: UUID) {
        noteId = noteID.uuidString
        tagId = tagID.uuidString
    }

    var key: [String: any DatabaseValueConvertible] { ["noteId": noteId, "tagId": tagId] }
}

/// One task ↔ note link (T3).
struct TaskNoteRecord: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "task_note"

    var taskId: String
    var noteId: String

    init(taskID: UUID, noteID: UUID) {
        taskId = taskID.uuidString
        noteId = noteID.uuidString
    }

    var key: [String: any DatabaseValueConvertible] { ["taskId": taskId, "noteId": noteId] }
}

/// One note ↔ note link (plan 023, A1). The two ids are stored in order, so the same pair is
/// always the same row whichever note comes first.
struct NoteLinkRecord: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "note_link"

    var noteAId: String
    var noteBId: String

    init(noteID: UUID, otherID: UUID) {
        let ids = [noteID.uuidString, otherID.uuidString].sorted()
        noteAId = ids[0]
        noteBId = ids[1]
    }

    var key: [String: any DatabaseValueConvertible] { ["noteAId": noteAId, "noteBId": noteBId] }
}
