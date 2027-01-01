import Foundation

/// How a piece of Markdown text is drawn while it is being written (T11).
public enum MarkdownStyle: Hashable, Sendable {
    /// The text of a heading line; levels deeper than 3 are drawn like level 3.
    case heading(Int)
    case bold
    case italic
    /// Text between "~~" marks (plan 013).
    case strikethrough
    /// Inline code and the lines of a fenced code block.
    case code
    /// The text of a link.
    case link
    /// A Markdown mark itself ("#", "**", "-", "](url)"): shown, but dimmed.
    case marker
}

/// What a Markdown mark is for (plan 013): the live preview hides most marks on the lines the
/// cursor is not on, and draws some of them in another way ("•", a checkbox, a bar, a line).
public enum MarkdownMarkKind: Hashable, Sendable {
    /// "#" to "######" before a heading.
    case heading
    /// "*", "_" and "~~" around emphasis.
    case emphasis
    /// The backticks around inline code.
    case code
    /// The "[" that opens a link.
    case linkOpen
    /// The "](target)" that closes a link.
    case linkClose
    /// "-", "*" or "+" before a list item.
    case bullet
    /// "1." or "1)" before a list item.
    case number
    /// "[ ]" or "[x]" after a list mark.
    case checkbox(isChecked: Bool)
    /// ">" before a quote.
    case quote
    /// A "```" line that opens or closes a code block.
    case fence
    /// "---", "***" or "___" alone on a line.
    case rule
}

/// A Markdown mark and what it is for.
public struct MarkdownMark: Hashable, Sendable {
    public let range: Range<Int>
    public let kind: MarkdownMarkKind

    public init(_ range: Range<Int>, _ kind: MarkdownMarkKind) {
        self.range = range
        self.kind = kind
    }
}

/// A link in the text: the range of the text that is shown and the address it points to.
/// A bare address ("https://…") is its own text.
public struct MarkdownLink: Hashable, Sendable {
    public let range: Range<Int>
    public let target: String
    /// "![text](target)": an image (plan 016).
    public let isImage: Bool

    public init(_ range: Range<Int>, target: String, isImage: Bool = false) {
        self.range = range
        self.target = target
        self.isImage = isImage
    }

    /// The attachment this link points to (`deskmate:<id>`, plan 016), if any.
    public var attachmentID: UUID? {
        AttachmentReference.id(fromTarget: target)
    }

    /// The note this link points to (`deskmate:note/<id>`, plan 023), if any.
    public var noteID: UUID? {
        NoteReference.id(fromTarget: target)
    }

    /// The address as a URL that may be opened: only `http`, `https` and `mailto` (T13). A
    /// note's text can come from elsewhere, so a hidden address must not open a file or an app.
    public var openableURL: URL? {
        let trimmed = target.trimmingCharacters(in: .whitespaces)
        guard let url = URL(string: trimmed), let scheme = url.scheme?.lowercased(),
              ["http", "https", "mailto"].contains(scheme)
        else { return nil }
        if scheme == "mailto" { return trimmed.count > "mailto:".count ? url : nil }
        return url.host?.isEmpty == false ? url : nil
    }
}

/// Everything the styler finds in a text: the styles, the marks by kind and the links.
public struct MarkdownAnalysis: Hashable, Sendable {
    public internal(set) var spans: [MarkdownSpan]
    public internal(set) var marks: [MarkdownMark]
    public internal(set) var links: [MarkdownLink]
}

/// A style over a range of the text, in UTF-16 offsets (what `NSRange` counts).
public struct MarkdownSpan: Hashable, Sendable {
    public let range: Range<Int>
    public let style: MarkdownStyle

    public init(_ range: Range<Int>, _ style: MarkdownStyle) {
        self.range = range
        self.style = style
    }
}

/// Finds what to style in Markdown text, without changing the text: the stored note stays
/// plain Markdown and the marks stay visible (Q1). Pure logic, so the rules are tested
/// without an editor. Spans may overlap (italic inside bold); marks that are never closed
/// style nothing.
public enum MarkdownStyler {
    public static func spans(in text: String) -> [MarkdownSpan] {
        analysis(of: text).spans
    }

    /// The styles, the marks by kind and the links of `text`, each sorted by where they start.
    public static func analysis(of text: String) -> MarkdownAnalysis {
        analysis(of: Array(text.utf16), lines: 0..<Int.max, inCodeBlock: false).analysis
    }

