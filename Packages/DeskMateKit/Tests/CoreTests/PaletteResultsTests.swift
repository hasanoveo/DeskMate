import Foundation
import Testing
@testable import Core

@Suite struct PaletteResultsTests {
    static let created = Date(timeIntervalSince1970: 1_795_687_200)
    static let locale = Locale(identifier: "az")

    let reportTask = TaskItem(title: "Rüblük hesabat", createdAt: created)
    let doneTask = TaskItem(title: "Köhnə hesabat", completedAt: created, createdAt: created)
    let homeProject = Project(name: "Ev", createdAt: created)
    let reportProject = Project(name: "Rüblük hesabat", createdAt: created)
    let callTag = Tag(name: "zəng", createdAt: created)

    var library: TaskLibrary {
        TaskLibrary(
            tasks: [reportTask, doneTask],
            projects: [homeProject, reportProject],
            tags: [callTag],
            tagIDsByTask: [reportTask.id: [callTag.id]]
        )
    }

    static let sectionTitles: [AppSection: String] = [
        .today: "Bu gün", .upcoming: "Gələn", .all: "Hamısı", .completed: "Bitənlər", .notes: "Notlar",
        .graph: "Qraf",
    ]

    static let allCommands: [(PaletteCommand, String)] = [
        (.toggleCompleted, "Bitmiş kimi qeyd et"),
        (.editDeadline, "Deadline…"),
        (.newTask, "Yeni task"),
        (.newProject, "Yeni layihə"),
        (.settings, "Sazlamalar"),
    ]

    func results(
        _ text: String,
        hits: [SearchHit] = [],
        commands: [(PaletteCommand, String)] = allCommands
    ) -> PaletteResults {
        PaletteResults.make(
            text: text,
            hits: hits,
            library: library,
            sectionTitle: { Self.sectionTitles[$0]! },
            commands: commands,
            locale: Self.locale
        )
    }

    func asking(_ text: String, hits: [SearchHit] = []) -> PaletteResults {
        PaletteResults.make(
            text: text,
            hits: hits,
            library: library,
            sectionTitle: { Self.sectionTitles[$0]! },
            commands: Self.allCommands,
            locale: Self.locale,
            asksAgent: true
        )
    }

    @Test func typedTextCanBeAskedOfTheAgentInTheLastRow() {
        let found = asking("  hesab  ", hits: [SearchHit(kind: .task, id: reportTask.id)])
        #expect(found.groups.last?.kind == .agent)
        #expect(found.items.last == .askAgent("hesab"))
        // The other rows are as before.
        #expect(Array(found.items.dropLast()) == results("hesab", hits: [SearchHit(kind: .task, id: reportTask.id)]).items)
        // Text that matches nothing still offers the agent; so do symbols only.
        #expect(asking("xyzzy").items == [.askAgent("xyzzy")])
        #expect(asking("???").items == [.askAgent("???")])
    }

    @Test func noAgentRowForAnEmptyFieldOrWhenItCannotBeAsked() {
        #expect(!asking("   ").items.contains { if case .askAgent = $0 { true } else { false } })
        #expect(!results("hesab").groups.contains { $0.kind == .agent })
        #expect(results("???").items.isEmpty)
    }

    @Test func anEmptyFieldShowsSectionsAndGeneralCommands() {
        let empty = results("  ")
        #expect(empty.groups.map(\.kind) == [.navigation, .commands])
        #expect(empty.groups[0].items == AppSection.allCases.map { .navigation(.section($0)) })
        #expect(empty.groups[1].items == [.command(.newTask), .command(.newProject), .command(.settings)])
    }

    @Test func tasksComeFromTheHitsInTheirOrder() {
        let found = results("hesab", hits: [
            SearchHit(kind: .task, id: reportTask.id),
            SearchHit(kind: .task, id: UUID()), // deleted meanwhile
            SearchHit(kind: .task, id: doneTask.id),
        ])
        #expect(found.groups.first?.kind == .tasks)
        #expect(found.groups.first?.items == [.task(reportTask.id), .task(doneTask.id)])
    }

    @Test func tasksAreLimited() {
        var library = library
        library.tasks = (0..<10).map { TaskItem(title: "Hesabat \($0)", createdAt: Self.created) }
        let found = PaletteResults.make(
            text: "hesabat",
            hits: library.tasks.map { SearchHit(kind: .task, id: $0.id) },
            library: library,
            sectionTitle: { Self.sectionTitles[$0]! },
            commands: [],
            locale: Self.locale
        )
        #expect(found.groups.first?.items.count == PaletteResults.maxTasks)
    }

