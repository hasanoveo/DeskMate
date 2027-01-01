import Core
import Foundation
import GRDB

/// The full-text index (T1): one FTS5 table for every kind of item. A row holds the
/// folded title and body (T2); `kind` and `itemId` are stored but not searched.
/// A task's body is its notes and its subtask titles, one per line; a note's title is its
/// first line and its body the rest of its text.
enum SearchIndex {
    static let tableName = "search_index"

    /// Writes the task's row again from the stored task and subtasks, or removes it when
    /// the task no longer exists. Runs inside the caller's transaction (T3).
    static func refreshTask(_ id: UUID, in db: Database) throws {
        try db.execute(
            sql: "DELETE FROM search_index WHERE kind = ? AND itemId = ?",
            arguments: [SearchHit.Kind.task.rawValue, id.uuidString]
        )
        guard let row = try Row.fetchOne(db, sql: "SELECT title, notes FROM task WHERE id = ?", arguments: [id.uuidString]) else {
            return
        }
        let subtasks = try String.fetchAll(
            db,
            sql: "SELECT title FROM subtask WHERE taskId = ? ORDER BY position, createdAt",
            arguments: [id.uuidString]
        )
        let title: String = row["title"]
        let notes: String = row["notes"]
        let body = ([notes] + subtasks).joined(separator: "\n")
        try db.execute(
            sql: "INSERT INTO search_index (kind, itemId, title, body) VALUES (?, ?, ?, ?)",
            arguments: [SearchHit.Kind.task.rawValue, id.uuidString, SearchText.indexed(title), SearchText.indexed(body)]
        )
    }

    /// Writes the note's row again from the stored note, or removes it when the note no
    /// longer exists (plan 005, T13). The title is the note's first line; the body is the rest —
    /// empty for a locked note, which is found by its title only (plan 015).
    static func refreshNote(_ id: UUID, in db: Database) throws {
        try db.execute(
            sql: "DELETE FROM search_index WHERE kind = ? AND itemId = ?",
            arguments: [SearchHit.Kind.note.rawValue, id.uuidString]
        )
        guard let row = try Row.fetchOne(db, sql: "SELECT body, isLocked FROM note WHERE id = ?", arguments: [id.uuidString]) else {
            return
        }
        let body: String = row["body"]
        let isLocked: Bool = row["isLocked"]
        try db.execute(
            sql: "INSERT INTO search_index (kind, itemId, title, body) VALUES (?, ?, ?, ?)",
            arguments: [
                SearchHit.Kind.note.rawValue, id.uuidString,
                SearchText.indexed(NoteText.title(of: body)),
                isLocked ? "" : SearchText.indexed(NoteText.textAfterTitle(of: body)),
            ]
        )
    }

    /// Indexes every stored task (the migration fills the index with this).
    static func refreshAllTasks(in db: Database) throws {
        for id in try String.fetchAll(db, sql: "SELECT id FROM task").compactMap(UUID.init(uuidString:)) {
            try refreshTask(id, in: db)
        }
    }

    /// Empties the index and writes it again from every stored task and note (a restore
    /// replaces all rows at once, plan 006).
    static func rebuild(in db: Database) throws {
        try db.execute(sql: "DELETE FROM search_index")
        try refreshAllTasks(in: db)
        for id in try String.fetchAll(db, sql: "SELECT id FROM note").compactMap(UUID.init(uuidString:)) {
            try refreshNote(id, in: db)
        }
    }
}

extension Migration {
    /// The search index (Plan 004, T1–T2), filled with the tasks already stored.
    /// Words are folded in Swift before they are stored, because SQLite's own folding
    /// keeps "ə" and "ı".
    static let createSearchIndex = Migration("v5-create-search-index") { db in
        try db.execute(sql: """
            CREATE VIRTUAL TABLE search_index USING fts5(
                kind UNINDEXED,
                itemId UNINDEXED,
                title,
                body,
                tokenize = 'unicode61 remove_diacritics 2'
            )
            """)
        try SearchIndex.refreshAllTasks(in: db)
    }
}

extension DataChange {
    /// The task whose searchable text this change touches; `nil` when it touches none
    /// (completion, deadline, projects, tags).
    var searchTaskID: UUID? {
        switch self {
        case let .insertTask(task), let .deleteTask(task): task.id
        case let .updateTask(old, new): old.title != new.title || old.notes != new.notes ? new.id : nil
        case let .insertSubtask(subtask), let .deleteSubtask(subtask): subtask.taskID
        case let .updateSubtask(old, new): old.title != new.title ? new.taskID : nil
        case .insertProject, .updateProject, .deleteProject,
             .insertTag, .updateTag, .deleteTag, .link, .unlink,
             .insertNote, .updateNote, .deleteNote, .linkNoteTag, .unlinkNoteTag,
             .linkTaskNote, .unlinkTaskNote, .linkNotes, .unlinkNotes, .setNoteLock,
             .insertPerson, .updatePerson, .deletePerson, .linkTaskPerson, .unlinkTaskPerson,
             .linkNotePerson, .unlinkNotePerson: nil
        }
    }

    /// The note whose searchable text this change touches; `nil` when it touches none
    /// (tags and links are not searched).
    var searchNoteID: UUID? {
        switch self {
        case let .insertNote(note), let .deleteNote(note): note.id
        case let .updateNote(old, new): old.body != new.body ? new.id : nil
        case let .setNoteLock(noteID, _): noteID
        default: nil
        }
    }
}
