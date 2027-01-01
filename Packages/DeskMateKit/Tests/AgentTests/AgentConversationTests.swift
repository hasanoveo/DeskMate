import AI
import Core
import Foundation
import Testing
@testable import Agent

@MainActor
@Suite struct AgentConversationTests {
    let data = FakeAgentData(Sample.snapshot())

    func conversation(_ provider: ScriptedProvider) -> AgentConversation {
        AgentConversation(makeProvider: { provider }, data: data)
    }

    /// Lets the answer run until it is no longer being written.
    func settle(_ conversation: AgentConversation) async {
        for _ in 0..<10_000 where conversation.isWorking { await Task.yield() }
    }

    static let today = ScriptedProvider.Step.call("list_tasks", #"{"view":"today"}"#, id: "c-today")

    @Test func aQuestionGetsAnAnswer() async throws {
        let provider = ScriptedProvider([[.thinking, .text("Salam"), .text("!")]])
        let conversation = conversation(provider)
        conversation.send("  Salam  ", screenItem: nil)
        #expect(conversation.isWorking)
        await settle(conversation)
        let turn = try #require(conversation.turns.first)
        #expect(turn.question == "Salam")
        #expect(turn.answer == "Salam!")
        #expect(turn.status == .done)
        let request = try #require(provider.requests.first)
        #expect(request.messages.map(\.role) == [.system, .user])
        #expect(request.tools.map(\.name) == AgentTool.definitions.map(\.name))
    }

    @Test func aToolResultGoesBackAndTheAnswerFollows() async throws {
        let provider = ScriptedProvider([[Self.today], [.text("Bu gün iki task var.")]])
        let conversation = conversation(provider)
        conversation.send("Bu gün nə var?", screenItem: nil)
        await settle(conversation)
        let turn = try #require(conversation.turns.first)
        #expect(turn.answer == "Bu gün iki task var.")
        #expect(turn.activities.map(\.tool) == [.listTasks])
        #expect(turn.activities.first?.items.map(\.title) == ["Gecikən ödəniş", "Hesabat hazırla"])
        let second = try #require(provider.requests.last)
        #expect(second.messages.map(\.role) == [.system, .user, .assistant, .tool])
        #expect(second.messages[2].toolCalls.map(\.id) == ["c-today"])
        #expect(second.messages[3].toolCallID == "c-today")
        #expect(second.messages[3].content.contains("Hesabat hazırla"))
    }

    @Test func textBeforeToolCallsIsNotPartOfTheAnswer() async {
        let provider = ScriptedProvider([[.text("Baxıram…"), Self.today], [.text("Hazırdır.")]])
        let conversation = conversation(provider)
        conversation.send("Bu gün?", screenItem: nil)
        await settle(conversation)
        #expect(conversation.turns.first?.answer == "Hazırdır.")
    }

    @Test func twoToolsInOneAnswer() async throws {
        let note = ScriptedProvider.Step.call("get_note", #"{"id":"\#(Sample.meetingNote.id.uuidString)"}"#, id: "c-note")
        let provider = ScriptedProvider([[Self.today, note], [.text("Oldu.")]])
        let conversation = conversation(provider)
        conversation.send("Hamısı?", screenItem: nil)
        await settle(conversation)
        #expect(conversation.turns.first?.activities.map(\.tool) == [.listTasks, .getNote])
        let last = try #require(provider.requests.last)
        #expect(last.messages.filter { $0.role == .tool }.map(\.toolCallID) == ["c-today", "c-note"])
    }

    @Test func afterSixToolRoundsTheModelIsAskedWithoutTools() async {
        let rounds = Array(repeating: [Self.today], count: AgentConversation.maxToolRounds)
        let provider = ScriptedProvider(rounds + [[.text("Son cavab.")]])
        let conversation = conversation(provider)
        conversation.send("Təkrar-təkrar", screenItem: nil)
        await settle(conversation)
        #expect(provider.requests.count == 7)
        #expect(provider.requests.prefix(6).allSatisfy { $0.tools.count == AgentTool.readingTools.count })
        #expect(provider.requests.last?.tools.isEmpty == true)
        #expect(conversation.turns.first?.answer == "Son cavab.")
        #expect(conversation.turns.first?.status == .done)
    }

    @Test func aModelThatNeverAnswersEndsAsAnEmptyAnswer() async {
        let provider = ScriptedProvider([[Self.today]])
        let conversation = conversation(provider)
        conversation.send("Sonsuz", screenItem: nil)
        await settle(conversation)
        #expect(provider.requests.count == 7)
        #expect(conversation.turns.first?.status == .failed(.emptyResponse))
    }

    /// Plan 023, D2: when the rounds ran out and the last answer is empty, the turn ends with the
    /// app's line instead of an error; what was done stays.
    @Test func runningOutOfRoundsEndsWithTheCutOffLine() async throws {
        let provider = ScriptedProvider([[Self.today]])
        let conversation = AgentConversation(makeProvider: { provider }, data: data, cutOffAnswer: { "Hamısını bitirə bilmədim." })
        conversation.send("Sonsuz", screenItem: nil)
        await settle(conversation)
        let turn = try #require(conversation.turns.first)
        #expect(turn.status == .done)
        #expect(turn.answer == "Hamısını bitirə bilmədim.")
        #expect(turn.activities.count == AgentConversation.maxToolRounds)
    }

    /// The OpenAI reader throws on an empty answer before the loop sees it (found live in D3).
    @Test func aThrownEmptyAnswerAfterTheLimitAlsoEndsWithTheCutOffLine() async throws {
        let rounds = Array(repeating: [Self.today], count: AgentConversation.maxToolRounds)
        let provider = ScriptedProvider(rounds + [[.fail(.emptyResponse)]])
        let conversation = AgentConversation(makeProvider: { provider }, data: data, cutOffAnswer: { "Hamısını bitirə bilmədim." })
        conversation.send("Sonsuz", screenItem: nil)
        await settle(conversation)
        #expect(conversation.turns.first?.status == .done)
        #expect(conversation.turns.first?.answer == "Hamısını bitirə bilmədim.")
    }

    @Test func anEmptyAnswerBeforeTheLimitIsStillAnError() async {
        let provider = ScriptedProvider([[.text("  ")]])
        let conversation = AgentConversation(makeProvider: { provider }, data: data, cutOffAnswer: { "Hamısını bitirə bilmədim." })
        conversation.send("Salam", screenItem: nil)
        await settle(conversation)
        #expect(conversation.turns.first?.status == .failed(.emptyResponse))
    }

    @Test func stoppingKeepsWhatWasWrittenAndEndsTheRequest() async throws {
        let provider = ScriptedProvider([[.text("Yarım"), .hang], [.text("Təzə")]])
        let conversation = conversation(provider)
        conversation.send("Uzun sual", screenItem: nil)
        for _ in 0..<10_000 where conversation.turns.first?.answer != "Yarım" { await Task.yield() }
        conversation.stop()
        #expect(conversation.turns.first?.status == .stopped)
        #expect(conversation.turns.first?.answer == "Yarım")
        #expect(!conversation.isWorking)
        for _ in 0..<10_000 where provider.ended < 1 { await Task.yield() }
        #expect(provider.ended == 1)
        // The stopped turn is not part of what the model sees next.
        conversation.send("Yeni sual", screenItem: nil)
        await settle(conversation)
        #expect(provider.requests.last?.messages.map(\.content).dropFirst() == ["Yeni sual"])
        #expect(conversation.turns.last?.answer == "Təzə")
    }

    @Test func aFailureCanBeTriedAgain() async throws {
        let provider = ScriptedProvider([[.fail(.timedOut)], [.text("İndi oldu.")]])
        let conversation = conversation(provider)
        conversation.send("Sual", screenItem: AgentItem(ref: .task(Sample.report.id), title: "Hesabat hazırla"))
        await settle(conversation)
        #expect(conversation.turns.first?.status == .failed(.timedOut))
        conversation.retry()
        await settle(conversation)
        #expect(conversation.turns.count == 1)
        #expect(conversation.turns.first?.answer == "İndi oldu.")
        #expect(conversation.turns.first?.screenItem?.title == "Hesabat hazırla")
        #expect(provider.requests.last?.messages.map(\.role) == [.system, .user])
        // Nothing to try again now.
        conversation.retry()
        #expect(provider.requests.count == 2)
    }

    @Test func providerProblemsFailAtOnce() async {
        let conversation = AgentConversation(makeProvider: { throw AIError.notConfigured }, data: data)
        conversation.send("Salam", screenItem: nil)
        await settle(conversation)
        #expect(conversation.turns.first?.status == .failed(.notConfigured))
    }

    @Test func finishedTurnsAreRememberedUntilANewConversation() async throws {
        let provider = ScriptedProvider([[Self.today], [.text("İki task.")], [.text("Bəli.")], [.text("Təzə.")]])
        let conversation = conversation(provider)
        conversation.send("Bu gün?", screenItem: nil)
        await settle(conversation)
        conversation.send("Əminsən?", screenItem: nil)
        await settle(conversation)
        let third = try #require(provider.requests.dropFirst(2).first)
        #expect(third.messages.map(\.role) == [.system, .user, .assistant, .tool, .assistant, .user])
        #expect(third.messages.last?.content == "Əminsən?")
        conversation.reset()
        #expect(conversation.turns.isEmpty)
        conversation.send("Yeni", screenItem: nil)
        await settle(conversation)
        #expect(provider.requests.last?.messages.map(\.role) == [.system, .user])
    }

    @Test func blankQuestionsAndQuestionsWhileWorkingAreIgnored() async {
        let provider = ScriptedProvider([[.text("Bir"), .hang]])
        let conversation = conversation(provider)
        conversation.send("   ", screenItem: nil)
        #expect(conversation.turns.isEmpty)
        conversation.send("Birinci", screenItem: nil)
        conversation.send("İkinci", screenItem: nil)
        #expect(conversation.turns.map(\.question) == ["Birinci"])
        conversation.reset()
    }

    @Test func theItemOnScreenReachesTheInstructions() async throws {
        let provider = ScriptedProvider([[.text("Bəli.")]])
        let conversation = conversation(provider)
        conversation.send("Bu task nədir?", screenItem: AgentItem(ref: .task(Sample.report.id), title: "Hesabat hazırla"))
        await settle(conversation)
        let system = try #require(provider.requests.first?.messages.first?.content)
        #expect(system.contains(#"the task "Hesabat hazırla" open"#))
        #expect(system.contains("Saturday, 2026-11-28 10:00"))
        // And right after the question (plan 010, step 9); the panel still shows the question alone.
        let question = try #require(provider.requests.first?.messages.last?.content)
        #expect(question.hasPrefix("Bu task nədir?\n\n(On screen now: the task \"Hesabat hazırla\""))
        #expect(conversation.turns.first?.question == "Bu task nədir?")
    }
}
