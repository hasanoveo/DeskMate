import Foundation

/// One note: a piece of Markdown text. Its title is the first line of the text, so there
/// is no separate name (T1).
public struct Note: Identifiable, Hashable, Sendable {
    public let id: UUID
    /// The whole Markdown text.
    public var body: String
    public let createdAt: Date
    /// When the text last changed; tags, links and the project do not move it (Q9; plan 012, T2).
    public var updatedAt: Date
    /// The project the note belongs to, if any (plan 012, T1).
    public var projectID: UUID?
    /// Whether the note's text is shown only after Touch ID or the Mac password (plan 015). A
    /// gate, not encryption: the text stays as it is in the database and in backups.
    public var isLocked: Bool

    public init(
        id: UUID = UUID(),
        body: String = "",
        createdAt: Date,
        updatedAt: Date? = nil,
        projectID: UUID? = nil,
        isLocked: Bool = false
    ) {
        self.id = id
        self.body = body
        self.createdAt = createdAt
        self.updatedAt = updatedAt ?? createdAt
        self.projectID = projectID
        self.isLocked = isLocked
    }

    /// The first line with text, without Markdown marks; empty for a note without text.
    public var title: String { NoteText.title(of: body) }

    /// The line after the title, without Markdown marks; empty when there is none.
    public var preview: String { NoteText.preview(of: body) }

    /// Whether the note has no text at all (only spaces and line breaks).
    public var isBlank: Bool { NoteText.isBlank(body) }
}

/// A task or a note: what a list has selected, what a link points to, what the palette
/// or a navigation request opens (T8).
public enum ItemRef: Hashable, Sendable {
    case task(UUID)
    case note(UUID)

    public var taskID: UUID? {
        if case let .task(id) = self { id } else { nil }
    }

    public var noteID: UUID? {
        if case let .note(id) = self { id } else { nil }
    }
}