    /// What the styler finds on some lines of a text (plan 019): the lines whose start is in
    /// `lines` (`lines.lowerBound` is the start of a line), read as if `inCodeBlock` held before
    /// the first of them. Everything found lies within its own line; a code fence is the only
    /// thing a line passes on to the next. Also says whether a code block is open after them.
    static func analysis(of units: [UInt16], lines: Range<Int>, inCodeBlock: Bool) -> (analysis: MarkdownAnalysis, inCodeBlock: Bool) {
        var parser = Parser(units: units)
        parser.inCodeBlock = inCodeBlock
        parser.run(lines)
        let analysis = MarkdownAnalysis(
            spans: parser.spans.sorted(by: spanOrder),
            marks: parser.marks.sorted { $0.range.lowerBound < $1.range.lowerBound },
            links: parser.links.sorted { $0.range.lowerBound < $1.range.lowerBound }
        )
        return (analysis, parser.inCodeBlock)
    }

    static func spanOrder(_ first: MarkdownSpan, _ second: MarkdownSpan) -> Bool {
        (first.range.lowerBound, first.range.upperBound) < (second.range.lowerBound, second.range.upperBound)
    }

    private struct Parser {
        let units: [UInt16]
        var spans: [MarkdownSpan] = []
        var marks: [MarkdownMark] = []
        var links: [MarkdownLink] = []
        var inCodeBlock = false
        /// Inside the text of a "[text](target)" link, where a bare address is not a second link.
        private var inLinkText = false
        /// Searches that already found nothing up to the end of their range: a later mark of
        /// the same kind cannot close either, so a line full of loose marks stays quick.
        private var deadEnds: Set<DeadEnd> = []

        private struct DeadEnd: Hashable {
            let mark: UInt16
            let length: Int
            let upper: Int
        }

        private static let hash = UInt16(ascii: "#")
        private static let star = UInt16(ascii: "*")
        private static let underscore = UInt16(ascii: "_")
        private static let tilde = UInt16(ascii: "~")
        private static let backtick = UInt16(ascii: "`")
        private static let space = UInt16(ascii: " ")
        private static let tab = UInt16(ascii: "\t")
        private static let newline = UInt16(ascii: "\n")
        private static let carriageReturn = UInt16(ascii: "\r")
        /// A link target longer than this is not looked for.
        private static let longestLinkTarget = 2048

        /// Reads the lines that start in `starts`.
        mutating func run(_ starts: Range<Int>) {
            var start = starts.lowerBound
            while start <= units.count, start < starts.upperBound {
                var end = start
                while end < units.count, units[end] != Self.newline { end += 1 }
                // A "\r\n" line break: the "\r" is not part of the line.
                let contentEnd = end > start && units[end - 1] == Self.carriageReturn ? end - 1 : end
                line(start, contentEnd)
                start = end + 1
            }
        }

        private mutating func add(_ lower: Int, _ upper: Int, _ style: MarkdownStyle) {
            if lower < upper { spans.append(MarkdownSpan(lower..<upper, style)) }
        }

        /// A mark: dimmed by its style, and remembered with its kind.
        private mutating func addMark(_ lower: Int, _ upper: Int, _ kind: MarkdownMarkKind) {
            guard lower < upper else { return }
            add(lower, upper, .marker)
            marks.append(MarkdownMark(lower..<upper, kind))
        }

        // MARK: - Lines

        private mutating func line(_ start: Int, _ end: Int) {
            deadEnds.removeAll(keepingCapacity: true)
            var index = start
            while index < end, isBlank(units[index]) { index += 1 }

            // Fenced code: the fence lines are marks, everything between them is code.
            if run(of: Self.backtick, at: index, upTo: end) >= 3 {
                addMark(index, end, .fence)
                inCodeBlock.toggle()
                return
            }
            if inCodeBlock {
                add(start, end, .code)
                return
            }
            guard index < end else { return }

            // A rule: "---", "***" or "___" alone on the line.
            if [UInt16(ascii: "-"), Self.star, Self.underscore].contains(units[index]) {
                let length = run(of: units[index], at: index, upTo: end)
                if length >= 3, (index + length..<end).allSatisfy({ isBlank(units[$0]) }) {
                    addMark(index, index + length, .rule)
                    return
                }
            }

            // A heading: one to six "#" and a space.
            let hashes = run(of: Self.hash, at: index, upTo: end)
            if (1...6).contains(hashes), index + hashes < end, isBlank(units[index + hashes]) {
                var textStart = index + hashes
                while textStart < end, isBlank(units[textStart]) { textStart += 1 }
                addMark(index, index + hashes, .heading)
                add(textStart, end, .heading(min(hashes, 3)))
                inline(textStart, end)
                return
            }

            // Quote marks, then a list mark, then an optional checkbox.
            while index < end, units[index] == UInt16(ascii: ">") {
                addMark(index, index + 1, .quote)
                index += 1
                while index < end, isBlank(units[index]) { index += 1 }
            }
            if let markEnd = listMark(at: index, upTo: end) {
                let isNumber = (UInt16(ascii: "0")...UInt16(ascii: "9")).contains(units[index])
                addMark(index, markEnd, isNumber ? .number : .bullet)
                index = markEnd
                while index < end, isBlank(units[index]) { index += 1 }
                if index + 3 <= end, units[index] == UInt16(ascii: "["), units[index + 2] == UInt16(ascii: "]"),
                   [Self.space, UInt16(ascii: "x"), UInt16(ascii: "X")].contains(units[index + 1]),
                   index + 3 == end || isBlank(units[index + 3]) {
                    addMark(index, index + 3, .checkbox(isChecked: units[index + 1] != Self.space))
                    index += 3
                }
            }
            inline(index, end)
        }

