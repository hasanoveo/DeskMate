import Foundation
import Testing
@testable import Core

@Suite struct WidgetContentTests {
    static let utc = TimeZone(identifier: "UTC")!
    // Thursday, 26 November 2026, 10:00 UTC.
    static let now = Date(timeIntervalSince1970: 1_795_687_200)
    static let today = LocalDay(year: 2026, month: 11, day: 26)!

    static func task(
        _ title: String, day offset: Int? = nil, time: String? = nil, high: Bool = false,
        project: UUID? = nil, done: Bool = false, created: Int = 0
    ) -> TaskItem {
        TaskItem(
            title: title,
            deadline: offset.map { Deadline(day: today.adding(days: $0), time: time.flatMap(TimeOfDay.init(storageString:))) },
            priority: high ? .high : .normal,
            projectID: project,
            completedAt: done ? now : nil,
            createdAt: now.addingTimeInterval(TimeInterval(created))
        )
    }

    /// Formatters may use narrow no-break spaces ("3:00 PM"); compare with plain spaces.
    static func plain(_ text: String) -> String {
        text.replacingOccurrences(of: "\u{202F}", with: " ").replacingOccurrences(of: "\u{00A0}", with: " ")
    }

    static func snapshot(_ library: TaskLibrary, language: String = "en") -> WidgetSnapshot {
        WidgetSnapshot.make(library: library, locale: Locale(identifier: language))
    }

    static func list(
        _ snapshot: WidgetSnapshot, _ source: WidgetTaskSource, limit: Int = 10
    ) -> WidgetTaskList {
        WidgetTaskList.make(snapshot: snapshot, source: source, limit: limit, now: now, timeZone: utc)
    }

    // MARK: - Tasks

    @Test func todayIsSortedAsInTheApp() {
        let library = TaskLibrary(tasks: [
            Self.task("Later today", day: 0, time: "17:30"),
            Self.task("Overdue", day: -2),
            Self.task("Untimed today", day: 0),
            Self.task("Soon today", day: 0, time: "15:00"),
            Self.task("Tomorrow", day: 1),
            Self.task("Done", day: 0, done: true),
            Self.task("No deadline"),
        ])
        let snapshot = Self.snapshot(library)
        let rules = TaskViewRules(timeZone: Self.utc)
        let app = rules.tasks(library.tasks, in: .today, now: Self.now).map(\.title)
        let widget = Self.list(snapshot, .today)
        #expect(widget.rows.map(\.title) == app)
        #expect(widget.rows.map(\.title) == ["Overdue", "Soon today", "Later today", "Untimed today"])
    }

    @Test func todayShowsOnlyTimesForTodayAndWordsForOverdueDays() {
        let snapshot = Self.snapshot(TaskLibrary(tasks: [
            Self.task("Overdue", day: -2, time: "09:00"),
            Self.task("Morning", day: 0, time: "08:00"),
            Self.task("Afternoon", day: 0, time: "15:00"),
            Self.task("Untimed", day: 0),
        ]))
        let rows = Self.list(snapshot, .today).rows
        #expect(rows.map { $0.deadline.map(Self.plain) } == ["2 days overdue", "8:00 AM", "3:00 PM", nil])
        #expect(rows.map(\.status) == [.overdue, .overdue, .today, nil])
    }

    @Test func overdueReadsInAzerbaijani() {
        let snapshot = Self.snapshot(TaskLibrary(tasks: [Self.task("Hesabat", day: -2)]), language: "az")
        #expect(Self.list(snapshot, .today).rows.first?.deadline == "2 gün gecikib")
        let timed = Self.snapshot(TaskLibrary(tasks: [Self.task("Zəng", day: 0, time: "15:00")]), language: "az")
        #expect(Self.list(timed, .today).rows.first?.deadline == "15:00")
    }

