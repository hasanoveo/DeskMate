import AI
import Foundation
import Synchronization

/// A provider that answers each request by looking at it: a stand-in for a model of a given
/// behaviour. No network, invented text only.
final class OracleProvider: AIProvider {
    typealias Step = ScriptedProvider.Step
    let respond: @Sendable (AIRequest) -> [Step]
    private let count = Mutex(0)

    init(_ respond: @escaping @Sendable (AIRequest) -> [Step]) {
        self.respond = respond
    }

    var requests: Int { count.withLock { $0 } }

    func stream(_ request: AIRequest) -> AsyncThrowingStream<AIStreamEvent, any Error> {
        count.withLock { $0 += 1 }
        let steps = respond(request)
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
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
