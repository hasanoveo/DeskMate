import Core
import Foundation
import GRDB
import Testing
@testable import Storage

@MainActor
@Suite struct SearchIndexTests {
    let database: AppDatabase
    let repository: TaskRepository
    let search: SearchRepository
    let editor: TaskEditor
    let undo: UndoManager
    let clock: TestClock

    @MainActor final class TestClock {
        var now = Date(timeIntervalSince1970: 1_795_687_200)
        func advance() { now = now.addingTimeInterval(60) }
    }

    init() throws {
        database = try AppDatabase.inMemory()
        repository = TaskRepository(database)
        search = SearchRepository(database)
        let clock = TestClock()
        self.clock = clock
        editor = TaskEditor(repository: repository, now: { clock.now }, actionName: { "\($0)" })
        undo = UndoManager()
        undo.groupsByEvent = false
    }

    /// Runs `body` as one undoable user action.
    func step(_ body: () throws -> Void) rethrows {
        clock.advance()
        undo.beginUndoGrouping()
        defer { undo.endUndoGrouping() }
        try body()
    }

    func makeTask(_ title: String, notes: String = "") throws -> TaskItem {
        var task: TaskItem?
        try step { task = try editor.create(title: title, undoManager: undo) }
        let created = try #require(task)
        if !notes.isEmpty {
            try editor.saveNotesDraft(notes, id: created.id)
            try step { try editor.finishTextEditing(from: created, action: .editNotes, undoManager: undo) }
        }
        return try #require(try repository.task(id: created.id))
    }

    /// The index rows as (folded title, folded body) per task id.
    func indexRows() throws -> [UUID: [String]] {
        try database.writer.read { db in
            var rows: [UUID: [String]] = [:]
            for row in try Row.fetchAll(db, sql: "SELECT itemId, title, body FROM search_index WHERE kind = 'task'") {
                let id = try #require(UUID(uuidString: row["itemId"]))
                #expect(rows[id] == nil, "one row per task")
                rows[id] = [row["title"], row["body"]]
            }
            return rows
        }
    }

    /// What the index should hold for the stored tasks and subtasks.
    func expectedRows() throws -> [UUID: [String]] {
        let library = try repository.library()
        var rows: [UUID: [String]] = [:]
        for task in library.tasks {
            let body = ([task.notes] + library.subtasks(ofTask: task.id).map(\.title)).joined(separator: "\n")
            rows[task.id] = [TextFolding.fold(task.title), TextFolding.fold(body)]
        }
        return rows
    }

    func expectIndexInSync(sourceLocation: SourceLocation = #_sourceLocation) throws {
        #expect(try indexRows() == expectedRows(), sourceLocation: sourceLocation)
    }

    func ids(_ typed: String, limit: Int = 20) async throws -> [UUID] {
        let query = try #require(SearchQuery(typed))
        return try await search.search(query, limit: limit).map(\.id)
    }

    // MARK: - Migration

    @Test func migrationCreatesAnEmptyIndex() throws {
        #expect(try database.appliedMigrations().contains("v5-create-search-index"))
        #expect(try indexRows().isEmpty)
    }

    @Test func plan003DatabaseIsIndexedOnUpgrade() async throws {
        // A Plan 003 database with a task and a subtask, before the index existed.
        let queue = try DatabaseQueue()
        _ = try AppDatabase(queue, migrations: Array(Migration.all.prefix(4)))
        let taskID = UUID()
        try await queue.write { db in
            try db.execute(
                sql: """
                INSERT INTO task (id, title, notes, priority, createdAt, updatedAt)
                VALUES (?, 'Rüblük hesabat', 'Şöbə ilə danış', 0, 1795687200000, 1795687200000)
                """,
                arguments: [taskID.uuidString]
            )
            try db.execute(
                sql: "INSERT INTO subtask (id, taskId, title, position, createdAt) VALUES (?, ?, 'Əməliyyatları yoxla', 0, 1795687200000)",
                arguments: [UUID().uuidString, taskID.uuidString]
            )
        }

        let upgraded = try AppDatabase(queue)
        #expect(try upgraded.appliedMigrations() == Migration.all.map(\.identifier))
        let search = SearchRepository(upgraded)
        for typed in ["rubluk", "sobe", "emeliyyat"] {
            let query = try #require(SearchQuery(typed))
            let found = try await search.search(query, limit: 5).map(\.id)
            #expect(found == [taskID])
        }

        // Opening again is harmless and does not index twice.
        let reopened = try AppDatabase(queue)
        let count = try await reopened.writer.read { db in try Int.fetchOne(db, sql: "SELECT count(*) FROM search_index") }
        #expect(count == 1)
    }

    // MARK: - Keeping the index in sync

