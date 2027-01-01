import Core
import Foundation
import GRDB
import Testing
@testable import Storage

/// Sample data and scratch folders for the backup and restore tests (plan 006).
@MainActor
struct BackupFixture {
    let folder: URL
    let database: AppDatabase
    let repository: TaskRepository
    let editor: TaskEditor

    /// A database on disk — a pool with a write-ahead log, as in the app.
    init(migrations: [Migration] = Migration.all) throws {
        folder = FileManager.default.temporaryDirectory
            .appending(path: "deskmate-backup-tests-\(UUID().uuidString)", directoryHint: .isDirectory)
        database = try AppDatabase.onDisk(at: folder.appending(path: "live/DeskMate.sqlite"), migrations: migrations)
        repository = TaskRepository(database)
        editor = TaskEditor(repository: repository)
    }

    func cleanUp() {
        try? FileManager.default.removeItem(at: folder)
    }

    /// A folder of its own inside the scratch folder.
    func scratch(_ name: String) throws -> URL {
        let url = folder.appending(path: name, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// Tasks with a project, tags and subtasks; notes with a tag and links.
    @discardableResult
    func seed() throws -> TaskLibrary {
        let report = try #require(try editor.create(title: "Rüblük hesabatı göndər", undoManager: nil))
        try editor.setProject(named: "Hesabatlar", id: report.id, undoManager: nil)
        try editor.addTag(named: "rüblük", toTask: report.id, undoManager: nil)
        try editor.addSubtask(title: "Rəqəmləri yığ", toTask: report.id, undoManager: nil)
        try editor.addSubtask(title: "Layihəni yaz", toTask: report.id, undoManager: nil)
        try editor.saveNotesDraft("Əsas **göstəricilər**", id: report.id)
        let call = try #require(try editor.create(title: "Təchizatçıya zəng et", undoManager: nil))
        try editor.setCompleted(true, id: call.id, undoManager: nil)
        let note = try #require(try editor.createNote(body: "# Görüş qeydləri\nBüdcə razılaşdırıldı", linkedToTask: report.id, undoManager: nil))
        try editor.addTag(named: "görüş", toNote: note.id, undoManager: nil)
        return try repository.library()
    }

    func integrityCheck(_ database: AppDatabase) throws -> String? {
        try database.writer.read { try String.fetchOne($0, sql: "PRAGMA integrity_check") }
    }

    func search(_ text: String, in database: AppDatabase) async throws -> [SearchHit] {
        let query = try #require(SearchQuery(text))
        return try await SearchRepository(database).search(query, taskLimit: 10, noteLimit: 10)
    }
}

@MainActor
@Suite struct DataBackupTests {
    @Test func theBackupIsOneFileWithEverythingInIt() async throws {
        let fixture = try BackupFixture()
        defer { fixture.cleanUp() }
        let library = try fixture.seed()
        let target = try fixture.scratch("chosen").appending(path: "My backup.sqlite")

        try DataBackup.write(fixture.database, to: target, workingDirectory: try fixture.scratch("work"))

        // One file: no "-wal" or "-shm" beside it, nothing left in the working folder.
        #expect(try FileManager.default.contentsOfDirectory(atPath: target.deletingLastPathComponent().path) == ["My backup.sqlite"])
        #expect(try FileManager.default.contentsOfDirectory(atPath: fixture.folder.appending(path: "work").path).isEmpty)

        // It opens as the app's database and holds the same library and search index.
        let copy = try AppDatabase(DatabaseQueue(path: target.path))
        #expect(try TaskRepository(copy).library() == library)
        #expect(try fixture.integrityCheck(copy) == "ok")
        #expect(try copy.appliedMigrations() == Migration.all.map(\.identifier))
        #expect(try await fixture.search("gorus", in: copy).count == 1)
        #expect(library.tasks.count == 2 && library.notes.count == 1 && library.subtasksByTask.count == 1)
    }

    @Test func whatIsStillInTheWriteAheadLogIsInTheBackup() throws {
        let fixture = try BackupFixture()
        defer { fixture.cleanUp() }
        try fixture.seed()
        // Written a moment ago: a pool keeps it in the "-wal" file until a checkpoint.
        let last = try #require(try fixture.editor.create(title: "Son yazı", undoManager: nil))
        let target = try fixture.scratch("chosen").appending(path: "backup.sqlite")

        try DataBackup.write(fixture.database, to: target, workingDirectory: try fixture.scratch("work"))

        let copy = try AppDatabase(DatabaseQueue(path: target.path))
        #expect(try TaskRepository(copy).task(id: last.id) == last)
    }

    @Test func anExistingFileIsReplaced() throws {
        let fixture = try BackupFixture()
        defer { fixture.cleanUp() }
        let target = try fixture.scratch("chosen").appending(path: "backup.sqlite")
        try Data("an older file".utf8).write(to: target)
        let library = try fixture.seed()

        try DataBackup.write(fixture.database, to: target, workingDirectory: try fixture.scratch("work"))

        #expect(try TaskRepository(AppDatabase(DatabaseQueue(path: target.path))).library() == library)
        #expect(try FileManager.default.contentsOfDirectory(atPath: target.deletingLastPathComponent().path) == ["backup.sqlite"])
    }

    @Test func aPlaceThatCannotBeWrittenGivesAnErrorAndNoFile() throws {
        let fixture = try BackupFixture()
        defer { fixture.cleanUp() }
        try fixture.seed()
        let missingFolder = fixture.folder.appending(path: "no-such-folder", directoryHint: .isDirectory)
        let target = missingFolder.appending(path: "backup.sqlite")

        #expect(throws: (any Error).self) {
            try DataBackup.write(fixture.database, to: target, workingDirectory: try fixture.scratch("work"))
        }
        #expect(!FileManager.default.fileExists(atPath: target.path))
        #expect(!FileManager.default.fileExists(atPath: missingFolder.path))
        #expect(try FileManager.default.contentsOfDirectory(atPath: fixture.folder.appending(path: "work").path).isEmpty)
    }

    @Test func theSafetyCopyLivesNextToTheDatabase() throws {
        let url = try DatabaseLocation.safetyCopyURL()
        #expect(url.lastPathComponent == "before-restore.sqlite")
        #expect(url.deletingLastPathComponent().lastPathComponent == "Safety")
        #expect(url.deletingLastPathComponent().deletingLastPathComponent() == (try DatabaseLocation.defaultURL()).deletingLastPathComponent())
    }
}
