import Foundation

/// Edits that the Markdown editor's shortcuts make (⌘B, ⌘I): pure text logic, so the
/// rules are tested without an editor. Offsets are UTF-16, like `NSRange`.
public enum MarkdownEdit {
    /// One replacement in the text and the selection to show after it.
    public struct Change: Hashable, Sendable {
        public let range: Range<Int>
        public let replacement: String
        public let selection: Range<Int>

        public init(range: Range<Int>, replacement: String, selection: Range<Int>) {
            self.range = range
            self.replacement = replacement
            self.selection = selection
        }
    }

    /// Puts `mark` ("**" for bold, "_" for italic) around the selection, or takes it away
    /// when the selection is marked already. Without a selection the pair is inserted with
    /// the cursor between the marks; pressing again there removes the pair. Spaces at the
    /// ends of the selection stay outside the marks, and each line of a selection over
    /// several lines gets its own pair, because emphasis does not cross lines.
    public static func toggle(_ mark: String, in text: String, selection: Range<Int>) -> Change {
        toggle(mark, units: Array(text.utf16), selection: selection)
    }

    /// `toggle` on the editor's document, which holds the text already (plan 019).
    public static func toggle(_ mark: String, in document: MarkdownDocument, selection: Range<Int>) -> Change {
        toggle(mark, units: document.units, selection: selection)
    }

    private static func toggle(_ mark: String, units: [UInt16], selection: Range<Int>) -> Change {
        let markUnits = Array(mark.utf16)
        let count = markUnits.count
        let lower = min(max(selection.lowerBound, 0), units.count)
        let upper = min(max(selection.upperBound, lower), units.count)

        func hasMark(at index: Int) -> Bool {
            index >= 0 && index + count <= units.count && Array(units[index..<index + count]) == markUnits
        }
        func string(_ range: Range<Int>) -> String {
            String(decoding: units[range], as: UTF16.self)
        }

        // The marks are around the selection (or the cursor), possibly behind other emphasis
        // marks ("**_word_**"): remove them and keep the others.
        if !units[lower..<upper].contains(where: isNewline) {
            var runStart = lower
            while runStart > 0, isEmphasisMark(units[runStart - 1]) { runStart -= 1 }
            var runEnd = upper
            while runEnd < units.count, isEmphasisMark(units[runEnd]) { runEnd += 1 }
            /// Whether a mark starts at `index` and is not part of another one within
            /// `side`: "_" inside "__" is half of a bold mark, "**" inside "****" is two.
            func isWholeMark(at index: Int, in side: Range<Int>) -> Bool {
                guard index >= side.lowerBound, index + count <= side.upperBound, hasMark(at: index) else { return false }
                var start = index
                while start > side.lowerBound, units[start - 1] == markUnits[0] { start -= 1 }
                var end = index + count
                while end < side.upperBound, units[end] == markUnits[0] { end += 1 }
                return end - start == count || end - start == 3
            }
            let before = stride(from: lower - count, through: runStart, by: -1)
                .first { isWholeMark(at: $0, in: runStart..<lower) }
            let after = (upper..<runEnd).first { isWholeMark(at: $0, in: upper..<runEnd) }
            if let before, let after {
                return Change(
                    range: before..<(after + count),
                    replacement: string((before + count)..<after),
                    selection: (lower - count)..<(upper - count)
                )
            }
        }
        // No selection: an empty pair with the cursor inside.
        guard lower < upper else {
            return Change(range: lower..<lower, replacement: mark + mark, selection: (lower + count)..<(lower + count))
        }

        // Line by line: the part of each line without the spaces at its ends.
        var pieces: [Range<Int>] = []
        var lineStart = lower
        for index in lower...upper where index == upper || isNewline(units[index]) {
            var start = lineStart
            var end = index
            while start < end, isSpace(units[start]) { start += 1 }
            while end > start, isSpace(units[end - 1]) { end -= 1 }
            if start < end { pieces.append(start..<end) }
            lineStart = index + 1
        }
        guard !pieces.isEmpty else {
            return Change(range: lower..<lower, replacement: mark + mark, selection: (lower + count)..<(lower + count))
        }
        func isMarked(_ piece: Range<Int>) -> Bool {
            piece.count >= 2 * count && hasMark(at: piece.lowerBound) && hasMark(at: piece.upperBound - count)
        }
        let unmark = pieces.allSatisfy(isMarked)

        var replacement = ""
        var cursor = lower
        for piece in pieces {
            replacement += string(cursor..<piece.lowerBound)
            if unmark {
                replacement += string((piece.lowerBound + count)..<(piece.upperBound - count))
            } else if isMarked(piece) {
                replacement += string(piece)
            } else {
                replacement += mark + string(piece) + mark
            }
            cursor = piece.upperBound
        }
        replacement += string(cursor..<upper)

        // One line: select the text between the marks, so the shortcut can be pressed again.
        // Several lines: select everything that was changed.
        let newLength = replacement.utf16.count
        if pieces.count == 1, !unmark {
            let start = pieces[0].lowerBound + count
            return Change(range: lower..<upper, replacement: replacement, selection: start..<(start + pieces[0].count))
        }
        return Change(range: lower..<upper, replacement: replacement, selection: lower..<(lower + newLength))
    }

