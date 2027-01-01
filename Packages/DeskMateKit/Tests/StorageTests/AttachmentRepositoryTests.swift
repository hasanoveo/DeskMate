import Core
import Foundation
import GRDB
import Testing
@testable import Storage

/// Attachments and link previews in the database (plan 016, step 1).
@MainActor
@Suite struct AttachmentRepositoryTests {
    let database: AppDatabase
    let attachments: AttachmentRepository
    let editor: TaskEditor
    let repository: TaskRepository

    init() throws {
        database = try AppDatabase.inMemory()
        attachments = AttachmentRepository(database)
        repository = TaskRepository(database)
        editor = TaskEditor(repository: repository)
    }

    @Test func aFileIsStoredAndReadBack() throws {
        let bytes = Data("uydurma şəkil".utf8)
        let added = try attachments.add(bytes, name: "Plan.png", typeIdentifier: "public.png")
        #expect(added.byteCount == bytes.count)
        #expect(try attachments.attachment(id: added.id) == added)
        #expect(try attachments.data(id: added.id) == bytes)
        #expect(try attachments.data(id: UUID()) == nil)
    }

    @Test func aFileOverTheLimitIsNotAdded() throws {
        let big = Data(count: Attachment.maxByteCount + 1)
        #expect(throws: AttachmentError.tooLarge) { try attachments.add(big, name: "Böyük.mov", typeIdentifier: "public.movie") }
        let count = try database.writer.read { db in try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM attachment") }
        #expect(count == 0)
    }

    @Test func unusedFilesAndPreviewsGoAtLaunch() throws {
        let used = try attachments.add(Data([1]), name: "a.png", typeIdentifier: "public.png")
        let inTask = try attachments.add(Data([2]), name: "b.pdf", typeIdentifier: "com.adobe.pdf")
        let unused = try attachments.add(Data([3]), name: "c.png", typeIdentifier: "public.png")
        let note = try editor.createNote()
        try editor.saveNoteDraft(
            "Not\n\(AttachmentReference.markdown(for: used, asImage: true))\nhttps://example.com/page", id: note.id
        )
        let task = try #require(try editor.create(title: "Task", undoManager: nil))
        try editor.saveNotesDraft(AttachmentReference.markdown(for: inTask, asImage: false), id: task.id)
        let kept = try attachments.savePreview(
            url: "https://example.com/page", title: "Nümunə", image: (Data([4]), "public.jpeg"), isImage: false
        )
        try attachments.savePreview(url: "https://example.com/gone", title: "Köhnə", image: (Data([5]), "public.jpeg"), isImage: false)

        #expect(try attachments.removeUnused() == 2)
        #expect(try attachments.data(id: used.id) != nil)
        #expect(try attachments.data(id: inTask.id) != nil)
        #expect(try attachments.data(id: unused.id) == nil)
        #expect(try attachments.preview(url: "https://example.com/gone") == nil)
        #expect(try attachments.data(id: try #require(kept.imageID)) != nil)
    }

    @Test func aNewPreviewReplacesTheOldOneAndItsPicture() throws {
        let first = try attachments.savePreview(url: "https://example.com", title: "Bir", image: (Data([1]), "public.png"), isImage: false)
        let second = try attachments.savePreview(url: "https://example.com", title: nil, image: nil, isImage: false)
        #expect(second.isEmpty)
        #expect(try attachments.preview(url: "https://example.com") == second)
        #expect(try attachments.data(id: try #require(first.imageID)) == nil)
    }

    @Test func aBackupCarriesTheFiles() throws {
        let source = try BackupFixture()
        let live = try BackupFixture()
        defer { source.cleanUp(); live.cleanUp() }
        let file = try AttachmentRepository(source.database).add(Data("pdf baytları".utf8), name: "x.pdf", typeIdentifier: "com.adobe.pdf")
        let url = try source.scratch("chosen").appending(path: "backup.sqlite")
        try DataBackup.write(source.database, to: url, workingDirectory: try source.scratch("work"))
        let work = try live.scratch("work")
        let candidate = try DataRestore.inspect(url, workingDirectory: work)
        try DataRestore.restore(candidate, into: live.database, safetyCopyAt: nil, workingDirectory: work)
        candidate.discard()
        #expect(try AttachmentRepository(live.database).data(id: file.id) == Data("pdf baytları".utf8))
    }
}
