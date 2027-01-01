import Core
import Foundation
import GRDB
import Testing
@testable import Storage

/// Looking at a backup and replacing the data with it (plan 006, step 12).
@MainActor
@Suite struct DataRestoreTests {
    /// A backup file of the seeded fixture, in its own folder.
    func backup(of fixture: BackupFixture, named name: String = "backup.sqlite") throws -> URL {
        let url = try fixture.scratch("chosen-\(UUID().uuidString)").appending(path: name)
        try DataBackup.write(fixture.database, to: url, workingDirectory: try fixture.scratch("work"))
        return url
    }

    func expectProblem(_ expected: BackupProblem, inspecting url: URL, in fixture: BackupFixture) throws {
        let work = try fixture.scratch("inspect-\(UUID().uuidString)")
        #expect(throws: expected) { try DataRestore.inspect(url, workingDirectory: work) }
        // A refused file leaves no copy behind.
        #expect(try FileManager.default.contentsOfDirectory(atPath: work.path).isEmpty)
    }

    // MARK: - Looking at a file

    @Test func aBackupIsAcceptedWithItsCounts() throws {
        let fixture = try BackupFixture()
        defer { fixture.cleanUp() }
        try fixture.seed()
        let url = try backup(of: fixture)
        let before = try Data(contentsOf: url)

        let candidate = try DataRestore.inspect(url, workingDirectory: try fixture.scratch("inspect"))
        #expect(candidate.taskCount == 2)
        #expect(candidate.noteCount == 1)
        // The chosen file is only read.
        #expect(try Data(contentsOf: url) == before)
        #expect(try FileManager.default.contentsOfDirectory(atPath: url.deletingLastPathComponent().path) == ["backup.sqlite"])

        candidate.discard()
        #expect(try FileManager.default.contentsOfDirectory(atPath: fixture.folder.appending(path: "inspect").path).isEmpty)
    }

    @Test func anOlderBackupIsMigratedInTheCopyAndRestored() throws {
        // The schema of plan 004: no notes yet.
        let old = try BackupFixture(migrations: Array(Migration.all.prefix(5)))
        defer { old.cleanUp() }
        let task = try #require(try old.editor.create(title: "Köhnə nüsxədəki task", undoManager: nil))
        try old.editor.addSubtask(title: "Alt addım", toTask: task.id, undoManager: nil)
        let url = try backup(of: old)
        let before = try Data(contentsOf: url)

        let current = try BackupFixture()
        defer { current.cleanUp() }
        try current.seed()
        let candidate = try DataRestore.inspect(url, workingDirectory: try current.scratch("inspect"))
        #expect(candidate.taskCount == 1)
        #expect(candidate.noteCount == 0)
        // Migrated in the copy: the chosen file is byte for byte what it was.
        #expect(try Data(contentsOf: url) == before)

        try DataRestore.restore(candidate, into: current.database, safetyCopyAt: nil, workingDirectory: try current.scratch("work"))
        let library = try current.repository.library()
        #expect(library.tasks.map(\.title) == ["Köhnə nüsxədəki task"])
        #expect(library.subtasks(ofTask: task.id).map(\.title) == ["Alt addım"])
        #expect(library.notes.isEmpty && library.projects.isEmpty && library.tags.isEmpty)
    }

    @Test func aFileThatIsNoDatabaseIsNotABackup() throws {
        let fixture = try BackupFixture()
        defer { fixture.cleanUp() }
        let text = try fixture.scratch("files").appending(path: "notes.sqlite")
        try Data("Just some text, long enough to be longer than a header.".utf8).write(to: text)
        try expectProblem(.notABackup, inspecting: text, in: fixture)

        let empty = try fixture.scratch("files").appending(path: "empty.sqlite")
        try Data().write(to: empty)
        try expectProblem(.notABackup, inspecting: empty, in: fixture)
    }

