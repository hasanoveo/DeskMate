import AI
import Core
import Foundation
import Observation

/// The app's one door to AI: the provider is built from Settings → AI and the Keychain each time
/// it is needed, so a changed setting takes effect at once.
@MainActor
@Observable
final class AIService {
    @ObservationIgnored private let settings: SettingsStore
    @ObservationIgnored private let secrets: any SecretStore
    /// Changes when a key is saved or removed, so views that show "saved" update.
    private var keyRevision = 0

    init(settings: SettingsStore, secrets: (any SecretStore)? = nil) {
        self.settings = settings
        self.secrets = secrets ?? CachingSecretStore(KeychainSecretStore(
            service: Bundle.main.bundleIdentifier ?? "DeskMate",
            label: "DeskMate AI"
        ))
    }

    /// What Settings say right now.
    var configuration: AIConfiguration {
        AIConfiguration(serverAddress: settings.agentServerAddress, model: settings.agentModel)
    }

    /// The configured provider; the key is read from the Keychain here.
    func provider() throws(AIError) -> any AIProvider {
        try configuration.makeProvider(secrets: secrets)
    }

    /// "Test connection": how long the first piece of an answer took, or what went wrong.
    func checkConnection() async -> Result<Duration, AIError> {
        do {
            return await AIConnectionCheck.run(try provider())
        } catch {
            return .failure(error)
        }
    }

    // MARK: Key

    /// Whether a key is saved for the server in Settings. Never asks the user for anything.
    var hasKey: Bool {
        _ = keyRevision
        return configuration.endpoint.map(secrets.hasKey(for:)) ?? false
    }

    /// Saves the key for the server in Settings; `false` when there is no usable address or the
    /// Keychain refused.
    @discardableResult
    func saveKey(_ key: String) -> Bool {
        let key = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty, let endpoint = configuration.endpoint else { return false }
        defer { keyRevision += 1 }
        return (try? secrets.setKey(key, for: endpoint)) != nil
    }

    func removeKey() {
        guard let endpoint = configuration.endpoint else { return }
        try? secrets.removeKey(for: endpoint)
        keyRevision += 1
    }
}
