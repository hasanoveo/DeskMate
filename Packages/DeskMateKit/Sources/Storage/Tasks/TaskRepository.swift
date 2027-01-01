import Core
import Foundation
import GRDB

/// Reads and writes tasks, projects, tags, subtasks and notes. All writes in the app go
/// through `TaskEditor`, which adds undo on top of this type (T4, T7).
public struct TaskRepository: Sendable {
    private let writer: any DatabaseWriter

    public init(_ database: AppDatabase) {
        writer = database.writer
    }

    // MARK: - Writes

    /// Writes all changes in one transaction: either all of them are stored or none.
    /// The search index is brought up to date in the same transaction (T3).
    public func apply(_ changes: [DataChange]) throws {
        guard !changes.isEmpty else { return }
        try writer.write { db in
            for change in changes {
                try Self.write(change, in: db)
            }
            for taskID in Set(changes.compactMap(\.searchTaskID)) {
                try SearchIndex.refreshTask(taskID, in: db)
            }
            for noteID in Set(changes.compactMap(\.searchNoteID)) {
                try SearchIndex.refreshNote(noteID, in: db)
            }
        }
    }

    /// Adds a new task, or puts a deleted one back with the same `id`.
    public func insert(_ task: TaskItem) throws {
        try apply([.insertTask(task)])
    }

    /// Replaces the stored task with the same `id`. Throws when it does not exist.
    public func update(_ task: TaskItem) throws {
        try writer.write { db in
            try TaskRecord(task).update(db)
            try SearchIndex.refreshTask(task.id, in: db)
        }
    }

    /// Removes the task and returns it as it was, so it can be restored; `nil` when missing.
    /// Its tag links and subtasks go with it.
    @discardableResult
    public func delete(id: UUID) throws -> TaskItem? {
        try writer.write { db in
            let record = try TaskRecord.fetchOne(db, key: id.uuidString)
            try TaskRecord.deleteOne(db, key: id.uuidString)
            try SearchIndex.refreshTask(id, in: db)
            return record?.task
        }
    }

    private static func write(_ change: DataChange, in db: Database) throws {
        switch change {
        case let .insertTask(task): try TaskRecord(task).insert(db)
        case let .updateTask(_, task): try TaskRecord(task).update(db)
        case let .deleteTask(task): try TaskRecord.deleteOne(db, key: task.id.uuidString)
        case let .insertProject(project): try ProjectRecord(project).insert(db)
        case let .updateProject(_, project): try ProjectRecord(project).update(db)
        case let .deleteProject(project): try ProjectRecord.deleteOne(db, key: project.id.uuidString)
        case let .insertTag(tag): try TagRecord(tag).insert(db)
        case let .updateTag(_, tag): try TagRecord(tag).update(db)
        case let .deleteTag(tag): try TagRecord.deleteOne(db, key: tag.id.uuidString)
        case let .link(taskID, tagID): try TaskTagRecord(taskID: taskID, tagID: tagID).insert(db)
        case let .unlink(taskID, tagID):
            try TaskTagRecord.deleteOne(db, key: TaskTagRecord(taskID: taskID, tagID: tagID).key)
        case let .insertSubtask(subtask): try SubtaskRecord(subtask).insert(db)
        case let .updateSubtask(_, subtask): try SubtaskRecord(subtask).update(db)
        case let .deleteSubtask(subtask): try SubtaskRecord.deleteOne(db, key: subtask.id.uuidString)
        case let .insertNote(note): try NoteRecord(note).insert(db)
        case let .updateNote(_, note): try NoteRecord(note).update(db, columns: NoteRecord.editableColumns)
        case let .deleteNote(note): try NoteRecord.deleteOne(db, key: note.id.uuidString)
        case let .linkNoteTag(noteID, tagID): try NoteTagRecord(noteID: noteID, tagID: tagID).insert(db)
        case let .unlinkNoteTag(noteID, tagID):
            try NoteTagRecord.deleteOne(db, key: NoteTagRecord(noteID: noteID, tagID: tagID).key)
        case let .linkTaskNote(taskID, noteID): try TaskNoteRecord(taskID: taskID, noteID: noteID).insert(db)
        case let .unlinkTaskNote(taskID, noteID):
            try TaskNoteRecord.deleteOne(db, key: TaskNoteRecord(taskID: taskID, noteID: noteID).key)
        case let .linkNotes(noteID, otherID): try NoteLinkRecord(noteID: noteID, otherID: otherID).insert(db)
        case let .unlinkNotes(noteID, otherID):
            try NoteLinkRecord.deleteOne(db, key: NoteLinkRecord(noteID: noteID, otherID: otherID).key)
        case let .setNoteLock(noteID, locked):
            try db.execute(
                sql: "UPDATE \(NoteRecord.databaseTableName) SET isLocked = ? WHERE id = ?",
                arguments: [locked, noteID.uuidString]
            )
        case let .insertPerson(person): try PersonRecord(person).insert(db)
        case let .updatePerson(_, person): try PersonRecord(person).update(db)
        case let .deletePerson(person): try PersonRecord.deleteOne(db, key: person.id.uuidString)
        case let .linkTaskPerson(taskID, personID, date):
            try TaskPersonRecord(taskID: taskID, personID: personID, at: date).insert(db)
        case let .unlinkTaskPerson(taskID, personID, date):
            try TaskPersonRecord.deleteOne(db, key: TaskPersonRecord(taskID: taskID, personID: personID, at: date).key)
        case let .linkNotePerson(noteID, personID, date):
            try NotePersonRecord(noteID: noteID, personID: personID, at: date).insert(db)
        case let .unlinkNotePerson(noteID, personID, date):
            try NotePersonRecord.deleteOne(db, key: NotePersonRecord(noteID: noteID, personID: personID, at: date).key)
        }
    }

