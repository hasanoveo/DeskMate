import AppKit
import Core
import DesignSystem
import SwiftUI

/// Settings → Integrations (plan 025): what Claude on this Mac may do in DeskMate, and how to
/// connect it. The integrations of stage 3 (mail, calendar, Jira) will join this pane.
struct IntegrationsSettingsView: View {
    @Environment(SettingsStore.self) private var settings
    /// The Claude Code command was just copied: the button says so for a moment.
    @State private var copied = false
    /// Why "Add to Claude Desktop" did not work; `nil` when it did or was not tried.
    @State private var failure: ClaudeConnection.Failure?

    var body: some View {
        @Bindable var settings = settings
        Form {
            Section("Claude") {
                Picker(selection: $settings.mcpAccess) {
                    Text("Off").tag(MCPAccess.off)
                    Text("Write only").tag(MCPAccess.write)
                    Text("Read and write").tag(MCPAccess.readAndWrite)
                } label: {
                    Text("Access")
                    Text(explanation(settings.mcpAccess))
                }

                // Connecting is shown only once something is allowed (hidden empty value).
                if settings.mcpAccess != .off {
                    LabeledContent {
                        Button("Add to Claude Desktop", action: addToClaudeDesktop)
                    } label: {
                        Text("Claude Desktop")
                        if let failure {
                            Text(message(for: failure))
                        } else {
                            Text("Claude Desktop asks to install DeskMate.")
                        }
                    }

                    LabeledContent {
                        Button(copied ? "Copied" : "Copy Command", action: copyCommand)
                    } label: {
                        Text("Claude Code")
                        Text("Run the command once in Terminal.")
                    }
                }
            }
        }
        .formStyle(.grouped)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func explanation(_ access: MCPAccess) -> LocalizedStringKey {
        switch access {
        case .off: "Claude on this Mac cannot reach DeskMate."
        case .write: "Claude can create and change tasks and notes. It sees only the names of projects, tags and people."
        case .readAndWrite: "Claude can also read your tasks and notes; they go to Claude’s servers."
        }
    }

    private func message(for failure: ClaudeConnection.Failure) -> LocalizedStringKey {
        switch failure {
        case .noClaudeDesktop: "Claude Desktop was not found."
        case .notCreated: "The extension could not be created."
        }
    }

    private func addToClaudeDesktop() {
        failure = nil
        Task {
            do throws(ClaudeConnection.Failure) {
                try await ClaudeConnection.addToClaudeDesktop()
            } catch {
                failure = error
            }
        }
    }

    private func copyCommand() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(ClaudeConnection.claudeCodeCommand, forType: .string)
        copied = true
        Task {
            try? await Task.sleep(for: .seconds(2))
            copied = false
        }
    }
}
