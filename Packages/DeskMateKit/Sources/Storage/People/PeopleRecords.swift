import Core
import Foundation
import GRDB

/// Database row for a `Person` (plan 029).
struct PersonRecord: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "person"

    var id: String
    var name: String
    var nameKey: String
    var email: String
    var createdAt: Int64
    var updatedAt: Int64

    init(_ person: Person) {
        id = person.id.uuidString
        name = person.name
        nameKey = person.nameKey
        email = person.email
        createdAt = person.createdAt.millisecondsSince1970
        updatedAt = person.updatedAt.millisecondsSince1970
    }

    var person: Person? {
        guard let uuid = UUID(uuidString: id) else { return nil }
        return Person(
            id: uuid,
            name: name,
            email: email,
            createdAt: Date(millisecondsSince1970: createdAt),
            updatedAt: Date(millisecondsSince1970: updatedAt)
        )
    }
}

/// One task ↔ person link. `createdAt` is when the person was added — what the picker's
/// "recently used" goes by (P3).
struct TaskPersonRecord: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "task_person"

    var taskId: String
    var personId: String
    var createdAt: Int64

    init(taskID: UUID, personID: UUID, at date: Date) {
        taskId = taskID.uuidString
        personId = personID.uuidString
        createdAt = date.millisecondsSince1970
    }

    var key: [String: any DatabaseValueConvertible] { ["taskId": taskId, "personId": personId] }
}

/// One note ↔ person link, like `TaskPersonRecord`.
struct NotePersonRecord: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "note_person"

    var noteId: String
    var personId: String
    var createdAt: Int64

    init(noteID: UUID, personID: UUID, at date: Date) {
        noteId = noteID.uuidString
        personId = personID.uuidString
        createdAt = date.millisecondsSince1970
    }

    var key: [String: any DatabaseValueConvertible] { ["noteId": noteId, "personId": personId] }
}

extension Migration {
    /// People and their links to tasks and notes (plan 029, A1). A person stays when nothing
    /// uses them (P1). Deleting a task, a note or a person removes their links; the editor
    /// writes those removals itself, so undo brings them back.
    static let addPeople = Migration("v14-add-people") { db in
        try db.create(table: PersonRecord.databaseTableName) { table in
            table.primaryKey("id", .text)
            table.column("name", .text).notNull().check(sql: "length(trim(name)) > 0")
            table.column("nameKey", .text).notNull().unique().check(sql: "length(nameKey) > 0")
            table.column("email", .text).notNull().defaults(to: "")
            table.column("createdAt", .datetime).notNull()
            table.column("updatedAt", .datetime).notNull()
        }
        try db.create(table: TaskPersonRecord.databaseTableName) { table in
            table.column("taskId", .text).notNull()
                .references(TaskRecord.databaseTableName, onDelete: .cascade)
            table.column("personId", .text).notNull()
                .references(PersonRecord.databaseTableName, onDelete: .cascade)
            table.column("createdAt", .datetime).notNull()
            table.primaryKey(["taskId", "personId"])
        }
        try db.create(index: "task_person_on_personId", on: TaskPersonRecord.databaseTableName, columns: ["personId"])
        try db.create(table: NotePersonRecord.databaseTableName) { table in
            table.column("noteId", .text).notNull()
                .references(NoteRecord.databaseTableName, onDelete: .cascade)
            table.column("personId", .text).notNull()
                .references(PersonRecord.databaseTableName, onDelete: .cascade)
            table.column("createdAt", .datetime).notNull()
            table.primaryKey(["noteId", "personId"])
        }
        try db.create(index: "note_person_on_personId", on: NotePersonRecord.databaseTableName, columns: ["personId"])
    }
}
