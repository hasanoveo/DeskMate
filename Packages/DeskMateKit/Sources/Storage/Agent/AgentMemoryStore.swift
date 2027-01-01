import Core
import Foundation
import GRDB
import Observation

/// The agent's memory in the database (plan 011, step 1). The one place where memories are written —
/// by the agent and by Settings — so `memories` is always what the database holds.
///
/// Each change registers its inverse with the given undo manager: the agent's changes join its
/// answer's undo step (`UndoBatch`), Settings' changes the Settings window's.
@MainActor
@Observable
public final class AgentMemoryStore {
    /// Every memory, oldest first.
    public private(set) var memories: [AgentMemory] = []

    @ObservationIgnored private let writer: any DatabaseWriter
    @ObservationIgnored private let now: @MainActor () -> Date

    public init(_ database: AppDatabase, now: @escaping @MainActor () -> Date = { .now }) {
        writer = database.writer
        self.now = now
        reload()
    }

    /// Reads the memories again (after a restore replaced the database's content).
    public func reload() {
        memories = (try? writer.read { db in
            try AgentMemoryRecord.order(Column("createdAt"), Column("rowid")).fetchAll(db).compactMap(\.memory)
        }) ?? []
    }

    // MARK: Changes

    /// Keeps `text` as a new memory. Returns it.
    @discardableResult
    public func add(_ text: String, source: AgentMemory.Source, undoManager: UndoManager?) throws -> AgentMemory {
        let text = try checked(text)
        guard memories.count < AgentMemoryLimits.count else { throw AgentMemoryError.full }
        let memory = AgentMemory(text: text, source: source, createdAt: timestamp())
        try write(.insert(memory), undoManager: undoManager)
        return memory
    }

    /// Replaces a memory's text. Unchanged text changes nothing.
    public func edit(_ id: UUID, text: String, undoManager: UndoManager?) throws {
        let text = try checked(text)
        guard let old = memories.first(where: { $0.id == id }) else { throw AgentMemoryError.notFound }
        guard old.text != text else { return }
        var new = old
        new.text = text
        new.updatedAt = timestamp()
        try write(.update(old: old, new: new), undoManager: undoManager)
    }

    /// Forgets one memory. Returns what it said.
    @discardableResult
    public func delete(_ id: UUID, undoManager: UndoManager?) throws -> AgentMemory {
        guard let memory = memories.first(where: { $0.id == id }) else { throw AgentMemoryError.notFound }
        try write(.delete(memory), undoManager: undoManager)
        return memory
    }

    /// Forgets everything, with no undo: Settings asks first.
    public func deleteAll() throws {
        _ = try writer.write { db in try AgentMemoryRecord.deleteAll(db) }
        reload()
    }

    // MARK: Writing

    private enum Change {
        case insert(AgentMemory)
        case update(old: AgentMemory, new: AgentMemory)
        case delete(AgentMemory)

        var inverse: Change {
            switch self {
            case .insert(let memory): .delete(memory)
            case .update(let old, let new): .update(old: new, new: old)
            case .delete(let memory): .insert(memory)
            }
        }
    }

    private func write(_ change: Change, undoManager: UndoManager?) throws {
        try writer.write { db in
            switch change {
            case .insert(let memory): try AgentMemoryRecord(memory).insert(db)
            case .update(_, let new): try AgentMemoryRecord(new).update(db)
            case .delete(let memory): _ = try AgentMemoryRecord.deleteOne(db, key: memory.id.uuidString)
            }
        }
        reload()
        guard let undoManager else { return }
        let inverse = change.inverse
        undoManager.registerUndo(withTarget: self) { store in
            MainActor.assumeIsolated {
                // Last in, first out: the stored state matches the inverse.
                try? store.write(inverse, undoManager: undoManager)
            }
        }
    }

    private func checked(_ text: String) throws -> String {
        guard let text = AgentMemoryLimits.cleaned(text) else { throw AgentMemoryError.empty }
        guard text.count <= AgentMemoryLimits.length else { throw AgentMemoryError.tooLong }
        return text
    }

    /// The current time at the stored millisecond precision.
    private func timestamp() -> Date {
        Date(millisecondsSince1970: now().millisecondsSince1970)
    }
}

struct AgentMemoryRecord: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "agent_memory"

    var id: String
    var text: String
    var source: String
    var createdAt: Int64
    var updatedAt: Int64

    init(_ memory: AgentMemory) {
        id = memory.id.uuidString
        text = memory.text
        source = memory.source.rawValue
        createdAt = memory.createdAt.millisecondsSince1970
        updatedAt = memory.updatedAt.millisecondsSince1970
    }

    var memory: AgentMemory? {
        guard let id = UUID(uuidString: id) else { return nil }
        return AgentMemory(
            id: id,
            text: text,
            source: AgentMemory.Source(rawValue: source) ?? .agent,
            createdAt: Date(millisecondsSince1970: createdAt),
            updatedAt: Date(millisecondsSince1970: updatedAt)
        )
    }
}

extension Migration {
    /// What the agent remembers about the user (plan 011, step 1).
    static let addAgentMemory = Migration("v11-add-agent-memory") { db in
        try db.create(table: AgentMemoryRecord.databaseTableName) { table in
            table.primaryKey("id", .text)
            table.column("text", .text).notNull()
            table.column("source", .text).notNull()
            table.column("createdAt", .datetime).notNull()
            table.column("updatedAt", .datetime).notNull()
        }
    }
}
