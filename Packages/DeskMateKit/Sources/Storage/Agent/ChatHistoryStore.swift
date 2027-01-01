import Core
import Foundation
import GRDB
import Observation

/// Saved conversations with the agent (plan 011, step 2). Only questions, answers and the lines
/// under them are kept — never what the tools read (Q7). Old conversations are deleted by
/// `deleteChats(lastChangedBefore:)`; deleted rows are overwritten (`secure_delete`, Q8).
@MainActor
@Observable
public final class ChatHistoryStore {
    /// Every saved conversation, the last changed first.
    public private(set) var chats: [SavedChat] = []

    @ObservationIgnored private let writer: any DatabaseWriter

    public init(_ database: AppDatabase) {
        writer = database.writer
        reload()
    }

    /// Reads the list again.
    public func reload() {
        chats = (try? writer.read { db in
            try ChatRecord.order(Column("updatedAt").desc).fetchAll(db).compactMap(\.chat)
        }) ?? []
    }

    /// Adds `turn` at the end of the conversation `chatID`, which is created by its first turn.
    public func append(_ turn: SavedChatTurn, to chatID: UUID) throws {
        try writer.write { db in
            let at = turn.createdAt.millisecondsSince1970
            if var chat = try ChatRecord.fetchOne(db, key: chatID.uuidString) {
                chat.updatedAt = at
                try chat.update(db)
            } else {
                try ChatRecord(id: chatID.uuidString, title: turn.question, createdAt: at, updatedAt: at).insert(db)
            }
            let position = try Int.fetchOne(
                db, sql: "SELECT COALESCE(MAX(position), -1) + 1 FROM \(ChatTurnRecord.databaseTableName) WHERE chatId = ?",
                arguments: [chatID.uuidString]
            ) ?? 0
            try ChatTurnRecord(chatID: chatID, position: position, turn).insert(db)
        }
        reload()
    }

    /// The questions and answers of a conversation, in order.
    public func turns(of chatID: UUID) throws -> [SavedChatTurn] {
        try writer.read { db in
            try ChatTurnRecord.filter(Column("chatId") == chatID.uuidString).order(Column("position")).fetchAll(db).map(\.turn)
        }
    }

    public func delete(_ chatID: UUID) throws {
        _ = try writer.write { db in try ChatRecord.deleteOne(db, key: chatID.uuidString) }
        afterDeleting()
    }

    public func deleteAll() throws {
        _ = try writer.write { db in try ChatRecord.deleteAll(db) }
        afterDeleting()
    }

    /// Deletes the conversations whose last question was saved before `cutoff`. Returns how many.
    @discardableResult
    public func deleteChats(lastChangedBefore cutoff: Date) throws -> Int {
        let count = try writer.write { db in
            try ChatRecord.filter(Column("updatedAt") < cutoff.millisecondsSince1970).deleteAll(db)
        }
        if count > 0 { afterDeleting() }
        return count
    }

    /// The list follows; the write-ahead log, which still holds the deleted text, is emptied
    /// when no reader is in the way.
    private func afterDeleting() {
        reload()
        _ = try? writer.writeWithoutTransaction { db in try db.checkpoint(.truncate) }
    }
}

struct ChatRecord: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "agent_chat"

    var id: String
    var title: String
    var createdAt: Int64
    var updatedAt: Int64

    var chat: SavedChat? {
        guard let uuid = UUID(uuidString: id) else { return nil }
        return SavedChat(
            id: uuid, title: title,
            createdAt: Date(millisecondsSince1970: createdAt), updatedAt: Date(millisecondsSince1970: updatedAt)
        )
    }
}

struct ChatTurnRecord: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "agent_chat_turn"

    var chatId: String
    var position: Int
    var question: String
    var answer: String
    var stopped: Bool
    var details: String
    var createdAt: Int64

    init(chatID: UUID, position: Int, _ turn: SavedChatTurn) {
        chatId = chatID.uuidString
        self.position = position
        question = turn.question
        answer = turn.answer
        stopped = turn.stopped
        details = turn.details
        createdAt = turn.createdAt.millisecondsSince1970
    }

    var turn: SavedChatTurn {
        SavedChatTurn(
            question: question, answer: answer, stopped: stopped, details: details,
            createdAt: Date(millisecondsSince1970: createdAt)
        )
    }
}

extension Migration {
    /// Saved conversations with the agent (plan 011, step 2). Deleting a conversation deletes its turns.
    static let addAgentChats = Migration("v12-add-agent-chats") { db in
        try db.create(table: ChatRecord.databaseTableName) { table in
            table.primaryKey("id", .text)
            table.column("title", .text).notNull()
            table.column("createdAt", .datetime).notNull()
            table.column("updatedAt", .datetime).notNull().indexed()
        }
        try db.create(table: ChatTurnRecord.databaseTableName) { table in
            table.column("chatId", .text).notNull()
                .references(ChatRecord.databaseTableName, onDelete: .cascade)
            table.column("position", .integer).notNull()
            table.column("question", .text).notNull()
            table.column("answer", .text).notNull()
            table.column("stopped", .boolean).notNull()
            table.column("details", .text).notNull()
            table.column("createdAt", .datetime).notNull()
            table.primaryKey(["chatId", "position"])
        }
    }
}