    @Test func navigationMatchesFoldedNames() {
        #expect(results("rubluk").items == [.navigation(.project(reportProject.id))])
        #expect(results("ZENG").items == [.navigation(.tag(callTag.id))])
        #expect(results("bitenler").items == [.navigation(.section(.completed))])
    }

    @Test func namesStartingWithTheQueryComeFirst() {
        var library = library
        library.projects = [Project(name: "Ofis hesabatı", createdAt: Self.created), reportProject]
        let found = PaletteResults.make(
            text: "hesab",
            hits: [],
            library: library,
            sectionTitle: { Self.sectionTitles[$0]! },
            commands: [],
            locale: Self.locale
        )
        // Neither name starts with "hesab", so the alphabetical order stays.
        #expect(found.items == [.navigation(.project(library.projects[0].id)), .navigation(.project(reportProject.id))])

        let hesabProject = Project(name: "Hesablar", createdAt: Self.created)
        library.projects.append(hesabProject)
        let reordered = PaletteResults.make(
            text: "hesab",
            hits: [],
            library: library,
            sectionTitle: { Self.sectionTitles[$0]! },
            commands: [],
            locale: Self.locale
        )
        #expect(reordered.items.first == .navigation(.project(hesabProject.id)))
    }

    @Test func navigationIsLimited() {
        var library = library
        library.projects = (0..<8).map { Project(name: "Layihə \($0)", createdAt: Self.created) }
        let found = PaletteResults.make(
            text: "layihe",
            hits: [],
            library: library,
            sectionTitle: { Self.sectionTitles[$0]! },
            commands: [],
            locale: Self.locale
        )
        #expect(found.items.count == PaletteResults.maxNavigation)
    }

    @Test func commandsMatchTheirTitles() {
        #expect(results("yeni").items == [.command(.newTask), .command(.newProject)])
        #expect(results("bitmis").items == [.command(.toggleCompleted)])
        #expect(results("sazla").items == [.command(.settings)])
    }

    @Test func taskCommandsAreOnlyThereWhenOffered() {
        let general = Self.allCommands.filter { !$0.0.actsOnSelection }
        #expect(results("bitmis", commands: general).items.isEmpty)
        #expect(results("deadline", commands: general).items.isEmpty)
    }

    @Test func groupsComeInOrder() {
        // "hesab" finds a task, a project and nothing else.
        let found = results("hesab", hits: [SearchHit(kind: .task, id: reportTask.id)])
        #expect(found.groups.map(\.kind) == [.tasks, .navigation])
        #expect(found.items == [.task(reportTask.id), .navigation(.project(reportProject.id))])
    }

    @Test(arguments: ["xyz", "* ! ?"])
    func nothingMatches(_ text: String) {
        #expect(results(text).groups.isEmpty)
    }

    // MARK: - Notes (plan 005)

    static let minutes = Note(body: "# Görüş qeydləri\nBüdcə bölgüsü", createdAt: created)
    static let reading = Note(body: "Oxunacaqlar", createdAt: created)

    var libraryWithNotes: TaskLibrary {
        var library = library
        library.notes = [Self.minutes, Self.reading]
        library.tagIDsByNote = [Self.minutes.id: [callTag.id]]
        return library
    }

    func noteResults(_ text: String, hits: [SearchHit], commands: [(PaletteCommand, String)] = []) -> PaletteResults {
        PaletteResults.make(
            text: text,
            hits: hits,
            library: libraryWithNotes,
            sectionTitle: { Self.sectionTitles[$0]! },
            commands: commands,
            locale: Self.locale
        )
    }

    @Test func notesComeAfterTasksInTheirOwnGroup() {
        let found = noteResults("hesab", hits: [
            SearchHit(kind: .task, id: reportTask.id),
            SearchHit(kind: .note, id: Self.reading.id),
            SearchHit(kind: .note, id: UUID()), // deleted meanwhile
            SearchHit(kind: .note, id: Self.minutes.id),
        ])
        #expect(found.groups.map(\.kind) == [.tasks, .notes, .navigation])
        #expect(found.groups[0].items == [.task(reportTask.id)])
        #expect(found.groups[1].items == [.note(Self.reading.id), .note(Self.minutes.id)])
        #expect(found.items.prefix(3) == [.task(reportTask.id), .note(Self.reading.id), .note(Self.minutes.id)])
    }

