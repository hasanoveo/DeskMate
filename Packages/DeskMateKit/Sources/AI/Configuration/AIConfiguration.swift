import Foundation

/// What Settings → Agent says about the AI server, read as a whole.
public struct AIConfiguration: Sendable, Equatable {
    public enum State: Sendable, Equatable {
        /// The address or the model is missing: AI is simply not set up.
        case notConfigured
        /// The address is written but cannot be used.
        case invalidAddress(AIEndpoint.Problem)
        case ready(endpoint: AIEndpoint, model: String)
    }

    public let state: State
    /// The server the address points to, when the address is usable — with or without a model.
    public let endpoint: AIEndpoint?

    public init(serverAddress: String, model: String) {
        let address = serverAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        let model = model.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !address.isEmpty else {
            (state, endpoint) = (.notConfigured, nil)
            return
        }
        do {
            let endpoint = try AIEndpoint(address: address)
            self.endpoint = endpoint
            state = model.isEmpty ? .notConfigured : .ready(endpoint: endpoint, model: model)
        } catch {
            (state, endpoint) = (.invalidAddress(error), nil)
        }
    }

    public var isReady: Bool {
        if case .ready = state { true } else { false }
    }

    /// The provider these settings describe. The key is read here, when a request is about to be made.
    public func makeProvider(
        secrets: any SecretStore,
        session: @autoclosure () -> URLSession = OpenAICompatibleProvider.makeSession()
    ) throws(AIError) -> any AIProvider {
        guard case .ready(let endpoint, let model) = state else { throw .notConfigured }
        let key: String?
        do {
            key = try secrets.key(for: endpoint)
        } catch {
            throw .keyUnavailable
        }
        return OpenAICompatibleProvider(endpoint: endpoint, model: model, key: key, session: session())
    }
}
