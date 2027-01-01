import Foundation

/// Text as the search index sees it (T2): folded with `TextFolding` and split into words
/// the way SQLite's `unicode61` tokenizer splits them (letters and digits; everything
/// else separates words).
public enum SearchText {
    /// The text stored in the index for `text`.
    public static func indexed(_ text: String) -> String {
        TextFolding.fold(text)
    }

    /// The folded words of `text`, in order.
    public static func words(_ text: String) -> [String] {
        TextFolding.fold(text)
            .split(whereSeparator: { !isWordCharacter($0) })
            .map(String.init)
    }

    /// Whether `character` belongs to a word.
    static func isWordCharacter(_ character: Character) -> Bool {
        character.isLetter || character.isNumber
    }
}

/// What the user typed into the search field, ready for the index (T4).
///
/// Every word is matched as the start of a word ("hesab" finds "hesabat"), and all words
/// must be found. Words are folded, so "rubluk" finds "Rüblük" and "emeliyyat" finds
/// "Əməliyyat". Operators and symbols are plain text: "AND", "*" or quotes cannot change
/// the query.
public struct SearchQuery: Hashable, Sendable {
    /// The folded words, in the order typed.
    public let words: [String]

    /// `nil` when the text has no words (empty, spaces or only symbols).
    public init?(_ text: String) {
        let words = SearchText.words(text)
        guard !words.isEmpty else { return nil }
        self.words = words
    }

    /// The FTS5 query: each word as a quoted prefix, all of them required.
    /// Words hold only letters and digits, so quoting cannot be broken.
    public var ftsPattern: String {
        words.map { "\"\($0)\"*" }.joined(separator: " ")
    }

    /// Whether every word of the query starts some word of `text`, the way the index matches.
    public func matches(_ text: String) -> Bool {
        let textWords = SearchText.words(text)
        return words.allSatisfy { word in textWords.contains { $0.hasPrefix(word) } }
    }

    /// Whether `word` (already folded) starts with one of the query's words.
    func matchesWord(_ word: String) -> Bool {
        words.contains { word.hasPrefix($0) }
    }
}
