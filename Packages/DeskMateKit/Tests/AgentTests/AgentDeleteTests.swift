import AI
import Core
import Foundation
import Testing
@testable import Agent

/// Plan 010, step 4: deleting only after the user's yes in the panel.
@MainActor
@Suite struct AgentDeleteTests {
    let store = LibraryAgentStore(library: Sample.library, now: Sample.now, timeZone: Sample.timeZone, locale: Locale(identifier: "az"))

    func conversation(_ provider: ScriptedProvider) -> AgentConversation {
        AgentConversation(makeProvider: { provider }, data: store, writer: store, capability: { .full })
    }

    func settle(_ conversation: AgentConversation) async {
        for _ in 0..<10_000 where conversation.isWorking { await Task.yield() }
    }

    func waitForConfirmation(_ conversation: AgentConversation) async {
        for _ in 0..<10_000 where conversation.turns.last?.pendingConfirmation == nil && conversation.isWorking {
            await Task.yield()
        }
    }

    static func deleteBook(_ extra: String = "") -> ScriptedProvider.Step {
        .call("delete_items", #"{"task_ids":["\#(Sample.book.id.uuidString)"\#(extra)]}"#, id: "c-delete")
    }

    @Test func deletesOnlyAfterYes() async throws {
        let provider = ScriptedProvider([[Self.deleteBook()], [.text("Silindi.")]])
        let conversation = conversation(provider)
        conversation.send("Kitab taskını sil", screenItem: nil)
        await waitForConfirmation(conversation)
        let pending = try #require(conversation.turns.last?.pendingConfirmation)
        #expect(pending.action == .delete)
        #expect(pending.items == [AgentItem(ref: .task(Sample.book.id), title: "Kitab oxu")])
        #expect(store.library.task(id: Sample.book.id) != nil) // nothing yet
        #expect(conversation.isWorking)

        conversation.confirm()
        await settle(conversation)
        let turn = try #require(conversation.turns.last)
        #expect(turn.status == .done)
        #expect(turn.answer == "Silindi.")
        #expect(turn.confirmations.map(\.decision) == [.confirmed])
        #expect(turn.pendingConfirmation == nil)
        #expect(store.library.task(id: Sample.book.id) == nil)
        #expect(turn.changes == [AgentChange(.deleted, AgentItem(ref: .task(Sample.book.id), title: "Kitab oxu"))])
        #expect(provider.requests.last?.messages.last?.content.contains("\"deleted\"") == true)
        #expect(store.finishedAnswers == 1) // one undo step for the answer
    }

    @Test func noDeletesNothingAndTheModelIsTold() async throws {
        let provider = ScriptedProvider([[Self.deleteBook()], [.text("Silmədim.")]])
        let conversation = conversation(provider)
        conversation.send("Kitab taskını sil", screenItem: nil)
        await waitForConfirmation(conversation)
        conversation.decline()
        await settle(conversation)
        let turn = try #require(conversation.turns.last)
        #expect(turn.status == .done)
        #expect(turn.confirmations.map(\.decision) == [.declined])
        #expect(turn.changes.isEmpty)
        #expect(store.library.task(id: Sample.book.id) != nil)
        #expect(provider.requests.last?.messages.last?.content.contains("declined") == true)
    }

    @Test func stoppingOrANewChatIsANo() async throws {
        for reset in [false, true] {
            let provider = ScriptedProvider([[Self.deleteBook()], [.text("…")]])
            let conversation = conversation(provider)
            conversation.send("Kitab taskını sil", screenItem: nil)
            await waitForConfirmation(conversation)
            if reset { conversation.reset() } else { conversation.stop() }
            for _ in 0..<1_000 { await Task.yield() }
            #expect(store.library.task(id: Sample.book.id) != nil)
            if reset {
                #expect(conversation.turns.isEmpty)
            } else {
                #expect(conversation.turns.last?.status == .stopped)
                #expect(conversation.turns.last?.confirmations.map(\.decision) == [.declined])
            }
        }
    }

    @Test func anUnknownIdAsksNothing() async throws {
        let provider = ScriptedProvider([[Self.deleteBook(##","\##(UUID().uuidString)""##)], [.text("Tapmadım.")]])
        let conversation = conversation(provider)
        conversation.send("Sil", screenItem: nil)
        await settle(conversation)
        let turn = try #require(conversation.turns.last)
        #expect(turn.confirmations.isEmpty)
        #expect(store.library.task(id: Sample.book.id) != nil)
        #expect(provider.requests.last?.messages.last?.content.contains("No task has") == true)
    }

    @Test func withoutAConfirmerNothingIsDeleted() async {
        let call = AIToolCall(id: "c", name: "delete_items", arguments: #"{"task_ids":["\#(Sample.book.id.uuidString)"]}"#)
        let result = await AgentTool.run(call, data: store, writer: store)
        #expect(result.content.contains("confirmation"))
        #expect(store.edits.isEmpty)
    }

    @Test func deletingATaskTakesItsSubtasksTagsAndLinks() async {
        let call = AIToolCall(
            id: "c", name: "delete_items",
            arguments: #"{"task_ids":["\#(Sample.report.id.uuidString)"],"note_ids":["\#(Sample.meetingNote.id.uuidString)"]}"#
        )
        var asked: [AgentConfirmation] = []
        let result = await AgentTool.run(call, data: store, writer: store, confirm: { asked.append($0); return true })
        #expect(asked.first?.items.map(\.title) == ["Hesabat hazırla", "Görüş qeydləri"])
        #expect(result.changes.map(\.kind) == [.deleted, .deleted])
        #expect(store.library.task(id: Sample.report.id) == nil)
        #expect(store.library.note(id: Sample.meetingNote.id) == nil)
        #expect(store.library.subtasks(ofTask: Sample.report.id).isEmpty)
        #expect(store.library.noteIDsByTask.isEmpty)
        #expect(store.library.tags.map(\.name) == ["zəng"]) // still on the meeting task
    }

    @Test func deletingCountsEveryItemAgainstTheBudget() async {
        let call = AIToolCall(
            id: "c", name: "delete_items",
            arguments: #"{"task_ids":["\#(Sample.book.id.uuidString)","\#(Sample.done.id.uuidString)"]}"#
        )
        let result = await AgentTool.run(call, data: store, writer: store, budget: AgentWriteBudget(limit: 1), confirm: { _ in true })
        #expect(result.content.contains("Too many"))
        #expect(store.edits.isEmpty)
    }
}