    // MARK: - Reads

    public func task(id: UUID) throws -> TaskItem? {
        try writer.read { db in try TaskRecord.fetchOne(db, key: id.uuidString)?.task }
    }

    /// Every task, oldest first. Views filter and sort with `TaskViewRules`.
    public func allTasks() throws -> [TaskItem] {
        try writer.read(Self.fetchAllTasks)
    }

    public func project(id: UUID) throws -> Project? {
        try writer.read { db in try ProjectRecord.fetchOne(db, key: id.uuidString)?.project }
    }

    /// The project whose name has this key (T3), if any.
    public func project(nameKey: String) throws -> Project? {
        try writer.read { db in try ProjectRecord.filter(Column("nameKey") == nameKey).fetchOne(db)?.project }
    }

    public func tag(id: UUID) throws -> Tag? {
        try writer.read { db in try TagRecord.fetchOne(db, key: id.uuidString)?.tag }
    }

    /// The tag whose name has this key (T3), if any.
    public func tag(nameKey: String) throws -> Tag? {
        try writer.read { db in try TagRecord.filter(Column("nameKey") == nameKey).fetchOne(db)?.tag }
    }

    /// Ids of the tasks in a project.
    public func taskIDs(inProject projectID: UUID) throws -> [UUID] {
        try writer.read { db in
            try String.fetchAll(db, TaskRecord.select(TaskRecord.Columns.id).filter(TaskRecord.Columns.projectId == projectID.uuidString))
                .compactMap(UUID.init(uuidString:))
        }
    }

    /// Ids of the tasks that have a tag.
    public func taskIDs(withTag tagID: UUID) throws -> [UUID] {
        try writer.read { db in
            try String.fetchAll(db, sql: "SELECT taskId FROM task_tag WHERE tagId = ?", arguments: [tagID.uuidString])
                .compactMap(UUID.init(uuidString:))
        }
    }

    /// Ids of a task's tags.
    public func tagIDs(ofTask taskID: UUID) throws -> [UUID] {
        try writer.read { db in
            try String.fetchAll(db, sql: "SELECT tagId FROM task_tag WHERE taskId = ?", arguments: [taskID.uuidString])
                .compactMap(UUID.init(uuidString:))
        }
    }

    /// A task's subtasks, in order.
    public func subtasks(ofTask taskID: UUID) throws -> [Subtask] {
        try writer.read { db in
            try SubtaskRecord
                .filter(Column("taskId") == taskID.uuidString)
                .order(Column("position"), Column("createdAt"))
                .fetchAll(db)
                .compactMap(\.subtask)
        }
    }

    public func subtask(id: UUID) throws -> Subtask? {
        try writer.read { db in try SubtaskRecord.fetchOne(db, key: id.uuidString)?.subtask }
    }

