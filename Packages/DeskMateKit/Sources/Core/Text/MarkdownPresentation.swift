import Foundation

/// A Markdown text read once, for the live preview (plan 013): the styler's findings and the
/// text's UTF-16 units, so that moving the cursor does not read the text again. A change reads
/// again only the lines it touches (plan 019): a note may be a whole book.
public struct MarkdownDocument: Sendable {
    public private(set) var analysis: MarkdownAnalysis
    /// The text, in UTF-16 units (what `NSRange` counts).
    public private(set) var units: [UInt16]
    /// Where the code fences start, in order: whether a line is in a code block is the only
    /// thing one line passes on to the next.
    private var fences: [Int]
    /// How many heading lines the text has (plan 019): whether it has a table of contents.
    public private(set) var headingCount: Int

    public init(_ text: String) {
        self.init(units: Array(text.utf16))
    }

    public init(units: [UInt16]) {
        self.units = units
        analysis = MarkdownStyler.analysis(of: units, lines: 0..<Int.max, inCodeBlock: false).analysis
        fences = Self.fenceStarts(in: analysis.marks)
        headingCount = Self.headings(in: analysis.marks[...])
    }

    /// The whole text. Made from the units each time: for what needs it as a string.
    public var text: String { String(decoding: units, as: UTF16.self) }

    public var length: Int { units.count }

    // MARK: - Changes (plan 019)

    /// The text changed: the units in `range` were replaced by `replacement`. Only the lines the
    /// change touches are read again — all lines after them as well when a code block opens or
    /// closes there. Returns the lines of the new text whose look may have changed, from the
    /// start of the first to the end of the last (the lines around them are as they were).
    @discardableResult
    public mutating func replace(_ range: Range<Int>, with replacement: some Collection<UInt16>) -> Range<Int> {
        let range = range.clamped(to: 0..<units.count)
        let delta = replacement.count - range.count
        // The whole lines around the change, in the old text: from a line start to a line break
        // (or the end of the text).
        var start = range.lowerBound
        while start > 0, units[start - 1] != Self.newline { start -= 1 }
        var oldEnd = range.upperBound
        while oldEnd < units.count, units[oldEnd] != Self.newline { oldEnd += 1 }
        let wasInCodeBlockAfter = Self.count(fences, below: oldEnd + 1) % 2 == 1
        let isInCodeBlockBefore = Self.count(fences, below: start) % 2 == 1

        units.replaceSubrange(range, with: replacement)
        var end = oldEnd + delta
        var (found, isInCodeBlockAfter) = MarkdownStyler.analysis(of: units, lines: start..<end + 1, inCodeBlock: isInCodeBlockBefore)
        var oldItemsEnd = oldEnd + 1
        if isInCodeBlockAfter != wasInCodeBlockAfter {
            // A fence came or went: every line after it is read again.
            (found, isInCodeBlockAfter) = MarkdownStyler.analysis(of: units, lines: start..<Int.max, inCodeBlock: isInCodeBlockBefore)
            end = units.count
            oldItemsEnd = Int.max
        }
        let oldMarks = Self.firstIndex(in: analysis.marks, atOrAfter: start)..<(
            oldItemsEnd == Int.max ? analysis.marks.count : Self.firstIndex(in: analysis.marks, atOrAfter: oldItemsEnd)
        )
        headingCount += Self.headings(in: found.marks[...]) - Self.headings(in: analysis.marks[oldMarks])
        Self.splice(&analysis.spans, found.spans, from: start, below: oldItemsEnd, delta: delta) { MarkdownSpan($0, $1.style) }
        Self.splice(&analysis.marks, found.marks, from: start, below: oldItemsEnd, delta: delta) { MarkdownMark($0, $1.kind) }
        Self.splice(&analysis.links, found.links, from: start, below: oldItemsEnd, delta: delta) {
            MarkdownLink($0, target: $1.target, isImage: $1.isImage)
        }
        let foundFences = Self.fenceStarts(in: found.marks)
        let fenceLower = Self.count(fences, below: start)
        let fenceUpper = oldItemsEnd == Int.max ? fences.count : Self.count(fences, below: oldItemsEnd)
        fences.replaceSubrange(fenceLower..<fenceUpper, with: foundFences)
        for index in (fenceLower + foundFences.count)..<fences.count { fences[index] += delta }
        return start..<min(end, units.count)
    }