    @Test func anotherAppsDatabaseIsNotABackup() throws {
        let fixture = try BackupFixture()
        defer { fixture.cleanUp() }
        let plain = try fixture.scratch("files").appending(path: "plain.sqlite")
        try DatabaseQueue(path: plain.path).write { db in try db.execute(sql: "CREATE TABLE task (id TEXT)") }
        try expectProblem(.notABackup, inspecting: plain, in: fixture)

        // Made with the same library, but with migrations of its own.
        let other = try fixture.scratch("files").appending(path: "other.sqlite")
        _ = try AppDatabase(DatabaseQueue(path: other.path), migrations: [AppDatabaseTests.sample])
        try expectProblem(.notABackup, inspecting: other, in: fixture)
    }

    @Test func aBackupFromANewerVersionIsRefused() throws {
        let fixture = try BackupFixture()
        defer { fixture.cleanUp() }
        try fixture.seed()
        let url = try backup(of: fixture)
        try DatabaseQueue(path: url.path).write { db in
            try db.execute(sql: "INSERT INTO grdb_migrations (identifier) VALUES ('v99-something-new')")
        }
        try expectProblem(.newerVersion, inspecting: url, in: fixture)
    }

    @Test func aDamagedBackupIsRefused() throws {
        let fixture = try BackupFixture()
        defer { fixture.cleanUp() }
        try fixture.seed()
        let url = try backup(of: fixture)
        // Keep the first page (the header), overwrite the rest.
        var data = try Data(contentsOf: url)
        #expect(data.count > 8192)
        data.replaceSubrange(4096..<data.count, with: Data(repeating: 0xA5, count: data.count - 4096))
        try data.write(to: url)
        try expectProblem(.damaged, inspecting: url, in: fixture)

        // Cut short.
        let short = try backup(of: fixture, named: "short.sqlite")
        try Data(try Data(contentsOf: short).prefix(6000)).write(to: short)
        try expectProblem(.damaged, inspecting: short, in: fixture)
    }

    @Test func rowsThatPointNowhereMakeABackupDamaged() throws {
        let fixture = try BackupFixture()
        defer { fixture.cleanUp() }
        try fixture.seed()
        let url = try backup(of: fixture)
        try brokenLink(in: url)
        try expectProblem(.damaged, inspecting: url, in: fixture)
    }

