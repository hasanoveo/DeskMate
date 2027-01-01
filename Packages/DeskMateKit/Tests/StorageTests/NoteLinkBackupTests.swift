import Core
import Foundation
import Testing
@testable import Storage

/// Note ↔ note links in a backup and a restore (plan 023, A6).
extension DataRestoreTests {
    @Test func noteLinksAreRestoredWithTheNotes() throws {
        let source = try BackupFixture()
        let live = try BackupFixture()
        defer { source.cleanUp(); live.cleanUp() }
        let note = try #require(try source.seed().notes.first)
        let other = try #require(try source.editor.createNote(body: "Əlavə qeyd", linkedToNote: note.id, undoManager: nil))
        let backedUp = try source.repository.library()
        try live.seed()

        let work = try live.scratch("work")
        let candidate = try DataRestore.inspect(try backup(of: source), workingDirectory: work)
        try DataRestore.restore(candidate, into: live.database, safetyCopyAt: nil, workingDirectory: work)
        candidate.discard()

        let restored = try live.repository.library()
        #expect(restored == backedUp)
        #expect(restored.noteIDs(linkedToNote: note.id) == [other.id])
        #expect(restored.noteIDs(linkedToNote: other.id) == [note.id])
    }

    @Test func aBackupFromBeforeNoteLinksIsRestoredAndLeavesNoLinks() throws {
        // The schema before plan 023: no table for note links yet.
        let old = try BackupFixture(migrations: Migration.all.filter { $0.identifier != "v13-create-note-link" })
        let live = try BackupFixture()
        defer { old.cleanUp(); live.cleanUp() }
        let task = try #require(try old.editor.create(title: "Köhnə task", undoManager: nil))
        try old.editor.createNote(body: "Köhnə not", linkedToTask: task.id, undoManager: nil)
        let url = try backup(of: old)

        let note = try #require(try live.seed().notes.first)
        try live.editor.createNote(body: "Canlı əlaqəli not", linkedToNote: note.id, undoManager: nil)
        #expect(try live.repository.library().noteIDsByNote.isEmpty == false)

        let work = try live.scratch("work")
        let candidate = try DataRestore.inspect(url, workingDirectory: work)
        #expect(candidate.noteCount == 1)
        try DataRestore.restore(candidate, into: live.database, safetyCopyAt: nil, workingDirectory: work)
        candidate.discard()

        let library = try live.repository.library()
        #expect(library.notes.map(\.body) == ["Köhnə not"])
        #expect(library.noteIDsByNote.isEmpty)
        #expect(library.notes(ofTask: task.id).map(\.body) == ["Köhnə not"])
    }
}