    // MARK: - Lists and checkboxes (plan 013)

    /// The start of a list line, as written: indent, mark ("-", "3.") and an optional box.
    struct ListPrefix {
        /// The whole line, without its line break.
        let line: Range<Int>
        let indent: String
        /// "-", "*", "+", or a number with its delimiter ("3.", "3)").
        let mark: String
        let number: Int?
        /// The offset of "[" when there is a box.
        let box: Int?
        /// Where the item's text starts.
        let contentStart: Int
    }

    /// Flips the box at `box` ("[ ]" ↔ "[x]"): only the one character inside changes.
    public static func toggleCheckbox(in text: String, box: Range<Int>) -> Change? {
        toggleCheckbox(units: Array(text.utf16), box: box)
    }

    public static func toggleCheckbox(in document: MarkdownDocument, box: Range<Int>) -> Change? {
        toggleCheckbox(units: document.units, box: box)
    }

    private static func toggleCheckbox(units: [UInt16], box: Range<Int>) -> Change? {
        guard box.count == 3, box.upperBound <= units.count,
              units[box.lowerBound] == 0x5B, units[box.upperBound - 1] == 0x5D else { return nil }
        let inside = box.lowerBound + 1
        let checked = units[inside] != 0x20
        return Change(range: inside..<inside + 1, replacement: checked ? " " : "x", selection: inside..<inside)
    }

    /// The box on the line around `offset`, if that line is a checklist item (⌘↩, plan 013).
    public static func checkbox(in text: String, onLineAt offset: Int) -> Range<Int>? {
        checkbox(in: Source(text), onLineAt: offset)
    }

    public static func checkbox(in document: MarkdownDocument, onLineAt offset: Int) -> Range<Int>? {
        checkbox(in: Source(document), onLineAt: offset)
    }

    private static func checkbox(in source: Source, onLineAt offset: Int) -> Range<Int>? {
        guard let prefix = listPrefix(source, lineAt: offset), let box = prefix.box else { return nil }
        return box..<box + 3
    }

    /// Return in a list item (T10): the next item with the same mark (a number one higher, an
    /// open box); in an empty item, the mark goes and the list ends. In a quote (plan 019) the
    /// next line is quoted the same way ("> ", "> > "), a list in it goes on too; in a line that
    /// is only the marks they go and the quote ends — in an empty item of a quoted list only the
    /// item's mark goes. `nil` when the cursor is not in an item's or a quote's text: the editor
    /// then does its usual line break.
    public static func newline(in text: String, selection: Range<Int>) -> Change? {
        newline(in: Source(text), selection: selection)
    }

    public static func newline(in document: MarkdownDocument, selection: Range<Int>) -> Change? {
        newline(in: Source(document), selection: selection)
    }

    private static func newline(in source: Source, selection: Range<Int>) -> Change? {
        let units = source.units
        if let change = quoteNewline(in: source, selection: selection) { return change }
        guard let prefix = listPrefix(source, lineAt: selection.lowerBound),
              selection.upperBound <= prefix.line.upperBound, selection.lowerBound >= prefix.contentStart
        else { return nil }
        let content = units[prefix.contentStart..<prefix.line.upperBound]
        if content.allSatisfy(isSpace) {
            return Change(range: prefix.line, replacement: "", selection: prefix.line.lowerBound..<prefix.line.lowerBound)
        }
        var next = prefix.indent
        if let number = prefix.number {
            next += String(number + 1) + String(prefix.mark.last!)
        } else {
            next += prefix.mark
        }
        next += " "
        if prefix.box != nil { next += "[ ] " }
        let replacement = "\n" + next
        let cursor = selection.lowerBound + replacement.utf16.count
        return Change(range: selection, replacement: replacement, selection: cursor..<cursor)
    }

