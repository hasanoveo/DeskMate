import Foundation

/// A piece of text inside a block, drawn in one way.
public struct MarkdownRun: Hashable, Sendable {
    public var text: String
    public var isBold: Bool
    public var isItalic: Bool
    public var isCode: Bool
    /// Between "~~" marks (plan 013).
    public var isStruck: Bool
    /// The address the run opens when it is clicked (plan 018): a link's text and its written-out
    /// address. Only what may be opened — `http`, `https`, `mailto` (D-131); `nil` otherwise.
    public var link: String?

    public init(
        _ text: String, isBold: Bool = false, isItalic: Bool = false, isCode: Bool = false, isStruck: Bool = false,
        link: String? = nil
    ) {
        self.text = text
        self.isBold = isBold
        self.isItalic = isItalic
        self.isCode = isCode
        self.isStruck = isStruck
        self.link = link
    }
}

/// One block of Markdown text as it is put on paper (plan 006, T2).
public enum MarkdownBlock: Hashable, Sendable {
    /// Lines that follow each other without an empty line; a line break is a "\n" in a run.
    case paragraph([MarkdownRun])
    /// Levels 1–3; deeper headings are level 3.
    case heading(level: Int, runs: [MarkdownRun])
    /// `marker` is "•", a number with a dot ("2.") or a checkbox ("☐", "☑"); `level` is
    /// how deep the item is indented, from 0.
    case listItem(marker: String, level: Int, runs: [MarkdownRun])
    case quote([MarkdownRun])
    /// The lines of a fenced code block, as written.
    case code(String)
    case rule
    /// `![name](deskmate:<id>)` alone on its line (plan 018): the image itself where it can be
    /// drawn, its name where it cannot.
    case image(name: String, id: UUID)
    /// A web address alone on its line (plan 018): a bare address (`text` is `nil`) or one
    /// `[text](address)`. Only addresses that may be opened (D-131).
    case webAddress(text: String?, address: String)
}

/// Markdown text for paper: the same rules as the editor (`MarkdownStyler`), but the marks
/// are gone instead of dimmed — "#", "**" and backticks are dropped, "-" becomes "•", a
/// link is written as "text (address)" so the address is not lost in print. A line that is only
/// an image or only a web address is a block of its own, as in the editor (plan 018); any other
/// attachment link is the file's name. The stored text is not changed. Pure logic, tested
/// without a PDF.
public enum MarkdownBlocks {
    /// The deepest list indent that is still drawn deeper.
    public static let maxListLevel = 4

    public static func blocks(in text: String) -> [MarkdownBlock] {
        var builder = Builder(units: Array(text.utf16), analysis: MarkdownStyler.analysis(of: text))
        builder.run()
        return builder.blocks
    }

    /// `text` as it reads without Markdown (plan 018): the body of a mail. Headings are plain
    /// lines, list marks are "•", boxes are "☐" and "☑", a quote is indented, a link is "text
    /// (address)", an image or a file is its name.
    public static func plainText(in text: String) -> String {
        var result = ""
        var previousWasListItem = false
        for block in blocks(in: text) {
            var isListItem = false
            let piece: String
            switch block {
            case let .paragraph(runs), let .heading(_, runs):
                piece = string(runs)
            case let .listItem(marker, level, runs):
                isListItem = true
                piece = String(repeating: "  ", count: level) + marker + " " + string(runs)
            case let .quote(runs):
                piece = string(runs).split(separator: "\n", omittingEmptySubsequences: false)
                    .map { quoteIndent + $0 }.joined(separator: "\n")
            case let .code(code):
                guard !code.isEmpty else { continue }
                piece = code
            case .rule:
                piece = plainRule
            case let .image(name, _):
                piece = name
            case let .webAddress(text, address):
                piece = text.map { "\($0)\n\(address)" } ?? address
            }
            if !result.isEmpty { result += isListItem && previousWasListItem ? "\n" : "\n\n" }
            result += piece
            previousWasListItem = isListItem
        }
        return result
    }

    private static let quoteIndent = "    "
    private static let plainRule = "———"

    private static func string(_ runs: [MarkdownRun]) -> String {
        runs.map(\.text).joined()
    }

    private struct Builder {
        let units: [UInt16]
        var blocks: [MarkdownBlock] = []

