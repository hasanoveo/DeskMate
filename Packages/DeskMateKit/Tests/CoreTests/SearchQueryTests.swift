import Foundation
import Testing
@testable import Core

@Suite struct SearchQueryTests {
    @Test(arguments: [
        ("rubluk", "Rüblük hesabat"),
        ("emeliyyat", "Əməliyyat günü"),
        ("is", "İş planı"),
        ("iliq", "Ilıq çay"),
        ("sobe", "Şöbə görüşü"),
        ("RÜBLÜK", "rüblük hesabat"),
        ("Ödəniş", "odenis"),
        ("hesab", "Rüblük hesabat"),
    ])
    func matchesWithoutAzerbaijaniLettersAndCase(_ typed: String, _ text: String) throws {
        let query = try #require(SearchQuery(typed))
        #expect(query.matches(text))
    }

    @Test func wordsMatchOnlyFromTheStart() throws {
        let query = try #require(SearchQuery("sabat"))
        #expect(!query.matches("Rüblük hesabat"))
    }

    @Test func everyWordMustMatch() throws {
        let query = try #require(SearchQuery("rüb hes"))
        #expect(query.matches("Rüblük hesabat"))
        #expect(!query.matches("Rüblük plan"))
    }

    @Test(arguments: ["", "   ", "*", "\"\"", " - / ! "])
    func textWithoutWordsIsNoQuery(_ typed: String) {
        #expect(SearchQuery(typed) == nil)
    }

    @Test func patternQuotesEveryWordAsAPrefix() throws {
        let query = try #require(SearchQuery("Rüblük  hesab"))
        #expect(query.words == ["rubluk", "hesab"])
        #expect(query.ftsPattern == #""rubluk"* "hesab"*"#)
    }

    @Test func operatorsAndSymbolsStayPlainWords() throws {
        #expect(try #require(SearchQuery("plan AND NOT")).ftsPattern == #""plan"* "and"* "not"*"#)
        #expect(try #require(SearchQuery("\"plan\"*")).ftsPattern == #""plan"*"#)
        #expect(try #require(SearchQuery("e-mail")).ftsPattern == #""e"* "mail"*"#)
        #expect(try #require(SearchQuery("q4: (hesabat)")).ftsPattern == #""q4"* "hesabat"*"#)
    }

    @Test func indexedTextIsFolded() {
        #expect(SearchText.indexed("Şöbə İŞ") == "sobe is")
        #expect(SearchText.words("Ilıq-çay, 2026") == ["iliq", "cay", "2026"])
    }
}

@Suite struct SearchSnippetTests {
    func snippet(_ text: String, _ typed: String, maxLength: Int = 80) throws -> String? {
        SearchSnippet.snippet(in: text, for: try #require(SearchQuery(typed)), maxLength: maxLength)
    }

    @Test func keepsTheOriginalLettersOfTheMatchingLine() throws {
        let notes = "Birinci sətir\nRüblük rəqəmləri yoxla\nSonuncu"
        #expect(try snippet(notes, "reqem") == "Rüblük rəqəmləri yoxla")
    }

    @Test func noMatchGivesNoSnippet() throws {
        #expect(try snippet("Heç nə yoxdur", "hesabat") == nil)
        #expect(try snippet("", "hesabat") == nil)
    }

    @Test func dropsMarkdownMarks() throws {
        #expect(try snippet("- [ ] **Şöbə** ilə `görüş`", "gorus") == "Şöbə ilə görüş")
        #expect(try snippet("## Plan: [rüblük](https://example.com)", "rub") == "Plan: rüblük")
        #expect(try snippet("> 1. sitat", "sitat") == "1. sitat")
    }

    @Test func longLinesAreCutAroundTheMatch() throws {
        let words = (1...30).map { "söz\($0)" }
        let line = (words[0..<20] + ["Əməliyyat"] + words[20...]).joined(separator: " ")
        let result = try #require(try snippet(line, "emel", maxLength: 40))
        #expect(result.hasPrefix("…"))
        #expect(result.hasSuffix("…"))
        #expect(result.contains("Əməliyyat"))
        #expect(result.count <= 42)
        // Cut on word boundaries.
        #expect(!result.contains("…öz"))
    }

    @Test func aMatchAtTheStartIsNotPrefixed() throws {
        let line = "Əməliyyat " + (1...30).map { "söz\($0)" }.joined(separator: " ")
        let result = try #require(try snippet(line, "emel", maxLength: 40))
        #expect(result.hasPrefix("Əməliyyat"))
        #expect(result.hasSuffix("…"))
    }
}
