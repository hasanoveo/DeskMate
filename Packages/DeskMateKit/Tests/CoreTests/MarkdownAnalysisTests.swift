import Foundation
import Testing
@testable import Core

/// What the styler tells the live preview (plan 013, step 2): marks by kind, links with their
/// addresses, strikethrough and bare addresses.
@Suite struct MarkdownAnalysisTests {
    func text(_ source: String, _ range: Range<Int>) -> String {
        String(decoding: Array(source.utf16)[range], as: UTF16.self)
    }

    func marks(_ source: String) -> [String] {
        MarkdownStyler.analysis(of: source).marks.map { "\($0.kind):\(text(source, $0.range))" }
    }

    func struck(_ source: String) -> [String] {
        MarkdownStyler.spans(in: source).filter { $0.style == .strikethrough }.map { text(source, $0.range) }
    }

    func links(_ source: String) -> [String] {
        MarkdownStyler.analysis(of: source).links.map { "\(text(source, $0.range))→\($0.target)" }
    }

    // MARK: - Kinds of marks

    @Test func blockMarksHaveTheirKinds() {
        #expect(marks("# Başlıq") == ["heading:#"])
        #expect(marks("- bənd") == ["bullet:-"])
        #expect(marks("* bənd") == ["bullet:*"])
        #expect(marks("12) bənd") == ["number:12)"])
        #expect(marks("- [ ] açıq") == ["bullet:-", "checkbox(isChecked: false):[ ]"])
        #expect(marks("1. [X] bitib") == ["number:1.", "checkbox(isChecked: true):[X]"])
        #expect(marks("> sitat") == ["quote:>"])
        #expect(marks("---") == ["rule:---"])
        #expect(marks("```\nkod\n```") == ["fence:```", "fence:```"])
    }

    @Test func inlineMarksHaveTheirKinds() {
        #expect(marks("**qalın** və _kursiv_") == ["emphasis:**", "emphasis:**", "emphasis:_", "emphasis:_"])
        #expect(marks("`kod`") == ["code:`", "code:`"])
        #expect(marks("[mətn](https://example.com)") == ["linkOpen:[", "linkClose:](https://example.com)"])
    }

    @Test func spansStayAsBefore() {
        // The kinds are extra: the styles the editor and paper read have not changed.
        let source = "# Plan\n- [ ] **ə** [a](https://example.com)"
        let spans = MarkdownStyler.spans(in: source)
        #expect(spans == MarkdownStyler.analysis(of: source).spans)
        #expect(spans.filter { $0.style == .marker }.count == MarkdownStyler.analysis(of: source).marks.count)
    }

    // MARK: - Strikethrough

    @Test func strikethroughNeedsTwoTildes() {
        #expect(struck("~~köhnə~~ plan") == ["köhnə"])
        #expect(marks("~~köhnə~~") == ["emphasis:~~", "emphasis:~~"])
        #expect(struck("~köhnə~").isEmpty)
        #expect(struck("~~~köhnə~~~").isEmpty)
        #expect(struck("~~ köhnə~~").isEmpty, "no blank right after the opening marks")
        #expect(struck("~~köhnə ~~").isEmpty, "no blank right before the closing marks")
        #expect(struck("~~köhnə\nplan~~").isEmpty, "it does not cross lines")
        #expect(struck("`~~kod~~`").isEmpty, "not inside code")
        #expect(struck("söz~~ortada~~söz") == ["ortada"])
    }

    @Test func strikethroughMixesWithOtherEmphasis() {
        let source = "**~~ikisi~~** və ~~**ikisi**~~"
        #expect(struck(source) == ["ikisi", "**ikisi**"])
        let bold = MarkdownStyler.spans(in: source).filter { $0.style == .bold }.map { text(source, $0.range) }
        #expect(bold.contains("~~ikisi~~"))
        #expect(bold.contains("ikisi"))
    }

    // MARK: - Links

    @Test func linkKeepsItsTarget() {
        #expect(links("Bax: [cədvəl](https://example.com/plan).") == ["cədvəl→https://example.com/plan"])
        #expect(links("[boş]()") == [], "an empty target is no link")
    }

    @Test func bareAddressIsALink() {
        #expect(links("Bax https://example.com/a?b=1 indi") == ["https://example.com/a?b=1→https://example.com/a?b=1"])
        #expect(links("http://example.com") == ["http://example.com→http://example.com"])
    }

    @Test func punctuationAfterABareAddressIsNotPartOfIt() {
        #expect(links("Bax: https://example.com.") == ["https://example.com→https://example.com"])
        #expect(links("(bax https://example.com)") == ["https://example.com→https://example.com"])
        #expect(links("https://example.com/a_(b)") == ["https://example.com/a_(b)→https://example.com/a_(b)"])
        #expect(links("https://example.com, sonra") == ["https://example.com→https://example.com"])
    }

    @Test func bareAddressNeedsAWordStartAndAHost() {
        #expect(links("xhttps://example.com").isEmpty)
        #expect(links("https://").isEmpty)
        #expect(links("`https://example.com`").isEmpty, "not inside code")
        #expect(links("ftp://example.com").isEmpty)
    }

    @Test func addressInsideALinkIsNotASecondLink() {
        #expect(links("[https://example.com](https://example.com/x)") == ["https://example.com→https://example.com/x"])
    }

    @Test func openableAddresses() {
        #expect(MarkdownLink(0..<1, target: "https://example.com").openableURL != nil)
        #expect(MarkdownLink(0..<1, target: "HTTP://example.com/a").openableURL != nil)
        #expect(MarkdownLink(0..<1, target: "mailto:ad@example.com").openableURL != nil)
        #expect(MarkdownLink(0..<1, target: "file:///etc/hosts").openableURL == nil)
        #expect(MarkdownLink(0..<1, target: "deskmate://x").openableURL == nil)
        #expect(MarkdownLink(0..<1, target: "example.com").openableURL == nil, "no scheme")
        #expect(MarkdownLink(0..<1, target: "https://").openableURL == nil)
        #expect(MarkdownLink(0..<1, target: "mailto:").openableURL == nil)
    }

    // MARK: - Offsets and speed

    @Test func offsetsAreUTF16() {
        let source = "🙂 ~~ə~~ [ş](https://example.com)"
        #expect(struck(source) == ["ə"])
        #expect(links(source) == ["ş→https://example.com"])
    }

    @Test func longTextStaysQuick() {
        let line = "- [ ] Bənd **qalın** ~~köhnə~~ və [link](https://example.com) https://example.com mətn"
        let source = Array(repeating: line, count: 2_500).joined(separator: "\n")
        let clock = ContinuousClock()
        let elapsed = clock.measure { _ = MarkdownStyler.analysis(of: source) }
        #expect(elapsed < .seconds(1), "about 220 000 characters")
    }
}