        private var isBold: [Bool]
        private var isItalic: [Bool]
        private var isCode: [Bool]
        private var isStruck: [Bool]
        /// Marks by where they start; marks never overlap.
        private var markStartingAt: [Int: Range<Int>] = [:]
        /// Heading texts by where they end (a heading runs to the end of its line).
        private var headingEndingAt: [Int: (level: Int, range: Range<Int>)] = [:]
        /// Link texts by where they end, to compare them with their targets.
        private var linkEndingAt: [Int: Range<Int>] = [:]
        /// For each character of the text of a link that may be opened, which link it belongs to
        /// (-1: none).
        private var linkIndex: [Int32]
        private let links: [MarkdownLink]

        private enum Pending { case paragraph, quote }
        private var pending: (kind: Pending, runs: [MarkdownRun])?
        private var codeLines: [String]?

        init(units: [UInt16], analysis: MarkdownAnalysis) {
            self.units = units
            isBold = Array(repeating: false, count: units.count)
            isItalic = isBold
            isCode = isBold
            isStruck = isBold
            links = analysis.links
            linkIndex = Array(repeating: -1, count: units.count)
            // Only links that may be opened count: a run is cut where what it opens changes.
            for (position, link) in analysis.links.enumerated() where link.openableURL != nil {
                for index in link.range where index < units.count { linkIndex[index] = Int32(position) }
            }
            for span in analysis.spans {
                switch span.style {
                case .bold: for index in span.range { isBold[index] = true }
                case .italic: for index in span.range { isItalic[index] = true }
                case .code: for index in span.range { isCode[index] = true }
                case .strikethrough: for index in span.range { isStruck[index] = true }
                case .marker: markStartingAt[span.range.lowerBound] = span.range
                case let .heading(level): headingEndingAt[span.range.upperBound] = (level, span.range)
                case .link: linkEndingAt[span.range.upperBound] = span.range
                }
            }
        }

        mutating func run() {
            var start = 0
            while start <= units.count {
                var end = start
                while end < units.count, units[end] != Self.newline { end += 1 }
                let contentEnd = end > start && units[end - 1] == Self.carriageReturn ? end - 1 : end
                line(start, contentEnd)
                start = end + 1
            }
            flush()
            if let codeLines {
                blocks.append(.code(codeLines.joined(separator: "\n")))
            }
        }

        // MARK: - Lines

        private mutating func line(_ start: Int, _ end: Int) {
            let first = skipBlanks(from: start, upTo: end)

            // A fence opens or closes a code block; the lines between are kept as written.
            if runLength(of: Self.backtick, at: first, upTo: end) >= 3 {
                flush()
                if let codeLines {
                    blocks.append(.code(codeLines.joined(separator: "\n")))
                    self.codeLines = nil
                } else {
                    codeLines = []
                }
                return
            }
            if var lines = codeLines {
                lines.append(string(start..<end))
                codeLines = lines
                return
            }
            guard first < end else {
                // An empty line ends the paragraph.
                flush()
                return
            }
            if isRule(first, end) {
                flush()
                blocks.append(.rule)
                return
            }
            if let embed = embed(first, end) {
                flush()
                blocks.append(embed)
                return
            }
            if let heading = headingEndingAt[end], heading.range.lowerBound >= first {
                flush()
                blocks.append(.heading(level: heading.level, runs: runs(in: heading.range)))
                return
            }

            // Quote marks, then a list mark, then an optional checkbox — as the styler reads them.
            var index = first
            var isQuote = false
            var listMarker: String?
            while let mark = markStartingAt[index], mark.upperBound <= end {
                let text = string(mark)
                if text == ">" {
                    isQuote = true
                    index = skipBlanks(from: mark.upperBound, upTo: end)
                } else if let marker = Self.listMarker(text), mark.upperBound < end, isBlank(units[mark.upperBound]) {
                    listMarker = marker
                    index = skipBlanks(from: mark.upperBound, upTo: end)
                    if let box = markStartingAt[index], box.upperBound <= end, box.count == 3,
                       units[box.lowerBound] == UInt16(ascii: "[") {
                        listMarker = units[box.lowerBound + 1] == Self.space ? "☐" : "☑"
                        index = skipBlanks(from: box.upperBound, upTo: end)
                    }
                    break
                } else {
                    break
                }
            }

            var content = runs(in: index..<end)
            // Only marks on the line ("# " while a heading is being typed): nothing to show.
            if content.allSatisfy({ $0.text.allSatisfy(\.isWhitespace) }) { content = [] }
            if isQuote {
                if let listMarker, !content.isEmpty { content = Self.merged([MarkdownRun(listMarker + " ")] + content) }
                append(content, to: .quote)
            } else if let listMarker {
                flush()
                guard !content.isEmpty else { return }
                let level = min(indentWidth(start..<first) / 2, MarkdownBlocks.maxListLevel)
                blocks.append(.listItem(marker: listMarker, level: level, runs: content))
            } else {
                append(content, to: .paragraph)
            }
        }