    @Test func aMissingFileIsAnError() throws {
        let fixture = try BackupFixture()
        defer { fixture.cleanUp() }
        let work = try fixture.scratch("inspect")
        #expect(throws: (any Error).self) {
            try DataRestore.inspect(fixture.folder.appending(path: "nowhere.sqlite"), workingDirectory: work)
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: work.path).isEmpty)
    }

    // MARK: - Replacing the data

    /// Two fixtures with different data: `source` is backed up, `live` is restored into.
    func pair() throws -> (source: BackupFixture, live: BackupFixture, liveTaskID: UUID) {
        let source = try BackupFixture()
        try source.seed()
        let live = try BackupFixture()
        let task = try #require(try live.editor.create(title: "Yalnız canlı bazada", undoManager: nil))
        try live.editor.setProject(named: "Canlı layihə", id: task.id, undoManager: nil)
        try live.editor.addTag(named: "canlı", toTask: task.id, undoManager: nil)
        _ = try live.editor.createNote(body: "Canlı not", linkedToTask: task.id, undoManager: nil)
        return (source, live, task.id)
    }

    @Test func restoreReplacesEverythingAndKeepsACopyOfWhatWasThere() async throws {
        let (source, live, liveTaskID) = try pair()
        defer { source.cleanUp(); live.cleanUp() }
        let backedUp = try source.repository.library()
        let previous = try live.repository.library()
        let safety = live.folder.appending(path: "Safety/before-restore.sqlite")
        let work = try live.scratch("work")

        let candidate = try DataRestore.inspect(try backup(of: source), workingDirectory: work)
        try DataRestore.restore(candidate, into: live.database, safetyCopyAt: safety, workingDirectory: work)
        candidate.discard()

        // The backup's data, and nothing of what was there.
        #expect(try live.repository.library() == backedUp)
        #expect(try live.repository.task(id: liveTaskID) == nil)
        #expect(try live.integrityCheck(live.database) == "ok")
        // Search follows: the restored items are found, the old ones are not.
        #expect(try await live.search("hesabat", in: live.database).map(\.kind) == [.task])
        #expect(try await live.search("gorus", in: live.database).map(\.kind) == [.note])
        #expect(try await live.search("canli", in: live.database).isEmpty)

        // What was there is in the safety copy, and can be brought back from it —
        // the copy then holds the restored state in its turn.
        #expect(try TaskRepository(AppDatabase(DatabaseQueue(path: safety.path))).library() == previous)
        let back = try DataRestore.inspect(safety, workingDirectory: work)
        try DataRestore.restore(back, into: live.database, safetyCopyAt: safety, workingDirectory: work)
        back.discard()
        #expect(try live.repository.library() == previous)
        #expect(try await live.search("canli", in: live.database).count == 2)
        #expect(try TaskRepository(AppDatabase(DatabaseQueue(path: safety.path))).library() == backedUp)
        #expect(try FileManager.default.contentsOfDirectory(atPath: work.path).isEmpty)
    }

    @Test func restoringAnEmptyBackupEmptiesTheData() throws {
        let empty = try BackupFixture()
        let live = try BackupFixture()
        defer { empty.cleanUp(); live.cleanUp() }
        try live.seed()
        let candidate = try DataRestore.inspect(try backup(of: empty), workingDirectory: try live.scratch("work"))
        #expect(candidate.taskCount == 0 && candidate.noteCount == 0)
        try DataRestore.restore(candidate, into: live.database, safetyCopyAt: nil)
        #expect(try live.repository.library() == .empty)
    }

    @Test func theLiveObservationSeesTheRestoredData() async throws {
        let (source, live, _) = try pair()
        defer { source.cleanUp(); live.cleanUp() }
        let backedUp = try source.repository.library()
        let previous = try live.repository.library()
        let candidate = try DataRestore.inspect(try backup(of: source), workingDirectory: try live.scratch("work"))

        var updates = live.repository.libraryUpdates().makeAsyncIterator()
        #expect(try await updates.next() == previous)
        try DataRestore.restore(candidate, into: live.database, safetyCopyAt: nil)
        #expect(try await updates.next() == backedUp)
    }

    @Test func aFailureInTheMiddleLeavesTheDataAsItWas() async throws {
        let (source, live, _) = try pair()
        defer { source.cleanUp(); live.cleanUp() }
        let previous = try live.repository.library()
        // A copy that passes for a candidate but cannot be inserted: a link to a missing task.
        let url = try backup(of: source)
        try brokenLink(in: url)
        let candidate = DataRestore.Candidate(taskCount: 2, noteCount: 1, folder: url.deletingLastPathComponent(), copy: url)

        #expect(throws: DatabaseError.self) {
            try DataRestore.restore(candidate, into: live.database, safetyCopyAt: nil)
        }
        #expect(try live.repository.library() == previous)
        #expect(try await live.search("canli", in: live.database).count == 2)
        // The database is usable afterwards: nothing stays attached or open.
        #expect(try live.editor.create(title: "Sonra yaradılan", undoManager: nil) != nil)
    }

    /// Adds a tag link whose task does not exist.
    private func brokenLink(in url: URL) throws {
        var configuration = Configuration()
        configuration.foreignKeysEnabled = false
        try DatabaseQueue(path: url.path, configuration: configuration).write { db in
            let tag = try #require(try String.fetchOne(db, sql: "SELECT id FROM tag"))
            try db.execute(sql: "INSERT INTO task_tag (taskId, tagId) VALUES ('no-such-task', ?)", arguments: [tag])
        }
    }
}
