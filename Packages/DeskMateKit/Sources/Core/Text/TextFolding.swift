import Foundation

/// Folds text for comparison: lowercased and without diacritics, with the Azerbaijani
/// letters that have no decomposition folded by hand ("Rüblük" → "rubluk",
/// "Ödəniş" → "odenis", "İş" → "is"). Used by the deadline parser, for names of
/// projects and tags (T3) and, later, for search.
public enum TextFolding {
    public static func fold(_ text: String) -> String {
        text
            // Fold the dotted capital first: lowercasing it yields "i" plus a combining dot.
            .replacingOccurrences(of: "İ", with: "i")
            .lowercased()
            .replacingOccurrences(of: "ı", with: "i")
            .replacingOccurrences(of: "ə", with: "e")
            .folding(options: .diacriticInsensitive, locale: nil)
    }
}

/// Rules for the names of projects and tags.
public enum ItemName {
    /// The name as it is stored: trimmed, with runs of whitespace collapsed to one space;
    /// `nil` when nothing is left.
    public static func cleaned(_ text: String) -> String? {
        let words = text.split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return nil }
        return words.joined(separator: " ")
    }

    /// A tag name as it is stored: like `cleaned`, and leading "#" characters are dropped,
    /// so typing "#zəng" gives the tag "zəng".
    public static func cleanedTag(_ text: String) -> String? {
        guard let name = cleaned(text) else { return nil }
        return cleaned(String(name.drop(while: { $0 == "#" })))
    }

    /// The key two names are compared by (T3): names with the same key are the same
    /// project or tag ("Zəng" and "zeng").
    public static func key(_ name: String) -> String {
        TextFolding.fold(cleaned(name) ?? "")
    }
}
