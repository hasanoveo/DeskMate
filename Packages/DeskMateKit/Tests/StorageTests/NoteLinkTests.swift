import Core
import Foundation
import GRDB
import Testing
@testable import Storage

/// The note ↔ note link table and its changes (plan 023, A1).
@Suite struct NoteLinkTests {
    static let created = Date(timeIntervalSince1970: 1_795_687_200)

    let database: AppDatabase
    let repository: TaskRepository

    init() throws {
        database = try AppDatabase.inMemory()
        repository = TaskRepository(database)
    }

    func note(_ body: String) -> Note {
        Note(body: body, createdAt: Self.created, updatedAt: Self.created)
    }

    func count() throws -> Int {
        try database.writer.read { db in try Int.fetchOne(db, sql: "SELECT count(*) FROM note_link") ?? 0 }
    }

    @Test func migrationCreatesTheTable() throws {
        #expect(try database.appliedMigrations().contains("v13-create-note-link"))
        #expect(try database.writer.read { db in try db.tableExists("note_link") })
    }

    @Test func aLinkIsReadFromBothNotes() throws {
        let first = note("Budget"), second = note("Meeting"), third = note("Unrelated")
        try repository.apply([
            .insertNote(first), .insertNote(second), .insertNote(third),
            .linkNotes(noteID: first.id, otherID: second.id),
        ])
        #expect(try repository.noteIDs(linkedToNote: first.id) == [second.id])
        #expect(try repository.noteIDs(linkedToNote: second.id) == [first.id])
        #expect(try repository.noteIDs(linkedToNote: third.id).isEmpty)
    }

    @Test func theSamePairInEitherOrderIsOneRow() throws {
        let first = note("Budget"), second = note("Meeting")
        try repository.apply([.insertNote(first), .insertNote(second), .linkNotes(noteID: first.id, otherID: second.id)])
        #expect(throws: (any Error).self) {
            try repository.apply([.linkNotes(noteID: second.id, otherID: first.id)])
        }
        #expect(try count() == 1)
        // Removing it names the notes the other way round and still finds the row.
        try repository.apply([.unlinkNotes(noteID: second.id, otherID: first.id)])
        #expect(try count() == 0)
    }

    @Test func aNoteCannotLinkToItself() throws {
        let only = note("Budget")
        try repository.apply([.insertNote(only)])
        #expect(throws: (any Error).self) {
            try repository.apply([.linkNotes(noteID: only.id, otherID: only.id)])
        }
        #expect(try count() == 0)
    }

    @Test func aLinkNeedsBothNotes() throws {
        let only = note("Budget")
        try repository.apply([.insertNote(only)])
        #expect(throws: (any Error).self) {
            try repository.apply([.linkNotes(noteID: only.id, otherID: UUID())])
        }
        #expect(try count() == 0)
    }

    @Test func aLinkIsUndoneByItsInverse() throws {
        let first = note("Budget"), second = note("Meeting")
        let changes: [DataChange] = [.insertNote(first), .insertNote(second), .linkNotes(noteID: first.id, otherID: second.id)]
        try repository.apply(changes)
        try repository.apply(changes.inverse)
        #expect(try count() == 0)
        #expect(try repository.note(id: first.id) == nil)
    }

    @Test func deletingANoteRemovesItsLinksAndKeepsTheOtherNote() throws {
        let first = note("Budget"), second = note("Meeting"), third = note("Plan")
        try repository.apply([
            .insertNote(first), .insertNote(second), .insertNote(third),
            .linkNotes(noteID: first.id, otherID: second.id), .linkNotes(noteID: third.id, otherID: second.id),
        ])
        try repository.apply([.deleteNote(second)])
        #expect(try count() == 0)
        #expect(try repository.note(id: first.id) != nil)
        #expect(try repository.note(id: third.id) != nil)
    }
}
