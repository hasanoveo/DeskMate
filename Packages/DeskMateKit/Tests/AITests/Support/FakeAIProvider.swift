import Foundation
import Synchronization
@testable import AI

/// A scripted provider: no network, invented text only.
final class FakeAIProvider: AIProvider {
    enum Step: Sendable {
        case text(String)
        /// The model says it is thinking.
        case thinking
        /// The model calls a tool.
        case toolCall(AIToolCall)
        case fail(AIError)
        /// Waits until the reading task is cancelled (or for a very long time).
        case hang
    }

    private struct State {
        var scripts: [[Step]]
        var requests: [AIRequest] = []
        var delivered = 0
        var terminations = 0
    }

    private let state: Mutex<State>

    /// Each call to `stream` plays the next script; the last one repeats.
    init(scripts: [[Step]]) {
        state = Mutex(State(scripts: scripts))
    }

    convenience init(_ steps: Step...) {
        self.init(scripts: [steps])
    }

    var requests: [AIRequest] { state.withLock { $0.requests } }
    /// How many text pieces left the provider.
    var delivered: Int { state.withLock { $0.delivered } }
    /// How many streams have ended, for any reason.
    var terminations: Int { state.withLock { $0.terminations } }

    func stream(_ request: AIRequest) -> AsyncThrowingStream<AIStreamEvent, any Error> {
        let steps = state.withLock { state -> [Step] in
            state.requests.append(request)
            let index = min(state.requests.count - 1, state.scripts.count - 1)
            return index >= 0 ? state.scripts[index] : []
        }
        return AsyncThrowingStream { continuation in
            let task = Task { [self] in
                do {
                    for step in steps {
                        try Task.checkCancellation()
                        // Lets the reader take each piece before the next one is produced.
                        await Task.yield()
                        switch step {
                        case .text(let text):
                            state.withLock { $0.delivered += 1 }
                            continuation.yield(.text(text))
                        case .thinking:
                            continuation.yield(.thinking)
                        case .toolCall(let call):
                            continuation.yield(.toolCall(call))
                        case .fail(let error):
                            throw error
                        case .hang:
                            try await Task.sleep(for: .seconds(3600))
                        }
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { [self] _ in
                state.withLock { $0.terminations += 1 }
                task.cancel()
            }
        }
    }
}
