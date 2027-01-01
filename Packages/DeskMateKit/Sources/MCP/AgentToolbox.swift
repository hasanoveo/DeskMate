import AI
import Agent
import Core
import Foundation

public extension MCPAccess {
    /// The agent's tools an MCP client gets at this level (plan 025, Q4, Q5). Deleting and the agent's
    /// memory are never offered.
    var tools: [AgentTool] {
        switch self {
        case .off: []
        case .write: Self.writing + [.listProjectsAndTags]
        case .readAndWrite: Self.writing + [.listProjectsAndTags] + Self.reading
        }
    }

    private static let writing: [AgentTool] = [.createTask, .updateTask, .createNote, .updateNote, .linkTaskAndNote, .linkNotes]
    private static let reading: [AgentTool] = [.search, .listTasks, .getTask, .getNote, .listNotes]

    /// Tools no level offers.
    static var neverOffered: [AgentTool] {
        AgentTool.allCases.filter { tool in !allCases.contains { $0.tools.contains(tool) } }
    }
}

/// The agent's tools for an MCP client (plan 025, step 3): each call runs as the agent's would, and
/// what it changed becomes one undo step of its own.
public struct AgentToolbox: MCPToolbox {
    let access: @Sendable () async -> MCPAccess
    let data: any AgentDataSource
    let writer: any AgentWriter
    /// What the client has read in full, kept across calls: a text is replaced only when the client
    /// saw all of it as it is now (plan 021), also when reading and writing are two calls.
    let reads: AgentReadLog

    public init(access: @escaping @Sendable () async -> MCPAccess, data: any AgentDataSource, writer: any AgentWriter, reads: AgentReadLog) {
        self.access = access
        self.data = data
        self.writer = writer
        self.reads = reads
    }

    public func tools() async -> [MCPToolDescriptor] {
        await access().tools.map(MCPToolDescriptor.init)
    }

    public func call(_ name: String, arguments: String) async -> MCPToolResult? {
        guard let tool = AgentTool(rawValue: name), !MCPAccess.neverOffered.contains(tool) else { return nil }
        let access = await access()
        guard access.tools.contains(tool) else {
            return MCPToolResult(text: Self.refusal(for: access), isError: true)
        }
        let call = AIToolCall(id: UUID().uuidString, name: name, arguments: arguments)
        let result = await AgentTool.run(call, data: data, writer: writer, budget: AgentWriteBudget(), reads: reads)
        if tool.writes {
            await writer.finishAnswer { _ in }
        }
        return MCPToolResult(text: result.content, isError: result.activity?.failed ?? true)
    }

    /// Why a tool is refused at `access`, for the client's model to pass on to the user.
    static func refusal(for access: MCPAccess) -> String {
        switch access {
        case .off:
            "DeskMate does not accept requests from outside apps: the user has turned this off in DeskMate's Settings "
                + "(Integrations)."
        case .write, .readAndWrite:
            "DeskMate lets outside apps create and change tasks and notes, but not read them. The user can allow "
                + "reading in DeskMate's Settings (Integrations)."
        }
    }
}
