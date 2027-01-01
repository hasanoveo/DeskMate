import Foundation
import Testing
@testable import Core

/// A page's title and picture for a preview card (plan 016, step 5). Invented pages only.
@Suite struct LinkPreviewParserTests {
    let base = URL(string: "https://example.com/blog/post")!

    @Test func openGraphFirst() {
        let html = """
            <html><head><title>Köhnə ad</title>
            <meta property="og:title" content="Nümunə &amp; yazı">
            <meta content='/img/cover.jpg' property='og:image'>
            </head><body><meta property="og:image" content="https://other.test/x.png"></body></html>
            """
        #expect(LinkPreviewParser.parse(html: html, baseURL: base) == .init(
            title: "Nümunə & yazı", imageURL: URL(string: "https://example.com/img/cover.jpg")
        ))
    }

    @Test func fallsBackToTheTitleAndTwitter() {
        let html = #"<head><TITLE> Sadə səhifə </TITLE><meta name="twitter:image" content="https://cdn.example.com/a.png"></head>"#
        #expect(LinkPreviewParser.parse(html: html, baseURL: base) == .init(
            title: "Sadə səhifə", imageURL: URL(string: "https://cdn.example.com/a.png")
        ))
    }

    @Test func nothingUsable() {
        let html = #"<head><title>  </title><meta property="og:image" content="file:///etc/passwd"></head>"#
        #expect(LinkPreviewParser.parse(html: html, baseURL: base) == .init(title: nil, imageURL: nil))
    }
}
