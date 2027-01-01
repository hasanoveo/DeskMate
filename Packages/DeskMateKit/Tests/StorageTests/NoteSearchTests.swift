import Core
import Foundation
import GRDB
import Testing
@testable import Storage

/// Notes in the full-text index and in search (plan 005, step 5).
@MainActor
@Suite struct NoteSearchTests {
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

    /// Runs `body` as one undoable user action.
    @discardableResult
    func step<T>(_ body: () throws -> T) rethrows -> T {
        clock.advance()
        undo.beginUndoGrouping()
        defer { undo.endUndoGrouping() }
        return try body()
    }

    @discardableResult
    func makeNote(_ body: String) throws -> Note {
        let empty = try editor.createNote()
        try step {
            try editor.saveNoteDraft(body, id: empty.id)
            try editor.finishNoteEditing(from: empty, undoManager: undo)
        }
        return try #require(try repository.note(id: empty.id))
    }

    @discardableResult
    func makeTask(_ title: String, notes: String = "") throws -> TaskItem {
        let task = try #require(try step { try editor.create(title: title, undoManager: undo) })
        if !notes.isEmpty { try editor.saveNotesDraft(notes, id: task.id) }
        return try #require(try repository.task(id: task.id))
    }

    /// The index rows of notes as (folded title, folded body) per note id.
    func indexRows() throws -> [UUID: [String]] {
        try database.writer.read { db in
            var rows: [UUID: [String]] = [:]
            for row in try Row.fetchAll(db, sql: "SELECT itemId, title, body FROM search_index WHERE kind = 'note'") {
                let id = try #require(UUID(uuidString: row["itemId"]))
                #expect(rows[id] == nil, "one row per note")
                rows[id] = [row["title"], row["body"]]
            }
            return rows
        }
    }

    /// What the index should hold for the stored notes.
    func expectedRows() throws -> [UUID: [String]] {
        var rows: [UUID: [String]] = [:]
        for note in try repository.library().notes {
            rows[note.id] = [
                TextFolding.fold(NoteText.title(of: note.body)),
                note.isLocked ? "" : TextFolding.fold(NoteText.textAfterTitle(of: note.body)),
            ]
        }
        return rows
    }

    func expectIndexInSync(sourceLocation: SourceLocation = #_sourceLocation) throws {
        #expect(try indexRows() == expectedRows(), sourceLocation: sourceLocation)
    }

    func notes(_ typed: String, limit: Int = 20) async throws -> [UUID] {
        let query = try #require(SearchQuery(typed))
        return try await search.searchNotes(query, limit: limit).map(\.id)
    }

    @Test func struckWordsAreFound() async throws {
        // Plan 013: "~~" marks do not hide a word from the search.
        let note = try makeNote("Plan\n~~köhnəlmiş~~ variant və - [x] tamamlanıb")
        #expect(try await notes("köhnəlmiş") == [note.id])
        #expect(try await notes("tamamlanıb") == [note.id])
        #expect(SearchSnippet.snippet(in: "~~köhnəlmiş~~ variant", for: try #require(SearchQuery("variant"))) == "köhnəlmiş variant")
    }

    // MARK: - Keeping the index in sync

    @Test func noteIsIndexedByTitleAndTheRestOfItsText() throws {
        let note = try makeNote("# Görüş qeydləri\nBüdcə **bölgüsü** razılaşdı\n- Şöbə ilə danış")
        #expect(try indexRows() == [note.id: ["gorus qeydleri", "budce **bolgusu** razilasdi\n- sobe ile danis"]])
        try expectIndexInSync()
    }

    @Test func typingDeletingAndUndoKeepTheIndexInSync() throws {
        let note = try makeNote("First title\nbody")
        try expectIndexInSync()

        // A draft, saved while typing.
        clock.advance()
        try editor.saveNoteDraft("Second title\nother body", id: note.id)
        try expectIndexInSync()
        #expect(try indexRows()[note.id] == ["second title", "other body"])
        try step { try editor.finishNoteEditing(from: note, undoManager: undo) }

        undo.undo()
        try expectIndexInSync()
        #expect(try indexRows()[note.id] == ["first title", "body"])
        undo.redo()
        try expectIndexInSync()

        try step { try editor.deleteNote(id: note.id, undoManager: undo) }
        #expect(try indexRows().isEmpty)
        undo.undo()
        try expectIndexInSync()
        #expect(try indexRows().count == 1)

        // Undo back to nothing: editing, then the note itself.
        undo.undo()
        undo.undo()
        #expect(try repository.library().notes.isEmpty)
        #expect(try indexRows().isEmpty)
        undo.redo()
        try expectIndexInSync()
        #expect(try indexRows().count == 1)
    }

    @Test func emptiedAndDiscardedNotesLeaveTheIndex() throws {
        let note = try makeNote("Text")
        clock.advance()
        try editor.saveNoteDraft("", id: note.id)
        #expect(try step { try editor.leaveNote(id: note.id, editedFrom: note, undoManager: undo) })
        #expect(try indexRows().isEmpty)
        undo.undo()
        try expectIndexInSync()
        #expect(try indexRows()[note.id] == ["text", ""])

        let blank = try editor.createNote()
        try expectIndexInSync()
        #expect(try editor.leaveNote(id: blank.id, editedFrom: blank, undoManager: undo))
        try expectIndexInSync()
        _ = try editor.createNote()
        #expect(try editor.discardBlankNotes() == 1)
        try expectIndexInSync()
        #expect(try indexRows().count == 1)
    }

