import Foundation
import Testing
@testable import Core

/// Boxes, Return, Tab, strikethrough and checklist items (plan 013, step 4). "▮" marks the cursor,
/// "«…»" a selection; results are written the same way.
@Suite struct MarkdownListEditTests {
    /// The text and selection that a marked string stands for.
    func parse(_ marked: String) -> (String, Range<Int>) {
        var text = ""
        var lower = 0
        var upper = 0
        for character in marked {
            switch character {
            case "▮":
                lower = text.utf16.count
                upper = lower
            case "«": lower = text.utf16.count
            case "»": upper = text.utf16.count
            default: text.append(character)
            }
        }
        return (text, lower..<max(lower, upper))
    }

    func show(_ text: String, _ change: MarkdownEdit.Change?) -> String? {
        guard let change else { return nil }
        var units = Array(text.utf16)
        units.replaceSubrange(change.range, with: Array(change.replacement.utf16))
        var result = units
        if change.selection.isEmpty {
            result.insert(contentsOf: Array("▮".utf16), at: change.selection.lowerBound)
        } else {
            result.insert(contentsOf: Array("»".utf16), at: change.selection.upperBound)
            result.insert(contentsOf: Array("«".utf16), at: change.selection.lowerBound)
        }
        return String(decoding: result, as: UTF16.self)
    }

    func newline(_ marked: String) -> String? {
        let (text, selection) = parse(marked)
        return show(text, MarkdownEdit.newline(in: text, selection: selection))
    }

    func indent(_ marked: String) -> String? {
        let (text, selection) = parse(marked)
        return show(text, MarkdownEdit.indent(in: text, selection: selection))
    }

    func outdent(_ marked: String) -> String? {
        let (text, selection) = parse(marked)
        return show(text, MarkdownEdit.outdent(in: text, selection: selection))
    }

    func checklist(_ marked: String) -> String? {
        let (text, selection) = parse(marked)
        return show(text, MarkdownEdit.toggleChecklist(in: text, selection: selection))
    }

    func toggle(_ mark: String, _ marked: String) -> String? {
        let (text, selection) = parse(marked)
        return show(text, MarkdownEdit.toggle(mark, in: text, selection: selection))
    }

    // MARK: - Boxes

    @Test func boxFlipsOneCharacter() {
        let text = "- [ ] açarlar\n- [x] müqavilə\n- [X] böyük"
        let open = MarkdownEdit.toggleCheckbox(in: text, box: 2..<5)
        #expect(open == MarkdownEdit.Change(range: 3..<4, replacement: "x", selection: 3..<3))
        let done = MarkdownEdit.toggleCheckbox(in: text, box: 16..<19)
        #expect(done?.replacement == " ")
        #expect(MarkdownEdit.toggleCheckbox(in: text, box: 31..<34)?.replacement == " ", "a capital X is checked too")
        #expect(MarkdownEdit.toggleCheckbox(in: text, box: 0..<3) == nil, "not a box")
    }

    @Test func boxOnTheCursorsLine() {
        let text = "mətn\n- [ ] açarlar\n1. [x] bitib\n- adi"
        #expect(MarkdownEdit.checkbox(in: text, onLineAt: 10) == 7..<10)
        #expect(MarkdownEdit.checkbox(in: text, onLineAt: 5) == 7..<10, "at the start of the line")
        #expect(MarkdownEdit.checkbox(in: text, onLineAt: 22) == 22..<25)
        #expect(MarkdownEdit.checkbox(in: text, onLineAt: 2) == nil)
        #expect(MarkdownEdit.checkbox(in: text, onLineAt: 35) == nil)
        #expect(MarkdownEdit.checkbox(in: "```\n- [ ] kod\n```", onLineAt: 6) == nil, "not in a code block")
    }

    // MARK: - Return

    @Test func returnContinuesTheList() {
        #expect(newline("- alma▮") == "- alma\n- ▮")
        #expect(newline("* alma▮") == "* alma\n* ▮")
        #expect(newline("3. alma▮") == "3. alma\n4. ▮")
        #expect(newline("9) alma▮") == "9) alma\n10) ▮")
        #expect(newline("- [x] alma▮") == "- [x] alma\n- [ ] ▮", "a new item gets an open box")
        #expect(newline("1. [ ] alma▮") == "1. [ ] alma\n2. [ ] ▮")
        #expect(newline("  - içəri▮") == "  - içəri\n  - ▮", "the indent stays")
    }

    @Test func returnSplitsAnItem() {
        #expect(newline("- al▮ma") == "- al\n- ▮ma")
        #expect(newline("- «al»ma\nson") == "- \n- ▮ma\nson")
    }

    @Test func returnInAnEmptyItemEndsTheList() {
        #expect(newline("- alma\n- ▮") == "- alma\n▮")
        #expect(newline("- alma\n- [ ] ▮\nson") == "- alma\n▮\nson")
        #expect(newline("  3.   ▮") == "▮")
    }

    @Test func returnElsewhereIsLeftToTheEditor() {
        #expect(newline("adi mətn▮") == nil)
        #expect(newline("▮- alma") == nil, "before the item's text")
        #expect(newline("-▮ alma") == nil)
        #expect(newline("```\n- kod▮\n```") == nil, "in a code block")
        #expect(newline("---▮") == nil, "a rule")
        #expect(newline("-alma▮") == nil, "no blank after the mark")
        #expect(newline("- «alma\nson»") == nil, "a selection over two lines")
    }

