import Foundation

/// "Test connection": one tiny request along the real path, stopped as soon as the model starts to
/// answer. The address, the key and the model are checked together.
public enum AIConnectionCheck {
    static let request = AIRequest(messages: [AIMessage(role: .user, content: "Reply with the single word OK.")])
    /// The longest the whole check may take.
    public static let defaultDeadline: Duration = .seconds(30)

    /// How long the model took to start answering — its first piece of text, or the first sign that
    /// it is thinking — or what went wrong. A check that outlasts `deadline` is a timeout.
    public static func run(
        _ provider: any AIProvider,
        deadline: Duration = defaultDeadline
    ) async -> Result<Duration, AIError> {
        let clock = ContinuousClock()
        let start = clock.now
        return await withTaskGroup(of: Result<Duration, AIError>?.self) { group in
            group.addTask {
                do {
                    // Leaving the loop ends the stream, and with it the request.
                    for try await _ in provider.stream(request) {
                        return .success(clock.now - start)
                    }
                    return Task.isCancelled ? nil : .failure(.emptyResponse)
                } catch {
                    return error is CancellationError ? nil : .failure(AIError(error))
                }
            }
            group.addTask {
                guard (try? await Task.sleep(for: deadline)) != nil else { return nil }
                return .failure(.timedOut)
            }
            var result: Result<Duration, AIError> = .failure(.timedOut)
            for await finished in group {
                guard let finished else { continue }
                result = finished
                break
            }
            group.cancelAll()
            return result
        }
    }
}