    @Test func tagsAndLinksDoNotTouchTheIndex() throws {
        let note = try makeNote("Minutes")
        let task = try makeTask("Report")
        #expect(DataChange.linkNoteTag(noteID: note.id, tagID: UUID()).searchNoteID == nil)
        #expect(DataChange.linkTaskNote(taskID: task.id, noteID: note.id).searchNoteID == nil)
        #expect(DataChange.linkTaskNote(taskID: task.id, noteID: note.id).searchTaskID == nil)
        #expect(DataChange.updateNote(old: note, new: note).searchNoteID == nil)
        #expect(DataChange.insertNote(note).searchNoteID == note.id)

        let rowIDs = { try self.database.writer.read { db in try Int64.fetchAll(db, sql: "SELECT rowid FROM search_index ORDER BY rowid") } }
        let before = try rowIDs()
        try step { try editor.addTag(named: "meeting", toNote: note.id, undoManager: undo) }
        try step { try editor.link(taskID: task.id, noteID: note.id, undoManager: undo) }
        try step { try editor.unlink(taskID: task.id, noteID: note.id, undoManager: undo) }
        #expect(try rowIDs() == before, "no row was rewritten")
        try expectIndexInSync()
    }

    @Test func noteCreatedFromATaskIsIndexed() async throws {
        let task = try makeTask("Report")
        let note = try #require(try step { try editor.createNote(body: "Zəng xülasəsi", linkedToTask: task.id, undoManager: undo) })
        try expectIndexInSync()
        #expect(try await notes("zeng") == [note.id])
        undo.undo()
        #expect(try await notes("zeng").isEmpty)
        #expect(try indexRows().isEmpty)
    }

    // MARK: - Searching

    @Test(arguments: [
        ("gorus", "Görüş qeydləri"), ("emeliyyat", "Əməliyyat planı"), ("is", "İş siyahısı"),
        ("iliq", "Ilıq rənglər"), ("sobe", "Şöbə yığıncağı"), ("RUBLUK", "Rüblük hesabat"),
    ])
    func notesAreFoundWithoutAzerbaijaniLetters(_ typed: String, _ title: String) async throws {
        let note = try makeNote("# \(title)\nmətn")
        try makeNote("Başqa not")
        #expect(try await notes(typed) == [note.id])
    }

    @Test func wordsMatchByPrefixInTitleAndText() async throws {
        let byTitle = try makeNote("Hesabat qeydləri")
        let byText = try makeNote("Toplantı\nKöhnə hesabları yoxla")
        try makeNote("Aidiyyəti yoxdur")
        #expect(try await notes("hesab") == [byTitle.id, byText.id], "the title counts for more")
        #expect(try await notes("hesab yoxla") == [byText.id], "all words are needed")
        #expect(try await notes("sabat").isEmpty, "only the start of a word matches")
    }

    @Test func amongEqualMatchesTheNoteChangedLastComesFirst() async throws {
        let older = try makeNote("Plan\nbirinci")
        let newer = try makeNote("Plan\nikinci")
        #expect(try await notes("plan") == [newer.id, older.id])
        try step {
            // Same number of words, so the relevance stays equal and only the date differs.
            try editor.saveNoteDraft("Plan\nyeddinci", id: older.id)
            try editor.finishNoteEditing(from: older, undoManager: undo)
        }
        #expect(try await notes("plan").first == older.id)
    }

    @Test func tasksAndNotesAreSearchedApartWithTheirOwnLimits() async throws {
        let tasks = try (0..<4).map { try makeTask("Hesabat task \($0)") }
        let found = try (0..<4).map { try makeNote("Hesabat not \($0)") }
        let query = try #require(SearchQuery("hesabat"))

        // The task search does not return notes, and the other way round.
        #expect(Set(try await search.search(query, limit: 20).map(\.id)) == Set(tasks.map(\.id)))
        #expect(Set(try await notes("hesabat")) == Set(found.map(\.id)))

        let both = try await search.search(query, taskLimit: 3, noteLimit: 2)
        #expect(both.map(\.kind) == [.task, .task, .task, .note, .note])
        #expect(Set(both.prefix(3).map(\.id)).isSubset(of: Set(tasks.map(\.id))))
        #expect(Set(both.suffix(2).map(\.id)).isSubset(of: Set(found.map(\.id))))

        let onlyNotes = try await search.search(try #require(SearchQuery("not")), taskLimit: 7, noteLimit: 5)
        #expect(onlyNotes.map(\.kind) == [.note, .note, .note, .note])
    }

    @Test func aTaskAndANoteWithTheSameWordAreBothFound() async throws {
        let task = try makeTask("Büdcə cədvəli", notes: "rüblük rəqəmlər")
        let note = try makeNote("Büdcə görüşü\nrüblük bölgü")
        let hits = try await search.search(try #require(SearchQuery("rubluk")), taskLimit: 7, noteLimit: 5)
        #expect(hits == [SearchHit(kind: .task, id: task.id), SearchHit(kind: .note, id: note.id)])
    }

    @Test func operatorsAndSymbolsArePlainText() async throws {
        let note = try makeNote("AND NOT \"quoted\" * note")
        #expect(try await notes("and not") == [note.id])
        #expect(try await notes("\"quoted\"*") == [note.id])
    }
}
