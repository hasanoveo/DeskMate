import Core
import Foundation
import GRDB

/// Database row for a `Project`.
struct ProjectRecord: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "project"

    var id: String
    var name: String
    var nameKey: String
    var createdAt: Int64
    var updatedAt: Int64

    init(_ project: Project) {
        id = project.id.uuidString
        name = project.name
        nameKey = project.nameKey
        createdAt = project.createdAt.millisecondsSince1970
        updatedAt = project.updatedAt.millisecondsSince1970
    }

    var project: Project? {
        guard let uuid = UUID(uuidString: id) else { return nil }
        return Project(
            id: uuid,
            name: name,
            createdAt: Date(millisecondsSince1970: createdAt),
            updatedAt: Date(millisecondsSince1970: updatedAt)
        )
    }
}

/// Database row for a `Tag`.
struct TagRecord: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "tag"

    var id: String
    var name: String
    var nameKey: String
    var createdAt: Int64

    init(_ tag: Tag) {
        id = tag.id.uuidString
        name = tag.name
        nameKey = tag.nameKey
        createdAt = tag.createdAt.millisecondsSince1970
    }

    var tag: Tag? {
        guard let uuid = UUID(uuidString: id) else { return nil }
        return Tag(id: uuid, name: name, createdAt: Date(millisecondsSince1970: createdAt))
    }
}

/// One task ↔ tag link.
struct TaskTagRecord: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "task_tag"

    var taskId: String
    var tagId: String

    init(taskID: UUID, tagID: UUID) {
        taskId = taskID.uuidString
        tagId = tagID.uuidString
    }

    var key: [String: any DatabaseValueConvertible] { ["taskId": taskId, "tagId": tagId] }
}

/// Database row for a `Subtask`.
struct SubtaskRecord: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "subtask"

    var id: String
    var taskId: String
    var title: String
    var completedAt: Int64?
    var position: Int
    var createdAt: Int64

    init(_ subtask: Subtask) {
        id = subtask.id.uuidString
        taskId = subtask.taskID.uuidString
        title = subtask.title
        completedAt = subtask.completedAt?.millisecondsSince1970
        position = subtask.position
        createdAt = subtask.createdAt.millisecondsSince1970
    }

    var subtask: Subtask? {
        guard let uuid = UUID(uuidString: id), let taskID = UUID(uuidString: taskId) else { return nil }
        return Subtask(
            id: uuid,
            taskID: taskID,
            title: title,
            completedAt: completedAt.map(Date.init(millisecondsSince1970:)),
            position: position,
            createdAt: Date(millisecondsSince1970: createdAt)
        )
    }
}
