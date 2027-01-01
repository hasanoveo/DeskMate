import Core
import Foundation
import GRDB
import Testing
@testable import Storage

/// Saved conversations with the agent (plan 011, step 2).
@MainActor
@Suite struct ChatHistoryStoreTests {
    let database: AppDatabase
    let store: ChatHistoryStore
    let start = Date(timeIntervalSince1970: 1_795_900_000)

    init() throws {
        database = try AppDatabase.inMemory()
        store = ChatHistoryStore(database)
    }

    func turn(_ question: String, after seconds: TimeInterval = 0) -> SavedChatTurn {
        SavedChatTurn(question: question, answer: "Cavab: \(question)", stopped: false, details: "[]", createdAt: start.addingTimeInterval(seconds))
    }

    @Test func aChatIsCreatedByItsFirstTurnAndKeepsItsOrder() throws {
        let chat = UUID()
        try store.append(turn("Bu gün nə var?"), to: chat)
        try store.append(turn("Bəs sabah?", after: 60), to: chat)
        #expect(store.chats.count == 1)
        #expect(store.chats[0].title == "Bu gün nə var?")
        #expect(store.chats[0].createdAt == start)
        #expect(store.chats[0].updatedAt == start.addingTimeInterval(60))
        #expect(try store.turns(of: chat).map(\.question) == ["Bu gün nə var?", "Bəs sabah?"])
        #expect(try store.turns(of: chat)[1] == turn("Bəs sabah?", after: 60))
    }

    @Test func theLastChangedChatComesFirst() throws {
        let older = UUID(), newer = UUID()
        try store.append(turn("Köhnə"), to: older)
        try store.append(turn("Yeni", after: 10), to: newer)
        #expect(store.chats.map(\.id) == [newer, older])
        try store.append(turn("Köhnəyə davam", after: 20), to: older)
        #expect(store.chats.map(\.id) == [older, newer])
    }

    @Test func deletingAChatDeletesItsTurns() throws {
        let chat = UUID(), other = UUID()
        try store.append(turn("Bir"), to: chat)
        try store.append(turn("İki"), to: other)
        try store.delete(chat)
        #expect(store.chats.map(\.id) == [other])
        #expect(try store.turns(of: chat).isEmpty)
        try store.deleteAll()
        #expect(store.chats.isEmpty)
        #expect(try database.writer.read { db in try Int.fetchOne(db, sql: "SELECT count(*) FROM agent_chat_turn") } == 0)
    }

    @Test func expiredChatsAreDeletedFromTheirLastQuestion() throws {
        let old = UUID(), kept = UUID()
        try store.append(turn("Köhnə"), to: old)
        try store.append(turn("Davam edən"), to: kept)
        try store.append(turn("Son sual", after: 3 * 86_400), to: kept)
        let now = start.addingTimeInterval(3 * 86_400 + 3600)
        // A day: the chat continued three days later is kept until a day after its last question.
        #expect(try store.deleteChats(lastChangedBefore: ChatRetention.day.cutoff(now: now)) == 1)
        #expect(store.chats.map(\.id) == [kept])
        // Exactly at the cutoff, it stays.
        #expect(try store.deleteChats(lastChangedBefore: start.addingTimeInterval(3 * 86_400)) == 0)
        // Off: everything goes.
        #expect(try store.deleteChats(lastChangedBefore: ChatRetention.off.cutoff(now: now)) == 1)
        #expect(store.chats.isEmpty)
    }

    @Test func retentionDurations() {
        #expect(ChatRetention.off.duration == nil)
        #expect(ChatRetention.day.duration == 86_400)
        #expect(ChatRetention.week.duration == 604_800)
        #expect(ChatRetention.month.duration == 2_592_000)
    }

    @Test func deletedTextIsOverwritten() throws {
        #expect(try database.writer.read { db in try Int.fetchOne(db, sql: "PRAGMA secure_delete") } == 1)
    }

    @Test @MainActor func backupsLeaveChatsOutAndRestoreKeepsTheCurrentOnes() throws {
        let fixture = try BackupFixture()
        defer { fixture.cleanUp() }
        try fixture.seed()
        #expect(try fixture.database.writer.read { db in try Int.fetchOne(db, sql: "PRAGMA secure_delete") } == 1)
        let chats = ChatHistoryStore(fixture.database)
        let memory = AgentMemoryStore(fixture.database)
        try memory.add("Hesabatlar cümə günü göndərilir", source: .user, undoManager: nil)
        let chat = UUID()
        try chats.append(turn("Gizli söhbət mətni"), to: chat)

        let backup = try fixture.scratch("out").appending(path: "backup.sqlite")
        try DataBackup.write(fixture.database, to: backup, workingDirectory: try fixture.scratch("work"))
        let bytes = try Data(contentsOf: backup)
        #expect(bytes.range(of: Data("Gizli söhbət mətni".utf8)) == nil)
        let copy = try DatabaseQueue(path: backup.path)
        #expect(try copy.read { db in try Int.fetchOne(db, sql: "SELECT count(*) FROM agent_chat") } == 0)
        #expect(try copy.read { db in try Int.fetchOne(db, sql: "SELECT count(*) FROM agent_memory") } == 1)
        try copy.close()

        // Restoring brings the memory back and leaves the chats of the moment alone.
        try memory.deleteAll()
        let candidate = try DataRestore.inspect(backup, workingDirectory: try fixture.scratch("restore"))
        try DataRestore.restore(candidate, into: fixture.database, safetyCopyAt: nil, workingDirectory: try fixture.scratch("restore2"))
        memory.reload()
        chats.reload()
        #expect(memory.memories.map(\.text) == ["Hesabatlar cümə günü göndərilir"])
        #expect(chats.chats.map(\.id) == [chat])
    }
}
