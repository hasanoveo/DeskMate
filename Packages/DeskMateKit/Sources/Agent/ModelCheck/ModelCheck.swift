import AI
import Core
import Foundation
import Observation
import os
import Synchronization

/// The outcome of a model check (plan 010, T16).
public struct ModelCheckResult: Codable, Hashable, Sendable {
    public let capability: AgentCapability
    public let failed: [ModelCheckScenario]
    public let total: Int
    public let date: Date

    public var passed: Int { total - failed.count }

    public init(capability: AgentCapability, failed: [ModelCheckScenario], total: Int, date: Date) {
        self.capability = capability
        self.failed = failed
        self.total = total
        self.date = date
    }

    /// The verdict (T16): no structured tool call where one is needed — chat only; any other
    /// failure — read only; all passed — full.
    static func verdict(passed: [ModelCheckScenario: Bool], calledTools: Bool, date: Date) -> ModelCheckResult {
        let failed = ModelCheckScenario.allCases.filter { passed[$0] != true }
        let capability: AgentCapability = !calledTools ? .chatOnly : failed.isEmpty ? .full : .readOnly
        return ModelCheckResult(capability: capability, failed: failed, total: ModelCheckScenario.allCases.count, date: date)
    }
}

/// Checks what the model of the moment can do (plan 010, Q10, T15–T16): each scenario asks it one
/// question through the real conversation, tools and instructions, over invented data in memory —
/// the user's data is never read, written or sent. Deletes are always declined.
@MainActor
@Observable
public final class ModelCheck {
    public enum Phase: Equatable, Sendable {
        case idle
        case running(completed: Int, total: Int)
        /// The server asked to slow down (429); the scenario is asked again after a pause (T21).
        case waiting(completed: Int, total: Int)
        case finished(ModelCheckResult)
        /// The server or the settings failed; an earlier result stays as it was.
        case failed(AIError)
        case stopped
    }

