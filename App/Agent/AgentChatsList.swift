import Agent
import Core
import DesignSystem
import Storage
import SwiftUI

/// The saved chats, from the panel's footer (plan 011, Q5): each one by its first question and when
/// it was last asked, the open one marked. Return or a double-click opens one and goes on with it;
/// the context menu deletes it, after asking.
struct AgentChatsList: View {
    let history: ChatHistoryStore
    let onOpen: (UUID) -> Void
    @Environment(AgentConversation.self) private var conversation
    @Environment(\.locale) private var locale
    @State private var selection: UUID?
    @State private var toDelete: UUID?

    var body: some View {
        List(selection: $selection) {
            ForEach(history.chats) { chat in
                row(chat).tag(chat.id)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .frame(
            width: Layout.Agent.chatsWidth,
            height: min(CGFloat(max(history.chats.count, 1)) * Layout.Agent.chatRowHeight, Layout.Agent.chatsMaxHeight)
        )
        .padding(.vertical, Spacing.xs)
        .contextMenu(forSelectionType: UUID.self) { ids in
            if let id = ids.first {
                Button("Open") { onOpen(id) }
                Button("Delete…") { toDelete = id }
            }
        } primaryAction: { ids in
            if let id = ids.first { onOpen(id) }
        }
        .onAppear { selection = history.chats.first(where: { $0.id == conversation.chatID })?.id ?? history.chats.first?.id }
        .confirmationDialog(
            Text("Delete this chat?"),
            isPresented: Binding(get: { toDelete != nil }, set: { if !$0 { toDelete = nil } })
        ) {
            Button("Delete", role: .destructive) { delete() }
            Button("Cancel", role: .cancel) { toDelete = nil }
        } message: {
            Text("This cannot be undone.")
        }
        .accessibilityLabel(Text("Saved Chats"))
    }

    private func row(_ chat: SavedChat) -> some View {
        HStack(spacing: Spacing.s) {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: chat.title)
                    .font(Typography.body)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Text(chat.updatedAt, format: .relative(presentation: .named).locale(locale))
                    .font(Typography.small)
                    .foregroundStyle(Palette.textTertiary)
            }
            Spacer(minLength: 0)
            if chat.id == conversation.chatID {
                Image(systemName: "checkmark")
                    .font(Typography.small)
                    .foregroundStyle(Palette.textSecondary)
                    .accessibilityLabel(Text("Open now"))
            }
        }
        .help(Text(verbatim: chat.title))
    }

    private func delete() {
        guard let id = toDelete else { return }
        toDelete = nil
        try? history.delete(id)
        // The chat on screen was deleted: it is gone from the panel too.
        if id == conversation.chatID { conversation.reset() }
    }
}
