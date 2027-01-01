import Foundation

/// Turns what the model sent into what goes into the user's text.
public enum TextEditOutput {
    /// The answer so far, for showing while it streams: thinking and leading blank space dropped.
    public static func preview(_ raw: String) -> String {
        let visible = withoutThinking(raw)
        return String(visible.drop(while: \.isWhitespace))
    }

    /// The finished proposal that replaces `original`.
    ///
    /// The model's wrapping is removed (thinking, blank space, the `<text>` tags, a code fence or
    /// quotation marks the original did not have), and the blank space the original began and ended
    /// with is kept, so replacing a selection does not glue it to the text around it.
    /// A title is brought down to one clean line. Throws when nothing is left.
    public static func proposal(from raw: String, replacing original: String, action: TextEditAction) throws(AIError) -> String {
        var text = withoutThinking(raw).trimmingCharacters(in: .whitespacesAndNewlines)
        text = unwrapped(text, original: original)
        if action == .suggestTitle {
            text = titleLine(from: text)
        }
        guard !text.isEmpty else { throw .emptyResponse }
        if action == .suggestTitle { return text }
        let leading = original.prefix(while: \.isWhitespace)
        let trailing = original.count > leading.count ? String(original.reversed().prefix(while: \.isWhitespace).reversed()) : ""
        return leading + text + trailing
    }

    private static func withoutThinking(_ raw: String) -> String {
        var filter = ThinkingFilter()
        return filter.filter(raw) + filter.finish()
    }

    private static func unwrapped(_ text: String, original: String) -> String {
        var text = text
        let original = original.trimmingCharacters(in: .whitespacesAndNewlines)
        // The tags the text was sent in.
        if text.hasPrefix(TextEditPrompt.openingTag) {
            text = String(text.dropFirst(TextEditPrompt.openingTag.count))
        }
        if text.hasSuffix(TextEditPrompt.closingTag) {
            text = String(text.dropLast(TextEditPrompt.closingTag.count))
        }
        text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        // One code fence around everything, when the original was not a code block itself.
        if !original.hasPrefix("```"), text.hasPrefix("```"), text.hasSuffix("```"), text.count >= 6 {
            var lines = text.components(separatedBy: "\n")
            if lines.count >= 2, lines.dropFirst().dropLast().allSatisfy({ !$0.hasPrefix("```") }) {
                lines.removeFirst()
                lines.removeLast()
                text = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        // Quotation marks around everything, when the original had none.
        for (open, close) in [("\"", "\""), ("“", "”"), ("«", "»")] as [(Character, Character)] {
            if text.count >= 2, text.first == open, text.last == close, original.first != open,
               !text.dropFirst().dropLast().contains(where: { $0 == open || $0 == close }) {
                text = String(text.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        return text
    }

    /// The first line with text, without heading marks, emphasis marks, quotation marks or a final full stop.
    private static func titleLine(from text: String) -> String {
        let line = text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { $0.contains(where: { $0.isLetter || $0.isNumber }) } ?? ""
        var title = Substring(line)
        title = title.drop(while: { $0 == "#" || $0 == " " })
        let wrappers: Set<Character> = ["\"", "“", "”", "«", "»", "*", "_", "`", " "]
        while let first = title.first, wrappers.contains(first) { title.removeFirst() }
        while let last = title.last, wrappers.contains(last) { title.removeLast() }
        if title.hasSuffix("."), !title.hasSuffix("..") { title.removeLast() }
        return title.trimmingCharacters(in: .whitespaces)
    }
}