    @Test func upcomingShowsDayAndTime() {
        let snapshot = Self.snapshot(TaskLibrary(tasks: [
            Self.task("Friday", day: 1, time: "15:00"),
            Self.task("Saturday", day: 2),
            Self.task("Today", day: 0),
        ]))
        let rows = Self.list(snapshot, .upcoming).rows
        #expect(rows.map(\.title) == ["Friday", "Saturday"])
        #expect(rows.map { $0.deadline.map(Self.plain) } == ["tomorrow 3:00 PM", "Saturday"])
        #expect(rows.map(\.status) == [.later, .later])
    }

    @Test func projectAndTagListsAndTheirNames() {
        let project = Project(name: "Home", createdAt: Self.now)
        let tag = Tag(name: "urgent", createdAt: Self.now)
        let inProject = Self.task("In project", day: 0, project: project.id)
        let tagged = Self.task("Tagged", high: true)
        let library = TaskLibrary(
            tasks: [inProject, tagged, Self.task("Other")],
            projects: [project], tags: [tag], tagIDsByTask: [tagged.id: [tag.id]]
        )
        let snapshot = Self.snapshot(library)
        let projectList = Self.list(snapshot, .project(project.id))
        #expect(projectList.name == "Home")
        #expect(projectList.rows.map(\.title) == ["In project"])
        #expect(projectList.rows.first?.deadline == "today")
        let tagList = Self.list(snapshot, .tag(tag.id))
        #expect(tagList.name == "urgent")
        #expect(tagList.rows.map(\.title) == ["Tagged"])
        #expect(tagList.rows.first?.isHighPriority == true)
    }

    @Test func aDeletedProjectOrTagFallsBackToToday() {
        let snapshot = Self.snapshot(TaskLibrary(tasks: [Self.task("Due", day: 0)]))
        let list = Self.list(snapshot, .project(UUID()))
        #expect(list.source == .today)
        #expect(list.name == nil)
        #expect(list.rows.map(\.title) == ["Due"])
        #expect(Self.list(snapshot, .tag(UUID())).source == .today)
    }

    @Test func rowsThatDoNotFitAreCounted() {
        let snapshot = Self.snapshot(TaskLibrary(tasks: (0..<5).map { Self.task("T\($0)", day: 0, created: $0) }))
        let list = Self.list(snapshot, .today, limit: 3)
        #expect(list.rows.map(\.title) == ["T0", "T1", "T2"])
        #expect(list.moreCount == 2)
        #expect(list.totalCount == 5)
        #expect(Self.list(snapshot, .today, limit: 10).moreCount == 0)
    }

    @Test func refreshesAtTodaysDeadlinesAndAtMidnight() {
        let snapshot = Self.snapshot(TaskLibrary(tasks: [
            Self.task("Past", day: 0, time: "08:00"),
            Self.task("Soon", day: 0, time: "15:00"),
            Self.task("Tomorrow", day: 1, time: "09:00"),
            Self.task("Untimed", day: 0),
        ]))
        let dates = WidgetTaskList.refreshDates(snapshot: snapshot, after: Self.now, timeZone: Self.utc)
        let calendar = TaskViewRules(timeZone: Self.utc).calendar
        let fifteen = Deadline(day: Self.today, time: TimeOfDay(hour: 15)).dueDate(in: calendar)
        let midnight = Self.today.adding(days: 1).startDate(in: calendar)
        // The untimed task passes at midnight too: one date, not two.
        #expect(dates == [fifteen, midnight])
    }

    // MARK: - Snapshot

    @Test func snapshotHoldsOpenTasksSortedNamesAndTheLanguage() throws {
        let b = Project(name: "Bağ", createdAt: Self.now)
        let a = Project(name: "Ağac", createdAt: Self.now)
        let library = TaskLibrary(tasks: [Self.task("Open"), Self.task("Done", done: true)], projects: [b, a])
        let snapshot = Self.snapshot(library, language: "az")
        #expect(snapshot.tasks.map(\.title) == ["Open"])
        #expect(snapshot.projects.map(\.name) == ["Ağac", "Bağ"])
        #expect(snapshot.language == "az")
        let decoded = try #require(WidgetSnapshot.decoded(from: snapshot.encoded()))
        #expect(decoded == snapshot)
    }