    /// Puts what was found on the changed lines in place of what was there (items that start
    /// from `lower` to below `upper`, old offsets); the items after them move by `delta`.
    private static func splice<Item>(
        _ items: inout [Item], _ found: [Item], from lower: Int, below upper: Int, delta: Int,
        moved: (Range<Int>, Item) -> Item
    ) where Item: MarkdownRanged {
        let first = firstIndex(in: items, atOrAfter: lower)
        let last = upper == Int.max ? items.count : firstIndex(in: items, atOrAfter: upper)
        items.replaceSubrange(first..<last, with: found)
        guard delta != 0 else { return }
        for index in (first + found.count)..<items.count {
            let range = items[index].range
            items[index] = moved((range.lowerBound + delta)..<(range.upperBound + delta), items[index])
        }
    }

    private static func headings(in marks: ArraySlice<MarkdownMark>) -> Int {
        marks.reduce(0) { $0 + ($1.kind == .heading ? 1 : 0) }
    }

    private static func fenceStarts(in marks: [MarkdownMark]) -> [Int] {
        marks.compactMap { $0.kind == .fence ? $0.range.lowerBound : nil }
    }

    /// How many of the sorted `values` are below `value`.
    private static func count(_ values: [Int], below value: Int) -> Int {
        var low = 0
        var high = values.count
        while low < high {
            let middle = (low + high) / 2
            if values[middle] < value { low = middle + 1 } else { high = middle }
        }
        return low
    }

    /// The first item that starts at or after `offset` (items sorted by where they start).
    static func firstIndex<Item: MarkdownRanged>(in items: [Item], atOrAfter offset: Int) -> Int {
        partition(items.count) { items[$0].range.lowerBound < offset }
    }

    /// The first of `count` indexes for which `isBefore` is false; it holds for a first part of them.
    static func partition(_ count: Int, isBefore: (Int) -> Bool) -> Int {
        var low = 0
        var high = count
        while low < high {
            let middle = (low + high) / 2
            if isBefore(middle) { low = middle + 1 } else { high = middle }
        }
        return low
    }

    /// Whether the line that starts at `offset` is between the fences of a code block.
    func isInCodeBlock(lineStartingAt offset: Int) -> Bool {
        Self.count(fences, below: offset) % 2 == 1
    }

    // MARK: - Lookups (plan 019: without going through the whole text)

    /// The spans that start in `range`, in order.
    public func spans(startingIn range: Range<Int>) -> ArraySlice<MarkdownSpan> {
        let spans = analysis.spans
        return spans[Self.firstIndex(in: spans, atOrAfter: range.lowerBound)..<Self.firstIndex(in: spans, atOrAfter: range.upperBound)]
    }

    /// The box ("[ ]", "[x]") that covers the character at `index`, on any line.
    public func checkbox(at index: Int) -> Range<Int>? {
        let marks = analysis.marks
        // Marks do not overlap: only the last one that starts at or before `index` can cover it.
        let next = Self.firstIndex(in: marks, atOrAfter: index + 1)
        guard next > 0, case .checkbox = marks[next - 1].kind, marks[next - 1].range.contains(index) else { return nil }
        return marks[next - 1].range
    }

    /// The link whose text is at `offset`; with `includingEnd`, also right after its last character
    /// (where a cursor that has just typed the link stands).
    public func link(at offset: Int, includingEnd: Bool = false) -> MarkdownLink? {
        let links = analysis.links
        let next = Self.firstIndex(in: links, atOrAfter: offset + 1)
        guard next > 0 else { return nil }
        let link = links[next - 1]
        return link.range.contains(offset) || (includingEnd && link.range.upperBound == offset) ? link : nil
    }

    // MARK: - Lines

