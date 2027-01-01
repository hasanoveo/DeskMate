import Foundation

/// Something the agent may do only after the user says yes in the panel (plan 010, T7): what will
/// be done, and to what. Deleting is the only such action so far; the integrations of stage 3
/// (sending mail and the like) will add theirs.
public struct AgentConfirmation: Identifiable, Hashable, Sendable {
    public enum Action: Hashable, Sendable {
        case delete
    }

    public enum Decision: Hashable, Sendable {
        case confirmed
        case declined
    }

    public let id: UUID
    public let action: Action
    /// The tasks and notes it is done to, in order.
    public let items: [AgentItem]
    /// `nil` while the panel waits for the user.
    public internal(set) var decision: Decision?

    public init(id: UUID = UUID(), action: Action, items: [AgentItem], decision: Decision? = nil) {
        self.id = id
        self.action = action
        self.items = items
        self.decision = decision
    }
}

/// Asks the user and answers whether they said yes. Asking again before an answer is not done.
public typealias AgentConfirmer = @MainActor @Sendable (AgentConfirmation) async -> Bool
