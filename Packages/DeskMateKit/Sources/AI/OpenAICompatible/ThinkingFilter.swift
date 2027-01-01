import Foundation

/// Drops a model's leading `<think>…</think>` block from text that arrives in pieces.
///
/// Only thinking at the very beginning of the answer is dropped; once visible text has started,
/// everything passes through, so a text that itself mentions the tag is not damaged.
struct ThinkingFilter {
    private static let open = "<think>"
    private static let close = "</think>"

    private var inside = false
    /// Visible text has started; the filter no longer looks for tags.
    private var settled = false
    /// The end of the last piece that may be the beginning of a tag.
    private var pending = ""

    mutating func filter(_ piece: String) -> String {
        if settled { return piece }
        var text = pending + piece
        pending = ""
        var output = ""
        while !text.isEmpty {
            let tag = inside ? Self.close : Self.open
            if let range = text.range(of: tag) {
                let before = text[..<range.lowerBound]
                if !inside {
                    guard before.allSatisfy(\.isWhitespace) else {
                        // Text came first: this is the answer, tag and all.
                        settled = true
                        return output + text
                    }
                    output += before
                }
                text = String(text[range.upperBound...])
                inside.toggle()
            } else {
                let held = Self.partialTag(atEndOf: text, tag: tag)
                let body = text.dropLast(held.count)
                if !inside {
                    output += body
                    if !body.allSatisfy(\.isWhitespace) {
                        settled = true
                        return output + held
                    }
                }
                pending = String(held)
                text = ""
            }
        }
        return output
    }

    /// What was held back as a possible tag when the answer ended.
    mutating func finish() -> String {
        defer { pending = "" }
        return inside ? "" : pending
    }

    /// The longest end of `text` that is a beginning of `tag`.
    private static func partialTag(atEndOf text: String, tag: String) -> Substring {
        for length in stride(from: min(tag.count - 1, text.count), to: 0, by: -1) {
            let end = text.suffix(length)
            if tag.hasPrefix(end) { return end }
        }
        return ""
    }
}
