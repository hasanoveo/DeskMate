import Core
import Foundation
import Testing
@testable import Storage

/// Plan 011, step 6: conversations are deleted when their time is up.
@MainActor
@Suite struct ChatRetentionSweeperTests {
    let store: ChatHistoryStore
    let start = Date(timeIntervalSince1970: 1_795_900_000)

    init() throws {
        store = ChatHistoryStore(try AppDatabase.inMemory())
    }

    func save(_ question: String, daysAgo: Double, now: Date) throws -> UUID {
        let id = UUID()
        try store.append(SavedChatTurn(question: question, answer: "", stopped: false, createdAt: now.addingTimeInterval(-daysAgo * 86_400)), to: id)
        return id
    }

    @Test(arguments: [(ChatRetention.day, 1), (.week, 2), (.month, 3), (.off, 0)])
    func eachRetentionKeepsItsOwn(retention: ChatRetention, kept: Int) throws {
        let now = start
        _ = try save("Saat əvvəl", daysAgo: 1.0 / 24, now: now)
        _ = try save("Üç gün əvvəl", daysAgo: 3, now: now)
        _ = try save("İyirmi gün əvvəl", daysAgo: 20, now: now)
        _ = try save("Qırx gün əvvəl", daysAgo: 40, now: now)
        let sweeper = ChatRetentionSweeper(store: store, retention: { retention }, now: { now })
        sweeper.sweep()
        #expect(store.chats.count == kept)
    }

    @Test func theBoundaryMomentIsKept() throws {
        let now = start
        _ = try save("Düz bir gün", daysAgo: 1, now: now)
        let sweeper = ChatRetentionSweeper(store: store, retention: { .day }, now: { now })
        #expect(sweeper.sweep() == 0)
        let later = ChatRetentionSweeper(store: store, retention: { .day }, now: { now.addingTimeInterval(0.01) })
        #expect(later.sweep() == 1)
    }

    @Test func theTimerSweepsAgain() async throws {
        var now = start
        _ = try save("Köhnələcək", daysAgo: 0, now: start)
        let sweeper = ChatRetentionSweeper(store: store, retention: { .day }, now: { now })
        sweeper.start(every: .milliseconds(20))
        #expect(store.chats.count == 1)
        now = start.addingTimeInterval(2 * 86_400)
        for _ in 0..<200 where !store.chats.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
        sweeper.stop()
        #expect(store.chats.isEmpty)
    }
}
