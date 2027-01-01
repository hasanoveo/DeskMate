import Foundation

/// A heading of a text, for going to it (plan 019): a note's table of contents.
public struct MarkdownHeading: Hashable, Sendable {
    /// 1 for "#", 2 for "##", up to 6.
    public let level: Int
    /// The heading's text without Markdown marks.
    public let title: String
    /// The heading's line, without its line break, in UTF-16 offsets.
    public let line: Range<Int>

    public init(level: Int, title: String, line: Range<Int>) {
        self.level = level
        self.title = title
        self.line = line
    }
}

public enum MarkdownHeadings {
    /// The headings of `document`, in the order of the text: "#" lines with text, not the ones in
    /// a code block.
    public static func headings(in document: MarkdownDocument) -> [MarkdownHeading] {
        var result: [MarkdownHeading] = []
        for mark in document.analysis.marks where mark.kind == .heading {
            let line = document.lineRange(containing: mark.range.lowerBound)
            let text = String(decoding: document.units[line], as: UTF16.self)
            let title = NoteText.plainLine(Substring(text))
            guard !title.isEmpty else { continue }
            result.append(MarkdownHeading(level: min(max(mark.range.count, 1), 6), title: title, line: line))
        }
        return result
    }

    /// The heading the text at `offset` comes under: the last one that starts at or before it;
    /// `nil` before the first heading.
    public static func current(in headings: [MarkdownHeading], at offset: Int) -> Int? {
        let after = MarkdownDocument.partition(headings.count) { headings[$0].line.lowerBound <= offset }
        return after > 0 ? after - 1 : nil
    }

    /// The headings that `text` finds by the palette's rules (every word as the start of a word,
    /// with or without Azerbaijani letters); all of them when nothing is typed.
    public static func filter(_ headings: [MarkdownHeading], by text: String) -> [MarkdownHeading] {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return headings }
        guard let query = SearchQuery(text) else { return [] }
        return headings.filter { query.matches($0.title) }
    }
}
