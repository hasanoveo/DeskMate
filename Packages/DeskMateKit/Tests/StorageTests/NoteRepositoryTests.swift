import Core
import Foundation
import GRDB
import Testing
@testable import Storage

/// The notes tables, their change list and the library with notes (plan 005, step 3).
@Suite struct NoteRepositoryTests {
    static let created = Date(timeIntervalSince1970: 1_795_687_200)

    let database: AppDatabase
    let repository: TaskRepository

    init() throws {
        database = try AppDatabase.inMemory()
        repository = TaskRepository(database)
    }

    func note(_ body: String = "# Meeting notes\nBudget split agreed", changed offset: Double = 0) -> Note {
        Note(body: body, createdAt: Self.created, updatedAt: Self.created.addingTimeInterval(offset))
    }

    func task(_ title: String = "Sample task") -> TaskItem {
        TaskItem(title: title, createdAt: Self.created)
    }

    func tag(_ name: String = "meeting") -> Tag {
        Tag(name: name, createdAt: Self.created)
    }

    func count(_ table: String) throws -> Int {
        try database.writer.read { db in try Int.fetchOne(db, sql: "SELECT count(*) FROM \(table)") ?? 0 }
    }

    // MARK: - Migration

    @Test func migrationCreatesTheNoteTables() throws {
        #expect(try database.appliedMigrations().contains("v6-create-notes"))
        let tables = try database.writer.read { db in
            try ["note", "note_tag", "task_note"].map { try db.tableExists($0) }
        }
        #expect(tables == [true, true, true])
        #expect(try repository.library().notes.isEmpty)
    }

    @Test func plan004DatabaseIsUpgradedAndKeepsItsTasksAndIndex() async throws {
        // A Plan 004 database: everything up to the search index, with a tagged task in it.
        let queue = try DatabaseQueue()
        let old = try AppDatabase(queue, migrations: Array(Migration.all.prefix(5)))
        let task = task("Rüblük hesabat")
        let tag = tag()
        try TaskRepository(old).apply([.insertTag(tag), .insertTask(task), .link(taskID: task.id, tagID: tag.id)])

        let upgraded = try AppDatabase(queue)
        #expect(try upgraded.appliedMigrations() == Migration.all.map(\.identifier))
        let library = try TaskRepository(upgraded).library()
        #expect(library.tasks == [task])
        #expect(library.tagIDsByTask == [task.id: [tag.id]])
        #expect(library.notes.isEmpty)
        let query = try #require(SearchQuery("rubluk"))
        #expect(try await SearchRepository(upgraded).search(query, limit: 5).map(\.id) == [task.id])

        // Opening again is harmless.
        let reopened = try AppDatabase(queue)
        #expect(try reopened.appliedMigrations() == Migration.all.map(\.identifier))
        #expect(try TaskRepository(reopened).library().tasks == [task])
    }

    // MARK: - Changes and their inverses

    @Test func noteIsStoredAndReadBackExactly() throws {
        let note = Note(
            body: "# Görüş qeydləri\n\nƏməliyyat **planı**\n- [ ] Şablon\n",
            createdAt: Self.created,
            updatedAt: Date(millisecondsSince1970: 1_795_687_290_123)
        )
        try repository.apply([.insertNote(note)])
        #expect(try repository.note(id: note.id) == note)
        #expect(try repository.library().notes == [note])
        #expect(try repository.note(id: UUID()) == nil)
    }

    @Test func noteChangesAreUndoneByTheirInverse() throws {
        let note = note()
        var edited = note
        edited.body = "# Meeting notes\nRewritten"
        edited.updatedAt = Self.created.addingTimeInterval(60)

        let insert: [DataChange] = [.insertNote(note)]
        try repository.apply(insert)
        let update: [DataChange] = [.updateNote(old: note, new: edited)]
        try repository.apply(update)
        #expect(try repository.note(id: note.id) == edited)
        try repository.apply(update.inverse)
        #expect(try repository.note(id: note.id) == note)
        try repository.apply(insert.inverse)
        #expect(try repository.note(id: note.id) == nil)
        #expect(try count("note") == 0)
    }

    @Test func tagAndTaskLinksAreWrittenAndUndone() throws {
        let note = note()
        let task = task()
        let tag = tag()
        let changes: [DataChange] = [
            .insertNote(note), .insertTask(task), .insertTag(tag),
            .linkNoteTag(noteID: note.id, tagID: tag.id),
            .linkTaskNote(taskID: task.id, noteID: note.id),
        ]
        try repository.apply(changes)
        #expect(try repository.tagIDs(ofNote: note.id) == [tag.id])
        #expect(try repository.noteIDs(withTag: tag.id) == [note.id])
        #expect(try repository.noteIDs(ofTask: task.id) == [note.id])
        #expect(try repository.taskIDs(ofNote: note.id) == [task.id])
        let library = try repository.library()
        #expect(library.tagIDsByNote == [note.id: [tag.id]])
        #expect(library.noteIDsByTask == [task.id: [note.id]])
        #expect(library.tagIDsByTask.isEmpty)

        try repository.apply(changes.inverse)
        #expect(try repository.library() == .empty)
        #expect(try count("note_tag") == 0)
        #expect(try count("task_note") == 0)
    }

