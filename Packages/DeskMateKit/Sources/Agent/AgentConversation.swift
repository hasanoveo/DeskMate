import AI
import Core
import Foundation
import Observation
import os

/// One question and the agent's answer to it, as the panel shows them.
public struct AgentTurn: Identifiable, Sendable {
    public enum Status: Sendable, Equatable {
        case working
        case done
        /// The user stopped it; what was written so far stays.
        case stopped
        case failed(AIError)
    }

    public let id = UUID()
    public let question: String
    /// What the user had open when asking (Q4).
    public let screenItem: AgentItem?
    /// The answer so far; text the model wrote before calling tools is not kept.
    public internal(set) var answer = ""
    /// What the tools did for this answer, in order.
    public internal(set) var activities: [AgentActivity] = []
    /// What the writing tools changed, in order (plan 010, T10).
    public internal(set) var changes: [AgentChange] = []
    /// What the agent saved to or deleted from its memory (plan 011).
    public internal(set) var memoryChanges: [AgentMemoryChange] = []
    /// What the user was asked to confirm, in order (T7).
    public internal(set) var confirmations: [AgentConfirmation] = []
    /// The changes were undone with ⌘Z (and not redone since).
    public internal(set) var changesUndone = false
    public internal(set) var status: Status = .working

    /// What the panel waits for the user to confirm.
    public var pendingConfirmation: AgentConfirmation? {
        confirmations.last.flatMap { $0.decision == nil ? $0 : nil }
    }
}

/// The conversation with the agent (plan 009, T7, T8): the questions, the answers and the loop in
/// between — ask the model, carry out the tools it calls, ask again with their results.
///
/// Only in memory: nothing is written to disk (Q3). Only finished answers become part of what the
/// model sees next time; a stopped or failed one stays on screen only.
@MainActor
@Observable
public final class AgentConversation {
    /// Most rounds of tool calls for one question; after them the model is asked once more without
    /// tools, so it has to answer.
    public static let maxToolRounds = 6