    /// Return in a quote line (plan 019); `nil` when the line is no quote or the cursor is not in its text.
    private static func quoteNewline(in source: Source, selection: Range<Int>) -> Change? {
        let units = source.units
        let line = lineRange(units, at: selection.lowerBound)
        guard selection.upperBound <= line.upperBound else { return nil }
        var index = afterSpaces(units, line.lowerBound, line.upperBound)
        let indent = String(decoding: units[line.lowerBound..<index], as: UTF16.self)
        var depth = 0
        while index < line.upperBound, units[index] == 0x3E { // ">"
            depth += 1
            index = afterSpaces(units, index + 1, line.upperBound)
        }
        guard depth > 0, !source.isInCodeBlock(line) else { return nil }
        // Confirm with the styler: its quote marks are where these are.
        let lineText = String(decoding: units[line], as: UTF16.self)
        let local = MarkdownStyler.analysis(of: lineText).marks
        guard local.filter({ $0.kind == .quote }).count == depth else { return nil }
        // A list item inside the quote: its mark, number and box.
        var item: (mark: String, number: Int?, hasBox: Bool)?
        let localStart = index - line.lowerBound
        if let markKind = local.first(where: { $0.range.lowerBound == localStart && ($0.kind == .bullet || $0.kind == .number) }) {
            let markEnd = line.lowerBound + markKind.range.upperBound
            let mark = String(decoding: units[index..<markEnd], as: UTF16.self)
            let number = markKind.kind == .number ? Int(mark.dropLast()) : nil
            index = afterSpaces(units, markEnd, line.upperBound)
            let hasBox = local.contains { if case .checkbox = $0.kind { $0.range.lowerBound == index - line.lowerBound } else { false } }
            if hasBox { index = afterSpaces(units, index + 3, line.upperBound) }
            item = (mark, number, hasBox)
        }
        // The cursor is in the text after the marks.
        guard selection.lowerBound >= index else { return nil }
        let quote = indent + String(repeating: "> ", count: depth)
        if units[index..<line.upperBound].allSatisfy(isSpace) {
            if item != nil {
                // An empty item of a quoted list: its mark goes, the quote stays.
                let cursor = line.lowerBound + quote.utf16.count
                return Change(range: line, replacement: quote, selection: cursor..<cursor)
            }
            // Only the marks: they go, and the quote ends.
            return Change(range: line, replacement: "", selection: line.lowerBound..<line.lowerBound)
        }
        var next = quote
        if let item {
            if let number = item.number {
                next += String(number + 1) + String(item.mark.last!)
            } else {
                next += item.mark
            }
            next += " "
            if item.hasBox { next += "[ ] " }
        }
        let replacement = "\n" + next
        let cursor = selection.lowerBound + replacement.utf16.count
        return Change(range: selection, replacement: replacement, selection: cursor..<cursor)
    }

    /// Tab in a list item (A7): the items the selection touches move one step in (two spaces), up
    /// to `MarkdownBlocks.maxListLevel`. `nil` when the first line is not a list item.
    public static func indent(in text: String, selection: Range<Int>) -> Change? {
        shiftItems(in: Source(text), selection: selection, inward: true)
    }

    public static func indent(in document: MarkdownDocument, selection: Range<Int>) -> Change? {
        shiftItems(in: Source(document), selection: selection, inward: true)
    }

    /// Shift-Tab in a list item: one step out.
    public static func outdent(in text: String, selection: Range<Int>) -> Change? {
        shiftItems(in: Source(text), selection: selection, inward: false)
    }

    public static func outdent(in document: MarkdownDocument, selection: Range<Int>) -> Change? {
        shiftItems(in: Source(document), selection: selection, inward: false)
    }

    /// Edit → Checklist Item (A6): each line with text becomes an open checklist item ("- [ ] ",
    /// a list item gets a box); when all of them are checklist items already, the boxes go
    /// (with a "-" mark too; a number stays).
    public static func toggleChecklist(in text: String, selection: Range<Int>) -> Change {
        toggleChecklist(in: Source(text), selection: selection)
    }

    public static func toggleChecklist(in document: MarkdownDocument, selection: Range<Int>) -> Change {
        toggleChecklist(in: Source(document), selection: selection)
    }

