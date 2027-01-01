import Core
import DesignSystem
import Storage
import SwiftUI

/// Settings → Agent → Chats (plan 011, Q6): how long conversations with the agent are kept, and a
/// way to delete them all. A conversation goes by itself when its time is up, counted from its
/// last question.
struct AgentChatsSection: View {
    @Environment(SettingsStore.self) private var settings
    @Environment(\.chatHistory) private var history
    @Environment(\.chatSweeper) private var sweeper
    @State private var asksToDeleteAll = false

    var body: some View {
        @Bindable var settings = settings
        Section {
            Picker(selection: $settings.chatRetention) {
                Text("Don’t Keep").tag(ChatRetention.off)
                Text("1 Day").tag(ChatRetention.day)
                Text("7 Days").tag(ChatRetention.week)
                Text("30 Days").tag(ChatRetention.month)
            } label: {
                Text("Keep Chats")
                Text(settings.chatRetention == .off
                    ? "A chat lasts only while DeskMate is open."
                    : "A chat is deleted by itself when its time is up, counted from its last question.")
            }
            // Nothing to show while chats are not kept and none is left.
            if settings.chatRetention != .off || !(history?.chats.isEmpty ?? true) {
                LabeledContent {
                    Button("Delete All…") { asksToDeleteAll = true }
                        .disabled(history?.chats.isEmpty ?? true)
                } label: {
                    Text("Saved Chats")
                    Text(savedDetails)
                }
            }
        } footer: {
            Text("Chats are kept only on this Mac and are not part of backups.")
                .font(Typography.small)
                .foregroundStyle(Palette.textSecondary)
        }
        .onChange(of: settings.chatRetention) { sweeper?.sweep() }
        .confirmationDialog(Text("Delete all saved chats?"), isPresented: $asksToDeleteAll) {
            Button("Delete All", role: .destructive) { try? history?.deleteAll() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This cannot be undone.")
        }
    }

    private var savedDetails: LocalizedStringResource {
        let count = history?.chats.count ?? 0
        return count == 0 ? "None" : "\(count) chats"
    }
}
