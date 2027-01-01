import Core
import Foundation
import GRDB
import Testing
@testable import Storage

/// A note's project in backups and restores (plan 012, step 7, T6).
@MainActor
@Suite struct NoteProjectBackupTests {
    func backup(of fixture: BackupFixture) throws -> URL {
        let url = try fixture.scratch("chosen-\(UUID().uuidString)").appending(path: "backup.sqlite")
        try DataBackup.write(fixture.database, to: url, workingDirectory: try fixture.scratch("work"))
        return url
    }

    func foreignKeyProblems(_ database: AppDatabase) throws -> Int {
        try database.writer.read { db in try Row.fetchAll(db, sql: "PRAGMA foreign_key_check").count }
    }

    @Test func aBackupKeepsTheNotesProject() throws {
        let source = try BackupFixture()
        let live = try BackupFixture()
        defer { source.cleanUp(); live.cleanUp() }
        let project = try #require(try source.editor.createProject(name: "Sample project", undoManager: nil))
        let inProject = try source.editor.createNote(projectID: project.id)
        try source.editor.saveNoteDraft("In a project", id: inProject.id)
        let loose = try source.editor.createNote()
        try source.editor.saveNoteDraft("Without a project", id: loose.id)
        let backedUp = try source.repository.library()

        let work = try live.scratch("work")
        let candidate = try DataRestore.inspect(try backup(of: source), workingDirectory: work)
        try DataRestore.restore(candidate, into: live.database, safetyCopyAt: nil, workingDirectory: work)
        candidate.discard()

        let restored = try live.repository.library()
        #expect(restored == backedUp)
        #expect(restored.note(id: inProject.id)?.projectID == project.id)
        #expect(restored.note(id: loose.id)?.projectID == nil)
        #expect(try foreignKeyProblems(live.database) == 0)
    }

    /// A backup made before this plan (schema v6): its notes come back without a project.
    @Test func aPlan010BackupIsRestoredWithNotesWithoutAProject() throws {
        let old = try BackupFixture(migrations: Migration.all.filter { $0.identifier != "v7-add-note-project" })
        defer { old.cleanUp() }
        _ = try old.editor.createProject(name: "Old project", undoManager: nil)
        // The note row as the older build writes it.
        try old.database.writer.write { db in
            try db.execute(
                sql: "INSERT INTO note (id, body, createdAt, updatedAt) VALUES (?, 'Old note', 0, 0)",
                arguments: [UUID().uuidString]
            )
        }

        let live = try BackupFixture()
        defer { live.cleanUp() }
        let work = try live.scratch("work")
        let candidate = try DataRestore.inspect(try backup(of: old), workingDirectory: work)
        #expect(candidate.noteCount == 1)
        try DataRestore.restore(candidate, into: live.database, safetyCopyAt: nil, workingDirectory: work)
        candidate.discard()

        let library = try live.repository.library()
        #expect(library.notes.map(\.body) == ["Old note"])
        #expect(library.notes.first?.projectID == nil)
        #expect(library.projects.map(\.name) == ["Old project"])
        #expect(try foreignKeyProblems(live.database) == 0)
    }
}
