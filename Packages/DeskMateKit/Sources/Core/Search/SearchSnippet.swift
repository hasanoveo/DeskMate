import Foundation

/// A short piece of a task's notes or checklist that shows why it was found (T5).
///
/// The index stores folded text, so the snippet is cut from the original text here:
/// words are folded one by one, which keeps their places in the original, and the
/// Azerbaijani letters stay as they were written.
public enum SearchSnippet {
    /// The first line of `text` with a word matching `query`, cleaned of Markdown marks and
    /// cut to about `maxLength` characters around the match ("…" where it was cut).
    /// `nil` when no line matches.
    public static func snippet(in text: String, for query: SearchQuery, maxLength: Int = 80) -> String? {
        for rawLine in text.split(whereSeparator: \.isNewline) {
            let line = plainText(String(rawLine))
            guard let match = firstMatch(in: line, for: query) else { continue }
            return excerpt(of: line, around: match, maxLength: maxLength)
        }
        return nil
    }

    /// A line without the Markdown marks that would look like noise in one line of text:
    /// list, heading and quote markers, checkboxes, emphasis and code marks, link targets.
    static func plainText(_ line: String) -> String {
        var text = line.trimmingCharacters(in: .whitespaces)
        // Leading block markers: "# ", "> ", "- ", "* ", "+ ", "1. ", then an optional "[ ] " / "[x] ".
        text = text.replacingOccurrences(
            of: #"^(?:#{1,6}|>+|[-*+]|\d+[.)])\s+(?:\[[ xX]\]\s+)?"#,
            with: "",
            options: .regularExpression
        )
        // Links and images: "[text](target)" and "![text](target)" → "text" (plan 016).
        text = text.replacingOccurrences(of: #"!?\[([^\]]*)\]\([^)]*\)"#, with: "$1", options: .regularExpression)
        // Emphasis, strike-through and code marks.
        text = text.replacingOccurrences(of: #"\*{1,3}|~~|`+"#, with: "", options: .regularExpression)
        return text.trimmingCharacters(in: .whitespaces)
    }

    /// The range of the first word in `line` that one of the query's words starts.
    static func firstMatch(in line: String, for query: SearchQuery) -> Range<String.Index>? {
        var index = line.startIndex
        while index < line.endIndex {
            guard SearchText.isWordCharacter(line[index]) else {
                index = line.index(after: index)
                continue
            }
            let start = index
            while index < line.endIndex, SearchText.isWordCharacter(line[index]) {
                index = line.index(after: index)
            }
            if query.matchesWord(TextFolding.fold(String(line[start..<index]))) {
                return start..<index
            }
        }
        return nil
    }

    /// `line` when it is short enough; otherwise a window of it that starts a little before
    /// the match, on a word boundary.
    static func excerpt(of line: String, around match: Range<String.Index>, maxLength: Int) -> String {
        guard line.count > maxLength else { return line }
        let lead = maxLength / 4
        var start = line.index(match.lowerBound, offsetBy: -lead, limitedBy: line.startIndex) ?? line.startIndex
        // Move forward to the start of a word, so the snippet does not begin mid-word.
        if start > line.startIndex {
            while start < match.lowerBound, SearchText.isWordCharacter(line[line.index(before: start)]) {
                start = line.index(after: start)
            }
        }
        var end = line.index(start, offsetBy: maxLength, limitedBy: line.endIndex) ?? line.endIndex
        if end < line.endIndex {
            // Move back to the end of a word, but never into the match itself.
            while end > match.upperBound, SearchText.isWordCharacter(line[end]) {
                end = line.index(before: end)
            }
        }
        let body = line[start..<end].trimmingCharacters(in: .whitespaces)
        return (start > line.startIndex ? "…" : "") + body + (end < line.endIndex ? "…" : "")
    }
}
