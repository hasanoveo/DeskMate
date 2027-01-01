import Core
import Foundation
import GRDB

/// Why a file could not be added.
public enum AttachmentError: Error, Equatable, Sendable {
    /// Larger than `Attachment.maxByteCount`.
    case tooLarge
}

/// Reads and writes attachments and link previews (plan 016). Attachments never change; they are
/// not undo steps — the text that points to one is, and a file no text points to any more is
/// removed at the next launch (`removeUnused`).
public struct AttachmentRepository: Sendable {
    private let writer: any DatabaseWriter

    public init(_ database: AppDatabase) {
        writer = database.writer
    }

    /// Stores a file. Throws `AttachmentError.tooLarge` above the limit.
    @discardableResult
    public func add(_ data: Data, name: String, typeIdentifier: String, now: Date = .now) throws -> Attachment {
        guard data.count <= Attachment.maxByteCount else { throw AttachmentError.tooLarge }
        let attachment = Attachment(
            name: name, typeIdentifier: typeIdentifier, byteCount: data.count, createdAt: now.roundedToMilliseconds
        )
        try writer.write { db in
            try AttachmentRecord(attachment, data: data).insert(db)
        }
        return attachment
    }

    public func attachment(id: UUID) throws -> Attachment? {
        try writer.read { db in
            try Row.fetchOne(
                db, sql: "SELECT id, name, typeIdentifier, byteCount, createdAt FROM attachment WHERE id = ?",
                arguments: [id.uuidString]
            ).flatMap(AttachmentRecord.attachment(from:))
        }
    }

    /// Every attachment the texts may point to, without their bytes (the export, plan 016).
    public func allAttachments() throws -> [Attachment] {
        try writer.read { db in
            try Row.fetchAll(db, sql: "SELECT id, name, typeIdentifier, byteCount, createdAt FROM attachment")
                .compactMap(AttachmentRecord.attachment(from:))
        }
    }

    /// The file's bytes.
    public func data(id: UUID) throws -> Data? {
        try writer.read { db in
            try Data.fetchOne(db, sql: "SELECT data FROM attachment WHERE id = ?", arguments: [id.uuidString])
        }
    }

    // MARK: - Link previews

    public func preview(url: String) throws -> LinkPreview? {
        try writer.read { db in try LinkPreviewRecord.fetchOne(db, key: url)?.preview }
    }

    /// Stores what was found for an address, with its picture when there is one; replaces an
    /// earlier result.
    @discardableResult
    public func savePreview(
        url: String, title: String?, image: (data: Data, typeIdentifier: String)?, isImage: Bool, now: Date = .now
    ) throws -> LinkPreview {
        try writer.write { db in
            var imageID: UUID?
            if let image, image.data.count <= Attachment.maxByteCount {
                let attachment = Attachment(
                    name: "preview", typeIdentifier: image.typeIdentifier, byteCount: image.data.count,
                    createdAt: now.roundedToMilliseconds
                )
                try AttachmentRecord(attachment, data: image.data).insert(db)
                imageID = attachment.id
            }
            let preview = LinkPreview(
                url: url, title: title, imageID: imageID, isImage: isImage, fetchedAt: now.roundedToMilliseconds
            )
            if let old = try LinkPreviewRecord.fetchOne(db, key: url), let oldImage = old.imageId {
                try db.execute(sql: "DELETE FROM attachment WHERE id = ?", arguments: [oldImage])
            }
            try LinkPreviewRecord(preview).save(db)
            return preview
        }
    }

    // MARK: - Cleanup

    /// Removes the attachments no note, no task's notes and no link preview points to, and the
    /// previews of addresses no text holds any more. Call at launch, while there is no undo
    /// history that could bring a reference back. Returns how many files went.
    @discardableResult
    public func removeUnused() throws -> Int {
        try writer.write { db in
            var texts = try String.fetchAll(db, sql: "SELECT body FROM note")
            texts += try String.fetchAll(db, sql: "SELECT notes FROM task")
            let all = texts.joined(separator: "\n")
            for url in try String.fetchAll(db, sql: "SELECT url FROM link_preview") where !all.contains(url) {
                try db.execute(sql: "DELETE FROM link_preview WHERE url = ?", arguments: [url])
            }
            var used = AttachmentReference.ids(in: all).map(\.uuidString)
            used += try String.fetchAll(db, sql: "SELECT imageId FROM link_preview WHERE imageId IS NOT NULL")
            let usedSet = Set(used)
            let unused = try String.fetchAll(db, sql: "SELECT id FROM attachment").filter { !usedSet.contains($0) }
            for id in unused {
                try db.execute(sql: "DELETE FROM attachment WHERE id = ?", arguments: [id])
            }
            return unused.count
        }
    }
}

struct AttachmentRecord: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "attachment"

    var id: String
    var name: String
    var typeIdentifier: String
    var byteCount: Int
    var data: Data
    var createdAt: Int64

    init(_ attachment: Attachment, data: Data) {
        id = attachment.id.uuidString
        name = attachment.name
        typeIdentifier = attachment.typeIdentifier
        byteCount = attachment.byteCount
        self.data = data
        createdAt = attachment.createdAt.millisecondsSince1970
    }

    /// The attachment of a row read without its bytes.
    static func attachment(from row: Row) -> Attachment? {
        guard let id = UUID(uuidString: row["id"]) else { return nil }
        return Attachment(
            id: id, name: row["name"], typeIdentifier: row["typeIdentifier"], byteCount: row["byteCount"],
            createdAt: Date(millisecondsSince1970: row["createdAt"])
        )
    }
}

struct LinkPreviewRecord: Codable, FetchableRecord, PersistableRecord {
    static let databaseTableName = "link_preview"

    var url: String
    var title: String?
    var imageId: String?
    var isImage: Bool
    var fetchedAt: Int64

    init(_ preview: LinkPreview) {
        url = preview.url
        title = preview.title
        imageId = preview.imageID?.uuidString
        isImage = preview.isImage
        fetchedAt = preview.fetchedAt.millisecondsSince1970
    }

    var preview: LinkPreview {
        LinkPreview(
            url: url, title: title, imageID: imageId.flatMap(UUID.init(uuidString:)), isImage: isImage,
            fetchedAt: Date(millisecondsSince1970: fetchedAt)
        )
    }
}

extension Migration {
    /// Attachments and link previews (plan 016, step 1). The bytes live in the database, so a
    /// backup and a restore carry them with the notes (D-067 stays one file).
    static let addAttachments = Migration("v9-add-attachments") { db in
        try db.create(table: AttachmentRecord.databaseTableName) { table in
            table.primaryKey("id", .text)
            table.column("name", .text).notNull()
            table.column("typeIdentifier", .text).notNull()
            table.column("byteCount", .integer).notNull()
            table.column("data", .blob).notNull()
            table.column("createdAt", .datetime).notNull()
        }
        try db.create(table: LinkPreviewRecord.databaseTableName) { table in
            table.primaryKey("url", .text)
            table.column("title", .text)
            table.column("imageId", .text)
            table.column("isImage", .boolean).notNull().defaults(to: false)
            table.column("fetchedAt", .datetime).notNull()
        }
    }
}
