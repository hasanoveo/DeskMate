import Foundation
import Testing
@testable import Core

/// What ⌘B and ⌘I do to the text and the selection (plan 005, step 8).
@Suite struct MarkdownEditTests {
    /// Applies the toggle to `text`, where "[" and "]" mark the selection ("|" a cursor),
    /// and returns the result marked the same way.
    func toggle(_ mark: String, _ marked: String) -> String {
        var text = marked
        let range: Range<Int>
        if let cursor = text.range(of: "|") {
            let offset = text.utf16.distance(from: text.utf16.startIndex, to: cursor.lowerBound)
            text.removeSubrange(cursor)
            range = offset..<offset
        } else {
            let open = text.range(of: "[")!
            let lower = text.utf16.distance(from: text.utf16.startIndex, to: open.lowerBound)
            text.removeSubrange(open)
            let close = text.range(of: "]")!
            let upper = text.utf16.distance(from: text.utf16.startIndex, to: close.lowerBound)
            text.removeSubrange(close)
            range = lower..<upper
        }
        let change = MarkdownEdit.toggle(mark, in: text, selection: range)
        var units = Array(text.utf16)
        units.replaceSubrange(change.range, with: Array(change.replacement.utf16))
        if change.selection.isEmpty {
            units.insert(contentsOf: Array("|".utf16), at: change.selection.lowerBound)
        } else {
            units.insert(contentsOf: Array("]".utf16), at: change.selection.upperBound)
            units.insert(contentsOf: Array("[".utf16), at: change.selection.lowerBound)
        }
        return String(decoding: units, as: UTF16.self)
    }

    @Test func wrapsTheSelectionAndKeepsItSelected() {
        #expect(toggle("**", "Büdcə [razılaşdı] bu gün") == "Büdcə **[razılaşdı]** bu gün")
        #expect(toggle("_", "[cümə] günü") == "_[cümə]_ günü")
        #expect(toggle("**", "[bütün sətir]") == "**[bütün sətir]**")
    }

    @Test func pressingAgainTakesTheMarksAway() {
        #expect(toggle("**", "Büdcə **[razılaşdı]** bu gün") == "Büdcə [razılaşdı] bu gün")
        #expect(toggle("_", "_[cümə]_ günü") == "[cümə] günü")
        // The marks were selected together with the text.
        #expect(toggle("**", "Büdcə [**razılaşdı**] bu gün") == "Büdcə [razılaşdı] bu gün")
        #expect(toggle("_", "[_cümə_]") == "[cümə]")
    }

    @Test func boldAndItalicCombine() {
        #expect(toggle("_", "**[vacib]**") == "**_[vacib]_**")
        #expect(toggle("**", "_[vacib]_") == "_**[vacib]**_")
        #expect(toggle("_", "**_[vacib]_**") == "**[vacib]**")
        // The outer mark is taken away from behind the inner one.
        #expect(toggle("**", "**_[vacib]_**") == "_[vacib]_")
        #expect(toggle("_", "_**[vacib]**_") == "**[vacib]**")
        #expect(toggle("**", "***[vacib]***") == "*[vacib]*")
        // Four presses bring the text back.
        #expect(toggle("_", toggle("**", toggle("_", toggle("**", "a [söz] b")))) == "a [söz] b")
    }

    @Test func halfOfABoldMarkIsNotAnItalicMark() {
        #expect(toggle("_", "__[qalın]__") == "___[qalın]___")
        #expect(toggle("**", "*[kursiv]*") == "***[kursiv]***")
    }

    @Test func withoutASelectionAnEmptyPairIsInserted() {
        #expect(toggle("**", "mətn |") == "mətn **|**")
        #expect(toggle("_", "|") == "_|_")
        // Again with the cursor between the marks: the pair goes.
        #expect(toggle("**", "mətn **|**") == "mətn |")
        #expect(toggle("_", "_|_") == "|")
    }

    @Test func spacesAtTheEndsStayOutside() {
        #expect(toggle("**", "a[ söz ]b") == "a **[söz]** b")
        #expect(toggle("_", "[söz ]sonra") == "_[söz]_ sonra")
        #expect(toggle("**", "a[   ]b") == "a**|**   b")
    }

    @Test func eachLineOfALongSelectionGetsItsOwnPair() {
        #expect(toggle("**", "[birinci\nikinci]") == "[**birinci**\n**ikinci**]")
        #expect(toggle("_", "[bir\n\n  iki  \nüç]") == "[_bir_\n\n  _iki_  \n_üç_]")
        // All marked: they are unmarked. Partly marked: the rest is marked.
        #expect(toggle("**", "[**birinci**\n**ikinci**]") == "[birinci\nikinci]")
        #expect(toggle("**", "[**birinci**\nikinci]") == "[**birinci**\n**ikinci**]")
    }

    @Test func offsetsCountUTF16() {
        #expect(toggle("**", "🎉 Əla [iş] 🎈") == "🎉 Əla **[iş]** 🎈")
        #expect(toggle("_", "🎉|") == "🎉_|_")
    }

    @Test func aSelectionPastTheEndIsClamped() {
        let change = MarkdownEdit.toggle("**", in: "abc", selection: 1..<99)
        #expect(change.range == 1..<3)
        #expect(change.replacement == "**bc**")
        #expect(MarkdownEdit.toggle("_", in: "", selection: 5..<5).replacement == "__")
    }

    @Test func theResultIsStyledByTheStyler() {
        let change = MarkdownEdit.toggle("**", in: "Büdcə razılaşdı", selection: 6..<15)
        var units = Array("Büdcə razılaşdı".utf16)
        units.replaceSubrange(change.range, with: Array(change.replacement.utf16))
        let text = String(decoding: units, as: UTF16.self)
        #expect(text == "Büdcə **razılaşdı**")
        #expect(MarkdownStyler.spans(in: text).contains(MarkdownSpan(8..<17, .bold)))
    }
}
