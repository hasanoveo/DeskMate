import GRDB

/// One schema change. Identifiers are permanent: never rename or edit a shipped
/// migration — add a new one instead.
public struct Migration: Sendable {
    public let identifier: String
    let apply: @Sendable (Database) throws -> Void

    public init(_ identifier: String, apply: @escaping @Sendable (Database) throws -> Void) {
        self.identifier = identifier
        self.apply = apply
    }
}

extension Migration {
    /// Every migration, oldest first.
    public static let all: [Migration] = [
        .createTask,
        .createProject,
        .createTag,
        .createSubtask,
        .createSearchIndex,
        .createNotes,
        .addNoteProject,
        .addNoteLock,
        .addAttachments,
        .addNoteReadingPosition,
        .addAgentMemory,
        .addAgentChats,
        .createNoteLink,
        .addPeople,
    ]
}
