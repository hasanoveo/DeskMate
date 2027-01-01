import Core
import Foundation

/// A task or a note the agent looked at, as the panel shows it: clickable, with its title.
public struct AgentItem: Hashable, Sendable {
    public let ref: ItemRef
    public let title: String

    public init(ref: ItemRef, title: String) {
        self.ref = ref
        self.title = title
    }
}

/// What one tool call did, in the user's terms: what was searched and which items were read.
/// Never the arguments or the result text.
public struct AgentActivity: Hashable, Sendable {
    public let tool: AgentTool
    /// The searched text (`search` only).
    public let query: String?
    /// The tasks and notes the call returned, in order.
    public let items: [AgentItem]
    /// The call could not be carried out (unknown tool, bad arguments, not found).
    public let failed: Bool

    public init(tool: AgentTool, query: String? = nil, items: [AgentItem] = [], failed: Bool = false) {
        self.tool = tool
        self.query = query
        self.items = items
        self.failed = failed
    }
}

/// One tool call carried out: what goes back to the model and what the panel shows.
public struct AgentToolResult: Sendable {
    /// JSON text for the model.
    public let content: String
    /// `nil` when the model asked for a tool that does not exist.
    public let activity: AgentActivity?
    /// What a writing tool changed (plan 010, T10).
    public let changes: [AgentChange]
    /// What a memory tool changed (plan 011).
    public let memoryChanges: [AgentMemoryChange]

    public init(content: String, activity: AgentActivity?, changes: [AgentChange] = [], memoryChanges: [AgentMemoryChange] = []) {
        self.content = content
        self.activity = activity
        self.changes = changes
        self.memoryChanges = memoryChanges
    }
}