    @Test func onlyTasksFoundMeansNoNotesGroup() {
        let found = noteResults("hesab", hits: [SearchHit(kind: .task, id: reportTask.id)])
        #expect(!found.groups.map(\.kind).contains(.notes))
        let onlyNotes = noteResults("oxunacaq", hits: [SearchHit(kind: .note, id: Self.reading.id)])
        #expect(onlyNotes.groups.map(\.kind) == [.notes])
    }

    @Test func notesAreLimited() {
        var library = library
        library.notes = (0..<9).map { Note(body: "Not \($0)", createdAt: Self.created) }
        let found = PaletteResults.make(
            text: "not",
            hits: library.notes.map { SearchHit(kind: .note, id: $0.id) },
            library: library,
            sectionTitle: { Self.sectionTitles[$0]! },
            commands: [],
            locale: Self.locale
        )
        #expect(found.groups.first { $0.kind == .notes }?.items.count == PaletteResults.maxNotes)
    }

    static let noteCommands: [(PaletteCommand, String)] = [
        (.newTask, "Yeni task"),
        (.newNote, "Yeni not"),
        (.newProject, "Yeni layihə"),
        (.settings, "Sazlamalar…"),
        (.editLinks, "Əlaqə…"),
        (.editNoteTags, "Teqlər…"),
        (.editNoteLinks, "Əlaqə…"),
        (.deleteNote, "Notu sil"),
    ]

