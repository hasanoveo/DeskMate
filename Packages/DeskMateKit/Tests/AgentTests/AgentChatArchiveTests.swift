import AI
import Core
import Foundation
import Testing
@testable import Agent

/// An archive in memory, as the app's database keeps it.
@MainActor
final class MemoryChatArchive: AgentChatArchive {
    var chats: [UUID: [SavedChatTurn]] = [:]
    var isOn = true

    func save(_ turn: SavedChatTurn, chatID: UUID) {
        guard isOn else { return }
        chats[chatID, default: []].append(turn)
    }

    func turns(of chatID: UUID) -> [SavedChatTurn] { chats[chatID] ?? [] }
}

/// Plan 011, step 5: conversations are saved and opened again.
@MainActor
@Suite struct AgentChatArchiveTests {
    let store = LibraryAgentStore(library: Sample.library, now: Sample.now, timeZone: Sample.timeZone, locale: Locale(identifier: "az"))
    let archive = MemoryChatArchive()

    func conversation(_ provider: ScriptedProvider, memory: InMemoryAgentMemory? = nil) -> AgentConversation {
        AgentConversation(
            makeProvider: { provider }, data: store, writer: store, capability: { .full },
            memory: memory, archive: archive, now: { Sample.now }
        )
    }

    func settle(_ conversation: AgentConversation) async {
        for _ in 0..<10_000 where conversation.isWorking { await Task.yield() }
    }

    static let today = ScriptedProvider.Step.call("list_tasks", #"{"view":"today"}"#, id: "c-today")

    @Test func finishedAnswersAreSavedWithTheirLinesButNotWhatTheToolsRead() async throws {
        let provider = ScriptedProvider([
            [Self.today],
            [.call("create_task", #"{"title":"Zəng et"}"#, id: "c1"), .call("remember", #"{"text":"Calls on Mondays"}"#, id: "c2")],
            [.text("Hazırdır.")],
        ])
        let conversation = conversation(provider, memory: InMemoryAgentMemory())
        conversation.send("Bu gün nə var? Zəng taskı yarat.", screenItem: nil)
        await settle(conversation)
        let saved = try #require(archive.chats[conversation.chatID]?.first)
        #expect(saved.question == "Bu gün nə var? Zəng taskı yarat.")
        #expect(saved.answer == "Hazırdır.")
        #expect(!saved.stopped)
        #expect(saved.createdAt == Sample.now)
        // Titles and ids of what was read, not the tool's result.
        #expect(saved.details.contains("Hesabat hazırla"))
        #expect(!saved.details.contains("deadline"))
        #expect(saved.details.contains("Calls on Mondays"))

        let shown = AgentTurn(saved)
        let original = try #require(conversation.turns.first)
        #expect(shown.question == original.question && shown.answer == original.answer)
        #expect(shown.activities == original.activities)
        #expect(shown.changes == original.changes)
        #expect(shown.memoryChanges == original.memoryChanges)
        #expect(shown.status == .done)
    }

    @Test func stoppedAnswersAreSavedFailedOnesAreNot() async throws {
        let failing = ScriptedProvider([[.fail(.server(status: 500))]])
        let conversation = conversation(failing)
        conversation.send("Salam", screenItem: nil)
        await settle(conversation)
        #expect(archive.chats.isEmpty)

        let slow = ScriptedProvider([[.text("Yazıram"), .hang]])
        let second = self.conversation(slow)
        second.send("Uzun cavab ver", screenItem: nil)
        for _ in 0..<1_000 where second.turns.last?.answer.isEmpty != false { await Task.yield() }
        second.stop()
        let saved = try #require(archive.chats[second.chatID]?.first)
        #expect(saved.stopped)
        #expect(saved.answer == "Yazıram")
    }

    @Test func anOpenedConversationGoesOnWithItsQuestionsAndAnswers() async throws {
        let first = ScriptedProvider([[.text("Bir.")], [.text("İki.")]])
        let conversation = conversation(first)
        conversation.send("Birinci sual", screenItem: nil)
        await settle(conversation)
        conversation.send("İkinci sual", screenItem: nil)
        await settle(conversation)
        let id = conversation.chatID

        conversation.reset()
        #expect(conversation.chatID != id)
        #expect(conversation.turns.isEmpty)

        let next = ScriptedProvider([[.text("Üç.")]])
        let reopened = self.conversation(next)
        reopened.open(id)
        #expect(reopened.chatID == id)
        #expect(reopened.turns.map(\.question) == ["Birinci sual", "İkinci sual"])
        reopened.send("Üçüncü sual", screenItem: nil)
        await settle(reopened)
        let request = try #require(next.requests.first)
        #expect(request.messages.map(\.role) == [.system, .user, .assistant, .user, .assistant, .user])
        #expect(request.messages[1].content == "Birinci sual")
        #expect(request.messages[4].content == "İki.")
        #expect(archive.chats[id]?.count == 3)
    }

    @Test func nothingIsSavedWhenTheArchiveIsOff() async throws {
        archive.isOn = false
        let conversation = conversation(ScriptedProvider([[.text("Salam")]]))
        conversation.send("Salam", screenItem: nil)
        await settle(conversation)
        #expect(archive.chats.isEmpty)
        conversation.open(conversation.chatID)
        #expect(conversation.turns.count == 1)
    }
}