    @Test func everyTextChangeAndItsUndoKeepTheIndexInSync() throws {
        let task = try makeTask("Rüblük hesabat", notes: "Rəqəmləri yoxla")
        let other = try makeTask("Ev")
        try expectIndexInSync()

        try editor.saveTitleDraft("Rüblük hesabat — yekun", id: task.id)
        try step { try editor.finishTextEditing(from: task, action: .editTitle, undoManager: undo) }
        try expectIndexInSync()

        var subtask: Subtask?
        try step { subtask = try editor.addSubtask(title: "Şöbəyə göndər", toTask: task.id, undoManager: undo) }
        try expectIndexInSync()
        let added = try #require(subtask)
        try step { try editor.setSubtaskTitle("Şöbə müdirinə göndər", id: added.id, undoManager: undo) }
        try expectIndexInSync()
        try step { try editor.setSubtaskCompleted(true, id: added.id, undoManager: undo) }
        try expectIndexInSync()
        try step { try editor.deleteSubtask(id: added.id, undoManager: undo) }
        try expectIndexInSync()

        try step { try editor.setDeadline(Deadline(day: LocalDay(year: 2026, month: 12, day: 1)!), id: other.id, undoManager: undo) }
        try step { try editor.setCompleted(true, id: other.id, undoManager: undo) }
        try expectIndexInSync()

        try step { _ = try editor.addSubtask(title: "Alt-task", toTask: task.id, undoManager: undo) }
        try step { try editor.delete(id: task.id, undoManager: undo) }
        try expectIndexInSync()
        #expect(try indexRows()[task.id] == nil)

        // Undo everything, checking after each step; then redo everything.
        while undo.canUndo {
            undo.undo()
            try expectIndexInSync()
        }
        #expect(try indexRows().isEmpty)
        while undo.canRedo {
            undo.redo()
            try expectIndexInSync()
        }
        #expect(try indexRows().count == 1)
    }

    @Test func directRepositoryWritesKeepTheIndexInSync() throws {
        var task = TaskItem(title: "Köhnə ad", createdAt: clock.now)
        try repository.insert(task)
        task.title = "Yeni ad"
        try repository.update(task)
        try expectIndexInSync()
        try repository.delete(id: task.id)
        #expect(try indexRows().isEmpty)
    }

    // MARK: - Searching

    @Test(arguments: [
        ("rubluk", "Rüblük hesabat"),
        ("emeliyyat", "Əməliyyat günü"),
        ("is", "İş planı"),
        ("iliq", "Ilıq çay"),
        ("sobe", "Şöbə görüşü"),
        ("ŞÖBƏ", "şöbə görüşü"),
    ])
    func findsTitlesWithoutAzerbaijaniLetters(_ typed: String, _ title: String) async throws {
        let task = try makeTask(title)
        _ = try makeTask("Başqa bir şey")
        #expect(try await ids(typed) == [task.id])
    }

    @Test func wordsMatchFromTheirStart() async throws {
        let task = try makeTask("Rüblük hesabat")
        #expect(try await ids("hesab") == [task.id])
        #expect(try await ids("sabat").isEmpty)
        #expect(try await ids("rüb hes") == [task.id])
        #expect(try await ids("rüb plan").isEmpty)
    }

    @Test func notesAndSubtasksAreSearched() async throws {
        let withNotes = try makeTask("Bir", notes: "Müqaviləni imzala")
        let withSubtask = try makeTask("İki")
        try step { _ = try editor.addSubtask(title: "Ödənişi yoxla", toTask: withSubtask.id, undoManager: undo) }
        #expect(try await ids("muqavile") == [withNotes.id])
        #expect(try await ids("odenis") == [withSubtask.id])
    }

    @Test func titleMatchesComeBeforeNoteMatches() async throws {
        let inNotes = try makeTask("Plan", notes: "Hesabatı hazırla və göndər")
        let inTitle = try makeTask("Hesabat")
        #expect(try await ids("hesabat") == [inTitle.id, inNotes.id])
    }

    @Test func openTasksComeBeforeCompletedOnes() async throws {
        let completed = try makeTask("Hesabat")
        try step { try editor.setCompleted(true, id: completed.id, undoManager: undo) }
        let open = try makeTask("Plan", notes: "hesabat")
        #expect(try await ids("hesabat") == [open.id, completed.id])
    }

    @Test func resultsAreLimited() async throws {
        for index in 1...5 { _ = try makeTask("Hesabat \(index)") }
        #expect(try await ids("hesabat", limit: 3).count == 3)
    }

    @Test func operatorsInTheQueryAreHarmless() async throws {
        let task = try makeTask("Plan and notes")
        let plain = try makeTask("Plan")
        #expect(try await ids("plan AND") == [task.id])
        // "NOT" is a word here ("notes"), not an operator that would exclude "plan".
        #expect(try await ids("NOT plan") == [task.id])
        #expect(Set(try await ids("\"plan\" *")) == [task.id, plain.id])
    }

    @Test func aThousandTasksStayFast() async throws {
        let changes = (1...1000).map { index in
            DataChange.insertTask(TaskItem(title: "Task \(index)", notes: "Qeyd \(index) rüblük", createdAt: clock.now))
        }
        try repository.apply(changes)
        let start = ContinuousClock.now
        let hits = try await ids("rubluk", limit: 7)
        var task = try #require(try repository.allTasks().first)
        let old = task
        task.title = "Yeni"
        try repository.apply([.updateTask(old: old, new: task)])
        let elapsed = ContinuousClock.now - start
        #expect(hits.count == 7)
        #expect(elapsed < .milliseconds(300))
    }
}
