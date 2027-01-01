import Foundation
import Testing
@testable import Core

/// A note's title and preview, and notes in the library: order, tags, links (plan 005, step 2).
@Suite struct NoteTests {
    typealias Tag = Core.Tag

    let created = Date(timeIntervalSince1970: 1_795_000_000)
    let locale = Locale(identifier: "az")

    func note(_ body: String, changed offset: Double = 0) -> Note {
        Note(body: body, createdAt: created, updatedAt: created.addingTimeInterval(offset))
    }

    // MARK: - Title and preview

    @Test func titleIsTheFirstLineWithText() {
        #expect(NoteText.title(of: "Görüş qeydləri\nBüdcə bölgüsü") == "Görüş qeydləri")
        #expect(NoteText.title(of: "\n\n  Əməliyyat planı  \nİkinci sətir") == "Əməliyyat planı")
        #expect(NoteText.title(of: "Bir sətirlik not") == "Bir sətirlik not")
    }

    @Test func titleHasNoMarkdownMarks() {
        #expect(NoteText.title(of: "# Rüblük hesabat\nmətn") == "Rüblük hesabat")
        #expect(NoteText.title(of: "## İş planı") == "İş planı")
        #expect(NoteText.title(of: "- birinci bənd\n- ikinci bənd") == "birinci bənd")
        #expect(NoteText.title(of: "**Vacib** qeyd") == "Vacib qeyd")
        #expect(NoteText.title(of: "> sitat") == "sitat")
        #expect(NoteText.title(of: "_Vacib_ qeyd, __çox__ vacib") == "Vacib qeyd, çox vacib")
        #expect(NoteText.title(of: "fayl_adı və snake_case_ad") == "fayl_adı və snake_case_ad")
        #expect(NoteText.preview(of: "Başlıq\nrazılaşdı, _cümə_ gününə") == "razılaşdı, cümə gününə")
        #expect(NoteText.title(of: "- [ ] Şablonu yenilə") == "Şablonu yenilə")
        #expect(NoteText.title(of: "[Sənəd](https://example.com/doc) haqqında") == "Sənəd haqqında")
        // Plan 013: strikethrough and checked boxes.
        #expect(NoteText.title(of: "~~Köhnə~~ plan") == "Köhnə plan")
        #expect(NoteText.title(of: "- [x] Bitib") == "Bitib")
        #expect(NoteText.preview(of: "Başlıq\n1. [ ] ~~ləğv~~ edildi") == "ləğv edildi")
        #expect(NoteText.title(of: "https://example.com/a_b") == "https://example.com/a_b")
    }

    @Test func linesOfOnlyMarksAreSkipped() {
        #expect(NoteText.title(of: "#\n---\nƏsl başlıq\nmətn") == "Əsl başlıq")
        #expect(NoteText.preview(of: "#\n---\nƏsl başlıq\n***\nmətn") == "mətn")
        #expect(NoteText.textAfterTitle(of: "#\n---\nƏsl başlıq\nmətn") == "mətn")
        #expect(NoteText.title(of: "#").isEmpty)
        #expect(NoteText.title(of: "?!") == "?!")
        #expect(NoteText.title(of: "# \n**\nƏsl başlıq") == "Əsl başlıq")
    }

    @Test func blankTextHasNoTitleOrPreview() {
        for body in ["", "   ", "\n\n", " \n\t\n "] {
            #expect(NoteText.title(of: body).isEmpty)
            #expect(NoteText.preview(of: body).isEmpty)
            #expect(NoteText.isBlank(body))
            #expect(note(body).isBlank)
        }
        #expect(!NoteText.isBlank(" a "))
    }

