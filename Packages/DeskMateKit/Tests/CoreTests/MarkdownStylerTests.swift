import Foundation
import Testing
@testable import Core

/// What the live Markdown styling finds in a text (plan 005, step 7).
@Suite struct MarkdownStylerTests {
    /// The styled pieces of `text` as (text, style), so tests read like the note itself.
    func pieces(_ text: String) -> [Piece] {
        let units = Array(text.utf16)
        return MarkdownStyler.spans(in: text).map { span in
            Piece(String(decoding: units[span.range], as: UTF16.self), span.style)
        }
    }

    struct Piece: Hashable, CustomStringConvertible {
        let text: String
        let style: MarkdownStyle
        init(_ text: String, _ style: MarkdownStyle) {
            self.text = text
            self.style = style
        }
        var description: String { "\(style)(\(text))" }
    }

    func styled(_ text: String, _ style: MarkdownStyle) -> [String] {
        pieces(text).filter { $0.style == style }.map(\.text)
    }

    @Test func plainTextHasNoSpans() {
        #expect(MarkdownStyler.spans(in: "").isEmpty)
        #expect(MarkdownStyler.spans(in: "Sadə mətn, heç bir işarə yoxdur.\nİkinci sətir").isEmpty)
    }

    // MARK: - Headings

    @Test func headingsOfThreeLevels() {
        #expect(pieces("# Görüş qeydləri") == [Piece("#", .marker), Piece("Görüş qeydləri", .heading(1))])
        #expect(pieces("## Qərarlar") == [Piece("##", .marker), Piece("Qərarlar", .heading(2))])
        #expect(pieces("### Əlavə") == [Piece("###", .marker), Piece("Əlavə", .heading(3))])
        #expect(styled("##### Dərin", .heading(3)) == ["Dərin"], "deeper levels are drawn like level 3")
    }

    @Test func headingNeedsASpaceAndTheLineStart() {
        #expect(MarkdownStyler.spans(in: "#teq").isEmpty)
        #expect(MarkdownStyler.spans(in: "#").isEmpty)
        #expect(MarkdownStyler.spans(in: "mətn # başlıq deyil").isEmpty)
        #expect(MarkdownStyler.spans(in: "####### yeddi").isEmpty)
        #expect(styled("  ## Girintili", .heading(2)) == ["Girintili"])
    }

    @Test func headingOnlyCoversItsLine() {
        let found = pieces("mətn\n# Başlıq\nyenə mətn")
        #expect(found == [Piece("#", .marker), Piece("Başlıq", .heading(1))])
    }

    @Test func emphasisInsideAHeading() {
        let found = pieces("# Plan **vacib**")
        #expect(found.contains(Piece("Plan **vacib**", .heading(1))))
        #expect(found.contains(Piece("vacib", .bold)))
    }

    // MARK: - Emphasis

