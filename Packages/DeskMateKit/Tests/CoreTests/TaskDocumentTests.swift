import Foundation
import Testing
@testable import Core

/// The content of a task's PDF and mail text (plan 006, step 3).
@Suite struct TaskDocumentTests {
    static let utc = TimeZone(identifier: "UTC")!
    static let az = Locale(identifier: "az")
    static let en = Locale(identifier: "en")
    /// 27 November 2026, 10:00 UTC.
    static let now = Date(timeIntervalSince1970: 1_795_773_600)

    /// A task with everything, and a library around it.
    struct Sample {
        var task: TaskItem
        var library: TaskLibrary

        init() {
            let project = Project(name: "Hesabatlar", createdAt: now)
            let rublük = Tag(name: "rüblük", createdAt: now)
            let görüş = Tag(name: "görüş", createdAt: now)
            task = TaskItem(
                title: "Rüblük hesabatı göndər",
                notes: "\n**Əsas** göstəricilər.\n- cədvəl\n\n",
                deadline: Deadline(day: LocalDay(year: 2026, month: 12, day: 5)!, time: TimeOfDay(hour: 15)),
                priority: .high,
                projectID: project.id,
                createdAt: now
            )
            let first = Subtask(taskID: task.id, title: "Rəqəmləri yığ", completedAt: now, position: 0, createdAt: now)
            let second = Subtask(taskID: task.id, title: "Layihəni yaz", position: 1, createdAt: now)
            let older = Note(body: "# Görüş qeydləri\n\nBüdcə **razılaşdırıldı**.\n", createdAt: now)
            let newer = Note(body: "Hesabat şablonu\n1. Giriş", createdAt: now.addingTimeInterval(60))
            let blank = Note(body: "  \n", createdAt: now.addingTimeInterval(120))
            library = TaskLibrary(
                tasks: [task],
                projects: [project],
                tags: [rublük, görüş],
                tagIDsByTask: [task.id: [rublük.id, görüş.id]],
                subtasksByTask: [task.id: [first, second]],
                notes: [older, newer, blank],
                noteIDsByTask: [task.id: [older.id, newer.id, blank.id]]
            )
        }

        func document(_ mode: LinkedNotesInExport = .titles, locale: Locale = az) -> TaskDocument {
            TaskDocument(task: task, library: library, linkedNotes: mode, locale: locale, timeZone: utc, now: now)
        }
    }

