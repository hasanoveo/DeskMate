import AI
import Core
import DesignSystem
import SwiftUI

/// Settings → AI (plan 008): where AI requests go. A server address, a model, an optional key
/// kept in the Keychain, and one action that checks the three together. Nothing is built in —
/// until the user writes an address, AI is simply not set up, and the pane says so quietly.
struct AgentSettingsView: View {
    @Environment(SettingsStore.self) private var settings
    @Environment(AIService.self) private var ai
    @Environment(\.locale) private var locale
    /// The key being typed; it leaves this field only for the Keychain.
    @State private var keyDraft = ""
    @State private var keyCouldNotBeSaved = false
    @FocusState private var keyIsFocused: Bool
    @State private var check: Check = .idle
    @State private var checkTask: Task<Void, Never>?

    private enum Check: Equatable {
        case idle
        /// Running; `isVisible` turns on after the delay that keeps quick checks silent.
        case running(isVisible: Bool)
        case finished(Result<Duration, AIError>)
    }

    var body: some View {
        @Bindable var settings = settings
        Form {
            Section {
                TextField(text: $settings.agentServerAddress, prompt: Text(verbatim: "https://")) {
                    Text("Server address")
                    Text(addressDetails)
                }
                .autocorrectionDisabled()
                .textContentType(.URL)

                TextField(text: $settings.agentModel, prompt: Text("agent.model.prompt")) {
                    Text("Model")
                    Text("The model’s name on the server.")
                }
                .autocorrectionDisabled()

                if ai.hasKey {
                    LabeledContent {
                        HStack(spacing: Spacing.m) {
                            Text("Saved")
                                .foregroundStyle(.secondary)
                            Button("Remove", action: removeKey)
                                .accessibilityLabel(Text("Remove the saved key"))
                        }
                    } label: {
                        Text("Key")
                        Text(keyDetails)
                    }
                } else {
                    SecureField(text: $keyDraft, prompt: Text("agent.key.prompt")) {
                        Text("Key")
                        Text(keyDetails)
                    }
                    .focused($keyIsFocused)
                    .onSubmit(saveKey)
                    .disabled(ai.configuration.endpoint == nil)
                }
            }

            Section {
                LabeledContent {
                    Button("Test Connection", action: testConnection)
                        .disabled(!ai.configuration.isReady || isChecking)
                } label: {
                    Text("Connection")
                    Text(connectionDetails)
                }
            }

            // What the agent may do with this model (plan 010); nothing to check before it is set up.
            if ai.configuration.isReady {
                ModelCheckSection()
            }
        }
        .formStyle(.grouped)
        .fixedSize(horizontal: false, vertical: true)
        .onChange(of: keyIsFocused) { _, focused in
            if !focused { saveKey() }
        }
        // A result describes the settings it was made with: any change takes it away.
        .onChange(of: settings.agentServerAddress) { resetCheck() }
        .onChange(of: settings.agentModel) { resetCheck() }
        .onDisappear {
            saveKey()
            // A check that is left behind is stopped, and must not stay on screen as "Checking…".
            resetCheck()
        }
    }

    // MARK: - Texts

    private var addressDetails: String {
        var lines = [string("The address of an OpenAI-compatible API. Text is sent only to this address.")]
        if case .invalidAddress(let problem) = ai.configuration.state {
            lines.append(string(AIText.message(for: problem)))
        }
        return lines.joined(separator: "\n")
    }

    private var keyDetails: String {
        var lines = [string("Kept in the Keychain and never shown.")]
        if keyCouldNotBeSaved { lines.append(string("The key could not be saved.")) }
        return lines.joined(separator: "\n")
    }

    /// One line at a time: what the check does, that it runs, or how it ended.
    private var connectionDetails: String {
        guard ai.configuration.isReady else { return string("Not set up yet.") }
        switch check {
        case .idle, .running(isVisible: false):
            return string("Sends one short request to check the address, the key and the model.")
        case .running(isVisible: true):
            return string("Checking…")
        case .finished(.success(let duration)):
            let seconds = Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18
            // An answer faster than a twentieth of a second has no time worth showing.
            guard seconds >= 0.05 else { return string("Works") }
            let number = seconds.formatted(.number.precision(.fractionLength(1)).locale(locale))
            return string("Works · \(number) s")
        case .finished(.failure(let error)):
            return string(AIText.message(for: error))
        }
    }

    private var isChecking: Bool {
        if case .running = check { true } else { false }
    }

    private func string(_ resource: LocalizedStringResource) -> String {
        var resource = resource
        resource.locale = locale
        return String(localized: resource)
    }

    // MARK: - Actions

    /// Moves the typed key into the Keychain; the field is emptied either way, so the key is
    /// never left on screen.
    private func saveKey() {
        let key = keyDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return }
        keyCouldNotBeSaved = !ai.saveKey(key)
        keyDraft = ""
        resetCheck()
    }

    private func removeKey() {
        ai.removeKey()
        keyCouldNotBeSaved = false
        resetCheck()
    }

    private func resetCheck() {
        checkTask?.cancel()
        checkTask = nil
        check = .idle
    }

    private func testConnection() {
        saveKey()
        checkTask?.cancel()
        check = .running(isVisible: false)
        checkTask = Task {
            // A quick answer shows only its result (DESIGN.md §8: nothing for the first 300 ms).
            let indicator = Task {
                try? await Task.sleep(for: .milliseconds(300))
                if !Task.isCancelled, check == .running(isVisible: false) {
                    check = .running(isVisible: true)
                }
            }
            let result = await ai.checkConnection()
            indicator.cancel()
            guard !Task.isCancelled else { return }
            check = .finished(result)
            AccessibilityNotification.Announcement(connectionDetails).post()
        }
    }
}