    @Test func boldAndItalic() {
        #expect(pieces("Büdcə **razılaşdı** bu gün") == [
            Piece("**", .marker), Piece("razılaşdı", .bold), Piece("**", .marker),
        ])
        #expect(pieces("_cümə_ günü") == [Piece("_", .marker), Piece("cümə", .italic), Piece("_", .marker)])
        #expect(styled("*ulduzla kursiv*", .italic) == ["ulduzla kursiv"])
        #expect(styled("__alt xətlə qalın__", .bold) == ["alt xətlə qalın"])
    }

    @Test func boldItalicTogether() {
        let found = pieces("***çox vacib***")
        #expect(found.contains(Piece("çox vacib", .bold)))
        #expect(found.contains(Piece("çox vacib", .italic)))
        #expect(found.filter { $0.style == .marker }.map(\.text) == ["***", "***"])
    }

    @Test func italicInsideBold() {
        let found = pieces("**qalın _və kursiv_ mətn**")
        #expect(found.contains(Piece("qalın _və kursiv_ mətn", .bold)))
        #expect(found.contains(Piece("və kursiv", .italic)))
    }

    @Test func severalOnOneLine() {
        #expect(styled("**a** və **b**, sonra *c*", .bold) == ["a", "b"])
        #expect(styled("**a** və **b**, sonra *c*", .italic) == ["c"])
    }

    @Test(arguments: [
        "**bağlanmayıb", "bağlanmayıb**", "*", "**", "*** mətn", "a * b * c", "2 * 3 = 6",
        "** boşluqla başlayır**", "_", "__", "ulduz* tək", "\\*qaçırılmış\\*",
    ])
    func unclosedOrLooseMarksStyleNothing(_ text: String) {
        #expect(MarkdownStyler.spans(in: text).isEmpty, "\(pieces(text))")
    }

    @Test func underscoresInsideWordsArePlain() {
        #expect(MarkdownStyler.spans(in: "fayl_adı_belə və snake_case").isEmpty)
        #expect(styled("bu _kursiv_dir", .italic).isEmpty)
        #expect(styled("(_mötərizədə_)", .italic) == ["mötərizədə"])
    }

    @Test func emphasisDoesNotCrossLines() {
        #expect(MarkdownStyler.spans(in: "**birinci\nikinci**").isEmpty)
    }

    // MARK: - Code

    @Test func inlineCodeIsNotStyledInside() {
        #expect(pieces("cədvəl `v2 **yox**` adlanır") == [
            Piece("`", .marker), Piece("v2 **yox**", .code), Piece("`", .marker),
        ])
        #expect(MarkdownStyler.spans(in: "tək ` işarə").isEmpty)
        #expect(MarkdownStyler.spans(in: "boş `` cüt").isEmpty)
    }

    @Test func fencedCodeBlock() {
        let found = pieces("əvvəl\n```\n# başlıq deyil\n**qalın deyil**\n```\nsonra **qalın**")
        #expect(found.filter { $0.style == .code }.map(\.text) == ["# başlıq deyil", "**qalın deyil**"])
        #expect(found.filter { $0.style == .marker }.map(\.text) == ["```", "```", "**", "**"])
        #expect(found.filter { $0.style == .bold }.map(\.text) == ["qalın"])
        #expect(!found.contains { if case .heading = $0.style { true } else { false } })
    }

    @Test func unclosedFenceRunsToTheEnd() {
        #expect(styled("```swift\nlet a = 1\nlet b = 2", .code) == ["let a = 1", "let b = 2"])
    }

    // MARK: - Lists, quotes, rules, links

    @Test func listMarksAreMarkers() {
        #expect(pieces("- birinci\n* ikinci\n+ üçüncü") == [
            Piece("-", .marker), Piece("*", .marker), Piece("+", .marker),
        ])
        #expect(pieces("1. Əvvəl\n12) Sonra") == [Piece("1.", .marker), Piece("12)", .marker)])
        #expect(styled("  - girintili **qalın**", .bold) == ["qalın"])
    }

    @Test func aListMarkNeedsASpace() {
        #expect(MarkdownStyler.spans(in: "-yox\n1.yox\n2024. il").map(\.style) == [.marker], "only \"2024.\" is a list mark")
        #expect(MarkdownStyler.spans(in: "-5 dərəcə").isEmpty)
    }

    @Test func checkboxesAreMarkers() {
        #expect(pieces("- [ ] Şablonu yenilə\n- [x] Hazırdır") == [
            Piece("-", .marker), Piece("[ ]", .marker), Piece("-", .marker), Piece("[x]", .marker),
        ])
    }

    @Test func starListItemWithEmphasis() {
        let found = pieces("* bənd *kursiv* mətn")
        #expect(found == [Piece("*", .marker), Piece("*", .marker), Piece("kursiv", .italic), Piece("*", .marker)])
    }

    @Test func quotesAndRules() {
        #expect(pieces("> Növbəti görüş: **gələn** həftə") == [
            Piece(">", .marker), Piece("**", .marker), Piece("gələn", .bold), Piece("**", .marker),
        ])
        #expect(pieces("> - sitatda siyahı") == [Piece(">", .marker), Piece("-", .marker)])
        #expect(pieces("mətn\n---\nmətn") == [Piece("---", .marker)])
        #expect(pieces("***") == [Piece("***", .marker)])
    }

    @Test func links() {
        #expect(pieces("Ətraflı: [layihə səhifəsi](https://example.com/layihe) burada") == [
            Piece("[", .marker), Piece("layihə səhifəsi", .link), Piece("](https://example.com/layihe)", .marker),
        ])
        #expect(MarkdownStyler.spans(in: "[mötərizə] adi mətn").isEmpty)
        #expect(MarkdownStyler.spans(in: "[bağlanmayıb](https://example.com").isEmpty)
        #expect(MarkdownStyler.spans(in: "massiv[0] və f(x)").isEmpty)
    }

    // MARK: - Offsets

    @Test func rangesCountUTF16LikeNSRange() {
        // "Əə" are one unit each, the emoji two: the bold word starts after them.
        let text = "Əə 🎉 **iş**"
        let bold = MarkdownStyler.spans(in: text).first { $0.style == .bold }
        let expected = (text as NSString).range(of: "iş")
        #expect(bold?.range == expected.location..<(expected.location + expected.length))
        #expect(pieces("🎉 _bayram_ 🎈").contains(Piece("bayram", .italic)))
    }

    @Test func windowsLineBreaks() {
        #expect(pieces("# Başlıq\r\n**qalın**\r\n") == [
            Piece("#", .marker), Piece("Başlıq", .heading(1)),
            Piece("**", .marker), Piece("qalın", .bold), Piece("**", .marker),
        ])
    }

    @Test func aFullNote() {
        let note = """
        # Görüş qeydləri

        Büdcə bölgüsü **razılaşdı**, _cümə_ gününə qədər.

        ## Qərarlar
        - Şablon yenilənir
        - Rəqəmlər `v2` cədvəlindən
        1. Əvvəl yoxlanır

        > Növbəti görüş: gələn həftə

        Ətraflı: [layihə səhifəsi](https://example.com/layihe)
        """
        #expect(styled(note, .heading(1)) == ["Görüş qeydləri"])
        #expect(styled(note, .heading(2)) == ["Qərarlar"])
        #expect(styled(note, .bold) == ["razılaşdı"])
        #expect(styled(note, .italic) == ["cümə"])
        #expect(styled(note, .code) == ["v2"])
        #expect(styled(note, .link) == ["layihə səhifəsi"])
        #expect(styled(note, .marker) == [
            "#", "**", "**", "_", "_", "##", "-", "-", "`", "`", "1.", ">", "[", "](https://example.com/layihe)",
        ])
    }

    // MARK: - Speed

    @Test func tenThousandCharactersAreStyledQuickly() {
        let paragraph = "## Bölmə\nBüdcə **razılaşdı**, _cümə_ gününə qədər `v2` cədvəli [link](https://example.com).\n- bənd *bir*\n"
        let text = String(repeating: paragraph, count: 10_000 / paragraph.count + 1)
        #expect(text.count >= 10_000)
        _ = MarkdownStyler.spans(in: text) // warm up
        let clock = ContinuousClock()
        var count = 0
        let elapsed = clock.measure { count = MarkdownStyler.spans(in: text).count }
        #expect(count > 1000)
        #expect(elapsed < .milliseconds(10), "styling took \(elapsed)")
    }

    @Test func manyLooseMarksStayQuick() {
        let text = String(repeating: "* _ ` [ ", count: 2500)
        let clock = ContinuousClock()
        let elapsed = clock.measure { _ = MarkdownStyler.spans(in: text) }
        #expect(elapsed < .milliseconds(50), "styling took \(elapsed)")
    }
}