    @Test func everythingInReadingOrderInAzerbaijani() {
        let document = Sample().document()
        #expect(document.createdOn == "27 noyabr 2026")
        #expect(document.title == "Rüblük hesabatı göndər")
        #expect(document.properties == [
            .init(label: "Deadline", value: "5 dekabr 2026, 15:00"),
            .init(label: "Prioritet", value: "Yüksək"),
            .init(label: "Layihə", value: "Hesabatlar"),
            .init(label: "Teqlər", value: "görüş, rüblük"),
        ])
        #expect(document.notes == "**Əsas** göstəricilər.\n- cədvəl")
        #expect(document.subtasksHeading == "Alt-tasklar")
        #expect(document.subtasks == [
            .init(title: "Rəqəmləri yığ", isCompleted: true),
            .init(title: "Layihəni yaz", isCompleted: false),
        ])
        #expect(document.linkedNotesHeading == "Əlaqəli notlar")
    }

    @Test func labelsAndDatesInEnglish() {
        let document = Sample().document(locale: Self.en)
        #expect(document.createdOn == "November 27, 2026")
        #expect(document.properties.map(\.label) == ["Deadline", "Priority", "Project", "Tags"])
        #expect(document.properties[0].value.hasPrefix("December 5, 2026, 3:00"))
        #expect(document.properties[1].value == "High")
        #expect(document.subtasksHeading == "Subtasks")
        #expect(document.linkedNotesHeading == "Linked notes")
    }

    @Test func onlyPropertiesWithAValueAreThere() {
        let task = TaskItem(title: "Plain task", createdAt: Self.now)
        let document = TaskDocument(
            task: task, library: TaskLibrary(tasks: [task]), linkedNotes: .full,
            locale: Self.en, timeZone: Self.utc, now: Self.now
        )
        #expect(document.properties.isEmpty)
        #expect(document.notes.isEmpty)
        #expect(document.subtasks.isEmpty)
        #expect(document.linkedNotes.isEmpty)
        #expect(document.plainText == "Plain task\n")
    }

    @Test func deadlineWithoutATimeAndNormalPriority() {
        var sample = Sample()
        sample.task.deadline = Deadline(day: LocalDay(year: 2027, month: 1, day: 9)!)
        sample.task.priority = .normal
        let properties = sample.document().properties
        #expect(properties.first == .init(label: "Deadline", value: "9 yanvar 2027"))
        #expect(!properties.contains { $0.label == "Prioritet" })
    }

    @Test func completedTaskShowsItsCompletionDay() {
        var sample = Sample()
        sample.task.completedAt = Self.now.addingTimeInterval(-86_400)
        #expect(sample.document().properties.last == .init(label: "Bitib", value: "26 noyabr 2026"))
        #expect(sample.document(locale: Self.en).properties.last == .init(label: "Completed", value: "November 26, 2026"))
    }

    @Test func linkedNotesFollowTheSetting() {
        let sample = Sample()
        #expect(sample.document(.none).linkedNotes.isEmpty)
        // The note changed last comes first; a note without text is left out.
        #expect(sample.document(.titles).linkedNotes == [
            .init(title: "Hesabat şablonu", body: nil),
            .init(title: "Görüş qeydləri", body: nil),
        ])
        #expect(sample.document(.full).linkedNotes == [
            .init(title: "Hesabat şablonu", body: "1. Giriş"),
            .init(title: "Görüş qeydləri", body: "Büdcə **razılaşdırıldı**."),
        ])
    }

    /// Plan 015: a locked linked note goes out with its title only, also when the setting is "full".
    @Test func aLockedLinkedNoteKeepsItsTextIn() {
        var sample = Sample()
        let index = try! #require(sample.library.notes.firstIndex { $0.title == "Görüş qeydləri" })
        sample.library.notes[index].isLocked = true
        #expect(sample.document(.full).linkedNotes == [
            .init(title: "Hesabat şablonu", body: "1. Giriş"),
            .init(title: "Görüş qeydləri", body: nil),
        ])
        #expect(!sample.document(.full).plainText.contains("razılaşdırıldı"))
    }

    @Test func plainTextWithNoteTitles() {
        #expect(Sample().document().plainText == """
            Rüblük hesabatı göndər

            Deadline: 5 dekabr 2026, 15:00
            Prioritet: Yüksək
            Layihə: Hesabatlar
            Teqlər: görüş, rüblük

            Əsas göstəricilər.

            • cədvəl

            Alt-tasklar
            ☑ Rəqəmləri yığ
            ☐ Layihəni yaz

            Əlaqəli notlar
            • Hesabat şablonu
            • Görüş qeydləri

            """)
    }

    @Test func plainTextWithFullNotesAndWithout() {
        let sample = Sample()
        #expect(sample.document(.full).plainText.hasSuffix("""
            ☐ Layihəni yaz

            Əlaqəli notlar

            Hesabat şablonu
            1. Giriş

            Görüş qeydləri
            Büdcə razılaşdırıldı.

            """))
        #expect(sample.document(.none).plainText.hasSuffix("☐ Layihəni yaz\n"))
    }

    @Test func aRecentMomentIsADayAndATime() {
        let az = LocalizedFormatting(locale: Self.az, timeZone: Self.utc)
        let en = LocalizedFormatting(locale: Self.en, timeZone: Self.utc)
        #expect(az.recentMoment(Self.now.addingTimeInterval(-3600), now: Self.now) == "bu gün 09:00")
        #expect(az.recentMoment(Self.now.addingTimeInterval(-86_400), now: Self.now) == "dünən 10:00")
        #expect(az.recentMoment(Self.now.addingTimeInterval(-5 * 86_400), now: Self.now) == "22 noy 10:00")
        #expect(en.recentMoment(Self.now.addingTimeInterval(-3600), now: Self.now).hasPrefix("today 9:00"))
    }

    @Test func fileNameComesFromTheTitle() {
        #expect(Sample().document().fileName(fallback: "Task") == "Rüblük hesabatı göndər")
        let document = TaskDocument(createdOn: "", title: " /:? ")
        #expect(document.fileName(fallback: "Task") == "Task")
    }
}

@Suite struct FileNameTests {
    @Test func keepsOrdinaryTitlesAndAzerbaijaniLetters() {
        #expect(FileName.cleaned("Rüblük hesabatı göndər") == "Rüblük hesabatı göndər")
        #expect(FileName.cleaned("Şöbə üçün əməliyyat ığİ") == "Şöbə üçün əməliyyat ığİ")
    }

    @Test func replacesWhatAFileNameCannotHold() {
        #expect(FileName.cleaned("Plan 5/12: büdcə") == "Plan 5 12 büdcə")
        #expect(FileName.cleaned("a\\b*c?d\"e<f>g|h") == "a b c d e f g h")
        #expect(FileName.cleaned("first line\nsecond\tline") == "first line second line")
    }

    @Test func trimsSpacesAndDotsAtTheEnds() {
        #expect(FileName.cleaned("  .hidden name.  ") == "hidden name")
        #expect(FileName.cleaned("v1.2 notes") == "v1.2 notes")
    }

    @Test func cutsLongTitles() {
        let long = String(repeating: "söz ", count: 40)
        let name = FileName.cleaned(long)
        #expect(name?.count == 79) // 80 characters end in a space, which is trimmed
        #expect(name?.hasSuffix("söz") == true)
    }

    @Test func nothingLeftGivesNil() {
        #expect(FileName.cleaned("") == nil)
        #expect(FileName.cleaned(" / : . ") == nil)
    }
}

/// A note's document for its PDF and mail (plans 017, 018).
@Suite struct NoteDocumentTests {
    let now = Date(timeIntervalSince1970: 1_795_773_600)
    let utc = TimeZone(identifier: "UTC")!
    let az = Locale(identifier: "az")

    /// Plan 018: the note as its reader sees it — no project, tags or linked tasks.
    @Test func onlyTheTitleAndTheText() {
        let project = Project(name: "Hesabatlar", createdAt: now)
        let note = Note(body: "# Görüş qeydləri\n\nBüdcə **razılaşdırıldı**.\n", createdAt: now, projectID: project.id)
        let document = TaskDocument(note: note, locale: az, timeZone: utc, now: now)
        #expect(document.title == "Görüş qeydləri")
        #expect(document.notes == "Büdcə **razılaşdırıldı**.")
        #expect(document.properties.isEmpty && document.linkedNotes.isEmpty && document.subtasks.isEmpty)
        #expect(document.plainText == "Görüş qeydləri\n\nBüdcə razılaşdırıldı.\n")
    }

    @Test func imagesAndFilesStayLinksForThePDFAndAreNamesInTheMail() {
        let image = UUID()
        let file = UUID()
        let note = Note(
            body: "Lövhə\n\n![Lövhə.png](deskmate:\(image.uuidString))\n\nBax: [Plan.pdf](deskmate:\(file.uuidString))\n\nhttps://example.com/a\n",
            createdAt: now
        )
        let document = TaskDocument(note: note, locale: az, timeZone: utc, now: now)
        #expect(document.notes.contains("deskmate:\(image.uuidString)"))
        #expect(document.embeds == [.image(image), .webAddress("https://example.com/a")])
        #expect(document.files == [.init(name: "Plan.pdf", id: file)])
        #expect(document.plainText == "Lövhə\n\nLövhə.png\n\nBax: Plan.pdf\n\nhttps://example.com/a\n")
    }

    /// The title line is left out of the text — unless it is itself a picture or an address.
    @Test func aNoteThatOpensWithAnImageKeepsIt() {
        let image = UUID()
        let note = Note(body: "![Sxem.png](deskmate:\(image.uuidString))\nİzah", createdAt: now)
        let document = TaskDocument(note: note, locale: az, timeZone: utc, now: now)
        #expect(document.title == "Sxem.png")
        #expect(document.embeds == [.image(image)])
        #expect(document.plainText == "Sxem.png\n\nSxem.png\n\nİzah\n")
    }

    @Test func aTasksNotesAndFullLinkedNotesGiveTheirEmbedsAndFiles() {
        let image = UUID()
        let file = UUID()
        let locked = UUID()
        let task = TaskItem(title: "Hesabat", notes: "[Cədvəl.xlsx](deskmate:\(file.uuidString))", createdAt: now)
        let open = Note(body: "Qeydlər\n![Şəkil.png](deskmate:\(image.uuidString))", createdAt: now)
        let closed = Note(body: "Gizli\n![x.png](deskmate:\(locked.uuidString))", createdAt: now, isLocked: true)
        let library = TaskLibrary(tasks: [task], notes: [open, closed], noteIDsByTask: [task.id: [open.id, closed.id]])
        let full = TaskDocument(task: task, library: library, linkedNotes: .full, locale: az, timeZone: utc, now: now)
        #expect(full.embeds == [.image(image)])
        #expect(full.files == [.init(name: "Cədvəl.xlsx", id: file)])
        let titles = TaskDocument(task: task, library: library, linkedNotes: .titles, locale: az, timeZone: utc, now: now)
        #expect(titles.embeds.isEmpty)
    }

    @Test func aNoteWithoutATitleInEnglish() {
        let document = TaskDocument(note: Note(body: "", createdAt: now), locale: Locale(identifier: "en"), timeZone: utc, now: now)
        #expect(document.title == "Note")
        #expect(document.plainText == "Note\n")
    }
}

/// People in a task's PDF and mail (plan 029, A6): names after the tags, never addresses; the
/// addresses go to the mail's "To"; a note's document stays as it was.
@Suite struct TaskDocumentPeopleTests {
    static let now = TaskDocumentTests.now
    let leyla = Person(name: "Leyla Əliyeva", email: "leyla@example.com", createdAt: now)
    let kamran = Person(name: "Kamran Quliyev", createdAt: now)
    let nigar = Person(name: "Nigar Səfərova", email: "Nigar@Example.com", createdAt: now)
    let alias = Person(name: "Nigar (iş)", email: "nigar@example.com", createdAt: now)

    func sample(people: [Person]) -> TaskDocumentTests.Sample {
        var sample = TaskDocumentTests.Sample()
        sample.library.people = [leyla, kamran, nigar, alias]
        sample.library.personIDsByTask = [sample.task.id: Set(people.map(\.id))]
        return sample
    }

    @Test func peopleComeAfterTheTagsByNameOnly() {
        let document = sample(people: [leyla, kamran]).document()
        #expect(document.properties.map(\.label) == ["Deadline", "Prioritet", "Layihə", "Teqlər", "Şəxslər"])
        #expect(document.properties.last == .init(label: "Şəxslər", value: "Kamran Quliyev, Leyla Əliyeva"))
        #expect(!document.plainText.contains("@"))
        #expect(document.plainText.contains("Şəxslər: Kamran Quliyev, Leyla Əliyeva"))
        #expect(sample(people: [leyla]).document(locale: TaskDocumentTests.en).properties.last?.label == "People")
    }

    @Test func aTaskWithoutPeopleHasNoLine() {
        let document = sample(people: []).document()
        #expect(!document.properties.contains { $0.label == "Şəxslər" })
    }

    @Test func onlyPeopleWithAnAddressAreMailedEachAddressOnce() {
        let sample = sample(people: [leyla, kamran, nigar, alias])
        // By name: Kamran has none; "Nigar (iş)" comes before "Nigar Səfərova", whose address
        // differs only in case and is left out.
        #expect(sample.library.mailAddresses(ofTask: sample.task.id, locale: TaskDocumentTests.az)
            == ["leyla@example.com", "nigar@example.com"])
        #expect(sample.library.mailAddresses(ofTask: UUID(), locale: TaskDocumentTests.az).isEmpty)
    }

    @Test func aNotesDocumentDoesNotChange() {
        let note = Note(body: "Görüş\n\nMətn", createdAt: Self.now)
        var library = TaskLibrary(people: [leyla])
        library.notes = [note]
        library.personIDsByNote = [note.id: [leyla.id]]
        let document = TaskDocument(note: note, locale: TaskDocumentTests.az, now: Self.now)
        #expect(document.properties.isEmpty)
        #expect(library.mailAddresses(ofNote: note.id, locale: TaskDocumentTests.az) == ["leyla@example.com"])
    }
}