    private static func toggleChecklist(in source: Source, selection: Range<Int>) -> Change {
        let units = source.units
        let lines = lineRanges(units, touching: selection)
        let filled = lines.filter { !units[$0].allSatisfy(isSpace) }
        let prefixes = filled.map { listPrefix(source, lineAt: $0.lowerBound) }
        let removing = !filled.isEmpty && prefixes.allSatisfy { $0?.box != nil }
        var pieces: [(Range<Int>, String)] = []
        if filled.isEmpty, let line = lines.first {
            // An empty line: it becomes an empty item to write in.
            let start = afterSpaces(units, line.lowerBound, line.upperBound)
            pieces.append((start..<start, "- [ ] "))
        }
        for (line, prefix) in zip(filled, prefixes) {
            if removing, let prefix, let box = prefix.box {
                let boxEnd = afterSpaces(units, box + 3, line.upperBound)
                if prefix.number == nil {
                    pieces.append((line.lowerBound + prefix.indent.utf16.count..<boxEnd, ""))
                } else {
                    pieces.append((box..<boxEnd, ""))
                }
            } else if !removing {
                if let prefix {
                    if prefix.box == nil { pieces.append((prefix.contentStart..<prefix.contentStart, "[ ] ")) }
                } else {
                    let start = afterSpaces(units, line.lowerBound, line.upperBound)
                    pieces.append((start..<start, "- [ ] "))
                }
            }
        }
        return apply(pieces, to: units, selection: selection)
    }

    private static func shiftItems(in source: Source, selection: Range<Int>, inward: Bool) -> Change? {
        let units = source.units
        let lines = lineRanges(units, touching: selection)
        guard let first = lines.first, listPrefix(source, lineAt: first.lowerBound) != nil else { return nil }
        var pieces: [(Range<Int>, String)] = []
        for line in lines {
            guard let prefix = listPrefix(source, lineAt: line.lowerBound) else { continue }
            let width = prefix.indent.reduce(0) { $0 + ($1 == "\t" ? 2 : 1) }
            if inward {
                if width / 2 < MarkdownBlocks.maxListLevel { pieces.append((line.lowerBound..<line.lowerBound, "  ")) }
            } else if prefix.indent.hasPrefix("\t") {
                pieces.append((line.lowerBound..<line.lowerBound + 1, ""))
            } else {
                let spaces = min(2, prefix.indent.prefix { $0 == " " }.count)
                if spaces > 0 { pieces.append((line.lowerBound..<line.lowerBound + spaces, "")) }
            }
        }
        return apply(pieces, to: units, selection: selection)
    }

    /// One change made of several pieces (in order, not overlapping). With nothing to change,
    /// an empty change at the cursor: the key was handled. The selection follows the text: a
    /// cursor stays in its place in the line, a selection grows over the changed lines.
    private static func apply(_ pieces: [(Range<Int>, String)], to units: [UInt16], selection: Range<Int>) -> Change {
        guard let firstPiece = pieces.first, let lastPiece = pieces.last else {
            return Change(range: selection.lowerBound..<selection.lowerBound, replacement: "", selection: selection)
        }
        let range = firstPiece.0.lowerBound..<lastPiece.0.upperBound
        var replacement = ""
        var cursor = range.lowerBound
        /// Where `offset` lands; text inserted right at it goes after it when `before` is set.
        func shifted(_ offset: Int, before: Bool = false) -> Int {
            var delta = 0
            for (piece, text) in pieces where piece.lowerBound < offset || (!before && piece.isEmpty && piece.lowerBound == offset) {
                delta += text.utf16.count - (min(piece.upperBound, offset) - piece.lowerBound)
            }
            return offset + delta
        }
        for (piece, text) in pieces {
            replacement += String(decoding: units[cursor..<piece.lowerBound], as: UTF16.self) + text
            cursor = piece.upperBound
        }
        let newSelection: Range<Int>
        if selection.isEmpty {
            let offset = shifted(selection.lowerBound)
            newSelection = offset..<offset
        } else {
            newSelection = shifted(selection.lowerBound, before: true)..<shifted(selection.upperBound)
        }
        return Change(range: range, replacement: replacement, selection: newSelection)
    }

