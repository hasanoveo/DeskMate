/// What an MCP client such as Claude may do in the app (plan 025, Q4). Off until the user turns it on.
public enum MCPAccess: String, CaseIterable, Identifiable, Sendable {
    case off
    /// Create and change tasks and notes; only the names of projects, tags and people are read (plan 030).
    case write
    /// Also search and read tasks and notes: their text goes to the client's provider.
    case readAndWrite

    public var id: Self { self }
}
