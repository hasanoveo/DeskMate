import Foundation

/// What a note's text says about itself (T1): its title is the first line with text, its
/// preview the text after it (plan 020). Both are shown without Markdown marks ("# Plan" → "Plan").
public enum NoteText {
    public static func isBlank(_ body: String) -> Bool {
        body.allSatisfy(\.isWhitespace)
    }

    /// `addition` after `text` as a new paragraph; just `addition` when `text` is blank (plan 010:
    /// the agent adds to a note or a task's notes, it never replaces them).
    public static func appendingParagraph(_ addition: String, to text: String) -> String {
        let addition = addition.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !addition.isEmpty else { return text }
        let kept = text.replacingOccurrences(of: "\\s+$", with: "", options: .regularExpression)
        return kept.isEmpty ? addition : kept + "\n\n" + addition
    }

    /// The first line with text, cleaned of Markdown marks; empty when there is none.
    public static func title(of body: String) -> String {
        lines(of: body).first ?? ""
    }

    /// How much of the text after the title a preview holds: more than a list row's line shows.
    static let previewLength = 200

    /// The text after the title as one line (plan 020): its lines with text, cleaned of Markdown
    /// marks and joined with spaces; at most `previewLength` characters, and only that much of
    /// the text is read. Empty when there is nothing after the title.
    public static func preview(of body: String) -> String {
        var preview = ""
        var hasTitle = false
        var index = body.startIndex
        while index < body.endIndex, preview.count < previewLength {
            let lineEnd = body[index...].firstIndex(where: \.isNewline) ?? body.endIndex
            let line = body[index..<lineEnd]
            let plain = plainLine(line)
            if !plain.isEmpty {
                if !hasTitle {
                    hasTitle = true
                } else if !isAttachmentLine(line) {
                    preview += preview.isEmpty ? plain : " " + plain
                }
            }
            index = lineEnd < body.endIndex ? body.index(after: lineEnd) : body.endIndex
        }
        return String(preview.prefix(previewLength))
    }

    /// The text after the title line, as written. The search index keeps it apart from the
    /// title, which counts for more (T13).
    public static func textAfterTitle(of body: String) -> String {
        var index = body.startIndex
        while index < body.endIndex {
            let lineEnd = body[index...].firstIndex(where: \.isNewline) ?? body.endIndex
            let next = lineEnd < body.endIndex ? body.index(after: lineEnd) : body.endIndex
            if !plainLine(body[index..<lineEnd]).isEmpty {
                return String(body[next...])
            }
            index = next
        }
        return ""
    }

    /// A line that is only an image or a file of the note (plan 016): its text is the file's name,
    /// which tells nothing in a preview. A line that is a link to another note is text like any
    /// other (plan 023).
    static func isAttachmentLine(_ line: Substring) -> Bool {
        line.trimmingCharacters(in: .whitespaces)
            .range(of: #"^!?\[[^\]]*\]\(deskmate:(?!note/)[^)\s]*\)$"#, options: [.regularExpression, .caseInsensitive]) != nil
    }

    /// The first `limit` lines that still have text once Markdown marks are removed. The text is
    /// read only as far as those lines (plan 019): a note may be a whole book, and a list asks
    /// for the title and the preview of every note it shows.
    private static func lines(of body: String, limit: Int = 1) -> [String] {
        var found: [String] = []
        var index = body.startIndex
        while index < body.endIndex, found.count < limit {
            let lineEnd = body[index...].firstIndex(where: \.isNewline) ?? body.endIndex
            let plain = plainLine(body[index..<lineEnd])
            if !plain.isEmpty { found.append(plain) }
            index = lineEnd < body.endIndex ? body.index(after: lineEnd) : body.endIndex
        }
        return found
    }

    /// A line without Markdown marks; empty when nothing but marks is left, such as "#"
    /// while a heading is being typed, or a "---" rule.
    static func plainLine(_ line: Substring) -> String {
        let plain = SearchSnippet.plainText(String(line))
            // "_emphasis_" marks too, but not the underscores inside a word ("file_name").
            .replacingOccurrences(
                of: #"(?<![\p{L}\p{N}_])_{1,3}(?=[^\s_])|(?<=[^\s_])_{1,3}(?![\p{L}\p{N}_])"#,
                with: "",
                options: .regularExpression
            )
        return plain.allSatisfy { "#>-*+_~`".contains($0) || $0.isWhitespace } ? "" : plain
    }
}