    /// The line around `offset`, without its line break.
    public func lineRange(containing offset: Int) -> Range<Int> {
        let offset = min(max(offset, 0), units.count)
        var start = offset
        while start > 0, units[start - 1] != Self.newline { start -= 1 }
        var end = offset
        while end < units.count, units[end] != Self.newline { end += 1 }
        if end > start, units[end - 1] == Self.carriageReturn { end -= 1 }
        return start..<end
    }

    /// The lines a selection touches (Q2: a line runs from one line break to the next), from the
    /// start of the first to the end of the last; with a cursor, its own line.
    public func openLines(for selection: Range<Int>) -> Range<Int> {
        let first = lineRange(containing: selection.lowerBound)
        let lastOffset = selection.count > 0 ? selection.upperBound - 1 : selection.upperBound
        let last = lineRange(containing: max(lastOffset, selection.lowerBound))
        return first.lowerBound..<max(last.upperBound, first.upperBound)
    }

    /// What the preview shows for the lines that touch `region` (all lines when `nil`): on
    /// lines outside `open`, marks are hidden or drawn another way; lines inside `open` show
    /// everything as written. `open == nil` means no line is open (the editor is not in use).
    public func presentation(open: Range<Int>?, region: Range<Int>? = nil) -> MarkdownPresentation {
        var result = MarkdownPresentation()
        let marks = analysis.marks
        let scan = region.map { lineRange(containing: $0.lowerBound).lowerBound..<lineRange(containing: $0.upperBound).upperBound }
            ?? 0..<units.count
        var markIndex = Self.firstIndex(in: marks, atOrAfter: scan.lowerBound)
        var start = scan.lowerBound
        while start <= scan.upperBound {
            let line = lineRange(containing: start)
            var lineMarks: [MarkdownMark] = []
            while markIndex < marks.count, marks[markIndex].range.lowerBound < line.upperBound {
                if marks[markIndex].range.lowerBound >= line.lowerBound { lineMarks.append(marks[markIndex]) }
                markIndex += 1
            }
            if !isOpen(line, open) { present(line, lineMarks, into: &result) }
            var next = line.upperBound
            while next < units.count, units[next] != Self.newline { next += 1 }
            guard next < units.count else { break }
            start = next + 1
        }
        let first = Self.partition(analysis.links.count) { analysis.links[$0].range.upperBound < scan.lowerBound + 1 }
        result.links = analysis.links[first...].prefix { $0.range.lowerBound <= scan.upperBound }.map { $0 }
        return result
    }

    /// The text as it reads with every line closed and nothing to edit (an agent's answer, plan
    /// 013, T15): hidden marks are left out, list marks are "•", boxes are "☐" / "☑". Each piece
    /// keeps the range of the text it comes from, so it can be drawn the way that text is styled.
    public func readingPieces() -> [MarkdownReadingPiece] {
        let presentation = presentation(open: nil)
        var replacements: [(Range<Int>, String)] = presentation.hidden.map { ($0, "") }
        replacements += presentation.bullets.map { ($0, "•") }
        replacements += presentation.checkboxes.map { ($0.range, $0.isChecked ? "☑" : "☐") }
        replacements.sort { $0.0.lowerBound < $1.0.lowerBound }
        var pieces: [MarkdownReadingPiece] = []
        var cursor = 0
        for (range, text) in replacements where range.lowerBound >= cursor {
            if cursor < range.lowerBound {
                pieces.append(MarkdownReadingPiece(text: string(cursor..<range.lowerBound), source: cursor..<range.lowerBound))
            }
            if !text.isEmpty { pieces.append(MarkdownReadingPiece(text: text, source: range)) }
            cursor = range.upperBound
        }
        if cursor < units.count {
            pieces.append(MarkdownReadingPiece(text: string(cursor..<units.count), source: cursor..<units.count))
        }
        return pieces
    }

    private func string(_ range: Range<Int>) -> String {
        String(decoding: units[range], as: UTF16.self)
    }

    // MARK: - One closed line

