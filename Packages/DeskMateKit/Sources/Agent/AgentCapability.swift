import Foundation

/// What the agent may do with the current model (plan 010, T14). The model check picks it (T16);
/// an unchecked model only reads (Q11).
public enum AgentCapability: String, Hashable, Sendable, CaseIterable, Codable {
    /// Reads and changes tasks and notes.
    case full
    /// Only reads.
    case readOnly
    /// No tools: the model cannot call them, so it only talks.
    case chatOnly

    /// The tools over tasks and notes the model is offered, and the only ones carried out. The memory
    /// tools come apart from the level (plan 011).
    public var tools: [AgentTool] {
        switch self {
        case .full: AgentTool.dataTools
        case .readOnly: AgentTool.readingTools
        case .chatOnly: []
        }
    }
}
