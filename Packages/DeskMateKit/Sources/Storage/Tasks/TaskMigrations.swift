import GRDB

extension Migration {
    /// The `task` table (Plan 002). Deadline day and time are stored as local
    /// `"YYYY-MM-DD"` and `"HH:mm"` text (T1). Timestamps are whole milliseconds
    /// since 1970 (integers in the `DATETIME` columns).
    static let createTask = Migration("v1-create-task") { db in
        try db.create(table: TaskRecord.databaseTableName) { table in
            table.primaryKey("id", .text)
            table.column("title", .text).notNull()
            table.column("notes", .text).notNull().defaults(to: "")
            table.column("dueDate", .text)
                .check(sql: "dueDate IS NULL OR dueDate GLOB '[0-9][0-9][0-9][0-9]-[0-1][0-9]-[0-3][0-9]'")
            table.column("dueTime", .text)
                .check(sql: "dueTime IS NULL OR (dueDate IS NOT NULL AND dueTime GLOB '[0-2][0-9]:[0-5][0-9]')")
            table.column("priority", .integer).notNull().defaults(to: 0)
                .check(sql: "priority IN (0, 1)")
            table.column("completedAt", .datetime)
            table.column("createdAt", .datetime).notNull()
            table.column("updatedAt", .datetime).notNull()
        }
        try db.create(index: "task_on_completedAt_dueDate", on: TaskRecord.databaseTableName, columns: ["completedAt", "dueDate"])
    }
}
