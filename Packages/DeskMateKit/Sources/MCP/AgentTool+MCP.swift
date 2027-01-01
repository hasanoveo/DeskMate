import Agent

public extension MCPToolDescriptor {
    /// How an MCP client is told about one of the agent's tools: the same name, purpose and
    /// parameters the agent's model gets (plan 025, Q5).
    init(_ tool: AgentTool) {
        let definition = AgentTool.definitions(of: [tool])[0]
        self.init(
            name: definition.name,
            description: definition.description,
            inputSchema: definition.parameters,
            readOnly: !tool.writes,
            destructive: tool.replacesOrRemoves
        )
    }
}

extension AgentTool {
    /// Whether the tool may replace or remove what is there: a whole text, a project, a tag, a
    /// link, an item. Creating only adds.
    var replacesOrRemoves: Bool {
        switch self {
        case .updateTask, .updateNote, .linkTaskAndNote, .linkNotes, .deleteItems, .forget: true
        case .search, .listTasks, .getTask, .getNote, .listNotes, .listProjectsAndTags, .createTask, .createNote, .remember:
            false
        }
    }
}
