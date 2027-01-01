import Observation

/// The panes of the Settings window.
enum SettingsPane: Hashable {
    case general
    case tasks
    case data
    /// Where AI requests go: server, model, key, connection and model check (plan 008, 010).
    case ai
    /// How the agent behaves between conversations: its memory and saved chats (plan 011).
    case agent
    /// Outside apps such as Claude (plan 025); the integrations of stage 3 join it.
    case integrations
}

/// Which pane the Settings window shows, so that the app can open it on a particular one
/// ("Open Settings" in the AI popover goes to AI).
@MainActor
@Observable
final class SettingsRouter {
    var pane: SettingsPane = .general
}
