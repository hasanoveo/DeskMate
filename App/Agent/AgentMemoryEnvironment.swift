import Agent
import Core
import Storage
import SwiftUI

/// The agent's saved conversations as the agent sees them (plan 011, step 5): kept in the database
/// for the chosen retention, and not at all while it is off.
@MainActor
final class AppChatArchive: AgentChatArchive {
    private let store: ChatHistoryStore?
    private let settings: SettingsStore

    init(store: ChatHistoryStore?, settings: SettingsStore) {
        self.store = store
        self.settings = settings
    }

    func save(_ turn: SavedChatTurn, chatID: UUID) {
        guard settings.chatRetention != .off else { return }
        try? store?.append(turn, to: chatID)
    }

    func turns(of chatID: UUID) -> [SavedChatTurn] {
        (try? store?.turns(of: chatID)) ?? []
    }
}

extension EnvironmentValues {
    /// The agent's memory; `nil` when the database could not be opened (plan 011).
    @Entry var agentMemoryStore: AgentMemoryStore? = nil
    /// The saved conversations; `nil` when the database could not be opened (plan 011).
    @Entry var chatHistory: ChatHistoryStore? = nil
    /// Deletes conversations whose time is up (plan 011).
    @Entry var chatSweeper: ChatRetentionSweeper? = nil
}