    // MARK: - Return in a quote (plan 019)

    @Test func returnContinuesTheQuote() {
        #expect(newline("> sitat▮") == "> sitat\n> ▮")
        #expect(newline(">sitat▮") == ">sitat\n> ▮", "the mark is written with its blank")
        #expect(newline("> > iç-içə▮") == "> > iç-içə\n> > ▮")
        #expect(newline(">> iç-içə▮") == ">> iç-içə\n> > ▮")
        #expect(newline("  > abzasla▮") == "  > abzasla\n  > ▮", "the indent stays")
        #expect(newline("> si▮tat") == "> si\n> ▮tat", "the line is split")
        #expect(newline("> «si»tat") == "> \n> ▮tat")
    }

    @Test func returnInAnEmptyQuoteLineEndsTheQuote() {
        #expect(newline("> sitat\n> ▮") == "> sitat\n▮")
        #expect(newline("> sitat\n> > ▮\nson") == "> sitat\n▮\nson")
        #expect(newline(">▮") == "▮")
    }

    @Test func aListInAQuoteGoesOn() {
        #expect(newline("> - bənd▮") == "> - bənd\n> - ▮")
        #expect(newline("> 2. bənd▮") == "> 2. bənd\n> 3. ▮")
        #expect(newline("> - [x] bənd▮") == "> - [x] bənd\n> - [ ] ▮")
        #expect(newline("> - bənd\n> - ▮") == "> - bənd\n> ▮", "an empty item: its mark goes, the quote stays")
        #expect(newline("> - bənd\n> - [ ] ▮") == "> - bənd\n> ▮")
    }

    @Test func returnInAQuotesMarksIsLeftToTheEditor() {
        #expect(newline("▮> sitat") == nil)
        #expect(newline(">▮ sitat") == nil)
        #expect(newline("> -▮ bənd") == nil, "in the item's mark")
        #expect(newline("```\n> kod▮\n```") == nil, "in a code block")
        #expect(newline("> «sitat\nson»") == nil, "a selection over two lines")
        #expect(newline("a > b▮") == nil, "a \">\" inside a line is no quote")
    }

    @Test func listsAreAsBefore() {
        #expect(newline("- alma▮") == "- alma\n- ▮")
        #expect(newline("- alma\n- ▮") == "- alma\n▮")
    }

    // MARK: - Tab

    @Test func tabMovesItemsInAndOut() {
        #expect(indent("- alma▮") == "  - alma▮")
        #expect(indent("▮- alma") == "  ▮- alma")
        #expect(outdent("  - alma▮") == "- alma▮")
        #expect(outdent("\t- alma▮") == "- alma▮")
        #expect(outdent(" - alma▮") == "- alma▮")
        #expect(indent("«- a\n- b»") == "«  - a\n  - b»")
        #expect(indent("«- a\nmətn\n- b»") == "«  - a\nmətn\n  - b»", "lines that are no items stay")
    }

    @Test func tabStopsAtTheEdges() {
        #expect(outdent("- alma▮") == "- alma▮", "handled, nothing to do")
        let deepest = String(repeating: "  ", count: MarkdownBlocks.maxListLevel) + "- alma▮"
        #expect(indent(deepest) == deepest)
    }

    @Test func tabOutsideAListIsLeftToTheEditor() {
        #expect(indent("mətn▮") == nil)
        #expect(outdent("mətn▮") == nil)
        #expect(indent("```\n- kod▮\n```") == nil)
    }

    // MARK: - Strikethrough

    @Test func strikethroughTogglesLikeBold() {
        #expect(toggle("~~", "«köhnə»") == "~~«köhnə»~~")
        #expect(toggle("~~", "~~«köhnə»~~") == "«köhnə»")
        #expect(toggle("~~", "a▮b") == "a~~▮~~b")
        #expect(toggle("~~", "a~~▮~~b") == "a▮b")
        #expect(toggle("~~", "**~~«ikisi»~~**") == "**«ikisi»**", "behind other marks")
        #expect(toggle("~~", "«bir\niki»") == "«~~bir~~\n~~iki~~»")
    }

    @Test func boldAndItalicStayAsBefore() {
        #expect(toggle("**", "«qalın»") == "**«qalın»**")
        #expect(toggle("_", "_«kursiv»_") == "«kursiv»")
    }

    // MARK: - Checklist item

    @Test func checklistItemFromAnyLine() {
        #expect(checklist("alma▮") == "- [ ] alma▮")
        #expect(checklist("▮alma") == "- [ ] ▮alma")
        #expect(checklist("  alma▮") == "  - [ ] alma▮")
        #expect(checklist("- alma▮") == "- [ ] alma▮")
        #expect(checklist("2. alma▮") == "2. [ ] alma▮")
        #expect(checklist("▮") == "- [ ] ▮")
    }

    @Test func checklistItemGoesBackWhenAllAreItems() {
        #expect(checklist("- [ ] alma▮") == "alma▮")
        #expect(checklist("- [x] alma▮") == "alma▮")
        #expect(checklist("  - [ ] alma▮") == "  alma▮")
        #expect(checklist("3. [ ] alma▮") == "3. alma▮", "a number stays")
    }

    @Test func checklistOverSeveralLines() {
        #expect(checklist("«alma\n\n- [ ] armud»") == "«- [ ] alma\n\n- [ ] armud»", "blank lines are skipped")
        #expect(checklist("«- [ ] alma\n- [x] armud»") == "«alma\narmud»")
    }
}
