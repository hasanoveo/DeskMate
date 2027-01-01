import Core
import Foundation
import GRDB

/// Database row for a `TaskItem`. Kept inside Storage so Core stays free of GRDB.
struct TaskRecord: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "task"

    var id: String
    var title: String
    var notes: String
    var dueDate: String?
    var dueTime: String?
    var priority: Int
    var projectId: String?
    // Timestamps as whole milliseconds since 1970: exact round trips (see `Date+Milliseconds`).
    var completedAt: Int64?
    var createdAt: Int64
    var updatedAt: Int64

    enum Columns {
        static let id = Column(CodingKeys.id)
        static let createdAt = Column(CodingKeys.createdAt)
        static let projectId = Column(CodingKeys.projectId)
    }

    init(_ task: TaskItem) {
        id = task.id.uuidString
        title = task.title
        notes = task.notes
        dueDate = task.deadline?.day.storageString
        dueTime = task.deadline?.time?.storageString
        priority = task.priority.rawValue
        projectId = task.projectID?.uuidString
        completedAt = task.completedAt?.millisecondsSince1970
        createdAt = task.createdAt.millisecondsSince1970
        updatedAt = task.updatedAt.millisecondsSince1970
    }

    /// The task this row describes. Unreadable values fall back safely: an unknown
    /// priority becomes `normal`, an unreadable deadline is dropped.
    var task: TaskItem? {
        guard let uuid = UUID(uuidString: id) else { return nil }
        let deadline = dueDate.flatMap(LocalDay.init(storageString:)).map { day in
            Deadline(day: day, time: dueTime.flatMap(TimeOfDay.init(storageString:)))
        }
        return TaskItem(
            id: uuid,
            title: title,
            notes: notes,
            deadline: deadline,
            priority: TaskPriority(rawValue: priority) ?? .normal,
            projectID: projectId.flatMap(UUID.init(uuidString:)),
            completedAt: completedAt.map(Date.init(millisecondsSince1970:)),
            createdAt: Date(millisecondsSince1970: createdAt),
            updatedAt: Date(millisecondsSince1970: updatedAt)
        )
    }
}
