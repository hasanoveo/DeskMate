import Core
import Foundation
import GRDB
import Testing
@testable import Storage

/// People in backups and restores (plan 029, A7): the backup is the database, so they travel
/// with their links; a backup made before the people tables comes back without anyone.
@MainActor
@Suite struct PeopleBackupTests {
    func backup(of fixture: BackupFixture) throws -> URL {
        let url = try fixture.scratch("chosen-\(UUID().uuidString)").appending(path: "backup.sqlite")
        try DataBackup.write(fixture.database, to: url, workingDirectory: try fixture.scratch("work"))
        return url
    }

    func foreignKeyProblems(_ database: AppDatabase) throws -> Int {
        try database.writer.read { db in try Row.fetchAll(db, sql: "PRAGMA foreign_key_check").count }
    }

    @Test func aBackupKeepsPeopleAndTheirLinks() throws {
        let source = try BackupFixture()
        let live = try BackupFixture()
        defer { source.cleanUp(); live.cleanUp() }
        let task = try #require(try source.editor.create(title: "Hesabatı göndər", undoManager: nil))
        let note = try source.editor.createNote()
        try source.editor.saveNoteDraft("Görüş qeydləri", id: note.id)
        let leyla = try #require(try source.editor.createPerson(name: "Leyla Əliyeva", email: "leyla@example.com", undoManager: nil))
        try source.editor.addPerson(id: leyla.id, toTask: task.id, undoManager: nil)
        try source.editor.addPerson(id: leyla.id, toNote: note.id, undoManager: nil)
        try source.editor.addPerson(named: "Kamran Quliyev", toTask: task.id, undoManager: nil)
        let backedUp = try source.repository.library()

        let work = try live.scratch("work")
        let candidate = try DataRestore.inspect(try backup(of: source), workingDirectory: work)
        try DataRestore.restore(candidate, into: live.database, safetyCopyAt: nil, workingDirectory: work)
        candidate.discard()

        let restored = try live.repository.library()
        #expect(restored == backedUp)
        #expect(restored.people.count == 2)
        #expect(restored.mailAddresses(ofTask: task.id, locale: Locale(identifier: "az")) == ["leyla@example.com"])
        #expect(restored.personIDsByNote[note.id] == [leyla.id])
        // The order of recently used people comes along too.
        #expect(restored.personLinkedAt == backedUp.personLinkedAt)
        #expect(try foreignKeyProblems(live.database) == 0)
    }

    /// A backup made before this plan (schema v13): restored without people.
    @Test func anOlderBackupIsRestoredWithoutPeople() throws {
        let old = try BackupFixture(migrations: Migration.all.filter { $0.identifier != "v14-add-people" })
        defer { old.cleanUp() }
        let task = try #require(try old.editor.create(title: "Köhnə task", undoManager: nil))

        let live = try BackupFixture()
        defer { live.cleanUp() }
        _ = try live.editor.createPerson(name: "Leyla", undoManager: nil)
        let work = try live.scratch("work")
        let candidate = try DataRestore.inspect(try backup(of: old), workingDirectory: work)
        try DataRestore.restore(candidate, into: live.database, safetyCopyAt: nil, workingDirectory: work)
        candidate.discard()

        let library = try live.repository.library()
        #expect(library.tasks.map(\.id) == [task.id])
        #expect(library.people.isEmpty)
        #expect(try live.database.appliedMigrations().last == "v14-add-people")
        #expect(try foreignKeyProblems(live.database) == 0)
    }
}
