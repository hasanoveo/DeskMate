import Foundation

/// One thing the agent remembers about the user (plan 011): a short fact or preference, sent with
/// every question while memory is on. Kept only on this Mac.
public struct AgentMemory: Identifiable, Hashable, Sendable {
    /// Who wrote it.
    public enum Source: String, Sendable, Codable {
        /// The agent, during a conversation.
        case agent
        /// The user, in Settings.
        case user
    }

    public let id: UUID
    public var text: String
    public var source: Source
    public var createdAt: Date
    public var updatedAt: Date

    public init(id: UUID = UUID(), text: String, source: Source, createdAt: Date, updatedAt: Date? = nil) {
        self.id = id
        self.text = text
        self.source = source
        self.createdAt = createdAt
        self.updatedAt = updatedAt ?? createdAt
    }
}

/// How much the agent may remember (plan 011, Q3): the whole memory goes with every question, so it
/// stays small enough for a small local model.
public enum AgentMemoryLimits {
    /// Most memories kept.
    public static let count = 30
    /// Most characters in one memory.
    public static let length = 200

    /// `text` as it is kept: trimmed, on one line. `nil` when it is empty.
    public static func cleaned(_ text: String) -> String? {
        let line = text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        return line.isEmpty ? nil : line
    }
}

/// Why a memory was not kept.
public enum AgentMemoryError: Error, Equatable, Sendable {
    case empty
    /// Longer than `AgentMemoryLimits.length`.
    case tooLong
    /// `AgentMemoryLimits.count` memories are kept already.
    case full
    /// No memory with this id.
    case notFound
}