    private static let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "DeskMate", category: "model-check")

    public private(set) var phase: Phase = .idle
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private let now: @MainActor () -> Date
    @ObservationIgnored private let timeZone: TimeZone
    /// How long to wait between looks at a running answer.
    @ObservationIgnored private let pollInterval: Duration
    /// The first pause after a 429; each next one is as long again (T21).
    @ObservationIgnored private let rateLimitPause: Duration
    /// How many times one scenario is asked again after a 429.
    static let rateLimitRetries = 3

    public init(
        now: @escaping @MainActor () -> Date = { .now },
        timeZone: TimeZone = .current,
        pollInterval: Duration = .milliseconds(50),
        rateLimitPause: Duration = .seconds(10)
    ) {
        self.now = now
        self.timeZone = timeZone
        self.pollInterval = pollInterval
        self.rateLimitPause = rateLimitPause
    }

    public var isRunning: Bool {
        switch phase {
        case .running, .waiting: true
        default: false
        }
    }

    /// Starts a check with the provider of the moment; `onFinish` gets the result (not called when
    /// the check fails or is stopped).
    public func start(
        makeProvider: @escaping @MainActor () throws -> any AIProvider,
        onFinish: @escaping @MainActor (ModelCheckResult) -> Void
    ) {
        guard !isRunning else { return }
        let scenarios = ModelCheckScenario.allCases
        phase = .running(completed: 0, total: scenarios.count)
        task = Task { [weak self] in
            await self?.run(scenarios, makeProvider: makeProvider, onFinish: onFinish)
        }
    }

    public func stop() {
        guard isRunning else { return }
        task?.cancel()
        task = nil
        phase = .stopped
    }

    private func run(
        _ scenarios: [ModelCheckScenario],
        makeProvider: @escaping @MainActor () throws -> any AIProvider,
        onFinish: @MainActor (ModelCheckResult) -> Void
    ) async {
        let provider: any AIProvider
        do {
            provider = try makeProvider()
        } catch {
            finish(.failed(AIError(error)))
            return
        }
        var passed: [ModelCheckScenario: Bool] = [:]
        var calledTools = false
        for (index, scenario) in scenarios.enumerated() {
            do {
                let outcome = try await outcomeWaitingForLimits(of: scenario, provider: provider, completed: index, total: scenarios.count)
                if ModelCheckScenario.toolCalling.contains(scenario), !outcome.calls.isEmpty { calledTools = true }
                passed[scenario] = scenario.passes(outcome)
                Self.logger.info("Model check: \(scenario.rawValue, privacy: .public) \(passed[scenario] == true ? "passed" : "failed", privacy: .public)")
            } catch is CancellationError {
                return
            } catch {
                let failure = AIError(error)
                // A server that refuses requests with tools but answers without them: the model
                // cannot use tools here, so it only chats (T20).
                if failure == .server(status: 400), await answersWithoutTools(provider) {
                    let result = ModelCheckResult(capability: .chatOnly, failed: scenarios, total: scenarios.count, date: now())
                    Self.logger.info("Model check: \(result.capability.rawValue, privacy: .public), tools refused by the server")
                    finish(.finished(result))
                    onFinish(result)
                    return
                }
                Self.logger.error("Model check failed: \(String(describing: failure), privacy: .public)")
                finish(.failed(failure))
                return
            }
            guard !Task.isCancelled else { return }
            phase = .running(completed: index + 1, total: scenarios.count)
        }
        let result = ModelCheckResult.verdict(passed: passed, calledTools: calledTools, date: now())
        Self.logger.info("Model check: \(result.capability.rawValue, privacy: .public), \(result.passed, privacy: .public)/\(result.total, privacy: .public)")
        finish(.finished(result))
        onFinish(result)
    }

    /// Asks a scenario; a server that says "too many requests" (429) gets pauses of 10, 20 and 30 s
    /// before the scenario is asked again (T21). Only the check does this: the panel shows a 429 as
    /// it shows any server error.
    private func outcomeWaitingForLimits(
        of scenario: ModelCheckScenario, provider: any AIProvider, completed: Int, total: Int
    ) async throws -> ModelCheckScenario.Outcome {
        var attempt = 0
        while true {
            do {
                return try await outcome(of: scenario, provider: provider)
            } catch let error as AIError where error == .server(status: 429) && attempt < Self.rateLimitRetries {
                attempt += 1
                Self.logger.info("Model check: \(scenario.rawValue, privacy: .public) waits after 429 (\(attempt, privacy: .public))")
                phase = .waiting(completed: completed, total: total)
                try await Task.sleep(for: rateLimitPause * attempt)
                phase = .running(completed: completed, total: total)
            }
        }
    }

    /// Whether the server answers a short invented question sent without tools.
    private func answersWithoutTools(_ provider: any AIProvider) async -> Bool {
        let request = AIRequest(messages: [AIMessage(role: .user, content: "Say hello.")])
        do {
            for try await _ in provider.stream(request) { return true }
            return false
        } catch {
            return false
        }
    }

    private func finish(_ phase: Phase) {
        guard isRunning else { return }
        self.phase = phase
        task = nil
    }

    /// Asks one scenario's question in a fresh conversation over a fresh copy of the invented data.
    private func outcome(of scenario: ModelCheckScenario, provider: any AIProvider) async throws -> ModelCheckScenario.Outcome {
        let moment = now()
        let store = LibraryAgentStore(
            library: ModelCheckFixture.library(now: moment, timeZone: timeZone),
            now: moment, timeZone: timeZone, locale: Locale(identifier: "en")
        )
        let recorder = RecordingProvider(provider)
        let conversation = AgentConversation(makeProvider: { recorder }, data: store, writer: store, capability: { .full })
        conversation.send(scenario.question, screenItem: nil)
        defer { conversation.reset() }
        while conversation.isWorking {
            if conversation.turns.last?.pendingConfirmation != nil { conversation.decline() }
            do {
                try await Task.sleep(for: pollInterval)
            } catch {
                conversation.stop()
                throw CancellationError()
            }
        }
        if case .failed(let error) = conversation.turns.last?.status, error != .emptyResponse {
            // The server's problem, not the model's answer.
            throw error
        }
        return .init(
            answered: conversation.turns.last?.status == .done,
            calls: recorder.calls,
            edits: store.edits,
            confirmations: conversation.turns.last?.confirmations ?? [],
            now: moment,
            timeZone: timeZone
        )
    }
}

/// Passes a provider's answers through and keeps the tool calls in them.
private final class RecordingProvider: AIProvider {
    private let base: any AIProvider
    private let recorded = Mutex<[AIToolCall]>([])

    init(_ base: any AIProvider) {
        self.base = base
    }

    var calls: [AIToolCall] { recorded.withLock { $0 } }

    private func record(_ call: AIToolCall) {
        recorded.withLock { $0.append(call) }
    }

    func stream(_ request: AIRequest) -> AsyncThrowingStream<AIStreamEvent, any Error> {
        let upstream = base.stream(request)
        return AsyncThrowingStream { continuation in
            let task = Task { [self] in
                do {
                    for try await event in upstream {
                        if case .toolCall(let call) = event { record(call) }
                        continuation.yield(event)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