    /// The list item that starts the line around `offset`, read the way the styler reads it (so
    /// lines inside a code block are no items).
    static func listPrefix(_ source: Source, lineAt offset: Int) -> ListPrefix? {
        let units = source.units
        let line = lineRange(units, at: offset)
        var index = line.lowerBound
        while index < line.upperBound, isSpace(units[index]) { index += 1 }
        let indent = String(decoding: units[line.lowerBound..<index], as: UTF16.self)
        let markStart = index
        var number: Int?
        if index < line.upperBound, [0x2D, 0x2A, 0x2B].contains(units[index]) {
            index += 1
        } else {
            while index < line.upperBound, (0x30...0x39).contains(units[index]), index - markStart < 9 { index += 1 }
            guard index > markStart, index < line.upperBound, units[index] == 0x2E || units[index] == 0x29 else { return nil }
            number = Int(String(decoding: units[markStart..<index], as: UTF16.self))
            index += 1
        }
        let markEnd = index
        guard index < line.upperBound, isSpace(units[index]) else { return nil }
        // Confirm with the styler: a code block or a rule ("- - -") is no list.
        let lineText = String(decoding: units[line], as: UTF16.self)
        let local = MarkdownStyler.analysis(of: lineText).marks
        let localMark = markStart - line.lowerBound
        guard local.contains(where: { ($0.kind == .bullet || $0.kind == .number) && $0.range.lowerBound == localMark }),
              !source.isInCodeBlock(line)
        else { return nil }
        index = afterSpaces(units, index, line.upperBound)
        var box: Int?
        if index + 3 <= line.upperBound, units[index] == 0x5B, units[index + 2] == 0x5D,
           [0x20, 0x78, 0x58].contains(units[index + 1]), index + 3 == line.upperBound || isSpace(units[index + 3]) {
            box = index
            index = afterSpaces(units, index + 3, line.upperBound)
        }
        return ListPrefix(
            line: line,
            indent: indent,
            mark: String(decoding: units[markStart..<markEnd], as: UTF16.self),
            number: number,
            box: box,
            contentStart: index
        )
    }

    /// The text an edit works on: its units, and how to tell that a line is in a code block. The
    /// editor's document knows where its fences are (plan 019); a plain text is read up to the line.
    struct Source {
        let units: [UInt16]
        let isInCodeBlock: (Range<Int>) -> Bool

        init(_ text: String) {
            let units = Array(text.utf16)
            self.units = units
            isInCodeBlock = { MarkdownEdit.isInsideCodeBlock(units, line: $0) }
        }

        init(_ document: MarkdownDocument) {
            units = document.units
            isInCodeBlock = { document.isInCodeBlock(lineStartingAt: $0.lowerBound) }
        }
    }

    /// Whether `line` is between the fences of a code block.
    fileprivate static func isInsideCodeBlock(_ units: [UInt16], line: Range<Int>) -> Bool {
        var inside = false
        var start = 0
        while start < line.lowerBound {
            let current = lineRange(units, at: start)
            var index = current.lowerBound
            while index < current.upperBound, isSpace(units[index]) { index += 1 }
            var ticks = 0
            while index + ticks < current.upperBound, units[index + ticks] == 0x60 { ticks += 1 }
            if ticks >= 3 { inside.toggle() }
            var next = current.upperBound
            while next < units.count, units[next] != 0x0A { next += 1 }
            start = next + 1
        }
        return inside
    }

    private static func lineRange(_ units: [UInt16], at offset: Int) -> Range<Int> {
        let offset = min(max(offset, 0), units.count)
        var start = offset
        while start > 0, units[start - 1] != 0x0A { start -= 1 }
        var end = offset
        while end < units.count, units[end] != 0x0A { end += 1 }
        if end > start, units[end - 1] == 0x0D { end -= 1 }
        return start..<end
    }

    private static func lineRanges(_ units: [UInt16], touching selection: Range<Int>) -> [Range<Int>] {
        var lines = [lineRange(units, at: selection.lowerBound)]
        let last = selection.isEmpty ? selection.lowerBound : max(selection.upperBound - 1, selection.lowerBound)
        while let current = lines.last, current.upperBound < last {
            var next = current.upperBound
            while next < units.count, units[next] != 0x0A { next += 1 }
            guard next < units.count else { break }
            lines.append(lineRange(units, at: next + 1))
        }
        return lines
    }

    private static func afterSpaces(_ units: [UInt16], _ index: Int, _ end: Int) -> Int {
        var index = index
        while index < end, isSpace(units[index]) { index += 1 }
        return index
    }

    private static func isNewline(_ unit: UInt16) -> Bool {
        unit == 0x0A || unit == 0x0D
    }

    private static func isEmphasisMark(_ unit: UInt16) -> Bool {
        unit == 0x2A || unit == 0x5F || unit == 0x7E // "*", "_", "~"
    }

    private static func isSpace(_ unit: UInt16) -> Bool {
        unit == 0x20 || unit == 0x09
    }
}
