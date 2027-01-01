import Foundation
import Testing
@testable import Core

/// Images, files and lone addresses in Markdown (plan 016, step 2).
@Suite struct MarkdownEmbedsTests {
    let id = UUID()

    @Test func anImageIsALinkWithItsMarks() {
        let text = "a ![Plan.png](deskmate:\(id.uuidString)) b"
        let analysis = MarkdownStyler.analysis(of: text)
        let link = try! #require(analysis.links.first)
        #expect(link.isImage && link.attachmentID == id)
        #expect((text as NSString).substring(with: NSRange(location: link.range.lowerBound, length: link.range.count)) == "Plan.png")
        // "![" is one opening mark.
        #expect(analysis.marks.first == MarkdownMark(2..<4, .linkOpen))
        #expect(MarkdownStyler.analysis(of: "Salam! [a](https://x.az)").links.map(\.isImage) == [false])
        #expect(MarkdownStyler.analysis(of: "!yox").links.isEmpty)
    }

    @Test func aFileLinkIsNotAnImage() {
        let link = try! #require(MarkdownStyler.analysis(of: "[x.pdf](deskmate:\(id.uuidString))").links.first)
        #expect(!link.isImage && link.attachmentID == id && link.openableURL == nil)
    }

    @Test func linesThatAreOnlyAnImageOrAnAddress() {
        let text = """
            Başlıq
            ![Şəkil](deskmate:\(id.uuidString))
              https://example.com/page
            [Sayt](https://example.com)
            mətn https://example.com
            ```
            https://kod.az
            ```
            ftp://example.com
            """
        let embeds = MarkdownEmbeds.embeds(in: text, analysis: MarkdownStyler.analysis(of: text))
        #expect(embeds.map(\.kind) == [.image(id), .webAddress("https://example.com/page"), .webAddress("https://example.com")])
        let lines = text.components(separatedBy: "\n")
        #expect((text as NSString).substring(with: NSRange(location: embeds[1].lineRange.lowerBound, length: embeds[1].lineRange.count)) == lines[2])
    }

    @Test func theTitleOfANoteThatStartsWithAnImageIsItsName() {
        #expect(NoteText.title(of: "![Plan.png](deskmate:\(id.uuidString))\nmətn") == "Plan.png")
    }
}