    // MARK: - Notes

    public func note(id: UUID) throws -> Note? {
        try writer.read { db in try NoteRecord.fetchOne(db, key: id.uuidString)?.note }
    }

    /// Ids of a note's tags.
    public func tagIDs(ofNote noteID: UUID) throws -> [UUID] {
        try ids("SELECT tagId FROM note_tag WHERE noteId = ?", noteID)
    }

    /// Ids of the notes that have a tag.
    public func noteIDs(withTag tagID: UUID) throws -> [UUID] {
        try ids("SELECT noteId FROM note_tag WHERE tagId = ?", tagID)
    }

    /// Ids of the notes in a project (plan 012).
    public func noteIDs(inProject projectID: UUID) throws -> [UUID] {
        try ids("SELECT id FROM note WHERE projectId = ?", projectID)
    }

    /// Ids of the notes linked to a task.
    public func noteIDs(ofTask taskID: UUID) throws -> [UUID] {
        try ids("SELECT noteId FROM task_note WHERE taskId = ?", taskID)
    }

    /// Ids of the tasks linked to a note.
    public func taskIDs(ofNote noteID: UUID) throws -> [UUID] {
        try ids("SELECT taskId FROM task_note WHERE noteId = ?", noteID)
    }

    /// Ids of the notes linked to a note (plan 023): the link is read from both of its sides.
    public func noteIDs(linkedToNote noteID: UUID) throws -> [UUID] {
        try writer.read { db in
            try String.fetchAll(
                db,
                sql: "SELECT noteBId FROM note_link WHERE noteAId = ? UNION SELECT noteAId FROM note_link WHERE noteBId = ?",
                arguments: [noteID.uuidString, noteID.uuidString]
            ).compactMap(UUID.init(uuidString:))
        }
    }

    // MARK: - People (plan 029)

    public func person(id: UUID) throws -> Person? {
        try writer.read { db in try PersonRecord.fetchOne(db, key: id.uuidString)?.person }
    }

    /// The person whose name has this key (P10), if any.
    public func person(nameKey: String) throws -> Person? {
        try writer.read { db in try PersonRecord.filter(Column("nameKey") == nameKey).fetchOne(db)?.person }
    }

    /// A task's people and when each was added.
    public func personLinks(ofTask taskID: UUID) throws -> [(personID: UUID, at: Date)] {
        try links("SELECT personId AS id, createdAt FROM task_person WHERE taskId = ?", taskID)
    }

    /// A note's people and when each was added.
    public func personLinks(ofNote noteID: UUID) throws -> [(personID: UUID, at: Date)] {
        try links("SELECT personId AS id, createdAt FROM note_person WHERE noteId = ?", noteID)
    }

    /// The tasks a person is on and when they were added.
    public func taskLinks(ofPerson personID: UUID) throws -> [(taskID: UUID, at: Date)] {
        try links("SELECT taskId AS id, createdAt FROM task_person WHERE personId = ?", personID).map { ($0.0, $0.1) }
    }

    /// The notes a person is on and when they were added.
    public func noteLinks(ofPerson personID: UUID) throws -> [(noteID: UUID, at: Date)] {
        try links("SELECT noteId AS id, createdAt FROM note_person WHERE personId = ?", personID).map { ($0.0, $0.1) }
    }

    private func links(_ sql: String, _ argument: UUID) throws -> [(personID: UUID, at: Date)] {
        try writer.read { db in
            try Row.fetchAll(db, sql: sql, arguments: [argument.uuidString]).compactMap { row in
                guard let id = UUID(uuidString: row["id"]) else { return nil }
                return (id, Date(millisecondsSince1970: row["createdAt"]))
            }
        }
    }

    private func ids(_ sql: String, _ argument: UUID) throws -> [UUID] {
        try writer.read { db in
            try String.fetchAll(db, sql: sql, arguments: [argument.uuidString]).compactMap(UUID.init(uuidString:))
        }
    }

    /// Everything at once (T9).
    public func library() throws -> TaskLibrary {
        try writer.read(Self.fetchLibrary)
    }

    // MARK: - Live updates

    /// Everything now and after each change (T9).
    public func libraryUpdates() -> AsyncThrowingStream<TaskLibrary, any Error> {
        Self.stream(ValueObservation.tracking(Self.fetchLibrary).removeDuplicates().values(in: writer))
    }

