import Foundation

/// A file the user put into a note or a task's notes: an image or any other file (plan 016).
/// Its bytes are stored in the database; the text points to it as `deskmate:<id>`. An attachment
/// never changes once added.
public struct Attachment: Identifiable, Hashable, Sendable {
    public let id: UUID
    /// The file's name as it was added ("Plan.pdf"); shown and used when the file is opened.
    public let name: String
    /// The file's type as a Uniform Type Identifier ("public.png").
    public let typeIdentifier: String
    public let byteCount: Int
    public let createdAt: Date

    public init(id: UUID = UUID(), name: String, typeIdentifier: String, byteCount: Int, createdAt: Date) {
        self.id = id
        self.name = name
        self.typeIdentifier = typeIdentifier
        self.byteCount = byteCount
        self.createdAt = createdAt
    }

    /// The largest file that may be added: 25 MB (plan 016).
    public static let maxByteCount = 25 * 1024 * 1024
}

/// How a text points to an attachment: `![name](deskmate:<id>)` for an image shown in place,
/// `[name](deskmate:<id>)` for a file (plan 016).
public enum AttachmentReference {
    /// The URL scheme of an attachment.
    public static let scheme = "deskmate"

    /// The link target of an attachment: `deskmate:<id>`.
    public static func target(for id: UUID) -> String {
        "\(scheme):\(id.uuidString)"
    }

    /// The attachment a link target points to, if it is one.
    public static func id(fromTarget target: String) -> UUID? {
        let trimmed = target.trimmingCharacters(in: .whitespaces)
        let prefix = "\(scheme):"
        guard trimmed.lowercased().hasPrefix(prefix) else { return nil }
        return UUID(uuidString: String(trimmed.dropFirst(prefix.count)))
    }

    /// The Markdown that puts an attachment into a text. Brackets in the name are left out, so
    /// the link stays one link.
    public static func markdown(for attachment: Attachment, asImage: Bool) -> String {
        let name = attachment.name.filter { !"[]\n\r".contains($0) }
        return "\(asImage ? "!" : "")[\(name)](\(target(for: attachment.id)))"
    }

    /// `text` with each image or file link replaced by the file's name: a PDF or a mail cannot
    /// carry the app's own files (plan 016).
    public static func replacingWithNames(in text: String) -> String {
        text.replacing(/!?\[([^\]\n]*)\]\(deskmate:[0-9A-Fa-f-]{36}\)/.ignoresCase()) { String($0.1) }
    }

    /// A file a text points to with `[name](deskmate:<id>)` — not an image shown in place.
    public struct File: Hashable, Sendable {
        public let name: String
        public let id: UUID

        public init(name: String, id: UUID) {
            self.name = name
            self.id = id
        }
    }

    /// The files `text` points to, in reading order, each once (plan 018): what goes along with a
    /// mail as its own attachment. Images are not among them — they are drawn in the PDF.
    public static func files(in text: String) -> [File] {
        var seen = Set<UUID>()
        var files: [File] = []
        for match in text.matches(of: /(!?)\[([^\]\n]*)\]\(deskmate:([0-9A-Fa-f-]{36})\)/.ignoresCase()) {
            guard match.1.isEmpty, let id = UUID(uuidString: String(match.3)), seen.insert(id).inserted else { continue }
            files.append(File(name: String(match.2), id: id))
        }
        return files
    }

    /// Every attachment a text points to, in no particular order.
    public static func ids(in text: String) -> Set<UUID> {
        var ids = Set<UUID>()
        let marker = "](\(scheme):"
        var rest = text[...]
        while let range = rest.range(of: marker, options: .caseInsensitive) {
            let after = rest[range.upperBound...]
            if after.count >= 36, let id = UUID(uuidString: String(after.prefix(36))) { ids.insert(id) }
            rest = after
        }
        return ids
    }
}

/// What a web address shows as a card (plan 016): the page's title and a picture. When the
/// address is itself an image, `isImage` is set and the picture is the image.
public struct LinkPreview: Hashable, Sendable {
    public let url: String
    public let title: String?
    /// The stored picture (an attachment row that no text points to).
    public let imageID: UUID?
    public let isImage: Bool
    public let fetchedAt: Date

    public init(url: String, title: String?, imageID: UUID?, isImage: Bool, fetchedAt: Date) {
        self.url = url
        self.title = title
        self.imageID = imageID
        self.isImage = isImage
        self.fetchedAt = fetchedAt
    }

    /// Whether there is anything to show; a failed fetch is stored without, so it is not tried again at once.
    public var isEmpty: Bool { title == nil && imageID == nil }
}
