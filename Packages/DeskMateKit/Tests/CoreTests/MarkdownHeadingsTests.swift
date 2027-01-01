import Foundation
import Testing
@testable import Core

/// A note's headings for its table of contents in the palette (plan 019, step 9).
@Suite struct MarkdownHeadingsTests {
    func titles(_ text: String) -> [String] {
        MarkdownHeadings.headings(in: MarkdownDocument(text)).map { "\($0.level) \($0.title)" }
    }

    @Test func headingsAreTheHashLinesWithText() {
        let text = """
            # Uydurma kitab
            Giriş mətni.
            ## Birinci fəsil
            ### **Qalın** başlıq və [link](https://example.com)
            #
            # \u{20}
            #başlıq deyil
            ```
            # kodun içində
            ```
            ###### Altıncı pillə
            ####### yeddi işarə başlıq deyil
            ## _First_ chapter `code` ~~old~~
            """
        #expect(titles(text) == [
            "1 Uydurma kitab", "2 Birinci fəsil", "3 Qalın başlıq və link", "6 Altıncı pillə", "2 First chapter code old",
        ])
    }

    @Test func linesAreWhereTheHeadingsAre() {
        let text = "Giriş\n## Fəsil 1\nmətn\r\n## Fəsil 2\r\nson"
        let headings = MarkdownHeadings.headings(in: MarkdownDocument(text))
        let units = Array(text.utf16)
        #expect(headings.map { String(decoding: units[$0.line], as: UTF16.self) } == ["## Fəsil 1", "## Fəsil 2"])
    }

    @Test func theCurrentHeadingIsTheLastOneBeforeThePlace() {
        let text = "Giriş\n## Fəsil 1\nmətn\n## Fəsil 2\nson"
        let headings = MarkdownHeadings.headings(in: MarkdownDocument(text))
        #expect(MarkdownHeadings.current(in: headings, at: 0) == nil, "before the first heading")
        #expect(MarkdownHeadings.current(in: headings, at: 6) == 0, "at the heading's start")
        #expect(MarkdownHeadings.current(in: headings, at: 20) == 0)
        #expect(MarkdownHeadings.current(in: headings, at: 22) == 1)
        #expect(MarkdownHeadings.current(in: headings, at: 1000) == 1)
        #expect(MarkdownHeadings.current(in: [], at: 5) == nil)
    }

    @Test func theFilterUsesThePalettesRules() {
        let headings = MarkdownHeadings.headings(in: MarkdownDocument("# Rüblük hesabat\n## Əməliyyat planı\n## Budget review\n## İş"))
        func found(_ text: String) -> [String] { MarkdownHeadings.filter(headings, by: text).map(\.title) }
        #expect(found("") == ["Rüblük hesabat", "Əməliyyat planı", "Budget review", "İş"])
        #expect(found("  ") == found(""))
        #expect(found("rubluk") == ["Rüblük hesabat"])
        #expect(found("emel") == ["Əməliyyat planı"])
        #expect(found("plan emeliyyat") == ["Əməliyyat planı"], "all words, in any order")
        #expect(found("view") == [], "words are matched from their start")
        #expect(found("budget") == ["Budget review"])
        #expect(found("is") == ["İş"])
        #expect(found("?!") == [])
    }

    @Test func aBooksHeadingsAreQuick() {
        let book = (1...4000).map { "## Fəsil \($0)\n\nAbzas **qalın** sözlə və [link](https://example.com). " + String(repeating: "söz ", count: 80) }
            .joined(separator: "\n")
        var document = MarkdownDocument("")
        // One reading of the book, measured in the same conditions (other tests may run beside).
        let reading = ContinuousClock().measure { document = MarkdownDocument(book) }
        var headings: [MarkdownHeading] = []
        let elapsed = ContinuousClock().measure { headings = MarkdownHeadings.headings(in: document) }
        #expect(headings.count == 4000)
        // The headings come from what was read: no slower than reading the book again.
        #expect(elapsed < reading * 2, "headings: \(elapsed), reading: \(reading)")
    }
}