    private static let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "DeskMate", category: "agent")

    public private(set) var turns: [AgentTurn] = []
    /// The conversation's id in the archive (plan 011, step 5): a new one for each new conversation.
    public private(set) var chatID = UUID()

    @ObservationIgnored private let makeProvider: @MainActor () throws -> any AIProvider
    @ObservationIgnored private let data: any AgentDataSource
    @ObservationIgnored private let writer: (any AgentWriter)?
    @ObservationIgnored private let capability: @MainActor () -> AgentCapability
    @ObservationIgnored private let memory: (any AgentMemoryKeeper)?
    @ObservationIgnored private let memoryEnabled: @MainActor () -> Bool
    /// The user's own instructions from Settings (plan 021), read for each question.
    @ObservationIgnored private let instructions: @MainActor () -> String
    @ObservationIgnored private let archive: (any AgentChatArchive)?
    /// The line shown when the tool rounds ran out and the model's last answer was empty (plan 023,
    /// D2), in the interface language; blank keeps that an error.
    @ObservationIgnored private let cutOffAnswer: @MainActor () -> String
    @ObservationIgnored private let now: @MainActor () -> Date
    /// The answer waits for the user's yes or no (T7).
    @ObservationIgnored private var confirmationWaiter: CheckedContinuation<Bool, Never>?
    /// What the model has seen of finished turns: questions, tool calls, results and answers.
    @ObservationIgnored private var history: [AIMessage] = []
    @ObservationIgnored private var task: Task<Void, Never>?

    /// - Parameter makeProvider: builds the provider from the settings of the moment; called for each
    ///   question, so a changed setting takes effect at once.
    /// - Parameters:
    ///   - writer: where changes go; without one the agent only reads.
    ///   - capability: what the agent may do with the model of the moment (T14); read for each
    ///     question, like the provider.
    public init(
        makeProvider: @escaping @MainActor () throws -> any AIProvider,
        data: any AgentDataSource,
        writer: (any AgentWriter)? = nil,
        capability: @escaping @MainActor () -> AgentCapability = { .readOnly },
        memory: (any AgentMemoryKeeper)? = nil,
        memoryEnabled: @escaping @MainActor () -> Bool = { true },
        instructions: @escaping @MainActor () -> String = { "" },
        archive: (any AgentChatArchive)? = nil,
        cutOffAnswer: @escaping @MainActor () -> String = { "" },
        now: @escaping @MainActor () -> Date = { .now }
    ) {
        self.archive = archive
        self.cutOffAnswer = cutOffAnswer
        self.now = now
        self.makeProvider = makeProvider
        self.data = data
        self.writer = writer
        self.capability = capability
        self.memory = memory
        self.memoryEnabled = memoryEnabled
        self.instructions = instructions
    }

    public var isWorking: Bool { turns.last?.status == .working }

    /// Asks `question`. Ignored while an answer is being written or when the text is blank.
    public func send(_ question: String, screenItem: AgentItem?) {
        let question = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty, !isWorking else { return }
        let turn = AgentTurn(question: question, screenItem: screenItem)
        turns.append(turn)
        task = Task { [weak self] in
            await self?.answer(turn)
        }
    }

    /// Stops the answer being written. A question waiting for confirmation is declined.
    public func stop() {
        guard isWorking else { return }
        decide(false)
        task?.cancel()
        task = nil
        turns[turns.count - 1].status = .stopped
        archive?.save(turns[turns.count - 1].saved(at: now()), chatID: chatID)
    }

    /// Asks the last question again after it failed.
    public func retry() {
        guard let last = turns.last, case .failed = last.status else { return }
        turns.removeLast()
        send(last.question, screenItem: last.screenItem)
    }

    /// Forgets everything: a new conversation.
    public func reset() {
        decide(false)
        task?.cancel()
        task = nil
        turns = []
        history = []
        chatID = UUID()
    }

    /// Shows a saved conversation again and goes on with it (plan 011, Q5): the model sees its finished
    /// questions and answers — not what the tools read then, which it reads again when needed (Q7).
    /// Ignored while an answer is being written.
    public func open(_ id: UUID) {
        guard !isWorking, let archive else { return }
        let saved = archive.turns(of: id)
        guard !saved.isEmpty else { return }
        reset()
        chatID = id
        turns = saved.map(AgentTurn.init)
        history = saved.filter { !$0.stopped }.flatMap {
            [AIMessage(role: .user, content: $0.question), AIMessage.assistant($0.answer)]
        }
    }

    /// Says yes to what the panel asks to confirm.
    public func confirm() { decide(true) }

    /// Says no to what the panel asks to confirm.
    public func decline() { decide(false) }

    private func decide(_ yes: Bool) {
        guard let waiter = confirmationWaiter else { return }
        confirmationWaiter = nil
        Self.logger.info("Agent confirmation: \(yes ? "confirmed" : "declined", privacy: .public)")
        if let turn = turns.indices.last, let index = turns[turn].confirmations.indices.last {
            turns[turn].confirmations[index].decision = yes ? .confirmed : .declined
        }
        waiter.resume(returning: yes)
    }

    /// Shows `confirmation` in the turn and waits for the user.
    private func ask(_ confirmation: AgentConfirmation, in id: UUID) async -> Bool {
        guard !Task.isCancelled, confirmationWaiter == nil,
              let index = turns.firstIndex(where: { $0.id == id }), turns[index].status == .working
        else { return false }
        turns[index].confirmations.append(confirmation)
        return await withCheckedContinuation { confirmationWaiter = $0 }
    }

    // MARK: The loop

    private func answer(_ turn: AgentTurn) async {
        let id = turn.id
        let provider: any AIProvider
        do {
            provider = try makeProvider()
        } catch {
            finish(id, .failed(AIError(error)))
            return
        }
        var messages = history + [AIMessage(role: .user, content: AgentPrompt.userMessage(turn.question, screenItem: turn.screenItem))]
        var rounds = 0
        let budget = AgentWriteBudget()
        let reads = AgentReadLog()
        var level = capability()
        if writer == nil, level == .full { level = .readOnly }
        // Memory (plan 011): read with every question while it is on; changed where tools are offered.
        let memory = memoryEnabled() ? self.memory : nil
        let available = level.tools + (memory != nil && level != .chatOnly ? AgentTool.memoryTools : [])
        // Whatever was written becomes one undo step, however the answer ends (T3).
        defer { finishWrites(of: id) }
        do {
            while true {
                let snapshot = await data.snapshot()
                let system = AgentPrompt.system(
                    now: snapshot.now, timeZone: snapshot.timeZone, screenItem: turn.screenItem, capability: level,
                    memory: memory.map { AgentPrompt.Memory(entries: $0.memories, canChange: level != .chatOnly) },
                    instructions: instructions()
                )
                let tools = rounds < Self.maxToolRounds ? AgentTool.definitions(of: available) : []
                let request = AIRequest(messages: [AIMessage(role: .system, content: system)] + messages, tools: tools)
                let text: String
                let calls: [AIToolCall]
                do {
                    (text, calls) = try await stream(request, from: provider, into: id)
                } catch AIError.emptyResponse where rounds >= Self.maxToolRounds {
                    // The provider reports an empty last answer itself; handled below like an empty text (D2).
                    (text, calls) = ("", [])
                }
                // The last request goes without tools; a model that still calls one has not answered.
                guard !calls.isEmpty, rounds < Self.maxToolRounds else {
                    if text.contains(where: { !$0.isWhitespace }) {
                        messages.append(.assistant(text))
                        break
                    }
                    // The rounds ran out and the model said nothing: what was done stays in the
                    // activity and change lines, so this is not an error — the user can ask again (D2).
                    let cutOff = cutOffAnswer()
                    guard rounds >= Self.maxToolRounds, cutOff.contains(where: { !$0.isWhitespace }) else {
                        throw AIError.emptyResponse
                    }
                    update(id) { $0.answer = cutOff }
                    messages.append(.assistant(cutOff))
                    break
                }
                rounds += 1
                // Text before tool calls ("Let me look…") is not part of the answer.
                update(id) { $0.answer = "" }
                messages.append(.assistant(text, toolCalls: calls))
                for call in calls {
                    try Task.checkCancellation()
                    // Only the level's tools are carried out, whatever the model calls (T14).
                    let result = if let tool = AgentTool(rawValue: call.name), !available.contains(tool) {
                        AgentToolResult(
                            content: ToolOutput.error("The tool \"\(call.name)\" is not available now."),
                            activity: AgentActivity(tool: tool, failed: true)
                        )
                    } else {
                        await AgentTool.run(
                            call, data: data, writer: level == .full ? writer : nil, budget: budget,
                            confirm: { [weak self] confirmation in await self?.ask(confirmation, in: id) ?? false },
                            memory: memory,
                            reads: reads
                        )
                    }
                    Self.logger.info("Agent tool: \(call.name, privacy: .public)")
                    messages.append(.toolResult(result.content, for: call))
                    // Changes are kept even when the answer was stopped meanwhile: they happened.
                    if let index = turns.firstIndex(where: { $0.id == id }) {
                        if let activity = result.activity, turns[index].status == .working {
                            turns[index].activities.append(activity)
                        }
                        turns[index].changes += result.changes
                        turns[index].memoryChanges += result.memoryChanges
                    }
                }
            }
        } catch {
            guard !Task.isCancelled, !(error is CancellationError) else { return }
            let failure = AIError(error)
            Self.logger.error("Agent answer failed: \(String(describing: failure), privacy: .public)")
            finish(id, .failed(failure))
            return
        }
        guard !Task.isCancelled else { return }
        let changes = turns.first(where: { $0.id == id })?.changes.count ?? 0
        Self.logger.info(
            "Agent answered after \(rounds, privacy: .public) tool rounds, \(changes, privacy: .public) changes, \(level.rawValue, privacy: .public)"
        )
        history = messages
        finish(id, .done)
    }

    /// Saves the finished turn (Q7); a stopped one is saved by `stop()`.
    private func save(_ id: UUID) {
        guard let turn = turns.first(where: { $0.id == id }), turn.status == .done else { return }
        archive?.save(turn.saved(at: now()), chatID: chatID)
    }

    /// Ends the answer's writes: they become one undo step, which marks the turn when undone.
    private func finishWrites(of id: UUID) {
        writer?.finishAnswer { [weak self] undone in
            guard let self, let index = turns.firstIndex(where: { $0.id == id }) else { return }
            turns[index].changesUndone = undone
        }
    }

    /// Reads one answer of the model: its text goes on screen as it arrives; the tool calls come back.
    private func stream(_ request: AIRequest, from provider: any AIProvider, into id: UUID) async throws -> (String, [AIToolCall]) {
        var text = ""
        var calls: [AIToolCall] = []
        for try await event in provider.stream(request) {
            try Task.checkCancellation()
            switch event {
            case .text(let piece):
                text += piece
                update(id) { $0.answer += piece }
            case .thinking:
                break
            case .toolCall(let call):
                calls.append(call)
            }
        }
        return (text, calls)
    }

    /// Changes the turn while its answer is being written. After a stop or a reset the turn is gone or
    /// finished, and a late piece of the old answer changes nothing.
    private func update(_ id: UUID, _ change: (inout AgentTurn) -> Void) {
        guard let index = turns.firstIndex(where: { $0.id == id }), turns[index].status == .working else { return }
        change(&turns[index])
    }

    private func finish(_ id: UUID, _ status: AgentTurn.Status) {
        guard let index = turns.firstIndex(where: { $0.id == id }), turns[index].status == .working else { return }
        turns[index].status = status
        task = nil
        if status == .done { save(id) }
    }
}
