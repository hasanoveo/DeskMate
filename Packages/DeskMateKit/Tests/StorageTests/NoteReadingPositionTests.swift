import Core
import Foundation
import GRDB
import Testing
@testable import Storage

/// Where a note was being read (plan 019, step 7): kept apart from the note.
@MainActor
@Suite struct NoteReadingPositionTests {
    let database: AppDatabase
    let repository: TaskRepository
    let editor: TaskEditor
    let positions: NoteReadingPositions
    let read = Date(timeIntervalSince1970: 1_795_700_000)

    init() throws {
        database = try AppDatabase.inMemory()
        repository = TaskRepository(database)
        editor = TaskEditor(repository: repository)
        positions = NoteReadingPositions(database)
    }

    func makeNote(_ body: String = "Uydurma kitab\nbirinci fəsil") throws -> Note {
        let note = try editor.createNote()
        try editor.saveNoteDraft(body, id: note.id)
        return try #require(try repository.note(id: note.id))
    }

    @Test func aPositionIsKeptAndReplaced() throws {
        let note = try makeNote()
        #expect(try positions.position(of: note.id) == nil)
        let first = NoteReadingPosition(noteID: note.id, top: 120, cursor: 130, updatedAt: read)
        try positions.save(first)
        #expect(try positions.position(of: note.id) == first)
        let second = NoteReadingPosition(noteID: note.id, top: 4000, cursor: nil, updatedAt: read.addingTimeInterval(60))
        try positions.save(second)
        #expect(try positions.position(of: note.id) == second)
    }

    @Test func aPositionGoesWithItsNote() throws {
        let note = try makeNote()
        try positions.save(NoteReadingPosition(noteID: note.id, top: 10, cursor: 12, updatedAt: read))
        let undo = UndoManager()
        undo.groupsByEvent = false
        undo.beginUndoGrouping()
        try editor.deleteNote(id: note.id, undoManager: undo)
        undo.endUndoGrouping()
        #expect(try positions.position(of: note.id) == nil)
        // Undo brings the note back, from its start.
        undo.undo()
        #expect(try repository.note(id: note.id) != nil)
        #expect(try positions.position(of: note.id) == nil)
        // A note that is gone keeps none.
        try positions.save(NoteReadingPosition(noteID: UUID(), top: 1, cursor: nil, updatedAt: read))
        #expect(try database.writer.read { db in try Int.fetchOne(db, sql: "SELECT count(*) FROM note_reading_position") } == 0)
    }

    @Test func aPositionIsNoChangeOfTheNote() throws {
        let note = try makeNote()
        let before = try repository.library()
        try positions.save(NoteReadingPosition(noteID: note.id, top: 5, cursor: 7, updatedAt: read))
        #expect(try repository.note(id: note.id) == note, "the note and its date stay as they were")
        #expect(try repository.library() == before)
    }

    @Test func theLibraryIsNotReadAgainForAPosition() async throws {
        let note = try makeNote()
        var updates = repository.libraryUpdates().makeAsyncIterator()
        _ = try await updates.next()
        try positions.save(NoteReadingPosition(noteID: note.id, top: 5, cursor: 7, updatedAt: read))
        // A change of the note itself comes next: the position did not bring a library of its own.
        try editor.saveNoteDraft("Uydurma kitab\nikinci fəsil", id: note.id)
        let next = try #require(try await updates.next())
        #expect(next.note(id: note.id)?.body == "Uydurma kitab\nikinci fəsil")
    }

    @Test func anOlderDatabaseGetsTheTable() throws {
        let queue = try DatabaseQueue()
        _ = try AppDatabase(queue, migrations: Migration.all.filter { $0.identifier != "v10-add-note-reading-position" })
        let upgraded = try AppDatabase(queue)
        #expect(try upgraded.appliedMigrations().contains("v10-add-note-reading-position"))
        #expect(try queue.read { db in try db.tableExists("note_reading_position") })
    }
}

/// A backup keeps the reading positions (plan 019, step 7).
@MainActor
@Suite struct NoteReadingPositionBackupTests {
    @Test func aBackupKeepsWhereNotesWereRead() throws {
        let source = try BackupFixture()
        let live = try BackupFixture()
        defer { source.cleanUp(); live.cleanUp() }
        let note = try source.editor.createNote()
        try source.editor.saveNoteDraft("Uydurma kitab", id: note.id)
        let position = NoteReadingPosition(noteID: note.id, top: 3, cursor: 9, updatedAt: Date(timeIntervalSince1970: 1_795_700_000))
        try NoteReadingPositions(source.database).save(position)

        let url = try source.scratch("chosen").appending(path: "backup.sqlite")
        try DataBackup.write(source.database, to: url, workingDirectory: try source.scratch("work"))
        let work = try live.scratch("work")
        let candidate = try DataRestore.inspect(url, workingDirectory: work)
        try DataRestore.restore(candidate, into: live.database, safetyCopyAt: nil, workingDirectory: work)
        candidate.discard()

        #expect(try NoteReadingPositions(live.database).position(of: note.id) == position)
    }
}