    private static func stream<Value: Sendable>(
        _ values: AsyncValueObservation<Value>
    ) -> AsyncThrowingStream<Value, any Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    for try await value in values {
                        continuation.yield(value)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    @Sendable private static func fetchAllTasks(_ db: Database) throws -> [TaskItem] {
        try TaskRecord
            .order(TaskRecord.Columns.createdAt, TaskRecord.Columns.id)
            .fetchAll(db)
            .compactMap(\.task)
    }

    @Sendable private static func fetchLibrary(_ db: Database) throws -> TaskLibrary {
        let tasks = try fetchAllTasks(db)
        let projects = try ProjectRecord.order(Column("createdAt"), Column("id")).fetchAll(db).compactMap(\.project)
        let tags = try TagRecord.order(Column("createdAt"), Column("id")).fetchAll(db).compactMap(\.tag)
        var tagIDsByTask: [UUID: Set<UUID>] = [:]
        for link in try TaskTagRecord.fetchAll(db) {
            guard let taskID = UUID(uuidString: link.taskId), let tagID = UUID(uuidString: link.tagId) else { continue }
            tagIDsByTask[taskID, default: []].insert(tagID)
        }
        var subtasksByTask: [UUID: [Subtask]] = [:]
        for subtask in try SubtaskRecord.order(Column("position"), Column("createdAt")).fetchAll(db).compactMap(\.subtask) {
            subtasksByTask[subtask.taskID, default: []].append(subtask)
        }
        let notes = try NoteRecord.order(Column("createdAt"), Column("id")).fetchAll(db).compactMap(\.note)
        var tagIDsByNote: [UUID: Set<UUID>] = [:]
        for link in try NoteTagRecord.fetchAll(db) {
            guard let noteID = UUID(uuidString: link.noteId), let tagID = UUID(uuidString: link.tagId) else { continue }
            tagIDsByNote[noteID, default: []].insert(tagID)
        }
        var noteIDsByTask: [UUID: Set<UUID>] = [:]
        for link in try TaskNoteRecord.fetchAll(db) {
            guard let taskID = UUID(uuidString: link.taskId), let noteID = UUID(uuidString: link.noteId) else { continue }
            noteIDsByTask[taskID, default: []].insert(noteID)
        }
        let notePairs = try NoteLinkRecord.fetchAll(db).compactMap { link -> (UUID, UUID)? in
            guard let first = UUID(uuidString: link.noteAId), let second = UUID(uuidString: link.noteBId) else { return nil }
            return (first, second)
        }
        let people = try PersonRecord.order(Column("createdAt"), Column("id")).fetchAll(db).compactMap(\.person)
        var personIDsByTask: [UUID: Set<UUID>] = [:]
        var personIDsByNote: [UUID: Set<UUID>] = [:]
        var personLinkedAt: [UUID: Date] = [:]
        func used(_ personID: UUID, at milliseconds: Int64) {
            let date = Date(millisecondsSince1970: milliseconds)
            if personLinkedAt[personID].map({ $0 < date }) ?? true { personLinkedAt[personID] = date }
        }
        for link in try TaskPersonRecord.fetchAll(db) {
            guard let taskID = UUID(uuidString: link.taskId), let personID = UUID(uuidString: link.personId) else { continue }
            personIDsByTask[taskID, default: []].insert(personID)
            used(personID, at: link.createdAt)
        }
        for link in try NotePersonRecord.fetchAll(db) {
            guard let noteID = UUID(uuidString: link.noteId), let personID = UUID(uuidString: link.personId) else { continue }
            personIDsByNote[noteID, default: []].insert(personID)
            used(personID, at: link.createdAt)
        }
        return TaskLibrary(
            tasks: tasks,
            projects: projects,
            tags: tags,
            tagIDsByTask: tagIDsByTask,
            subtasksByTask: subtasksByTask,
            notes: notes,
            tagIDsByNote: tagIDsByNote,
            noteIDsByTask: noteIDsByTask,
            noteIDsByNote: TaskLibrary.noteLinks(notePairs),
            people: people,
            personIDsByTask: personIDsByTask,
            personIDsByNote: personIDsByNote,
            personLinkedAt: personLinkedAt
        )
    }
}