    /// A note may hold a whole book (plan 019): the title and the preview come from its first
    /// lines, however much text follows them.
    @Test func titleAndPreviewReadOnlyTheFirstLines() {
        let tail = String(repeating: "Uzun mətnin bir sətri, **qalın** söz və [link](https://example.com).\n", count: 300_000)
        let body = "\n# Uydurma kitab\r\n\n---\n_Birinci_ abzas\n" + tail
        var title = ""
        var preview = ""
        let elapsed = ContinuousClock().measure {
            for _ in 0..<20 {
                title = NoteText.title(of: body)
                preview = NoteText.preview(of: body)
            }
        }
        #expect(title == "Uydurma kitab")
        #expect(preview.hasPrefix("Birinci abzas Uzun mətnin bir sətri, qalın söz və link. Uzun"))
        #expect(preview.count == NoteText.previewLength)
        // Reading the whole text twenty times would take seconds.
        #expect(elapsed < .milliseconds(200))
        #expect(NoteText.preview(of: "Tək sətir\n\n\n").isEmpty)
        #expect(NoteText.title(of: "\r\n\r\nİkinci sətirdə\r\nüçüncü") == "İkinci sətirdə")
        #expect(NoteText.preview(of: "\r\n\r\nİkinci sətirdə\r\nüçüncü") == "üçüncü")
        #expect(NoteText.preview(of: "Başlıq\r\nbir\r\niki") == "bir iki")
    }

    /// Plan 020: the preview is the text after the title as one line, so a short heading under the
    /// title ("Goal:") does not fill the row alone.
    @Test func previewIsTheTextAfterTheTitle() {
        #expect(NoteText.preview(of: "Başlıq\n\nBüdcə bölgüsü **razılaşdı**\nüçüncü") == "Büdcə bölgüsü razılaşdı üçüncü")
        #expect(NoteText.preview(of: "Plan\n\n## Məqsəd:\n\nUydurma layihənin məqsədi") == "Məqsəd: Uydurma layihənin məqsədi")
        #expect(NoteText.preview(of: "Başlıq\n![](deskmate:6F1D0C4E-0000-0000-0000-000000000000)\nşəkildən sonra") == "şəkildən sonra")
        #expect(NoteText.preview(of: "Başlıq\n![Şəkil.png](deskmate:6F1D0C4E-0000-0000-0000-000000000000)\nşəkildən sonra") == "şəkildən sonra")
        #expect(NoteText.preview(of: "Başlıq\n[hesabat.pdf](deskmate:6F1D0C4E-0000-0000-0000-000000000000)\nfayldan sonra") == "fayldan sonra")
        #expect(NoteText.preview(of: "Başlıq\nBax: [hesabat.pdf](deskmate:6F1D0C4E-0000-0000-0000-000000000000)") == "Bax: hesabat.pdf")
        #expect(NoteText.preview(of: "# Başlıq\n- birinci bənd") == "birinci bənd")
        #expect(NoteText.preview(of: "Bir sətirlik not").isEmpty)
        #expect(NoteText.preview(of: "Başlıq\n\n\n").isEmpty)
    }

    @Test func noteGivesItsTitleAndPreview() {
        let note = note("# Oxunacaqlar\nMəqalə siyahısı")
        #expect(note.title == "Oxunacaqlar")
        #expect(note.preview == "Məqalə siyahısı")
        #expect(!note.isBlank)
    }

    @Test func textAfterTitleIsEverythingBelowTheTitleLine() {
        #expect(NoteText.textAfterTitle(of: "# Başlıq\nbirinci\nikinci") == "birinci\nikinci")
        #expect(NoteText.textAfterTitle(of: "\n\nBaşlıq\n\nmətn\n") == "\nmətn\n")
        #expect(NoteText.textAfterTitle(of: "Bir sətir").isEmpty)
        #expect(NoteText.textAfterTitle(of: "").isEmpty)
        #expect(NoteText.textAfterTitle(of: "Başlıq\r\nmətn") == "mətn")
    }

    // MARK: - Library

    @Test func notesAreListedMostRecentlyChangedFirst() {
        let old = note("old", changed: 10)
        let recent = note("recent", changed: 300)
        let middle = note("middle", changed: 200)
        let library = TaskLibrary(notes: [old, recent, middle])
        #expect(library.sortedNotes.map(\.body) == ["recent", "middle", "old"])
        #expect(library.note(id: middle.id) == middle)
        #expect(library.note(id: UUID()) == nil)
    }

    @Test func notesChangedAtTheSameMomentKeepAStableOrder() {
        let first = Note(body: "first", createdAt: created)
        let second = Note(body: "second", createdAt: created.addingTimeInterval(1), updatedAt: created)
        let library = TaskLibrary(notes: [first, second])
        #expect(library.sortedNotes.map(\.body) == ["second", "first"])
        #expect(TaskLibrary(notes: [second, first]).sortedNotes.map(\.body) == ["second", "first"])
    }

