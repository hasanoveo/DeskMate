import AppKit
import Core
import SwiftUI

/// An answer of the agent: Markdown drawn as the notes' editor shows a line the cursor is not on
/// (marks hidden, plan 013, A8), read-only — it can be selected and copied (plan 009, T12).
struct AnswerText: View {
    let markdown: String

    var body: some View {
        Text(Self.attributed(markdown))
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The text as VoiceOver should read it: without the Markdown marks ("**", "#", "-").
    static func spoken(_ markdown: String) -> String {
        let text = markdown as NSString
        let marks = MarkdownStyler.spans(in: markdown).filter { $0.style == .marker }.map(\.range)
        var kept = ""
        var location = 0
        for range in marks.sorted(by: { $0.lowerBound < $1.lowerBound }) where range.lowerBound >= location {
            kept += text.substring(with: NSRange(location: location, length: range.lowerBound - location))
            location = range.upperBound
        }
        kept += text.substring(from: min(location, text.length))
        return kept
    }

    /// The editor's styling (`MarkdownAttributes`) with every line closed, carried over to SwiftUI
    /// text (plan 013, T15): no marks, "•" and "☐ / ☑" for lists, links that open in the browser
    /// (only `http`, `https`, `mailto`). Nothing here is edited, so no line ever opens.
    static func attributed(_ markdown: String) -> AttributedString {
        let document = MarkdownDocument(markdown)
        let storage = NSTextStorage(string: markdown)
        storage.beginEditing()
        MarkdownAttributes.apply(to: storage, document: document, open: nil)
        storage.endEditing()
        let links = document.analysis.links
        var result = AttributedString()
        for piece in document.readingPieces() {
            // A piece may cross style boundaries: draw each styled part of its source.
            let isReplacement = piece.text.utf16.count != piece.source.count
            let source = NSRange(location: piece.source.lowerBound, length: piece.source.count)
            storage.enumerateAttributes(in: source) { attributes, range, _ in
                let text = isReplacement ? piece.text : (markdown as NSString).substring(with: range)
                var part = AttributedString(text)
                if let font = attributes[.font] as? NSFont { part.font = Font(font as CTFont) }
                if attributes[.markdownCheckbox] != nil {
                    part.foregroundColor = Color(nsColor: attributes[.markdownCheckbox] as? Bool == true ? .secondaryLabelColor : .labelColor)
                } else if let color = attributes[.foregroundColor] as? NSColor {
                    part.foregroundColor = Color(nsColor: color)
                }
                if attributes[.strikethroughStyle] != nil { part.strikethroughStyle = .single }
                if let url = links.first(where: { $0.range.contains(range.location) })?.openableURL { part.link = url }
                result += part
            }
        }
        return result
    }
}
