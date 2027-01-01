import Foundation

/// A saved conversation with the agent, as the list of conversations shows it (plan 011, Q5).
public struct SavedChat: Identifiable, Hashable, Sendable {
    public let id: UUID
    /// The first question.
    public var title: String
    public var createdAt: Date
    /// When its last question was saved; the retention is counted from here (Q6).
    public var updatedAt: Date

    public init(id: UUID, title: String, createdAt: Date, updatedAt: Date) {
        self.id = id
        self.title = title
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

/// One question and its answer as they are saved (Q7): what was shown, not what the tools read.
public struct SavedChatTurn: Hashable, Sendable {
    public var question: String
    public var answer: String
    /// The user stopped the answer.
    public var stopped: Bool
    /// The lines under the answer (what was read and changed), encoded by the agent module.
    public var details: String
    public var createdAt: Date

    public init(question: String, answer: String, stopped: Bool, details: String = "", createdAt: Date) {
        self.question = question
        self.answer = answer
        self.stopped = stopped
        self.details = details
        self.createdAt = createdAt
    }
}

/// How long conversations are kept (plan 011, Q6). Counted from a conversation's last question.
public enum ChatRetention: String, CaseIterable, Sendable {
    /// Not saved: a conversation lives only while the app is open.
    case off
    case day
    case week
    case month

    /// How long a conversation is kept; `nil` when nothing is saved.
    public var duration: TimeInterval? {
        switch self {
        case .off: nil
        case .day: 86_400
        case .week: 7 * 86_400
        case .month: 30 * 86_400
        }
    }

    /// Conversations last changed before this moment are deleted; with `off`, all of them.
    public func cutoff(now: Date) -> Date {
        guard let duration else { return .distantFuture }
        return now.addingTimeInterval(-duration)
    }
}
