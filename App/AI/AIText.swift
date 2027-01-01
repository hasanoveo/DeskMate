import AI
import Foundation

/// The plain messages AI failures are shown with: what happened, in the user's words.
enum AIText {
    static func message(for error: AIError) -> LocalizedStringResource {
        switch error {
        case .notConfigured: "AI isn’t set up yet."
        case .keyUnavailable: "The key couldn’t be read from the Keychain."
        case .unreachable: "Couldn’t connect to the server."
        case .unauthorized: "The server didn’t accept the key."
        case .modelNotFound: "The server doesn’t have this model."
        case .timedOut: "The server didn’t respond."
        case .server(let status?): "The server returned an error (\(status))."
        case .server(nil): "The server returned an error."
        case .emptyResponse: "The model returned an empty answer."
        }
    }

    static func message(for problem: AIEndpoint.Problem) -> LocalizedStringResource {
        switch problem {
        case .notAnAddress: "Start the address with https:// (http:// for a local server)."
        case .plainHTTPNotLocal: "Plain http works only for this Mac and the local network. Use https."
        }
    }
}
