import Foundation

/// One item the search index found, best first.
public struct SearchHit: Hashable, Sendable {
    /// What was found; stored in the index's `kind` column.
    public enum Kind: String, Hashable, Sendable {
        case task
        case note
    }

    public let kind: Kind
    public let id: UUID

    public init(kind: Kind, id: UUID) {
        self.kind = kind
        self.id = id
    }
}