    @Test func unlinkingRemovesOnlyThatLink() throws {
        let note = note()
        let other = self.note("Other")
        let task = task()
        let tag = tag()
        try repository.apply([
            .insertNote(note), .insertNote(other), .insertTask(task), .insertTag(tag),
            .linkNoteTag(noteID: note.id, tagID: tag.id), .linkNoteTag(noteID: other.id, tagID: tag.id),
            .linkTaskNote(taskID: task.id, noteID: note.id), .linkTaskNote(taskID: task.id, noteID: other.id),
        ])
        try repository.apply([
            .unlinkNoteTag(noteID: note.id, tagID: tag.id),
            .unlinkTaskNote(taskID: task.id, noteID: note.id),
        ])
        let library = try repository.library()
        #expect(library.tagIDsByNote == [other.id: [tag.id]])
        #expect(library.noteIDsByTask == [task.id: [other.id]])
    }

    @Test func sameLinkTwiceIsRejectedAndNothingIsWritten() throws {
        let note = note()
        let task = task()
        try repository.apply([.insertNote(note), .insertTask(task), .linkTaskNote(taskID: task.id, noteID: note.id)])
        #expect(throws: DatabaseError.self) {
            try repository.apply([.insertNote(self.note("Second")), .linkTaskNote(taskID: task.id, noteID: note.id)])
        }
        #expect(try count("note") == 1)
        #expect(try count("task_note") == 1)
    }

    @Test func linkNeedsAnExistingTaskNoteAndTag() throws {
        let note = note()
        try repository.apply([.insertNote(note)])
        #expect(throws: DatabaseError.self) {
            try repository.apply([.linkTaskNote(taskID: UUID(), noteID: note.id)])
        }
        #expect(throws: DatabaseError.self) {
            try repository.apply([.linkNoteTag(noteID: note.id, tagID: UUID())])
        }
    }

    // MARK: - Cascades

    @Test func deletingANoteRemovesItsLinksAndKeepsTheOtherSide() throws {
        let note = note()
        let task = task()
        let tag = tag()
        try repository.apply([
            .insertNote(note), .insertTask(task), .insertTag(tag),
            .linkNoteTag(noteID: note.id, tagID: tag.id), .linkTaskNote(taskID: task.id, noteID: note.id),
        ])
        try repository.apply([.deleteNote(note)])
        let library = try repository.library()
        #expect(library.notes.isEmpty)
        #expect(library.tasks == [task])
        #expect(library.tags == [tag])
        #expect(try count("note_tag") == 0)
        #expect(try count("task_note") == 0)
    }

    @Test func deletingATaskOrTagRemovesTheLinkAndKeepsTheNote() throws {
        let note = note()
        let task = task()
        let tag = tag()
        try repository.apply([
            .insertNote(note), .insertTask(task), .insertTag(tag),
            .linkNoteTag(noteID: note.id, tagID: tag.id), .linkTaskNote(taskID: task.id, noteID: note.id),
        ])
        try repository.delete(id: task.id)
        try repository.apply([.deleteTag(tag)])
        let library = try repository.library()
        #expect(library.notes == [note])
        #expect(library.noteIDsByTask.isEmpty)
        #expect(library.tagIDsByNote.isEmpty)
        #expect(try count("task_note") == 0)
        #expect(try count("note_tag") == 0)
    }

    // MARK: - Live updates

    @Test func libraryUpdatesDeliverNoteChanges() async throws {
        var iterator = repository.libraryUpdates().makeAsyncIterator()
        #expect(try await iterator.next() == .empty)

        let note = note()
        try repository.apply([.insertNote(note)])
        #expect(try await iterator.next()?.notes == [note])

        var edited = note
        edited.body = "Changed"
        edited.updatedAt = Self.created.addingTimeInterval(5)
        try repository.apply([.updateNote(old: note, new: edited)])
        #expect(try await iterator.next()?.notes == [edited])

        let task = task()
        try repository.apply([.insertTask(task), .linkTaskNote(taskID: task.id, noteID: note.id)])
        #expect(try await iterator.next()?.noteIDsByTask == [task.id: [note.id]])

        let tag = tag()
        try repository.apply([.insertTag(tag), .linkNoteTag(noteID: note.id, tagID: tag.id)])
        #expect(try await iterator.next()?.tagIDsByNote == [note.id: [tag.id]])

        try repository.apply([.deleteNote(edited)])
        let last = try #require(try await iterator.next())
        #expect(last.notes.isEmpty)
        #expect(last.noteIDsByTask.isEmpty)
        #expect(last.tagIDsByNote.isEmpty)
    }

    // MARK: - Size

    @Test func aThousandNotesAreReadQuickly() throws {
        // 1000 notes of about 2 KB each: far more than a personal database holds.
        let paragraph = String(repeating: "Sample line of a note with some words in it. ", count: 45)
        let notes = (0..<1000).map { index in
            note("# Note \(index)\n\(paragraph)", changed: Double(index))
        }
        try repository.apply(notes.map(DataChange.insertNote))

        let clock = ContinuousClock()
        var library = TaskLibrary.empty
        let elapsed = try clock.measure { library = try repository.library() }
        #expect(library.notes.count == 1000)
        #expect(library.notes[0].body.utf8.count > 2000)
        #expect(elapsed < .milliseconds(300), "reading took \(elapsed)")
    }
}
