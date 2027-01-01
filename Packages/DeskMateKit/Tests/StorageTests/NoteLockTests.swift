import Core
import Foundation
import GRDB
import Testing
@testable import Storage

/// Locked notes in the database, the undo history, search and backups (plan 015, step 1).
@MainActor
@Suite struct NoteLockTests {
    let database: AppDatabase
    let repository: TaskRepository
    let search: SearchRepository
    let editor: TaskEditor
    let undo: UndoManager
    let clock: TaskEditorTests.TestClock

    init() throws {
        database = try AppDatabase.inMemory()
        repository = TaskRepository(database)
        search = SearchRepository(database)
        let clock = TaskEditorTests.TestClock()
        self.clock = clock
        editor = TaskEditor(repository: repository, now: { clock.now }, actionName: { "\($0)" })
        undo = UndoManager()
        undo.groupsByEvent = false
    }

    func step(_ body: () throws -> Void) rethrows {
        clock.advance()
        undo.beginUndoGrouping()
        defer { undo.endUndoGrouping() }
        try body()
    }

    func makeNote(_ body: String) throws -> Note {
        let empty = try editor.createNote()
        try step {
            try editor.saveNoteDraft(body, id: empty.id)
            try editor.finishNoteEditing(from: empty, undoManager: undo)
        }
        return try #require(try repository.note(id: empty.id))
    }

    func note(_ id: UUID) throws -> Note { try #require(try repository.note(id: id)) }

    func found(_ typed: String) async throws -> [UUID] {
        try await search.searchNotes(try #require(SearchQuery(typed)), limit: 10).map(\.id)
    }

    @Test func lockingKeepsTheDateAndIsNoUndoStep() throws {
        let made = try makeNote("Bank kodları\nGizli mətn")
        let stepsBefore = undo.canUndo
        try editor.setLocked(true, noteID: made.id)
        let locked = try note(made.id)
        #expect(locked.isLocked)
        #expect(locked.updatedAt == made.updatedAt)
        #expect(locked.body == made.body)
        // The only step is still the note's creation: undoing it removes the note.
        #expect(undo.canUndo == stepsBefore)
        try editor.setLocked(false, noteID: made.id)
        #expect(try note(made.id).isLocked == false)
    }

    @Test func aNoteWithoutTextIsNotLocked() throws {
        let empty = try editor.createNote()
        try editor.setLocked(true, noteID: empty.id)
        #expect(try note(empty.id).isLocked == false)
    }

    @Test func undoingAnEarlierEditKeepsTheLock() throws {
        let made = try makeNote("Başlıq\nbirinci")
        let before = try note(made.id)
        try step {
            try editor.saveNoteDraft("Başlıq\nikinci", id: made.id)
            try editor.finishNoteEditing(from: before, undoManager: undo)
        }
        try editor.setLocked(true, noteID: made.id)
        undo.undo()
        let undone = try note(made.id)
        #expect(undone.body == "Başlıq\nbirinci")
        #expect(undone.isLocked)
        undo.redo()
        #expect(try note(made.id).isLocked)
    }

    @Test func aDeletedLockedNoteComesBackLocked() throws {
        let made = try makeNote("Başlıq\nmətn")
        try editor.setLocked(true, noteID: made.id)
        try step { try editor.deleteNote(id: made.id, undoManager: undo) }
        #expect(try repository.note(id: made.id) == nil)
        undo.undo()
        #expect(try note(made.id).isLocked)
    }

    @Test func aLockedNoteIsFoundByItsTitleOnly() async throws {
        let made = try makeNote("Səyahət planı\nparol sözü burada")
        #expect(try await found("parol") == [made.id])
        try editor.setLocked(true, noteID: made.id)
        #expect(try await found("parol").isEmpty)
        #expect(try await found("səyahət") == [made.id])
        try editor.setLocked(false, noteID: made.id)
        #expect(try await found("parol") == [made.id])
    }

    @Test func editingALockedNoteKeepsItsTextOutOfTheIndex() async throws {
        let made = try makeNote("Səyahət planı\nbirinci")
        try editor.setLocked(true, noteID: made.id)
        try editor.saveNoteDraft("Səyahət planı\nikinci söz", id: made.id)
        #expect(try await found("ikinci").isEmpty)
        try await database.writer.write { db in try SearchIndex.rebuild(in: db) }
        #expect(try await found("ikinci").isEmpty)
        #expect(try await found("planı") == [made.id])
    }

    /// A database made before this plan: its notes open unlocked.
    @Test func existingNotesStartUnlocked() throws {
        let queue = try DatabaseQueue()
        _ = try AppDatabase(queue, migrations: Migration.all.filter { $0.identifier != "v8-add-note-lock" })
        let id = UUID()
        try queue.write { db in
            try db.execute(sql: "INSERT INTO note (id, body, createdAt, updatedAt) VALUES (?, 'Köhnə not', 0, 0)", arguments: [id.uuidString])
        }
        let migrated = try AppDatabase(queue)
        let old = try #require(try TaskRepository(migrated).note(id: id))
        #expect(old.isLocked == false)
        #expect(old.body == "Köhnə not")
    }

    @Test func aBackupKeepsTheLockAndAnOlderOneRestoresUnlocked() throws {
        func backup(of fixture: BackupFixture) throws -> URL {
            let url = try fixture.scratch("chosen-\(UUID().uuidString)").appending(path: "backup.sqlite")
            try DataBackup.write(fixture.database, to: url, workingDirectory: try fixture.scratch("work"))
            return url
        }
        func restore(_ url: URL, into live: BackupFixture) throws {
            let work = try live.scratch("work")
            let candidate = try DataRestore.inspect(url, workingDirectory: work)
            try DataRestore.restore(candidate, into: live.database, safetyCopyAt: nil, workingDirectory: work)
            candidate.discard()
        }

        let source = try BackupFixture()
        let live = try BackupFixture()
        defer { source.cleanUp(); live.cleanUp() }
        let locked = try source.editor.createNote()
        try source.editor.saveNoteDraft("Kilidli\nmətn", id: locked.id)
        try source.editor.setLocked(true, noteID: locked.id)
        try restore(try backup(of: source), into: live)
        #expect(try live.repository.note(id: locked.id)?.isLocked == true)
        let hits = try live.database.writer.read { db in
            try String.fetchAll(db, sql: "SELECT body FROM search_index WHERE itemId = ?", arguments: [locked.id.uuidString])
        }
        #expect(hits == [""])

        let old = try BackupFixture(migrations: Migration.all.filter { $0.identifier != "v8-add-note-lock" })
        defer { old.cleanUp() }
        let id = UUID()
        try old.database.writer.write { db in
            try db.execute(sql: "INSERT INTO note (id, body, createdAt, updatedAt) VALUES (?, 'Köhnə', 0, 0)", arguments: [id.uuidString])
        }
        try restore(try backup(of: old), into: live)
        #expect(try live.repository.note(id: id)?.isLocked == false)
    }
}
