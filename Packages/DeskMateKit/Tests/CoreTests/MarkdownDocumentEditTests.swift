import Foundation
import Testing
@testable import Core

/// A change reads again only the lines it touches (plan 019, step 2): after any series of
/// changes the document is what reading the whole text gives, and the lines it says did not
/// change look exactly as before.
@Suite struct MarkdownDocumentEditTests {
    /// A text with everything the styler reads, a code block and a "\r\n" line among it.
    static let base = """
        # Uydurma kitab

        Birinci abzas, **qalın** və _kursiv_ söz, `kod`, ~~köhnə~~ və [link](https://example.com).
        > Sitat sətri
        > > iç-içə sitat
        - bənd
        - [ ] açıq qutu
        1. [x] bağlı qutu\r
        ```
        # kodun içində başlıq deyil
        - siyahı deyil
        ```
        ---
        ![şəkil](deskmate:00000000-0000-0000-0000-000000000001)
        https://example.com/a_b)
        Son 😀 sətir
        """

    /// Pieces typed or pasted in the tests: marks that open and close things across lines.
    static let pieces = [
        "a", " ", "\n", "\n\n", "```", "```\n", "**", "_", "~~", "`", "[", "](https://x.az)", "> ", "# ", "- [ ] ", "1. ",
        "---", "\r\n", "ə", "😀", "https://example.com ", "![a](deskmate:x)", "\\", "*",
    ]

