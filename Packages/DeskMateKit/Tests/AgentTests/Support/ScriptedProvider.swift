import AI
import Foundation
import Synchronization

/// A provider that plays scripted answers, one per request; no network, invented text only.
final class ScriptedProvider: AIProvider {
    enum Step: Sendable {
        case text(String)
        case thinking
        case call(String, String, id: String = UUID().uuidString)
        case fail(AIError)
        /// Waits until the reader is cancelled.
        case hang
    }

    private let state: Mutex<(scripts: [[Step]], requests: [AIRequest], ended: Int)>

    /// Each request plays the next script; the last one repeats.
    init(_ scripts: [[Step]]) {
        state = Mutex((scripts, [], 0))
    }

    var requests: [AIRequest] { state.withLock { $0.requests } }
    var ended: Int { state.withLock { $0.ended } }

    func stream(_ request: AIRequest) -> AsyncThrowingStream<AIStreamEvent, any Error> {
        let steps = state.withLock { state -> [Step] in
            state.requests.append(request)
            return state.scripts.isEmpty ? [] : state.scripts[min(state.requests.count - 1, state.scripts.count - 1)]
        }
        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    for step in steps {
                        try Task.checkCancellation()
                        await Task.yield()
                        switch step {
                        case .text(let text): continuation.yield(.text(text))
                        case .thinking: continuation.yield(.thinking)
                        case let .call(name, arguments, id): continuation.yield(.toolCall(AIToolCall(id: id, name: name, arguments: arguments)))
                        case .fail(let error): throw error
                        case .hang: try await Task.sleep(for: .seconds(3600))
                        }
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { [self] _ in
                state.withLock { $0.ended += 1 }
                task.cancel()
            }
        }
    }
}
