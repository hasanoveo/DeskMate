import Foundation

/// A line the editor may draw as something else than text, while the cursor is not on it
/// (plan 016): a line that is only an image, or only a web address.
public struct MarkdownEmbed: Hashable, Sendable {
    public enum Kind: Hashable, Sendable {
        /// `![name](deskmate:<id>)` alone on its line.
        case image(UUID)
        /// A bare `https://…` or one `[text](https://…)` alone on its line: a preview card, or the
        /// image itself when the address is an image.
        case webAddress(String)
    }

    /// The line, without its line break, in UTF-16 offsets.
    public let lineRange: Range<Int>
    public let kind: Kind

    public init(lineRange: Range<Int>, kind: Kind) {
        self.lineRange = lineRange
        self.kind = kind
    }
}

public enum MarkdownEmbeds {
    /// The lines of `text` that are only an image or only a web address. Lines in a code block
    /// stay text.
    public static func embeds(in text: String, analysis: MarkdownAnalysis) -> [MarkdownEmbed] {
        let codeRanges = analysis.spans.filter { $0.style == .code }.map(\.range)
        var result: [MarkdownEmbed] = []
        var offset = 0
        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            let length = line.utf16.count
            defer { offset += length + 1 }
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty, !codeRanges.contains(where: { $0.contains(offset) || $0.contains(offset + length - 1) })
            else { continue }
            let lineRange = offset..<(offset + length)
            if let kind = kind(of: trimmed) { result.append(MarkdownEmbed(lineRange: lineRange, kind: kind)) }
        }
        return result
    }

    /// The embeds of the editor's document on the lines that start in `lines` (plan 019): what
    /// `embeds(in:analysis:)` finds there, without going through the whole text.
    public static func embeds(in document: MarkdownDocument, lines: Range<Int>) -> [MarkdownEmbed] {
        let units = document.units
        var result: [MarkdownEmbed] = []
        var start = document.lineRange(containing: max(lines.lowerBound, 0)).lowerBound
        while start <= units.count, start < lines.upperBound {
            var end = start
            while end < units.count, units[end] != 0x0A { end += 1 }
            defer { start = end + 1 }
            // A line that is only an image or an address starts with "!", "[" or "h" after its spaces.
            var first = start
            while first < end, units[first] == 0x20 || units[first] == 0x09 { first += 1 }
            guard first < end, [0x21, 0x5B, 0x68].contains(units[first]) else { continue }
            let length = end - start
            let inCode = document.spans(startingIn: start..<end).contains {
                $0.style == .code && ($0.range.contains(start) || $0.range.contains(start + length - 1))
            }
            guard !inCode else { continue }
            let line = String(decoding: units[start..<end], as: UTF16.self).trimmingCharacters(in: .whitespaces)
            if let kind = kind(of: line) { result.append(MarkdownEmbed(lineRange: start..<end, kind: kind)) }
        }
        return result
    }

    static func kind(of line: String) -> MarkdownEmbed.Kind? {
        if let match = line.wholeMatch(of: /!\[[^\]\n]*\]\((deskmate:[^)\s]+)\)/),
           let id = AttachmentReference.id(fromTarget: String(match.1)) {
            return .image(id)
        }
        if let match = line.wholeMatch(of: /\[[^\]\n]+\]\((https?:\/\/[^)\s]+)\)/) {
            return webAddress(String(match.1))
        }
        if line.wholeMatch(of: /https?:\/\/\S+/) != nil {
            return webAddress(line)
        }
        return nil
    }

    private static func webAddress(_ address: String) -> MarkdownEmbed.Kind? {
        guard MarkdownLink(0..<0, target: address).openableURL != nil else { return nil }
        return .webAddress(address)
    }
}
