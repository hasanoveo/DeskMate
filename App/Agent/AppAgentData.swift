import Agent
import Core
import Foundation
import Storage

/// The agent's view of the app's data: the live library and the search index (plan 009, T3).
/// Without a database the agent sees an empty library.
struct AppAgentData: AgentDataSource {
    let store: TaskStore?
    let settings: SettingsStore

    func snapshot() async -> AgentSnapshot {
        await MainActor.run {
            AgentSnapshot(
                // Straight from the database: a tool reads what it has just written (plan 010, step 9).
                library: store?.libraryNow() ?? .empty,
                now: .now,
                timeZone: .current,
                locale: settings.language.locale
            )
        }
    }

    func search(_ query: SearchQuery, taskLimit: Int, noteLimit: Int) async throws -> [SearchHit] {
        guard let search = await MainActor.run(body: { store?.search }) else { return [] }
        return try await search.search(query, taskLimit: taskLimit, noteLimit: noteLimit)
    }
}