    @Test func anotherFormatIsNotRead() throws {
        var snapshot = Self.snapshot(TaskLibrary())
        snapshot.version = WidgetSnapshot.currentVersion + 1
        #expect(WidgetSnapshot.decoded(from: try snapshot.encoded()) == nil)
        #expect(WidgetSnapshot.decoded(from: Data("not json".utf8)) == nil)
    }

    // MARK: - Notes

    @Test func aLockedNotesTextIsNeverWritten() throws {
        let secret = Note(body: "Bank\nPIN is 0000", createdAt: Self.now, isLocked: true)
        let snapshot = Self.snapshot(TaskLibrary(notes: [secret]))
        #expect(snapshot.notes.first?.title == "Bank")
        #expect(snapshot.notes.first?.body == "")
        let file = String(decoding: try snapshot.encoded(), as: UTF8.self)
        #expect(!file.contains("PIN"))
        let content = try #require(WidgetNoteContent.make(snapshot: snapshot, noteID: secret.id, now: Self.now, timeZone: Self.utc))
        #expect(content.isLocked)
        #expect(content.body == "")
    }

    @Test func noteBodyIsPlainWithMarksForListsAndBoxes() {
        let body = """
            # Plan

            Some **bold** and _italic_ text.

            - first
            - [ ] open box
            - [x] done box
            ![photo](deskmate:6F9619FF-8B86-D011-B42D-00C04FC964FF)
            [report.pdf](deskmate:1F9619FF-8B86-D011-B42D-00C04FC964FF)

            ---
            > quoted
            """
        #expect(WidgetNoteText.body(of: body, maxLength: 1_000) == """
            Some bold and italic text.
            • first
            ☐ open box
            ☑ done box
            quoted
            """)
    }

    @Test func noteBodyIsCut() {
        let body = "Title\n" + String(repeating: "word ", count: 1_000)
        #expect(WidgetNoteText.body(of: body, maxLength: 50).count == 50)
    }

    @Test func chosenNoteOrTheLatest() throws {
        let old = Note(body: "Old", createdAt: Self.now.addingTimeInterval(-86_400))
        let new = Note(body: "New\nText", createdAt: Self.now.addingTimeInterval(-60))
        let snapshot = Self.snapshot(TaskLibrary(notes: [old, new]))
        let chosen = try #require(WidgetNoteContent.make(snapshot: snapshot, noteID: old.id, now: Self.now, timeZone: Self.utc))
        #expect(chosen.title == "Old")
        #expect(chosen.moment == "yesterday")
        let latest = try #require(WidgetNoteContent.make(snapshot: snapshot, noteID: nil, now: Self.now, timeZone: Self.utc))
        #expect(latest.title == "New")
        #expect(latest.body == "Text")
        #expect(Self.plain(latest.moment) == "9:59 AM")
        let deleted = WidgetNoteContent.make(snapshot: snapshot, noteID: UUID(), now: Self.now, timeZone: Self.utc)
        #expect(deleted?.id == new.id)
        #expect(WidgetNoteContent.make(snapshot: Self.snapshot(TaskLibrary()), noteID: nil, now: Self.now) == nil)
    }

    // MARK: - Notes widget (plan 033)

    static func notes(
        _ snapshot: WidgetSnapshot, _ source: WidgetNoteSource, limit: Int = 10
    ) -> WidgetNoteList {
        WidgetNoteList.make(snapshot: snapshot, source: source, limit: limit, now: now, timeZone: utc)
    }

    @Test func notesListIsRecentFirstWithLocksAndMoments() {
        let old = Note(body: "Old", createdAt: Self.now.addingTimeInterval(-86_400))
        let locked = Note(body: "Bank\nPIN is 0000", createdAt: Self.now.addingTimeInterval(-3_600), isLocked: true)
        let empty = Note(body: "", createdAt: Self.now.addingTimeInterval(-60))
        let list = Self.notes(Self.snapshot(TaskLibrary(notes: [old, locked, empty])), .all)
        #expect(list.source == .all)
        #expect(list.name == nil)
        #expect(list.rows.map(\.title) == ["", "Bank", "Old"])
        #expect(list.rows.map(\.isLocked) == [false, true, false])
        #expect(list.rows.map { Self.plain($0.moment) } == ["9:59 AM", "9:00 AM", "yesterday"])
        #expect(list.totalCount == 3)
        #expect(list.moreCount == 0)
    }

    @Test func notesOfAProjectOrATag() {
        let project = Project(name: "Garden", createdAt: Self.now)
        let tag = Tag(name: "ideas", createdAt: Self.now)
        let inProject = Note(body: "Seeds", createdAt: Self.now, projectID: project.id)
        let tagged = Note(body: "Pond", createdAt: Self.now.addingTimeInterval(-60))
        let other = Note(body: "Other", createdAt: Self.now.addingTimeInterval(-120))
        let library = TaskLibrary(
            projects: [project], tags: [tag], notes: [inProject, tagged, other], tagIDsByNote: [tagged.id: [tag.id]]
        )
        let snapshot = Self.snapshot(library)
        let byProject = Self.notes(snapshot, .project(project.id))
        #expect(byProject.name == "Garden")
        #expect(byProject.rows.map(\.title) == ["Seeds"])
        let byTag = Self.notes(snapshot, .tag(tag.id))
        #expect(byTag.name == "ideas")
        #expect(byTag.rows.map(\.title) == ["Pond"])
        let decoded = WidgetSnapshot.decoded(from: try! snapshot.encoded())
        #expect(decoded?.notes.first { $0.id == tagged.id }?.tagIDs == [tag.id])
        #expect(decoded?.notes.first { $0.id == inProject.id }?.projectID == project.id)
    }

    @Test func aDeletedProjectOrTagShowsAllNotes() {
        let snapshot = Self.snapshot(TaskLibrary(notes: [Note(body: "One", createdAt: Self.now)]))
        #expect(Self.notes(snapshot, .project(UUID())).source == .all)
        #expect(Self.notes(snapshot, .tag(UUID())).rows.map(\.title) == ["One"])
    }

    @Test func notesThatDoNotFitAreCounted() {
        let notes = (0..<6).map { Note(body: "Note \($0)", createdAt: Self.now.addingTimeInterval(TimeInterval(-$0 * 60))) }
        let list = Self.notes(Self.snapshot(TaskLibrary(notes: notes)), .all, limit: 4)
        #expect(list.rows.map(\.title) == ["Note 0", "Note 1", "Note 2", "Note 3"])
        #expect(list.moreCount == 2)
        #expect(list.totalCount == 6)
    }
}

@Suite struct WidgetStringsTests {
    let en = WidgetStrings(locale: Locale(identifier: "en"))
    let az = WidgetStrings(locale: Locale(identifier: "az"))

    @Test func listNamesAndEmptyLines() {
        #expect(en.listName(.today) == "Today")
        #expect(az.listName(.upcoming) == "Gələn")
        #expect(az.listName(.project(UUID())) == nil)
        #expect(en.empty(.today) == "No tasks for today")
        #expect(az.empty(.tag(UUID())) == "Bu teqdə açıq task yoxdur")
    }

    @Test func moreCountsInBothLanguages() {
        #expect(en.more(1) == "and 1 more")
        #expect(en.more(3) == "and 3 more")
        #expect(az.more(3) == "və daha 3")
    }

    @Test func buttons() {
        #expect(az.newTask == "Yeni task")
        #expect(az.complete == "Bitmiş kimi qeyd et")
        #expect(en.openApp == "Open DeskMate")
        #expect(az.newNote == "Yeni not")
    }

    @Test func notesListNamesAndEmptyLines() {
        #expect(az.notesListName(.all) == "Notlar")
        #expect(en.notesListName(.tag(UUID())) == nil)
        #expect(az.notesEmpty(.all) == "Hələ not yoxdur")
        #expect(en.notesEmpty(.project(UUID())) == "No notes in this project")
        #expect(az.notesEmpty(.tag(UUID())) == "Bu teqdə not yoxdur")
    }
}
