import Foundation

/// Why a request to a model did not produce an answer. Each case has one plain message in the app.
public enum AIError: Error, Equatable, Sendable {
    /// No server address or model in Settings.
    case notConfigured
    /// The saved key could not be read from the Keychain (the user did not allow it, for example).
    case keyUnavailable
    /// The server could not be reached.
    case unreachable
    /// The server rejected the key (or asked for one).
    case unauthorized
    /// The server does not know the model.
    case modelNotFound
    /// The server stopped answering.
    case timedOut
    /// The server answered with an error; `status` is the HTTP code when the error came as one.
    case server(status: Int?)
    /// The answer ended without any text.
    case emptyResponse

    /// The `AIError` behind any error a provider's stream failed with.
    public init(_ error: any Error) {
        self = (error as? AIError) ?? .unreachable
    }
}