        /// The end of a list mark at `index` ("-", "*", "+", "1." or "1)") that a space follows.
        private func listMark(at index: Int, upTo end: Int) -> Int? {
            guard index < end else { return nil }
            var markEnd = index
            if [UInt16(ascii: "-"), Self.star, UInt16(ascii: "+")].contains(units[index]) {
                markEnd = index + 1
            } else {
                while markEnd < end, (UInt16(ascii: "0")...UInt16(ascii: "9")).contains(units[markEnd]) { markEnd += 1 }
                guard markEnd > index, markEnd - index <= 9, markEnd < end,
                      [UInt16(ascii: "."), UInt16(ascii: ")")].contains(units[markEnd]) else { return nil }
                markEnd += 1
            }
            guard markEnd < end, isBlank(units[markEnd]) else { return nil }
            return markEnd
        }

        // MARK: - Inside a line

        private mutating func inline(_ lower: Int, _ upper: Int) {
            var index = lower
            while index < upper {
                let unit = units[index]
                if unit == UInt16(ascii: "\\") {
                    // An escaped character is plain text.
                    index += 2
                } else if unit == Self.backtick {
                    index = code(at: index, upTo: upper)
                } else if unit == UInt16(ascii: "!"), index + 1 < upper, units[index + 1] == UInt16(ascii: "[") {
                    // "![text](target)": an image (plan 016); a "!" without a link stays text.
                    let end = link(at: index + 1, upTo: upper, isImage: true)
                    index = end > index + 2 ? end : index + 1
                } else if unit == UInt16(ascii: "[") {
                    index = link(at: index, upTo: upper)
                } else if unit == Self.star || unit == Self.underscore {
                    index = emphasis(at: index, upTo: upper)
                } else if unit == Self.tilde {
                    index = strikethrough(at: index, upTo: upper)
                } else if !inLinkText, unit == UInt16(ascii: "h"), let end = bareLink(at: index, upTo: upper) {
                    index = end
                } else {
                    index += 1
                }
            }
        }

        /// "`code`": nothing inside it is styled further.
        private mutating func code(at index: Int, upTo upper: Int) -> Int {
            let deadEnd = DeadEnd(mark: Self.backtick, length: 1, upper: upper)
            guard !deadEnds.contains(deadEnd) else { return index + 1 }
            guard let close = (index + 1..<upper).first(where: { units[$0] == Self.backtick }) else {
                deadEnds.insert(deadEnd)
                return index + 1
            }
            // "``": nothing between the marks.
            guard close > index + 1 else { return close + 1 }
            addMark(index, index + 1, .code)
            add(index + 1, close, .code)
            addMark(close, close + 1, .code)
            return close + 1
        }

        /// "[text](target)": the text is the link, the rest are marks.
        private mutating func link(at index: Int, upTo upper: Int, isImage: Bool = false) -> Int {
            let deadEnd = DeadEnd(mark: UInt16(ascii: "]"), length: 1, upper: upper)
            guard !deadEnds.contains(deadEnd) else { return index + 1 }
            guard let textEnd = (index + 1..<upper).first(where: { units[$0] == UInt16(ascii: "]") }) else {
                deadEnds.insert(deadEnd)
                return index + 1
            }
            guard textEnd > index + 1, textEnd + 1 < upper, units[textEnd + 1] == UInt16(ascii: "("),
                  let close = (textEnd + 2..<textEnd + 2 + Self.longestLinkTarget).first(where: {
                      $0 >= upper || units[$0] == UInt16(ascii: ")")
                  }), close < upper
            else { return index + 1 }
            addMark(isImage ? index - 1 : index, index + 1, .linkOpen)
            add(index + 1, textEnd, .link)
            let target = String(decoding: units[textEnd + 2..<close], as: UTF16.self)
            if target.contains(where: { !$0.isWhitespace }) {
                links.append(MarkdownLink(index + 1..<textEnd, target: target, isImage: isImage))
            }
            inLinkText = true
            inline(index + 1, textEnd)
            inLinkText = false
            addMark(textEnd, close + 1, .linkClose)
            return close + 1
        }

