import GRDB

extension Migration {
    /// Projects (Plan 003, T1): a task belongs to at most one. Deleting a project keeps
    /// its tasks without a project.
    static let createProject = Migration("v2-create-project") { db in
        try db.create(table: ProjectRecord.databaseTableName) { table in
            table.primaryKey("id", .text)
            table.column("name", .text).notNull().check(sql: "length(trim(name)) > 0")
            table.column("nameKey", .text).notNull().unique().check(sql: "length(nameKey) > 0")
            table.column("createdAt", .datetime).notNull()
            table.column("updatedAt", .datetime).notNull()
        }
        try db.alter(table: TaskRecord.databaseTableName) { table in
            table.add(column: "projectId", .text).references(ProjectRecord.databaseTableName, onDelete: .setNull)
        }
        try db.create(index: "task_on_projectId", on: TaskRecord.databaseTableName, columns: ["projectId"])
    }

    /// Tags and the task ↔ tag link (T2). Notes get their own link table in Plan 005.
    static let createTag = Migration("v3-create-tag") { db in
        try db.create(table: TagRecord.databaseTableName) { table in
            table.primaryKey("id", .text)
            table.column("name", .text).notNull().check(sql: "length(trim(name)) > 0")
            table.column("nameKey", .text).notNull().unique().check(sql: "length(nameKey) > 0")
            table.column("createdAt", .datetime).notNull()
        }
        try db.create(table: TaskTagRecord.databaseTableName) { table in
            table.column("taskId", .text).notNull()
                .references(TaskRecord.databaseTableName, onDelete: .cascade)
            table.column("tagId", .text).notNull()
                .references(TagRecord.databaseTableName, onDelete: .cascade)
            table.primaryKey(["taskId", "tagId"])
        }
        try db.create(index: "task_tag_on_tagId", on: TaskTagRecord.databaseTableName, columns: ["tagId"])
    }

    /// A task's checklist (T5).
    static let createSubtask = Migration("v4-create-subtask") { db in
        try db.create(table: SubtaskRecord.databaseTableName) { table in
            table.primaryKey("id", .text)
            table.column("taskId", .text).notNull()
                .references(TaskRecord.databaseTableName, onDelete: .cascade)
            table.column("title", .text).notNull()
            table.column("completedAt", .datetime)
            table.column("position", .integer).notNull()
            table.column("createdAt", .datetime).notNull()
        }
        try db.create(index: "subtask_on_taskId_position", on: SubtaskRecord.databaseTableName, columns: ["taskId", "position"])
    }
}