    @Test func anEmptyFieldOffersNewNoteWithTheGeneralCommands() {
        let empty = noteResults("", hits: [], commands: Self.noteCommands)
        #expect(empty.groups.map(\.kind) == [.navigation, .commands])
        #expect(empty.groups[1].items == [
            .command(.newTask), .command(.newNote), .command(.newProject), .command(.settings),
        ])
    }

    @Test func noteCommandsMatchTheirTitlesWhenOffered() {
        #expect(noteResults("yeni", hits: [], commands: Self.noteCommands).items == [
            .command(.newTask), .command(.newNote), .command(.newProject),
        ])
        #expect(noteResults("teq", hits: [], commands: Self.noteCommands).items == [.command(.editNoteTags)])
        #expect(noteResults("elaqe", hits: [], commands: Self.noteCommands).items == [
            .command(.editLinks), .command(.editNoteLinks),
        ])
        #expect(noteResults("sil", hits: [], commands: Self.noteCommands).items == [.command(.deleteNote)])
        // No note selected: the app does not offer its commands, so nothing matches.
        let general = Self.noteCommands.filter { !$0.0.actsOnSelection }
        #expect(noteResults("sil", hits: [], commands: general).items.isEmpty)
        #expect(noteResults("teq", hits: [], commands: general).items.isEmpty)
    }

    // Plan 006: taking a task out of the app.

    @Test func savingAsPDFIsOfferedOnlyForASelectedTaskWhileTyping() {
        let withTask = Self.allCommands + [(.exportPDF, "PDF kimi saxla…")]
        #expect(results("pdf", hits: [], commands: withTask).items == [.command(.exportPDF)])
        #expect(results("saxla", hits: [], commands: withTask).items == [.command(.exportPDF)])
        // Not in the empty palette, and not when the app does not offer it (no task selected).
        #expect(!results("", hits: [], commands: withTask).items.contains(.command(.exportPDF)))
        #expect(results("pdf", hits: [], commands: Self.allCommands.filter { !$0.0.actsOnSelection }).items.isEmpty)
    }

    // Plan 008: the text of the selected task or note.

    @Test func aiCommandsAreOfferedOnlyWhenTheAppOffersThemAndWhileTyping() {
        let withText = Self.allCommands + [(.editWithAI, "AI ilə redaktə…"), (.suggestTitle, "Başlıq təklif et")]
        #expect(results("redakte", hits: [], commands: withText).items == [.command(.editWithAI)])
        #expect(results("ai", hits: [], commands: withText).items == [.command(.editWithAI)])
        #expect(results("basliq", hits: [], commands: withText).items == [.command(.suggestTitle)])
        // Not in the empty palette: they act on the selected item.
        #expect(PaletteCommand.editWithAI.actsOnSelection)
        #expect(PaletteCommand.suggestTitle.actsOnSelection)
        #expect(!results("", hits: [], commands: withText).items.contains(.command(.editWithAI)))
        #expect(!results("", hits: [], commands: withText).items.contains(.command(.suggestTitle)))
        // Nothing selected, or no text to work on: the app leaves them out.
        #expect(results("redakte", hits: [], commands: Self.allCommands).items.isEmpty)
        // A title needs a source: only editing is offered when there are no notes to suggest it from.
        let withoutSource = Self.allCommands + [(.editWithAI, "AI ilə redaktə…")]
        #expect(results("basliq", hits: [], commands: withoutSource).items.isEmpty)
    }

    @Test func sendingByMailIsOfferedOnlyWhenTheAppOffersIt() {
        let withTask = Self.allCommands + [(.shareByMail, "Mail ilə göndər…"), (.exportPDF, "PDF kimi saxla…")]
        #expect(results("mail", hits: [], commands: withTask).items == [.command(.shareByMail)])
        #expect(results("gonder", hits: [], commands: withTask).items == [.command(.shareByMail)])
        #expect(!results("", hits: [], commands: withTask).items.contains(.command(.shareByMail)))
        // No mail service: the app leaves the command out.
        let withoutMail = Self.allCommands + [(.exportPDF, "PDF kimi saxla…")]
        #expect(results("mail", hits: [], commands: withoutMail).items.isEmpty)
    }

    @Test func everyCommandIsGeneralOrActsOnTheSelection() {
        let general = PaletteCommand.allCases.filter { !$0.actsOnSelection }
        #expect(general == [
            .newTask, .newNote, .newProject, .settings, .filterGraph, .showGraphPeople, .showGraphTags,
            .showGraphProjects, .showPeople,
        ])
    }

    @Test func aNoteInTheCurrentViewStaysThere() {
        let library = libraryWithNotes
        #expect(PaletteResults.destination(for: Self.minutes, current: .section(.notes), library: library) == nil)
        #expect(PaletteResults.destination(for: Self.reading, current: .section(.notes), library: library) == nil)
        // The view of one of its tags lists it too (Q3).
        #expect(PaletteResults.destination(for: Self.minutes, current: .tag(callTag.id), library: library) == nil)
    }

    @Test func otherNotesGoToNotes() {
        let library = libraryWithNotes
        #expect(PaletteResults.destination(for: Self.reading, current: .tag(callTag.id), library: library) == .section(.notes))
        #expect(PaletteResults.destination(for: Self.minutes, current: .tag(UUID()), library: library) == .section(.notes))
        #expect(PaletteResults.destination(for: Self.minutes, current: .section(.today), library: library) == .section(.notes))
        #expect(PaletteResults.destination(for: Self.minutes, current: .project(homeProject.id), library: library) == .section(.notes))
        #expect(PaletteResults.destination(for: Self.minutes, current: nil, library: library) == .section(.notes))
    }

    // MARK: - Where a task is shown

    @Test func aTaskInTheCurrentViewStaysThere() {
        let rules = TaskViewRules(timeZone: .gmt)
        #expect(PaletteResults.destination(for: reportTask, currentView: .all, library: library, rules: rules, now: Self.created) == nil)
        #expect(PaletteResults.destination(for: reportTask, currentView: .tag(callTag.id), library: library, rules: rules, now: Self.created) == nil)
        #expect(PaletteResults.destination(for: doneTask, currentView: .completed, library: library, rules: rules, now: Self.created) == nil)
    }

    @Test func otherTasksGoToAllOrCompleted() {
        let rules = TaskViewRules(timeZone: .gmt)
        #expect(PaletteResults.destination(for: reportTask, currentView: .today, library: library, rules: rules, now: Self.created) == .section(.all))
        #expect(PaletteResults.destination(for: reportTask, currentView: .project(homeProject.id), library: library, rules: rules, now: Self.created) == .section(.all))
        #expect(PaletteResults.destination(for: doneTask, currentView: .all, library: library, rules: rules, now: Self.created) == .section(.completed))
        // Notes has no task view.
        #expect(PaletteResults.destination(for: reportTask, currentView: nil, library: library, rules: rules, now: Self.created) == .section(.all))
    }

    @Test func aNoteInItsProjectsViewStaysThere() {
        var minutes = Self.minutes
        minutes.projectID = homeProject.id
        let library = libraryWithNotes
        #expect(PaletteResults.destination(for: minutes, current: .project(homeProject.id), library: library) == nil)
        // Another project's view and the sections do not list it.
        #expect(PaletteResults.destination(for: minutes, current: .project(reportProject.id), library: library) == .section(.notes))
        #expect(PaletteResults.destination(for: minutes, current: .section(.all), library: library) == .section(.notes))
    }
}
