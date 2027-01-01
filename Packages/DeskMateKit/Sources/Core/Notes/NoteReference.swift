import Foundation

/// How a text points to another note (plan 023, C): `[text](deskmate:note/<id>)` — an ordinary
/// Markdown link whose target names the note by its id, so the link survives the note's title
/// changing. The text is what the note was called when the link was made; like any link text it
/// may be edited.
public enum NoteReference {
    /// What follows the scheme in a link to a note.
    static let prefix = "note/"

    /// The link target of a note: `deskmate:note/<id>`.
    public static func target(for id: UUID) -> String {
        "\(AttachmentReference.scheme):\(prefix)\(id.uuidString)"
    }

    /// The note a link target points to, if it is such a link.
    public static func id(fromTarget target: String) -> UUID? {
        let trimmed = target.trimmingCharacters(in: .whitespaces)
        let start = "\(AttachmentReference.scheme):\(prefix)"
        guard trimmed.lowercased().hasPrefix(start) else { return nil }
        return UUID(uuidString: String(trimmed.dropFirst(start.count)))
    }

    /// The Markdown that links to a note under `text`. Brackets and line ends in the text are
    /// left out, so the link stays one link; an empty text falls back to `fallback`.
    public static func markdown(text: String, id: UUID, fallback: String = "") -> String {
        var cleaned = text.filter { !"[]\n\r".contains($0) }.trimmingCharacters(in: .whitespaces)
        if cleaned.isEmpty { cleaned = fallback.filter { !"[]\n\r".contains($0) } }
        return "[\(cleaned)](\(target(for: id)))"
    }

    /// `text` with each link to a note pointing where `path` says; a link it has no path for —
    /// the note is gone — becomes its plain text.
    public static func replacingTargets(in text: String, path: (UUID) -> String?) -> String {
        guard text.range(of: "](\(AttachmentReference.scheme):\(prefix)", options: .caseInsensitive) != nil else { return text }
        return text.replacing(/\[([^\]\n]*)\]\(deskmate:note\/([0-9A-Fa-f-]{36})\)/.ignoresCase()) { match in
            guard let id = UUID(uuidString: String(match.2)), let target = path(id) else { return String(match.1) }
            return "[\(match.1)](\(target))"
        }
    }

    /// `text` with each link to a note replaced by its text: outside the app such a link leads
    /// nowhere (a PDF, a mail).
    public static func replacingWithText(in text: String) -> String {
        replacingTargets(in: text) { _ in nil }
    }
}
