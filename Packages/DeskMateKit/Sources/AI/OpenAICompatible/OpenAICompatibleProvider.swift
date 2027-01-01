import Foundation
import os
import Synchronization

/// A server that speaks the OpenAI-compatible chat API (a local GLM, for example), read as a stream.
///
/// One request, sent once: a failure is not retried — trying again is the user's decision. The one
/// exception is a server that rejects the request until the model's reasoning is turned off (plan
/// 010, T19): the request is sent again once with `reasoning_effort: "none"`; when that helps, later
/// requests to the same server and model send it at once. The address, the model, the key and the text never
/// reach the log; only the kind of a failure does.
public struct OpenAICompatibleProvider: AIProvider {
    /// How long the server may stay silent before the request stops.
    public static let defaultIdleTimeout: Duration = .seconds(60)

    private static let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "DeskMate", category: "ai")
    /// How much of an error answer is read to find out what went wrong.
    private static let errorBodyLimit = 64 * 1024

    /// Server and model pairs that take requests only with reasoning turned off; kept while the app runs.
    private static let reasoningOff = Mutex<Set<String>>([])

    private let endpoint: AIEndpoint
    private let model: String
    private let key: String?
    private let session: URLSession

    /// - Parameter session: made by `makeSession`; tests pass one that never touches the network.
    public init(endpoint: AIEndpoint, model: String, key: String?, session: URLSession = makeSession()) {
        self.endpoint = endpoint
        self.model = model
        self.key = key
        self.session = session
    }

    /// A session that keeps nothing: no cache, no cookies, no stored credentials.
    public static func makeSession(
        idleTimeout: Duration = defaultIdleTimeout,
        protocolClasses: [AnyClass]? = nil
    ) -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = Double(idleTimeout.components.seconds)
            + Double(idleTimeout.components.attoseconds) / 1e18
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.urlCache = nil
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCredentialStorage = nil
        configuration.waitsForConnectivity = false
        if let protocolClasses { configuration.protocolClasses = protocolClasses }
        return URLSession(configuration: configuration)
    }

    public func stream(_ request: AIRequest) -> AsyncThrowingStream<AIStreamEvent, any Error> {
        let (endpoint, model, key, session) = (endpoint, model, key, session)
        let pair = "\(endpoint.baseURL.absoluteString)\n\(model)"
        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let remembered = Self.reasoningOff.withLock { $0.contains(pair) }
                    var reasoningOff = remembered
                    var bytes: URLSession.AsyncBytes
                    while true {
                        let urlRequest = OpenAIChatFormat.urlRequest(
                            endpoint: endpoint, model: model, key: key, request: request, reasoningOff: reasoningOff
                        )
                        let (answer, response) = try await session.bytes(for: urlRequest)
                        guard let status = (response as? HTTPURLResponse)?.statusCode else {
                            throw AIError.unreachable
                        }
                        if (200..<300).contains(status) {
                            // Remembered only when turning reasoning off helped: a model that does not
                            // take "none" must not get it with every later request.
                            if reasoningOff, !remembered { Self.reasoningOff.withLock { _ = $0.insert(pair) } }
                            bytes = answer
                            break
                        }
                        var body = Data()
                        for try await byte in answer.prefix(Self.errorBodyLimit) { body.append(byte) }
                        guard !reasoningOff, OpenAIChatFormat.asksToTurnOffReasoning(status: status, body: body) else {
                            throw OpenAIChatFormat.error(status: status, body: body)
                        }
                        reasoningOff = true
                        Self.logger.info("AI request sent again with reasoning turned off")
                    }
                    var reader = OpenAIStreamReader()
                    for try await byte in bytes {
                        if let piece = try reader.consume(byte) {
                            continuation.yield(.text(piece))
                        } else if reader.takeThinking() {
                            continuation.yield(.thinking)
                        }
                        for call in reader.takeToolCalls() { continuation.yield(.toolCall(call)) }
                        if reader.isDone { break }
                    }
                    if let tail = try reader.finish() {
                        continuation.yield(.text(tail))
                    }
                    for call in reader.takeToolCalls() { continuation.yield(.toolCall(call)) }
                    continuation.finish()
                } catch {
                    if Self.isCancellation(error) {
                        continuation.finish(throwing: CancellationError())
                    } else {
                        let failure = Self.failure(from: error)
                        Self.logger.error("AI request failed: \(String(describing: failure), privacy: .public)")
                        continuation.finish(throwing: failure)
                    }
                }
            }
            // Cancelling the reader closes the connection at once.
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private static func isCancellation(_ error: any Error) -> Bool {
        error is CancellationError || (error as? URLError)?.code == .cancelled
    }

    private static func failure(from error: any Error) -> AIError {
        if let error = error as? AIError { return error }
        if (error as? URLError)?.code == .timedOut { return .timedOut }
        return .unreachable
    }
}