        /// A line that is only an image of the app or only a web address (plan 018), as the editor
        /// finds them (`MarkdownEmbeds`).
        private func embed(_ first: Int, _ end: Int) -> MarkdownBlock? {
            // Only a line that starts like one is read as text: most lines are neither.
            let opensLink = units[first] == UInt16(ascii: "[")
                || (units[first] == UInt16(ascii: "!") && first + 1 < end && units[first + 1] == UInt16(ascii: "["))
            guard opensLink || (units[first] == UInt16(ascii: "h") && first + 4 < end && units[first + 3] == UInt16(ascii: "p"))
            else { return nil }
            var last = end
            while last > first, isBlank(units[last - 1]) { last -= 1 }
            switch MarkdownEmbeds.kind(of: string(first..<last)) {
            case let .image(id)?:
                guard let link = links.first(where: { $0.range.lowerBound >= first && $0.range.upperBound <= last }) else { return nil }
                return .image(name: string(link.range), id: id)
            case let .webAddress(address)?:
                let link = links.first { $0.range.lowerBound >= first && $0.range.upperBound <= last }
                let text = link.map { self.runs(in: $0.range).map(\.text).joined() }
                return .webAddress(text: text == address || text?.isEmpty == true ? nil : text, address: address)
            case nil:
                return nil
            }
        }

        /// Adds a line to the paragraph or quote being collected, starting one when needed.
        private mutating func append(_ runs: [MarkdownRun], to kind: Pending) {
            guard !runs.isEmpty else { return }
            if var current = pending, current.kind == kind {
                current.runs = Self.merged(current.runs + [MarkdownRun("\n")] + runs)
                pending = current
            } else {
                flush()
                pending = (kind, runs)
            }
        }

        private mutating func flush() {
            guard let current = pending else { return }
            pending = nil
            switch current.kind {
            case .paragraph: blocks.append(.paragraph(current.runs))
            case .quote: blocks.append(.quote(current.runs))
            }
        }

        /// "•" for "-", "*" and "+"; "3." for "3." and "3)"; `nil` when `mark` is no list mark.
        private static func listMarker(_ mark: String) -> String? {
            if ["-", "*", "+"].contains(mark) { return "•" }
            guard let last = mark.last, last == "." || last == ")" else { return nil }
            let digits = mark.dropLast()
            guard !digits.isEmpty, digits.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
            return digits + "."
        }

        /// "---", "***" or "___" alone on the line.
        private func isRule(_ first: Int, _ end: Int) -> Bool {
            guard [UInt16(ascii: "-"), UInt16(ascii: "*"), UInt16(ascii: "_")].contains(units[first]) else { return false }
            let length = runLength(of: units[first], at: first, upTo: end)
            return length >= 3 && (first + length..<end).allSatisfy { isBlank(units[$0]) }
        }

        // MARK: - Inside a line

