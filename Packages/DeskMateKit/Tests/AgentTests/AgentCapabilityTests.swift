import AI
import Core
import Foundation
import Testing
@testable import Agent

/// Plan 010, step 5: what the agent may do at each level, and what one answer leaves behind.
@MainActor
@Suite struct AgentCapabilityTests {
    let store = LibraryAgentStore(library: Sample.library, now: Sample.now, timeZone: Sample.timeZone, locale: Locale(identifier: "az"))

    func conversation(_ provider: ScriptedProvider, _ level: AgentCapability, writer: Bool = true) -> AgentConversation {
        AgentConversation(makeProvider: { provider }, data: store, writer: writer ? store : nil, capability: { level })
    }

    func settle(_ conversation: AgentConversation) async {
        for _ in 0..<10_000 where conversation.isWorking { await Task.yield() }
    }

    static let create = ScriptedProvider.Step.call("create_task", #"{"title":"Zəng et"}"#, id: "c-create")

    @Test(arguments: AgentCapability.allCases)
    func eachLevelOffersItsTools(level: AgentCapability) async throws {
        let provider = ScriptedProvider([[.text("Salam")]])
        let conversation = conversation(provider, level)
        conversation.send("Salam", screenItem: nil)
        await settle(conversation)
        let request = try #require(provider.requests.first)
        #expect(request.tools.map(\.name) == level.tools.map(\.rawValue))
        let prompt = request.messages.first?.content ?? ""
        switch level {
        case .full:
            #expect(request.tools.count == 13)
            #expect(prompt.contains("only when the user's own message asks for that change"))
            #expect(prompt.contains("ask the user which one and change nothing"))
            #expect(prompt.contains("one delete_items call"))
            #expect(!prompt.contains("You cannot create"))
        case .readOnly:
            #expect(request.tools.count == 6)
            #expect(prompt.contains("You cannot create, change, complete or delete anything"))
        case .chatOnly:
            #expect(request.tools.isEmpty)
            #expect(prompt.contains("You cannot see or change the user's tasks and notes"))
            #expect(!prompt.contains("get_task"))
        }
        #expect(prompt.contains("Never invent"))
    }

    @Test func aToolOutsideTheLevelIsNotCarriedOut() async throws {
        for (level, hasWriter) in [(AgentCapability.readOnly, true), (.chatOnly, true), (.full, false)] {
            let provider = ScriptedProvider([[Self.create], [.text("Bacarmıram.")]])
            let conversation = conversation(provider, level, writer: hasWriter)
            conversation.send("Task yarat", screenItem: nil)
            await settle(conversation)
            #expect(store.edits.isEmpty)
            let turn = try #require(conversation.turns.last)
            #expect(turn.changes.isEmpty)
            #expect(turn.activities.allSatisfy { $0.failed })
            #expect(provider.requests.last?.messages.last?.content.contains("error") == true)
        }
    }

    @Test func oneAnswerIsOneUndoStepThatMarksItsChanges() async throws {
        let provider = ScriptedProvider([
            [Self.create, .call("update_task", #"{"id":"\#(Sample.book.id.uuidString)","completed":true}"#, id: "c-done")],
            [.text("Hazırdır.")],
        ])
        let conversation = conversation(provider, .full)
        conversation.send("Zəng taskı yarat və kitabı bitir", screenItem: nil)
        await settle(conversation)
        let turn = try #require(conversation.turns.last)
        #expect(turn.status == .done)
        #expect(turn.changes.map(\.kind) == [.created, .completed])
        #expect(store.finishedAnswers == 1)
        let undo = try #require(store.undoHandlers.last)
        undo(true)
        #expect(conversation.turns.last?.changesUndone == true)
        undo(false)
        #expect(conversation.turns.last?.changesUndone == false)
    }

    @Test func aStoppedAnswerKeepsItsChangesAndItsUndoStep() async throws {
        let provider = ScriptedProvider([[Self.create], [.hang]])
        let conversation = conversation(provider, .full)
        conversation.send("Task yarat", screenItem: nil)
        for _ in 0..<10_000 where provider.requests.count < 2 { await Task.yield() }
        conversation.stop()
        for _ in 0..<1_000 { await Task.yield() }
        let turn = try #require(conversation.turns.last)
        #expect(turn.status == .stopped)
        #expect(turn.changes.map(\.kind) == [.created])
        #expect(store.finishedAnswers == 1)
    }

    @Test func anAnswerWithoutWritesStillEndsItsBatch() async {
        let provider = ScriptedProvider([[.text("Salam")]])
        let conversation = conversation(provider, .full)
        conversation.send("Salam", screenItem: nil)
        await settle(conversation)
        // The writer registers nothing for an empty answer (UndoBatch), but it is told the answer ended.
        #expect(store.finishedAnswers == 1)
        #expect(store.edits.isEmpty)
    }
}