    private func present(_ line: Range<Int>, _ marks: [MarkdownMark], into result: inout MarkdownPresentation) {
        guard !marks.isEmpty else { return }
        if marks.contains(where: { $0.kind == .fence }) { return }
        if let rule = marks.first(where: { $0.kind == .rule }) {
            result.hidden.append(rule.range)
            result.rules.append(line)
            return
        }
        // Only marks on the line ("#", "- " while it is written): nothing to hide (T4).
        guard hasText(in: line, outside: marks) else { return }
        for (position, mark) in marks.enumerated() {
            switch mark.kind {
            case .heading:
                result.hidden.append(mark.range.lowerBound..<afterBlanks(mark.range.upperBound, line))
            case .quote:
                result.hidden.append(mark.range.lowerBound..<afterBlanks(mark.range.upperBound, line))
                if result.quotes.last != line { result.quotes.append(line) }
            case .bullet:
                let next = position + 1 < marks.count ? marks[position + 1] : nil
                if case .checkbox = next?.kind {
                    // "- [ ]": the box stands for the whole mark.
                    result.hidden.append(mark.range.lowerBound..<afterBlanks(mark.range.upperBound, line))
                } else {
                    result.bullets.append(mark.range)
                }
            case .number:
                break
            case let .checkbox(isChecked):
                result.checkboxes.append(MarkdownPresentation.Checkbox(
                    range: mark.range,
                    isChecked: isChecked,
                    content: afterBlanks(mark.range.upperBound, line)..<line.upperBound
                ))
            case .emphasis, .code, .linkOpen, .linkClose:
                result.hidden.append(mark.range)
            case .fence, .rule:
                break
            }
        }
    }

    private func isOpen(_ line: Range<Int>, _ open: Range<Int>?) -> Bool {
        guard let open else { return false }
        return line.lowerBound <= open.upperBound && line.upperBound >= open.lowerBound
    }

    private func hasText(in line: Range<Int>, outside marks: [MarkdownMark]) -> Bool {
        var index = line.lowerBound
        var markIndex = 0
        while index < line.upperBound {
            if markIndex < marks.count, marks[markIndex].range.lowerBound == index {
                index = max(marks[markIndex].range.upperBound, index + 1)
                markIndex += 1
                continue
            }
            if !Self.isBlank(units[index]) { return true }
            index += 1
        }
        return false
    }

    private func afterBlanks(_ index: Int, _ line: Range<Int>) -> Int {
        var index = index
        while index < line.upperBound, Self.isBlank(units[index]) { index += 1 }
        return index
    }

    private static func isBlank(_ unit: UInt16) -> Bool { unit == 0x20 || unit == 0x09 }
    private static let newline: UInt16 = 0x0A
    private static let carriageReturn: UInt16 = 0x0D
}

/// Something found in a Markdown text, with the range it covers.
public protocol MarkdownRanged {
    var range: Range<Int> { get }
}

extension MarkdownSpan: MarkdownRanged {}
extension MarkdownMark: MarkdownRanged {}
extension MarkdownLink: MarkdownRanged {}

/// How the closed lines of a Markdown text are shown (plan 013, T2–T4). The text itself never
/// changes: these are ranges of it, in UTF-16 offsets, that the editor draws differently.
public struct MarkdownPresentation: Hashable, Sendable {
    /// A "[ ]" or "[x]" drawn as a box; `content` is the item's text after it.
    public struct Checkbox: Hashable, Sendable {
        public let range: Range<Int>
        public let isChecked: Bool
        public let content: Range<Int>
    }

    /// Marks that take no space: "# ", "**", "](address)", the "- " before a box.
    public var hidden: [Range<Int>] = []
    /// List marks ("-", "*", "+") shown as "•".
    public var bullets: [Range<Int>] = []
    public var checkboxes: [Checkbox] = []
    /// Quote lines (their "> " is hidden): a bar is drawn beside them.
    public var quotes: [Range<Int>] = []
    /// Rule lines ("---", hidden): a thin line is drawn across them.
    public var rules: [Range<Int>] = []
    /// The links of the lines asked for, open lines too: they can be opened wherever they are.
    public var links: [MarkdownLink] = []
}

/// A piece of text as it reads in the preview, and the range of the Markdown it comes from.
public struct MarkdownReadingPiece: Hashable, Sendable {
    public let text: String
    public let source: Range<Int>
}