    /// A seeded generator, so a failing series can be run again.
    struct Generator: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return state
        }
    }

    /// An offset that does not split an emoji's surrogate pair.
    func boundary(_ units: [UInt16], near offset: Int) -> Int {
        var offset = min(max(offset, 0), units.count)
        if offset > 0, offset < units.count, UTF16.isTrailSurrogate(units[offset]) { offset -= 1 }
        return offset
    }

    /// The items of `analysis` that start outside `region` (old offsets), moved to the new text.
    func outside(_ analysis: MarkdownAnalysis, _ region: Range<Int>, delta: Int) -> [String] {
        func moved(_ range: Range<Int>) -> Range<Int> {
            range.lowerBound >= region.upperBound ? (range.lowerBound + delta)..<(range.upperBound + delta) : range
        }
        let keep = { (range: Range<Int>) in range.lowerBound < region.lowerBound || range.lowerBound > region.upperBound }
        return analysis.spans.filter { keep($0.range) }.map { "s\(moved($0.range))\($0.style)" }
            + analysis.marks.filter { keep($0.range) }.map { "m\(moved($0.range))\($0.kind)" }
            + analysis.links.filter { keep($0.range) }.map { "l\(moved($0.range))\($0.target)" }
    }

    @Test(arguments: [1, 2, 3, 4, 5, 6, 7, 8] as [UInt64])
    func changesGiveWhatReadingTheWholeTextGives(seed: UInt64) throws {
        var random = Generator(state: seed)
        var document = MarkdownDocument(Self.base)
        for step in 0..<300 {
            let before = document
            let units = document.units
            let lower = boundary(units, near: Int.random(in: 0...units.count, using: &random))
            let length = Bool.random(using: &random) ? 0 : Int.random(in: 0...12, using: &random)
            let upper = boundary(units, near: lower + length)
            let range = lower..<max(lower, upper)
            let inserted = Int.random(in: 0..<4, using: &random) == 0 ? "" : Self.pieces.randomElement(using: &random)!
            let replacement = Array(inserted.utf16)

            let changed = document.replace(range, with: replacement)

            var expectedUnits = units
            expectedUnits.replaceSubrange(range, with: replacement)
            let whole = MarkdownDocument(units: expectedUnits)
            #expect(document.units == expectedUnits, "seed \(seed), step \(step)")
            #expect(document.analysis == whole.analysis, "seed \(seed), step \(step): \(range) ← \(inserted.debugDescription)")
            #expect(document.presentation(open: nil) == whole.presentation(open: nil), "seed \(seed), step \(step)")
            #expect(document.headingCount == whole.headingCount, "seed \(seed), step \(step)")

            // What is outside the lines said to have changed is as it was, moved by the change.
            let delta = replacement.count - range.count
            #expect(changed.lowerBound == document.lineRange(containing: changed.lowerBound).lowerBound)
            #expect(changed.upperBound == document.length || document.units[changed.upperBound] == 0x0A)
            let oldRegion = changed.lowerBound..<(changed.upperBound - delta)
            let expected = outside(before.analysis, oldRegion, delta: delta)
            let actual = outside(whole.analysis, changed, delta: 0)
            #expect(expected == actual, "seed \(seed), step \(step)")
            if document.analysis != whole.analysis { return }
        }
    }

    @Test func aFenceChangesTheLinesAfterIt() {
        var document = MarkdownDocument("bir\n# başlıq\nson")
        let changed = document.replace(0..<0, with: Array("```\n".utf16))
        #expect(changed == 0..<document.length, "a code block opened: everything after it is read again")
        #expect(!document.analysis.spans.contains { if case .heading = $0.style { true } else { false } })
        let closed = document.replace(document.length..<document.length, with: Array("\n```".utf16))
        #expect(closed.lowerBound == document.lineRange(containing: document.length - 5).lowerBound)
        #expect(document.analysis == MarkdownDocument(document.text).analysis)
    }

    @Test func typingInALineReadsOnlyThatLine() {
        var document = MarkdownDocument("bir\n**iki**\nüç")
        let changed = document.replace(6..<6, with: Array("x".utf16))
        #expect(changed == 4..<12)
        #expect(document.text == "bir\n**xiki**\nüç")
        #expect(document.analysis == MarkdownDocument(document.text).analysis)
    }

    /// Texts for the editor's lookups: lists, boxes, a code block, images and addresses (LF only:
    /// `MarkdownEmbeds.embeds(in:analysis:)` keeps a "\r\n" text as one line).
    static let samples = [
        Self.base.replacingOccurrences(of: "\r", with: ""),
        "- [ ] bir\n  - [x] iki\n```\n- [ ] kod\n```\n3. [ ] üç\n> - [ ] sitatda\n- - -\n* \n",
        "![a](deskmate:00000000-0000-0000-0000-000000000002)\n  https://example.com/b\n[x](https://example.com/c)\n`https://kod.az`\n",
        "",
    ]

    @Test(arguments: samples)
    func theDocumentsEditsAreTheTextsEdits(text: String) {
        let document = MarkdownDocument(text)
        let length = document.length
        for lower in 0...length {
            for upper in [lower, min(lower + 3, length), length] {
                let selection = lower..<upper
                #expect(MarkdownEdit.newline(in: document, selection: selection) == MarkdownEdit.newline(in: text, selection: selection))
                #expect(MarkdownEdit.indent(in: document, selection: selection) == MarkdownEdit.indent(in: text, selection: selection))
                #expect(MarkdownEdit.outdent(in: document, selection: selection) == MarkdownEdit.outdent(in: text, selection: selection))
                #expect(MarkdownEdit.toggleChecklist(in: document, selection: selection) == MarkdownEdit.toggleChecklist(in: text, selection: selection))
                #expect(MarkdownEdit.toggle("**", in: document, selection: selection) == MarkdownEdit.toggle("**", in: text, selection: selection))
            }
            #expect(MarkdownEdit.checkbox(in: document, onLineAt: lower) == MarkdownEdit.checkbox(in: text, onLineAt: lower))
            let box = document.analysis.marks.first { mark in
                if case .checkbox = mark.kind { return mark.range.contains(lower) }
                return false
            }?.range
            #expect(document.checkbox(at: lower) == box)
            #expect(document.link(at: lower) == document.analysis.links.first { $0.range.contains(lower) })
            #expect(
                document.link(at: lower, includingEnd: true)
                    == document.analysis.links.first { $0.range.lowerBound <= lower && lower <= $0.range.upperBound }
            )
        }
    }

    @Test(arguments: samples)
    func embedsOfSomeLinesAreTheWholeTextsEmbeds(text: String) {
        let document = MarkdownDocument(text)
        let all = MarkdownEmbeds.embeds(in: text, analysis: document.analysis)
        #expect(MarkdownEmbeds.embeds(in: document, lines: 0..<(document.length + 1)) == all)
        for lower in 0...document.length {
            for upper in lower...min(lower + 40, document.length) {
                let lines = document.lineRange(containing: lower).lowerBound..<(document.lineRange(containing: upper).upperBound + 1)
                let expected = all.filter { lines.contains($0.lineRange.lowerBound) }
                #expect(MarkdownEmbeds.embeds(in: document, lines: lower..<(upper + 1)) == expected, "\(lower)..<\(upper)")
            }
        }
    }

    @Test func aChangeInABookIsQuick() {
        let paragraph = "Uzun mətnin abzası, **qalın** söz, _kursiv_ və [link](https://example.com). " + String(repeating: "söz ", count: 60)
        let book = (1...4000).map { "## Fəsil \($0)\n\n\(paragraph)\n" }.joined(separator: "\n")
        var document = MarkdownDocument(book)
        // One reading of the whole book, measured in the same conditions (other tests may run beside).
        let whole = ContinuousClock().measure { _ = MarkdownDocument(book) }
        let middle = document.length / 2
        let elapsed = ContinuousClock().measure {
            for index in 0..<50 { document.replace((middle + index)..<(middle + index), with: [0x61]) }
        }
        #expect(document.length == book.utf16.count + 50)
        // Fifty changes take less than a few readings of the whole book, not fifty.
        #expect(elapsed < whole * 5, "50 changes: \(elapsed), one whole reading: \(whole)")
    }
}