    @Test func tagViewListsItsNotes() {
        let meeting = Tag(name: "görüş", createdAt: created)
        let call = Tag(name: "zəng", createdAt: created)
        let a = note("a", changed: 1)
        let b = note("b", changed: 2)
        let c = note("c", changed: 3)
        let library = TaskLibrary(
            tags: [meeting, call],
            notes: [a, b, c],
            tagIDsByNote: [a.id: [meeting.id], b.id: [meeting.id, call.id]]
        )
        #expect(library.notes(withTag: meeting.id).map(\.body) == ["b", "a"])
        #expect(library.notes(withTag: call.id).map(\.body) == ["b"])
        #expect(library.notes(withTag: UUID()).isEmpty)
        #expect(library.tags(ofNote: b.id, locale: locale).map(\.name) == ["görüş", "zəng"])
        #expect(library.tags(ofNote: c.id, locale: locale).isEmpty)
    }

    @Test func tagUsedOnlyByANoteIsInTheSidebarAndStaysSelected() {
        let ideas = Tag(name: "ideya", createdAt: created)
        let n = note("n")
        let library = TaskLibrary(tags: [ideas], notes: [n], tagIDsByNote: [n.id: [ideas.id]])
        #expect(library.sortedTags(locale: locale) == [ideas])
        #expect(SidebarItem.tag(ideas.id).resolved(in: library) == .tag(ideas.id))
    }

    @Test func linksAreReadFromBothSides() {
        let open1 = TaskItem(title: "open 1", createdAt: created)
        let open2 = TaskItem(title: "open 2", createdAt: created.addingTimeInterval(1))
        let doneEarlier = TaskItem(title: "done earlier", completedAt: created.addingTimeInterval(50), createdAt: created.addingTimeInterval(2))
        let doneLater = TaskItem(title: "done later", completedAt: created.addingTimeInterval(90), createdAt: created.addingTimeInterval(3))
        let unlinked = TaskItem(title: "unlinked", createdAt: created.addingTimeInterval(4))
        let minutes = note("minutes", changed: 5)
        let draft = note("draft", changed: 9)
        let library = TaskLibrary(
            tasks: [doneEarlier, open1, doneLater, open2, unlinked],
            notes: [minutes, draft],
            noteIDsByTask: [
                open1.id: [minutes.id, draft.id],
                open2.id: [minutes.id],
                doneEarlier.id: [minutes.id],
                doneLater.id: [minutes.id],
            ]
        )
        #expect(library.notes(ofTask: open1.id).map(\.body) == ["draft", "minutes"])
        #expect(library.notes(ofTask: unlinked.id).isEmpty)
        #expect(library.hasNotes(task: open2.id))
        #expect(!library.hasNotes(task: unlinked.id))
        #expect(library.tasks(ofNote: minutes.id).map(\.title) == ["open 1", "open 2", "done later", "done earlier"])
        #expect(library.tasks(ofNote: draft.id).map(\.title) == ["open 1"])
        #expect(library.taskIDs(ofNote: draft.id) == [open1.id])
        #expect(library.tasksOpenFirst.map(\.title) == ["open 1", "open 2", "unlinked", "done later", "done earlier"])
        #expect(library.task(id: open2.id) == open2)
    }

    @Test func itemRefTellsTasksAndNotesApart() {
        let id = UUID()
        #expect(ItemRef.task(id) != ItemRef.note(id))
        #expect(ItemRef.task(id).taskID == id)
        #expect(ItemRef.task(id).noteID == nil)
        #expect(ItemRef.note(id).noteID == id)
        #expect(ItemRef.note(id).taskID == nil)
    }

    // MARK: - Project (plan 012)

    @Test func aProjectListsOnlyItsNotesMostRecentlyChangedFirst() {
        let project = UUID()
        var old = note("old", changed: 10)
        old.projectID = project
        var recent = note("recent", changed: 300)
        recent.projectID = project
        var elsewhere = note("elsewhere", changed: 200)
        elsewhere.projectID = UUID()
        let loose = note("loose", changed: 400)
        let library = TaskLibrary(notes: [old, elsewhere, loose, recent])
        #expect(library.notes(inProject: project).map(\.body) == ["recent", "old"])
        #expect(library.notes(inProject: UUID()).isEmpty)
    }

    @Test func aNewNoteHasNoProject() {
        #expect(Note(createdAt: created).projectID == nil)
    }
}