        /// "*italic*", "**bold**", "***both***" and the same with "_". An underscore only
        /// counts at the edge of a word, so "file_name" stays plain.
        private mutating func emphasis(at index: Int, upTo upper: Int) -> Int {
            let mark = units[index]
            let length = run(of: mark, at: index, upTo: upper)
            let textStart = index + length
            let deadEnd = DeadEnd(mark: mark, length: length, upper: upper)
            guard length <= 3, textStart < upper, !isBlank(units[textStart]),
                  mark != Self.underscore || index == 0 || !isWordUnit(units[index - 1]),
                  !deadEnds.contains(deadEnd)
            else { return textStart }
            guard let close = closingRun(of: mark, length: length, from: textStart + 1, upTo: upper) else {
                deadEnds.insert(deadEnd)
                return textStart
            }
            addMark(index, textStart, .emphasis)
            if length != 2 { add(textStart, close, .italic) }
            if length >= 2 { add(textStart, close, .bold) }
            inline(textStart, close)
            addMark(close, close + length, .emphasis)
            return close + length
        }

        /// "~~struck~~": exactly two tildes on each side, text right inside them (plan 013, T12).
        private mutating func strikethrough(at index: Int, upTo upper: Int) -> Int {
            let length = run(of: Self.tilde, at: index, upTo: upper)
            let textStart = index + length
            let deadEnd = DeadEnd(mark: Self.tilde, length: length, upper: upper)
            guard length == 2, textStart < upper, !isBlank(units[textStart]), !deadEnds.contains(deadEnd) else { return textStart }
            guard let close = closingRun(of: Self.tilde, length: 2, from: textStart + 1, upTo: upper) else {
                deadEnds.insert(deadEnd)
                return textStart
            }
            addMark(index, textStart, .emphasis)
            add(textStart, close, .strikethrough)
            inline(textStart, close)
            addMark(close, close + 2, .emphasis)
            return close + 2
        }

        /// A bare "http://" or "https://" address at the start of a word, up to the next blank;
        /// punctuation at its end belongs to the sentence (plan 013, A4). Returns where it ends.
        private mutating func bareLink(at index: Int, upTo upper: Int) -> Int? {
            guard index == 0 || !isWordUnit(units[index - 1]) else { return nil }
            // "[text](https://…" that never closes: the address belongs to the broken link.
            if index >= 2, units[index - 1] == UInt16(ascii: "("), units[index - 2] == UInt16(ascii: "]") { return nil }
            let prefixes = ["https://", "http://"].map { Array($0.utf16) }
            guard let prefix = prefixes.first(where: { index + $0.count < upper && Array(units[index..<index + $0.count]) == $0 })
            else { return nil }
            var end = index + prefix.count
            while end < upper, !isBlank(units[end]) { end += 1 }
            let trailing = Set(".,;:!?'\"".utf16)
            let opened = units[index..<end].filter { $0 == UInt16(ascii: "(") }.count
            var closed = units[index..<end].filter { $0 == UInt16(ascii: ")") }.count
            while end > index + prefix.count {
                let last = units[end - 1]
                if trailing.contains(last) {
                    end -= 1
                } else if last == UInt16(ascii: ")"), closed > opened {
                    closed -= 1
                    end -= 1
                } else {
                    break
                }
            }
            guard end > index + prefix.count else { return nil }
            add(index, end, .link)
            links.append(MarkdownLink(index..<end, target: String(decoding: units[index..<end], as: UTF16.self)))
            return end
        }

        /// Where a run of exactly `length` marks closes the emphasis: right after text, and
        /// for "_" not in the middle of a word.
        private func closingRun(of mark: UInt16, length: Int, from lower: Int, upTo upper: Int) -> Int? {
            var index = lower
            while index < upper {
                guard units[index] == mark else {
                    index += units[index] == UInt16(ascii: "\\") ? 2 : 1
                    continue
                }
                let found = run(of: mark, at: index, upTo: upper)
                let after = index + found
                if found == length, !isBlank(units[index - 1]),
                   mark != Self.underscore || after >= units.count || !isWordUnit(units[after]) {
                    return index
                }
                index = after
            }
            return nil
        }

        // MARK: - Characters

        private func run(of unit: UInt16, at index: Int, upTo end: Int) -> Int {
            var length = 0
            while index + length < end, units[index + length] == unit { length += 1 }
            return length
        }

        private func isBlank(_ unit: UInt16) -> Bool {
            unit == Self.space || unit == Self.tab
        }

        /// Letters and digits; half of a surrogate pair (an emoji) is not one.
        private func isWordUnit(_ unit: UInt16) -> Bool {
            guard let scalar = Unicode.Scalar(unit) else { return false }
            return scalar.properties.isAlphabetic || scalar.properties.numericType != nil
        }
    }
}

extension UInt16 {
    fileprivate init(ascii character: Unicode.Scalar) {
        self.init(character.value)
    }
}
