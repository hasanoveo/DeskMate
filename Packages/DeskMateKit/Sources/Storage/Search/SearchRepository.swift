import Core
import Foundation
import GRDB

/// Searches the full-text index (T4).
public struct SearchRepository: Sendable {
    private let writer: any DatabaseWriter

    public init(_ database: AppDatabase) {
        writer = database.writer
    }

    /// Tasks matching `query`, best first: open tasks before completed ones, then by
    /// relevance, where a match in the title counts five times a match in the body.
    public func search(_ query: SearchQuery, limit: Int) async throws -> [SearchHit] {
        let pattern = query.ftsPattern
        return try await writer.read { db in try Self.tasks(matching: pattern, limit: limit, in: db) }
    }

    /// Notes matching `query`, best first: by relevance (title five times the rest of the
    /// text), then the one changed last.
    public func searchNotes(_ query: SearchQuery, limit: Int) async throws -> [SearchHit] {
        let pattern = query.ftsPattern
        return try await writer.read { db in try Self.notes(matching: pattern, limit: limit, in: db) }
    }

    /// Tasks, then notes, each with its own limit and read at the same moment (T13).
    public func search(_ query: SearchQuery, taskLimit: Int, noteLimit: Int) async throws -> [SearchHit] {
        let pattern = query.ftsPattern
        return try await writer.read { db in
            try Self.tasks(matching: pattern, limit: taskLimit, in: db)
                + Self.notes(matching: pattern, limit: noteLimit, in: db)
        }
    }

    private static func tasks(matching pattern: String, limit: Int, in db: Database) throws -> [SearchHit] {
        try hits(.task, in: db, sql: """
            SELECT search_index.itemId
            FROM search_index
            JOIN task ON task.id = search_index.itemId
            WHERE search_index MATCH ? AND search_index.kind = ?
            ORDER BY task.completedAt IS NOT NULL, bm25(search_index, 0, 0, 5.0, 1.0)
            LIMIT ?
            """, pattern: pattern, limit: limit)
    }

    private static func notes(matching pattern: String, limit: Int, in db: Database) throws -> [SearchHit] {
        try hits(.note, in: db, sql: """
            SELECT search_index.itemId
            FROM search_index
            JOIN note ON note.id = search_index.itemId
            WHERE search_index MATCH ? AND search_index.kind = ?
            ORDER BY bm25(search_index, 0, 0, 5.0, 1.0), note.updatedAt DESC
            LIMIT ?
            """, pattern: pattern, limit: limit)
    }

    private static func hits(
        _ kind: SearchHit.Kind,
        in db: Database,
        sql: String,
        pattern: String,
        limit: Int
    ) throws -> [SearchHit] {
        try String.fetchAll(db, sql: sql, arguments: [pattern, kind.rawValue, limit])
            .compactMap(UUID.init(uuidString:))
            .map { SearchHit(kind: kind, id: $0) }
    }
}
