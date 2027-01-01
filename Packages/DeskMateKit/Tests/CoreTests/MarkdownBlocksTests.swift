import Foundation
import Testing
@testable import Core

/// Markdown as it is put on paper (plan 006, step 4).
@Suite struct MarkdownBlocksTests {
    private func blocks(_ text: String) -> [MarkdownBlock] {
        MarkdownBlocks.blocks(in: text)
    }

    private func plain(_ text: String) -> [MarkdownRun] { [MarkdownRun(text)] }

    @Test func emptyTextHasNoBlocks() {
        #expect(blocks("").isEmpty)
        #expect(blocks("  \n\n\t\n").isEmpty)
    }

    @Test func linesWithoutAnEmptyLineBetweenAreOneParagraph() {
        #expect(blocks("First line\nSecond line\n\nNext paragraph") == [
            .paragraph(plain("First line\nSecond line")),
            .paragraph(plain("Next paragraph")),
        ])
    }

    @Test func headingsLoseTheirMarksAndKeepTheirLevel() {
        #expect(blocks("# One\n## Two\n### Three\n##### Deep") == [
            .heading(level: 1, runs: plain("One")),
            .heading(level: 2, runs: plain("Two")),
            .heading(level: 3, runs: plain("Three")),
            .heading(level: 3, runs: plain("Deep")),
        ])
        // No space after the mark: ordinary text. A mark alone: nothing to show.
        #expect(blocks("#tag\n# ") == [.paragraph(plain("#tag"))])
    }

    @Test func listsGetBulletsNumbersAndCheckboxes() {
        #expect(blocks("- one\n* two\n+ three\n1. first\n2) second\n- [ ] open\n- [x] done") == [
            .listItem(marker: "•", level: 0, runs: plain("one")),
            .listItem(marker: "•", level: 0, runs: plain("two")),
            .listItem(marker: "•", level: 0, runs: plain("three")),
            .listItem(marker: "1.", level: 0, runs: plain("first")),
            .listItem(marker: "2.", level: 0, runs: plain("second")),
            .listItem(marker: "☐", level: 0, runs: plain("open")),
            .listItem(marker: "☑", level: 0, runs: plain("done")),
        ])
    }

    @Test func indentedItemsAreDeeper() {
        #expect(blocks("- top\n  - inner\n\t- tabbed\n            - very deep") == [
            .listItem(marker: "•", level: 0, runs: plain("top")),
            .listItem(marker: "•", level: 1, runs: plain("inner")),
            .listItem(marker: "•", level: 1, runs: plain("tabbed")),
            .listItem(marker: "•", level: MarkdownBlocks.maxListLevel, runs: plain("very deep")),
        ])
    }

    @Test func aDashWithoutASpaceIsText() {
        #expect(blocks("-5 dərəcə\n1.5 saat") == [.paragraph(plain("-5 dərəcə\n1.5 saat"))])
    }

    @Test func quotesCollectTheirLines() {
        #expect(blocks("> first\n> second\n\n> - item") == [
            .quote(plain("first\nsecond")),
            .quote(plain("• item")),
        ])
    }

    @Test func codeBlocksKeepTheirLinesAsWritten() {
        #expect(blocks("Before\n```swift\nlet a = **1**\n  indented\n```\nAfter") == [
            .paragraph(plain("Before")),
            .code("let a = **1**\n  indented"),
            .paragraph(plain("After")),
        ])
        // A block that is never closed runs to the end, as in the editor.
        #expect(blocks("```\nopen") == [.code("open")])
    }

    @Test func rules() {
        #expect(blocks("above\n---\n***\n___\nbelow") == [
            .paragraph(plain("above")), .rule, .rule, .rule, .paragraph(plain("below")),
        ])
    }

    @Test func boldItalicAndCodeBecomeRuns() {
        #expect(blocks("Plain **bold** and _italic_ and *also* and `code`.") == [
            .paragraph([
                MarkdownRun("Plain "),
                MarkdownRun("bold", isBold: true),
                MarkdownRun(" and "),
                MarkdownRun("italic", isItalic: true),
                MarkdownRun(" and "),
                MarkdownRun("also", isItalic: true),
                MarkdownRun(" and "),
                MarkdownRun("code", isCode: true),
                MarkdownRun("."),
            ]),
        ])
    }

    @Test func nestedStyles() {
        #expect(blocks("**bold _both_ bold** ***all***") == [
            .paragraph([
                MarkdownRun("bold ", isBold: true),
                MarkdownRun("both", isBold: true, isItalic: true),
                MarkdownRun(" bold", isBold: true),
                MarkdownRun(" "),
                MarkdownRun("all", isBold: true, isItalic: true),
            ]),
        ])
        #expect(blocks("## A **strong** heading") == [
            .heading(level: 2, runs: [MarkdownRun("A "), MarkdownRun("strong", isBold: true), MarkdownRun(" heading")]),
        ])
    }

    @Test func linksAreWrittenWithTheirAddress() {
        // The text and the address written after it open the address (plan 018).
        #expect(blocks("See [the page](https://example.com/a) now.") == [
            .paragraph([
                MarkdownRun("See "), MarkdownRun("the page (https://example.com/a)", link: "https://example.com/a"), MarkdownRun(" now."),
            ]),
        ])
        // An address that may not be opened is written, not linked (D-131).
        #expect(blocks("[**bold** link](x.md)") == [
            .paragraph([MarkdownRun("bold", isBold: true), MarkdownRun(" link (x.md)")]),
        ])
        #expect(blocks("Yaz: [mənə](mailto:a@example.com), bax https://example.com.") == [
            .paragraph([
                MarkdownRun("Yaz: "), MarkdownRun("mənə (mailto:a@example.com)", link: "mailto:a@example.com"),
                MarkdownRun(", bax "), MarkdownRun("https://example.com", link: "https://example.com"), MarkdownRun("."),
            ]),
        ])
    }

    /// Plan 018: a line that is only an image or only a web address is its own block.
    @Test func imagesAndAddressesAloneOnALine() {
        let id = UUID()
        #expect(blocks("Mətn\n![Sxem 1.png](deskmate:\(id.uuidString))\nDavamı") == [
            .paragraph(plain("Mətn")), .image(name: "Sxem 1.png", id: id), .paragraph(plain("Davamı")),
        ])
        #expect(blocks("https://example.com/a") == [.webAddress(text: nil, address: "https://example.com/a")])
        #expect(blocks("  [Məqalə **1**](https://example.com/a)  ") == [.webAddress(text: "Məqalə 1", address: "https://example.com/a")])
        // The address is not repeated when it is the text.
        #expect(blocks("[https://example.com](https://example.com)") == [.webAddress(text: nil, address: "https://example.com")])
        // In a list, a quote or a code block it stays text.
        #expect(blocks("- https://example.com") == [
            .listItem(marker: "•", level: 0, runs: [MarkdownRun("https://example.com", link: "https://example.com")]),
        ])
        #expect(blocks("```\nhttps://example.com\n```") == [.code("https://example.com")])
    }

    /// Inside a line an image or a file is its name: nothing of the app's own address is shown.
    @Test func attachmentsInsideALineAreTheirNames() {
        let id = UUID().uuidString
        #expect(blocks("Bax ![a.png](deskmate:\(id)) və [Plan.pdf](deskmate:\(id)).") == [.paragraph(plain("Bax a.png və Plan.pdf."))])
        #expect(blocks("[Plan.pdf](deskmate:\(id))") == [.paragraph(plain("Plan.pdf"))])
    }

    @Test func plainTextHasNoMarks() {
        let id = UUID().uuidString
        let text = """
            ## Fəsil

            Mətn **qalın** və [link](https://example.com/a).
            ikinci sətir

            > Sitat
            > davamı

            - bənd
              - iç bənd
            - [ ] açıq
            - [x] bitmiş
            1. bir

            ---

            ```
            let a = 1
            ```
            ![Sxem.png](deskmate:\(id))
            [Məqalə](https://example.com/b)
            """
        #expect(MarkdownBlocks.plainText(in: text) == """
            Fəsil

            Mətn qalın və link (https://example.com/a).
            ikinci sətir

                Sitat
                davamı

            • bənd
              • iç bənd
            ☐ açıq
            ☑ bitmiş
            1. bir

            ———

            let a = 1

            Sxem.png

            Məqalə
            https://example.com/b
            """)
        #expect(MarkdownBlocks.plainText(in: " \n") == "")
    }

    @Test func unclosedMarksStayAsText() {
        #expect(blocks("2 * 3 ** 4 and `open and [text](") == [.paragraph(plain("2 * 3 ** 4 and `open and [text]("))])
        #expect(blocks("file_name_v2") == [.paragraph(plain("file_name_v2"))])
    }

    @Test func escapedMarksLoseTheBackslash() {
        #expect(blocks(#"\*not italic\* and C:\temp and `a\*b`"#) == [
            .paragraph([MarkdownRun(#"*not italic* and C:\temp and "#), MarkdownRun(#"a\*b"#, isCode: true)]),
        ])
    }

    @Test func azerbaijaniLettersAndEmojiKeepTheirPlaces() {
        #expect(blocks("Şöbə üçün **əməliyyat** 🎯 _ığİ_ 👍🏽 son") == [
            .paragraph([
                MarkdownRun("Şöbə üçün "),
                MarkdownRun("əməliyyat", isBold: true),
                MarkdownRun(" 🎯 "),
                MarkdownRun("ığİ", isItalic: true),
                MarkdownRun(" 👍🏽 son"),
            ]),
        ])
    }

    @Test func windowsLineBreaks() {
        #expect(blocks("# Title\r\n- item\r\ntext") == [
            .heading(level: 1, runs: plain("Title")),
            .listItem(marker: "•", level: 0, runs: plain("item")),
            .paragraph(plain("text")),
        ])
    }

    @Test func aWholeNote() {
        let text = """
            ## Məqsəd

            Rübün **əsas göstəricilərini** toplamaq.

            - Gəlir cədvəli
            - Xərc cədvəli

            > Büdcə hələ təsdiqlənməyib.

            1. Layihəni yaz
            """
        #expect(blocks(text) == [
            .heading(level: 2, runs: plain("Məqsəd")),
            .paragraph([MarkdownRun("Rübün "), MarkdownRun("əsas göstəricilərini", isBold: true), MarkdownRun(" toplamaq.")]),
            .listItem(marker: "•", level: 0, runs: plain("Gəlir cədvəli")),
            .listItem(marker: "•", level: 0, runs: plain("Xərc cədvəli")),
            .quote(plain("Büdcə hələ təsdiqlənməyib.")),
            .listItem(marker: "1.", level: 0, runs: plain("Layihəni yaz")),
        ])
    }

    @Test func tenThousandCharactersAreQuick() {
        let line = "Sətir **qalın** və _kursiv_ mətn, `kod` və [link](https://example.com) ilə.\n- bənd ığİ əöü\n\n"
        let text = String(repeating: line, count: 10_000 / line.count + 1)
        #expect(text.count >= 10_000)
        _ = MarkdownBlocks.blocks(in: text) // warm-up
        let clock = ContinuousClock()
        let elapsed = clock.measure { _ = MarkdownBlocks.blocks(in: text) }
        #expect(elapsed < .milliseconds(20), "took \(elapsed)")
    }
}
