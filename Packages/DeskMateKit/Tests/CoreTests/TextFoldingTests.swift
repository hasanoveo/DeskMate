import Foundation
import Testing
@testable import Core

typealias Tag = Core.Tag

@Suite struct TextFoldingTests {
    @Test(arguments: [
        ("Cümə", "cume"),
        ("Rüblük", "rubluk"),
        ("Ödəniş", "odenis"),
        ("İŞ", "is"),
        ("İstanbul", "istanbul"),
        ("Qığılcım", "qigilcim"),
        ("ÇƏTİN", "cetin"),
        ("Ağac", "agac"),
        ("Review", "review"),
    ])
    func foldsAzerbaijaniAndCase(_ text: String, _ folded: String) {
        #expect(TextFolding.fold(text) == folded)
    }

    @Test func cleanedNamesAreTrimmedAndCollapsed() {
        #expect(ItemName.cleaned("  Rüblük   hesabat \n") == "Rüblük hesabat")
        #expect(ItemName.cleaned("Ev") == "Ev")
    }

    @Test(arguments: ["", "   ", "\n\t"])
    func emptyNamesAreRejected(_ text: String) {
        #expect(ItemName.cleaned(text) == nil)
        #expect(ItemName.cleanedTag(text) == nil)
    }

    @Test func tagNamesDropLeadingHashes() {
        #expect(ItemName.cleanedTag("#zəng") == "zəng")
        #expect(ItemName.cleanedTag("## iş  vaxtı") == "iş vaxtı")
        #expect(ItemName.cleanedTag("c#") == "c#")
        #expect(ItemName.cleanedTag("#") == nil)
        #expect(ItemName.cleanedTag("# ") == nil)
    }

    @Test func namesWithTheSameKeyMatch() {
        #expect(ItemName.key("Zəng") == ItemName.key("zeng"))
        #expect(ItemName.key(" Rüblük  hesabat") == ItemName.key("rubluk hesabat"))
        #expect(ItemName.key("Ev") != ItemName.key("Evlər"))
        #expect(Project(name: "İş", createdAt: .now).nameKey == Tag(name: "is", createdAt: .now).nameKey)
    }
}