        /// The text of `range` without its marks, cut where the way it is drawn changes.
        private func runs(in range: Range<Int>) -> [MarkdownRun] {
            var runs: [MarkdownRun] = []
            var buffer: [UInt16] = []
            var style = (bold: false, italic: false, code: false, struck: false, link: Int32(-1))

            func close() {
                guard !buffer.isEmpty else { return }
                runs.append(MarkdownRun(
                    String(decoding: buffer, as: UTF16.self),
                    isBold: style.bold, isItalic: style.italic, isCode: style.code, isStruck: style.struck,
                    link: style.link >= 0 ? links[Int(style.link)].openableURL?.absoluteString : nil
                ))
                buffer.removeAll(keepingCapacity: true)
            }
            func emit(_ unit: UInt16, bold: Bool, italic: Bool, code: Bool, struck: Bool = false, link: Int32 = -1) {
                if (bold, italic, code, struck, link) != style {
                    close()
                    style = (bold, italic, code, struck, link)
                }
                buffer.append(unit)
            }

            var index = range.lowerBound
            while index < range.upperBound {
                if let mark = markStartingAt[index], mark.upperBound <= range.upperBound {
                    // "](address)" after a link's text: the address is written out. A file of the
                    // app has no address worth reading: its name is the link's text (plan 016).
                    if let target = linkTarget(mark), let text = linkEndingAt[mark.lowerBound],
                       string(text) != target, AttachmentReference.id(fromTarget: target) == nil,
                       NoteReference.id(fromTarget: target) == nil {
                        let link = text.isEmpty ? -1 : linkIndex[text.lowerBound]
                        for unit in " (\(target))".utf16 { emit(unit, bold: false, italic: false, code: false, link: link) }
                    }
                    index = mark.upperBound
                    continue
                }
                // "\*": the character itself, without the backslash.
                if units[index] == UInt16(ascii: "\\"), !isCode[index], index + 1 < range.upperBound,
                   Self.isASCIIPunctuation(units[index + 1]) {
                    index += 1
                }
                emit(
                    units[index], bold: isBold[index], italic: isItalic[index], code: isCode[index], struck: isStruck[index],
                    link: linkIndex[index]
                )
                index += 1
            }
            close()
            return runs
        }

        /// The address inside a "](address)" mark; `nil` for any other mark.
        private func linkTarget(_ mark: Range<Int>) -> String? {
            guard mark.count >= 3, units[mark.lowerBound] == UInt16(ascii: "]"),
                  units[mark.lowerBound + 1] == UInt16(ascii: "("), units[mark.upperBound - 1] == UInt16(ascii: ")")
            else { return nil }
            let target = string(mark.lowerBound + 2..<mark.upperBound - 1).trimmingCharacters(in: .whitespaces)
            return target.isEmpty ? nil : target
        }

        /// Neighbouring runs that are drawn the same way become one.
        private static func merged(_ runs: [MarkdownRun]) -> [MarkdownRun] {
            var result: [MarkdownRun] = []
            for run in runs {
                if let last = result.last, last.link == run.link,
                   (last.isBold, last.isItalic, last.isCode, last.isStruck) == (run.isBold, run.isItalic, run.isCode, run.isStruck) {
                    result[result.count - 1].text += run.text
                } else {
                    result.append(run)
                }
            }
            return result
        }

        // MARK: - Characters

        private static let newline = UInt16(ascii: "\n")
        private static let carriageReturn = UInt16(ascii: "\r")
        private static let backtick = UInt16(ascii: "`")
        private static let space = UInt16(ascii: " ")
        private static let tab = UInt16(ascii: "\t")

        private func string(_ range: Range<Int>) -> String {
            String(decoding: units[range], as: UTF16.self)
        }

        private func isBlank(_ unit: UInt16) -> Bool {
            unit == Self.space || unit == Self.tab
        }

        private func skipBlanks(from index: Int, upTo end: Int) -> Int {
            var index = index
            while index < end, isBlank(units[index]) { index += 1 }
            return index
        }

        private func runLength(of unit: UInt16, at index: Int, upTo end: Int) -> Int {
            var length = 0
            while index + length < end, units[index + length] == unit { length += 1 }
            return length
        }

        /// Spaces before the line's text, a tab counting as two.
        private func indentWidth(_ range: Range<Int>) -> Int {
            range.reduce(0) { $0 + (units[$1] == Self.tab ? 2 : 1) }
        }

        private static func isASCIIPunctuation(_ unit: UInt16) -> Bool {
            guard unit < 128, let scalar = Unicode.Scalar(unit) else { return false }
            return scalar.properties.generalCategory.isPunctuationOrSymbol
        }
    }
}

extension Unicode.GeneralCategory {
    fileprivate var isPunctuationOrSymbol: Bool {
        switch self {
        case .connectorPunctuation, .dashPunctuation, .openPunctuation, .closePunctuation, .initialPunctuation,
             .finalPunctuation, .otherPunctuation, .mathSymbol, .currencySymbol, .modifierSymbol, .otherSymbol:
            true
        default:
            false
        }
    }
}

extension UInt16 {
    fileprivate init(ascii character: Unicode.Scalar) {
        self.init(character.value)
    }
}
