import Foundation

/// Someone a task or a note is about: who takes part in it, who it came from (plan 029, P1).
/// A name and, when known, a mail address — nothing else. Unlike a tag, a person stays when
/// nothing uses them: the list is there so a name is typed once.
public struct Person: Identifiable, Hashable, Sendable {
    public let id: UUID
    /// The display name, cleaned with `ItemName.cleaned`; unique by `nameKey` (P10).
    public var name: String
    /// The mail address; empty when there is none.
    public var email: String
    public let createdAt: Date
    public var updatedAt: Date

    public init(id: UUID = UUID(), name: String, email: String = "", createdAt: Date, updatedAt: Date? = nil) {
        self.id = id
        self.name = name
        self.email = email
        self.createdAt = createdAt
        self.updatedAt = updatedAt ?? createdAt
    }

    /// What names are compared by (D-029).
    public var nameKey: String { ItemName.key(name) }

    public var hasEmail: Bool { !email.isEmpty }
}

/// A mail address as it is stored (plan 029, A1).
public enum PersonEmail {
    /// The address without surrounding spaces; empty text stays empty (no address). `nil` when
    /// the text is not an address: it needs one "@" with text on both sides, a dot in the part
    /// after it and no spaces. Anything stricter is left to the mail app.
    public static func cleaned(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        let parts = trimmed.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 2, !parts[0].isEmpty, trimmed.allSatisfy({ !$0.isWhitespace }) else { return nil }
        let domain = parts[1]
        guard domain.contains("."), !domain.hasPrefix("."), !domain.hasSuffix(".") else { return nil }
        return trimmed
    }
}

/// A mail address that is not one (plan 029, A5): nothing is saved.
public struct InvalidEmailError: Error, Equatable, Sendable {
    public init() {}
}
