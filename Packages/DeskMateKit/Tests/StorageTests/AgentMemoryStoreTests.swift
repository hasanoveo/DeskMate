import Core
import Foundation
import GRDB
import Testing
@testable import Storage

/// The agent's memory in the database (plan 011, step 1).
@MainActor
@Suite struct AgentMemoryStoreTests {
    let database: AppDatabase
    let store: AgentMemoryStore
    let moment = Date(timeIntervalSince1970: 1_795_900_000)

    init() throws {
        database = try AppDatabase.inMemory()
        let moment = moment
        store = AgentMemoryStore(database, now: { moment })
    }

    func batch() -> UndoManager {
        let undo = UndoManager()
        undo.groupsByEvent = false
        undo.beginUndoGrouping()
        return undo
    }

    @Test func theMigrationMakesTheTable() throws {
        #expect(try database.appliedMigrations().contains("v11-add-agent-memory"))
        #expect(try database.writer.read { db in try db.tableExists("agent_memory") })
    }

    @Test func aMemoryIsKeptCleanedAndReadBack() throws {
        let memory = try store.add("  Prefers short answers\n  in English ", source: .agent, undoManager: nil)
        #expect(memory.text == "Prefers short answers in English")
        #expect(memory.createdAt == moment)
        #expect(store.memories == [memory])
        // A second store over the same database reads the same.
        #expect(AgentMemoryStore(database).memories == [memory])
    }

    @Test func limitsAreKept() throws {
        #expect(throws: AgentMemoryError.empty) { try store.add(" \n ", source: .user, undoManager: nil) }
        let long = String(repeating: "a", count: AgentMemoryLimits.length + 1)
        #expect(throws: AgentMemoryError.tooLong) { try store.add(long, source: .user, undoManager: nil) }
        try store.add(String(repeating: "a", count: AgentMemoryLimits.length), source: .user, undoManager: nil)
        for number in 2...AgentMemoryLimits.count {
            try store.add("Fact \(number)", source: .agent, undoManager: nil)
        }
        #expect(store.memories.count == AgentMemoryLimits.count)
        #expect(throws: AgentMemoryError.full) { try store.add("One more", source: .agent, undoManager: nil) }
    }

    @Test func editAndDelete() throws {
        let memory = try store.add("Works from Baku", source: .agent, undoManager: nil)
        try store.edit(memory.id, text: "Works from Ganja", undoManager: nil)
        #expect(store.memories.map(\.text) == ["Works from Ganja"])
        #expect(throws: AgentMemoryError.notFound) { try store.edit(UUID(), text: "x", undoManager: nil) }
        let deleted = try store.delete(memory.id, undoManager: nil)
        #expect(deleted.text == "Works from Ganja")
        #expect(store.memories.isEmpty)
    }

    @Test func undoAndRedoEveryChange() throws {
        let first = try store.add("First fact", source: .agent, undoManager: nil)
        let undo = batch()
        let second = try store.add("Second fact", source: .agent, undoManager: undo)
        try store.edit(first.id, text: "First fact, edited", undoManager: undo)
        try store.delete(second.id, undoManager: undo)
        undo.endUndoGrouping()
        #expect(store.memories.map(\.text) == ["First fact, edited"])

        undo.undo()
        #expect(store.memories == [first])
        undo.redo()
        #expect(store.memories.map(\.text) == ["First fact, edited"])
    }

    @Test func deleteAllForgetsEverything() throws {
        try store.add("One", source: .agent, undoManager: nil)
        try store.add("Two", source: .user, undoManager: nil)
        try store.deleteAll()
        #expect(store.memories.isEmpty)
        #expect(try database.writer.read { db in try Int.fetchOne(db, sql: "SELECT count(*) FROM agent_memory") } == 0)
    }
}
