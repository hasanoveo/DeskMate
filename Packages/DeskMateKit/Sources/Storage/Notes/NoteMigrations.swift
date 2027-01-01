import GRDB

extension Migration {
    /// Notes, their tags and the task ↔ note links (Plan 005, T1–T3). A note is one text;
    /// its title is not stored. Timestamps are whole milliseconds since 1970, as for tasks.
    /// Deleting a task or a note removes their links and leaves the other side.
    static let createNotes = Migration("v6-create-notes") { db in
        try db.create(table: NoteRecord.databaseTableName) { table in
            table.primaryKey("id", .text)
            table.column("body", .text).notNull().defaults(to: "")
            table.column("createdAt", .datetime).notNull()
            table.column("updatedAt", .datetime).notNull()
        }
        try db.create(index: "note_on_updatedAt", on: NoteRecord.databaseTableName, columns: ["updatedAt"])

        try db.create(table: NoteTagRecord.databaseTableName) { table in
            table.column("noteId", .text).notNull()
                .references(NoteRecord.databaseTableName, onDelete: .cascade)
            table.column("tagId", .text).notNull()
                .references(TagRecord.databaseTableName, onDelete: .cascade)
            table.primaryKey(["noteId", "tagId"])
        }
        try db.create(index: "note_tag_on_tagId", on: NoteTagRecord.databaseTableName, columns: ["tagId"])

        try db.create(table: TaskNoteRecord.databaseTableName) { table in
            table.column("taskId", .text).notNull()
                .references(TaskRecord.databaseTableName, onDelete: .cascade)
            table.column("noteId", .text).notNull()
                .references(NoteRecord.databaseTableName, onDelete: .cascade)
            table.primaryKey(["taskId", "noteId"])
        }
        try db.create(index: "task_note_on_noteId", on: TaskNoteRecord.databaseTableName, columns: ["noteId"])
    }

    /// A note belongs to at most one project, like a task (plan 012, T1). Deleting the
    /// project keeps its notes without one. Existing notes start without a project.
    static let addNoteProject = Migration("v7-add-note-project") { db in
        try db.alter(table: NoteRecord.databaseTableName) { table in
            table.add(column: "projectId", .text).references(ProjectRecord.databaseTableName, onDelete: .setNull)
        }
        try db.create(index: "note_on_projectId", on: NoteRecord.databaseTableName, columns: ["projectId"])
    }

    /// A note may be locked: its text is shown only after Touch ID or the Mac password (plan
    /// 015, step 1). Existing notes start unlocked.
    static let addNoteLock = Migration("v8-add-note-lock") { db in
        try db.alter(table: NoteRecord.databaseTableName) { table in
            table.add(column: "isLocked", .boolean).notNull().defaults(to: false)
        }
    }

    /// Note ↔ note links (plan 023, A1). A link has no direction and is one row: the smaller id
    /// is always `noteAId`, so A–B and B–A are the same row and a note cannot link to itself.
    /// Deleting either note removes the link and leaves the other note.
    static let createNoteLink = Migration("v13-create-note-link") { db in
        try db.create(table: NoteLinkRecord.databaseTableName) { table in
            table.column("noteAId", .text).notNull()
                .references(NoteRecord.databaseTableName, onDelete: .cascade)
            table.column("noteBId", .text).notNull()
                .references(NoteRecord.databaseTableName, onDelete: .cascade)
            table.primaryKey(["noteAId", "noteBId"])
            table.check(sql: "noteAId < noteBId")
        }
        try db.create(index: "note_link_on_noteBId", on: NoteLinkRecord.databaseTableName, columns: ["noteBId"])
    }
}
