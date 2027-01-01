import SwiftUI

/// Settings → Agent (plan 011): the user's instructions to the agent (plan 021), what it remembers,
/// and how long chats are kept. Apart from AI, whose connection and model check already fill a pane.
struct MemorySettingsView: View {
    var body: some View {
        Form {
            AgentInstructionsSection()
            AgentMemorySection()
            AgentChatsSection()
        }
        .formStyle(.grouped)
        .fixedSize(horizontal: false, vertical: true)
    }
}
