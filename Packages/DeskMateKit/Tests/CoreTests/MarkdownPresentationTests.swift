import Foundation
import Testing
@testable import Core

/// Which lines are open and what the closed ones hide (plan 013, step 3).
@Suite struct MarkdownPresentationTests {
    func text(_ source: String, _ range: Range<Int>) -> String {
        String(decoding: Array(source.utf16)[range], as: UTF16.self)
    }

    /// The hidden pieces of `source` with every line closed.
    func hidden(_ source: String, open: Range<Int>? = nil) -> [String] {
        MarkdownDocument(source).presentation(open: open).hidden.map { text(source, $0) }
    }

    // MARK: - Open lines

    @Test func cursorOpensItsLine() {
        let document = MarkdownDocument("bir\niki\nüç")
        #expect(document.openLines(for: 5..<5) == 4..<7)
        #expect(document.openLines(for: 4..<4) == 4..<7, "at the start of the line")
        #expect(document.openLines(for: 7..<7) == 4..<7, "at the end of the line")
        #expect(document.openLines(for: 0..<0) == 0..<3)
        #expect(document.openLines(for: 10..<10) == 8..<10)
    }

    @Test func selectionOpensEveryLineItTouches() {
        let document = MarkdownDocument("bir\niki\nüç")
        #expect(document.openLines(for: 1..<5) == 0..<7)
        #expect(document.openLines(for: 0..<4) == 0..<3, "ending right after a line break keeps the next line closed")
        #expect(document.openLines(for: 0..<10) == 0..<10)
    }

    @Test func emptyTextAndWindowsLineBreaks() {
        #expect(MarkdownDocument("").openLines(for: 0..<0) == 0..<0)
        #expect(MarkdownDocument("").presentation(open: nil) == MarkdownPresentation())
        let document = MarkdownDocument("# a\r\n# b")
        #expect(document.lineRange(containing: 1) == 0..<3)
        #expect(document.presentation(open: nil).hidden.count == 2)
    }

    @Test func openLineHidesNothing() {
        let source = "# Plan\n**qalın** mətn"
        #expect(hidden(source, open: 0..<6) == ["**", "**"])
        #expect(hidden(source, open: 7..<20) == ["# "])
        #expect(hidden(source, open: 0..<20).isEmpty)
        #expect(hidden(source) == ["# ", "**", "**"], "nothing open: everything is hidden")
    }

    // MARK: - What a closed line hides

    @Test func inlineMarksAreHidden() {
        #expect(hidden("**qalın** _kursiv_ `kod` ~~köhnə~~") == ["**", "**", "_", "_", "`", "`", "~~", "~~"])
        #expect(hidden("Bax [cədvəl](https://example.com) indi") == ["[", "](https://example.com)"])
    }

    @Test func headingAndQuoteHideTheirMarkAndTheBlanksAfter() {
        #expect(hidden("##   Başlıq") == ["##   "])
        let quote = MarkdownDocument("> Lift\n> işləyir").presentation(open: nil)
        #expect(quote.hidden.map { text("> Lift\n> işləyir", $0) } == ["> ", "> "])
        #expect(quote.quotes == [0..<6, 7..<16])
    }

    @Test func bulletsBecomeDots() {
        let source = "- alma\n  * armud\n3. heyva"
        let presentation = MarkdownDocument(source).presentation(open: nil)
        #expect(presentation.bullets.map { text(source, $0) } == ["-", "*"])
        #expect(presentation.hidden.isEmpty, "the blank after a dot stays; numbers stay as written")
    }

    @Test func checkboxesStandForTheirListMark() {
        let source = "- [ ] açarlar\n1. [x] müqavilə"
        let presentation = MarkdownDocument(source).presentation(open: nil)
        #expect(presentation.hidden.map { text(source, $0) } == ["- "])
        #expect(presentation.bullets.isEmpty)
        #expect(presentation.checkboxes.map { text(source, $0.range) } == ["[ ]", "[x]"])
        #expect(presentation.checkboxes.map(\.isChecked) == [false, true])
        #expect(presentation.checkboxes.map { text(source, $0.content) } == ["açarlar", "müqavilə"])
    }

    @Test func ruleIsHiddenAndDrawn() {
        let presentation = MarkdownDocument("üst\n---\nalt").presentation(open: nil)
        #expect(presentation.hidden == [4..<7])
        #expect(presentation.rules == [4..<7])
    }

    // MARK: - What stays

    @Test func linesOfMarksAloneStay() {
        #expect(hidden("#").isEmpty)
        #expect(hidden("- ").isEmpty)
        #expect(hidden("- [ ] ").isEmpty)
        #expect(MarkdownDocument("- [ ] ").presentation(open: nil).checkboxes.isEmpty)
        #expect(hidden("> ").isEmpty)
        #expect(hidden("1. ").isEmpty)
    }

    @Test func codeBlocksAndEscapesStay() {
        #expect(hidden("```\n**kod**\n# deyil\n```").isEmpty)
        #expect(hidden("\\*ulduz\\*").isEmpty)
        #expect(hidden("**bağlanmayıb").isEmpty)
    }

    // MARK: - Links and regions

    @Test func linksAreListedOnOpenLinesToo() {
        let source = "[a](https://example.com/a)\nhttps://example.com/b"
        let document = MarkdownDocument(source)
        #expect(document.presentation(open: 0..<26).links.map(\.target) == ["https://example.com/a", "https://example.com/b"])
    }

    @Test func regionLimitsTheLinesLookedAt() {
        let source = "# a\n**b**\n# c"
        let document = MarkdownDocument(source)
        let middle = document.presentation(open: nil, region: 5..<6)
        #expect(middle.hidden.map { text(source, $0) } == ["**", "**"])
        let all = document.presentation(open: nil)
        #expect(all.hidden.count == 4)
        let last = document.presentation(open: nil, region: 13..<13)
        #expect(last.hidden.map { text(source, $0) } == ["# "])
    }

    @Test func azerbaijaniLettersAndEmojiKeepTheirOffsets() {
        let source = "🙂 **ə** [ş](https://example.com)"
        #expect(hidden(source) == ["**", "**", "[", "](https://example.com)"])
    }

    // MARK: - Reading text (an agent's answer)

    func reading(_ source: String) -> String {
        MarkdownDocument(source).readingPieces().map(\.text).joined()
    }

    @Test func readingTextHasNoMarks() {
        #expect(reading("# Plan\n**Vacib:** _bu gün_ `kod` ~~köhnə~~") == "Plan\nVacib: bu gün kod köhnə")
        #expect(reading("- alma\n- [ ] armud\n- [x] heyva\n3. gilas") == "• alma\n☐ armud\n☑ heyva\n3. gilas")
        #expect(reading("> sitat\n---\nson") == "sitat\n\nson")
        #expect(reading("Bax [cədvəl](https://example.com) və https://example.com/b") == "Bax cədvəl və https://example.com/b")
    }

    @Test func readingKeepsUnfinishedMarks() {
        // An answer still arriving: a mark that is not closed yet stays as it is.
        #expect(reading("**yarım") == "**yarım")
        #expect(reading("```\n**kod**") == "```\n**kod**")
    }

    @Test func readingPiecesPointAtTheirSource() {
        let source = "- [x] **ə**"
        let pieces = MarkdownDocument(source).readingPieces()
        #expect(pieces.map(\.text) == ["☑", " ", "ə"])
        #expect(pieces.map { text(source, $0.source) } == ["[x]", " ", "ə"])
    }
}
