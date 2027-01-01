import AI
import Core
import Foundation
import Synchronization
import Testing
@testable import Agent

/// An invented library behind the data source; the search answers what it is told to.
final class FakeAgentData: AgentDataSource {
    let snapshotValue: AgentSnapshot
    private let state: Mutex<(hits: [SearchHit], searches: [(SearchQuery, Int, Int)])>

    init(_ snapshot: AgentSnapshot, hits: [SearchHit] = []) {
        snapshotValue = snapshot
        state = Mutex((hits, []))
    }

    var searches: [(query: SearchQuery, tasks: Int, notes: Int)] { state.withLock { $0.searches } }

    func snapshot() async -> AgentSnapshot { snapshotValue }

    func search(_ query: SearchQuery, taskLimit: Int, noteLimit: Int) async throws -> [SearchHit] {
        state.withLock { state in
            state.searches.append((query, taskLimit, noteLimit))
            return state.hits
        }
    }
}

/// Invented tasks and notes, on 28 November 2026 at 10:00 in Baku.
enum Sample {
    static let timeZone = TimeZone(identifier: "Asia/Baku")!
    static let now: Date = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar.date(from: DateComponents(year: 2026, month: 11, day: 28, hour: 10))!
    }()
    static let today = LocalDay(year: 2026, month: 11, day: 28)!

    static let project = Project(name: "Rüblük plan", createdAt: now)
    static let tag = Tag(name: "zəng", createdAt: now)
    static let report = TaskItem(
        title: "Hesabat hazırla", notes: "## Plan\n- rəqəmləri yoxla", deadline: Deadline(day: today, time: TimeOfDay(hour: 15)),
        priority: .high, projectID: project.id, createdAt: now
    )
    static let payment = TaskItem(title: "Gecikən ödəniş", deadline: Deadline(day: today.adding(days: -1)), createdAt: now)
    static let meeting = TaskItem(title: "Görüşə hazırlıq", deadline: Deadline(day: today.adding(days: 3)), createdAt: now)
    static let book = TaskItem(title: "Kitab oxu", createdAt: now)
    static let done = TaskItem(title: "Bitmiş iş", completedAt: now.addingTimeInterval(-3600), createdAt: now)
    static let meetingNote = Note(body: "Görüş qeydləri\nMövzu: büdcə", createdAt: now)
    static let steps = [
        Subtask(taskID: report.id, title: "Cədvəl", completedAt: now, position: 0, createdAt: now),
        Subtask(taskID: report.id, title: "Mətn", position: 1, createdAt: now),
    ]

    static var library: TaskLibrary {
        TaskLibrary(
            tasks: [report, payment, meeting, book, done],
            projects: [project],
            tags: [tag],
            tagIDsByTask: [report.id: [tag.id], meeting.id: [tag.id]],
            subtasksByTask: [report.id: steps],
            notes: [meetingNote],
            tagIDsByNote: [meetingNote.id: [tag.id]],
            noteIDsByTask: [report.id: [meetingNote.id]]
        )
    }

    static func snapshot(_ library: TaskLibrary = library) -> AgentSnapshot {
        AgentSnapshot(library: library, now: now, timeZone: timeZone, locale: Locale(identifier: "az"))
    }
}

@Suite struct AgentToolTests {
    func run(_ name: String, _ arguments: String, data: FakeAgentData = FakeAgentData(Sample.snapshot())) async -> (json: [String: Any], activity: AgentActivity?) {
        let result = await AgentTool.run(AIToolCall(id: "c", name: name, arguments: arguments), data: data)
        let json = (try? JSONSerialization.jsonObject(with: Data(result.content.utf8))) as? [String: Any] ?? [:]
        return (json, result.activity)
    }

    func ids(_ json: [String: Any], key: String = "tasks") -> [String] {
        (json[key] as? [[String: Any]] ?? []).compactMap { $0["id"] as? String }
    }

    @Test func fiveToolsWithObjectSchemas() throws {
        let definitions = AgentTool.definitions
        #expect(definitions.map(\.name) == ["search", "list_tasks", "get_task", "get_note", "list_notes", "list_projects_and_tags"])
        for tool in definitions {
            let schema = try #require(try JSONSerialization.jsonObject(with: Data(tool.parameters.utf8)) as? [String: Any])
            #expect(schema["type"] as? String == "object")
            #expect(!tool.description.isEmpty)
        }
    }

    @Test(arguments: [("today", TaskView.today), ("upcoming", .upcoming), ("all", .all), ("completed", .completed)])
    func listsMatchTheAppsViews(name: String, view: TaskView) async {
        let (json, activity) = await run("list_tasks", #"{"view":"\#(name)"}"#)
        let expected = Sample.snapshot().rules.tasks(Sample.library.tasks, in: view, now: Sample.now, tagIDsByTask: Sample.library.tagIDsByTask)
        #expect(ids(json) == expected.map(\.id.uuidString))
        #expect(json["count"] as? Int == expected.count)
        #expect(activity?.items.map(\.ref) == expected.map { .task($0.id) })
        #expect(activity?.failed == false)
    }

    @Test func aTaskSummaryCarriesWhatIsSet() async throws {
        let (json, _) = await run("list_tasks", #"{"view":"today"}"#)
        let tasks = try #require(json["tasks"] as? [[String: Any]])
        // Overdue first, as in the app.
        #expect(tasks.first?["title"] as? String == "Gecikən ödəniş")
        #expect(tasks.first?["overdue"] as? Bool == true)
        let report = try #require(tasks.first { $0["title"] as? String == "Hesabat hazırla" })
        #expect(report["deadline"] as? String == "2026-11-28")
        #expect(report["deadline_time"] as? String == "15:00")
        #expect(report["priority"] as? String == "high")
        #expect(report["project"] as? String == "Rüblük plan")
        #expect(report["tags"] as? [String] == ["zəng"])
        #expect(report["checklist"] as? String == "1/2")
        #expect(report["has_notes"] as? Bool == true)
        #expect(report["overdue"] == nil)
        #expect(report["completed"] == nil)
    }

    @Test func projectAndTagAreFoundByNameWithoutMarks() async {
        let (byProject, _) = await run("list_tasks", #"{"view":"all","project":"rubluk PLAN"}"#)
        #expect(ids(byProject) == [Sample.report.id.uuidString])
        #expect(byProject["project"] as? String == "Rüblük plan")
        let (byTag, _) = await run("list_tasks", ##"{"view":"all","tag":"#zeng"}"##)
        #expect(Set(ids(byTag)) == [Sample.report.id.uuidString, Sample.meeting.id.uuidString])
        #expect(byTag["tag"] as? String == "zəng")
    }

    @Test func unknownNamesAndViewsAreReportedToTheModel() async {
        for arguments in [#"{"view":"all","project":"Yoxdur"}"#, #"{"view":"all","tag":"yoxdur"}"#, #"{"view":"later"}"#] {
            let (json, activity) = await run("list_tasks", arguments)
            #expect(json["error"] is String)
            #expect(activity?.failed == true)
            #expect(activity?.items.isEmpty == true)
        }
    }

    @Test func aTaskIsReadInFull() async throws {
        let (json, activity) = await run("get_task", #"{"id":"\#(Sample.report.id.uuidString)"}"#)
        let task = try #require(json["task"] as? [String: Any])
        #expect(task["title"] as? String == "Hesabat hazırla")
        #expect(json["notes"] as? String == "## Plan\n- rəqəmləri yoxla")
        let steps = try #require(json["checklist"] as? [[String: Any]])
        #expect(steps.map { $0["title"] as? String } == ["Cədvəl", "Mətn"])
        #expect(steps.map { $0["done"] as? Bool } == [true, false])
        let linked = try #require(json["linked_notes"] as? [[String: Any]])
        #expect(linked.first?["id"] as? String == Sample.meetingNote.id.uuidString)
        #expect(linked.first?["title"] as? String == "Görüş qeydləri")
        #expect(activity?.items == [AgentItem(ref: .task(Sample.report.id), title: "Hesabat hazırla")])
    }

    @Test func aCompletedTaskSaysWhen() async throws {
        let (json, _) = await run("get_task", #"{"id":"\#(Sample.done.id.uuidString)"}"#)
        let task = try #require(json["task"] as? [String: Any])
        #expect(task["completed"] as? String == "2026-11-28")
        #expect(json["notes"] == nil && json["checklist"] == nil && json["linked_notes"] == nil)
    }

    @Test func aNoteIsReadInFull() async throws {
        let (json, activity) = await run("get_note", #"{"id":"\#(Sample.meetingNote.id.uuidString)"}"#)
        let note = try #require(json["note"] as? [String: Any])
        #expect(note["title"] as? String == "Görüş qeydləri")
        #expect(note["tags"] as? [String] == ["zəng"])
        #expect(note["updated"] as? String == "2026-11-28")
        #expect(json["text"] as? String == "Görüş qeydləri\nMövzu: büdcə")
        let linked = try #require(json["linked_tasks"] as? [[String: Any]])
        #expect(linked.first?["title"] as? String == "Hesabat hazırla")
        #expect(activity?.items == [AgentItem(ref: .note(Sample.meetingNote.id), title: "Görüş qeydləri")])
    }

    @Test func missingAndMalformedIdsAreReported() async {
        for (tool, id) in [("get_task", UUID().uuidString), ("get_task", "abc"), ("get_note", Sample.report.id.uuidString), ("get_note", "")] {
            let (json, activity) = await run(tool, #"{"id":"\#(id)"}"#)
            #expect(json["error"] is String, "\(tool) \(id)")
            #expect(activity?.failed == true)
        }
    }

    @Test func searchReturnsTheIndexHitsThatStillExist() async throws {
        let data = FakeAgentData(Sample.snapshot(), hits: [
            SearchHit(kind: .note, id: Sample.meetingNote.id),
            SearchHit(kind: .task, id: UUID()),
            SearchHit(kind: .task, id: Sample.report.id),
        ])
        let (json, activity) = await run("search", #"{"query":"gorus"}"#, data: data)
        #expect(json["query"] as? String == "gorus")
        let results = try #require(json["results"] as? [[String: Any]])
        #expect(results.map { $0["type"] as? String } == ["note", "task"])
        #expect(activity?.query == "gorus")
        #expect(activity?.items.map(\.ref) == [.note(Sample.meetingNote.id), .task(Sample.report.id)])
        #expect(data.searches.first?.query == SearchQuery("gorus"))
        #expect(data.searches.first.map { [$0.tasks, $0.notes] } == [10, 10])
    }

    @Test func searchKindSetsTheLimits() async {
        let data = FakeAgentData(Sample.snapshot())
        _ = await run("search", #"{"query":"plan","kind":"tasks"}"#, data: data)
        _ = await run("search", #"{"query":"plan","kind":"notes"}"#, data: data)
        #expect(data.searches.map { [$0.tasks, $0.notes] } == [[20, 0], [0, 20]])
        let (json, activity) = await run("search", #"{"query":"plan","kind":"files"}"#, data: data)
        #expect(json["error"] is String)
        #expect(activity?.failed == true)
    }

    @Test func aQueryWithoutWordsFindsNothingWithoutSearching() async {
        let data = FakeAgentData(Sample.snapshot())
        let (json, activity) = await run("search", #"{"query":"*** ???"}"#, data: data)
        #expect((json["results"] as? [Any])?.isEmpty == true)
        #expect(activity?.items.isEmpty == true && activity?.failed == false)
        #expect(data.searches.isEmpty)
        let (missing, _) = await run("search", "{}", data: data)
        #expect(missing["error"] is String)
    }

    @Test func listsAndTextsAreCutAtTheirLimits() async throws {
        var library = Sample.library
        library.tasks = (0..<60).map { TaskItem(title: "Task \($0)", createdAt: Sample.now) }
        let long = TaskItem(title: "Uzun", notes: String(repeating: "ə", count: 9_000), createdAt: Sample.now)
        library.tasks.append(long)
        let data = FakeAgentData(Sample.snapshot(library))
        let (list, activity) = await run("list_tasks", #"{"view":"all"}"#, data: data)
        #expect(ids(list).count == 50)
        #expect(list["count"] as? Int == 61)
        #expect(list["truncated"] as? Bool == true)
        #expect(activity?.items.count == 50)
        let (task, _) = await run("get_task", #"{"id":"\#(long.id.uuidString)"}"#, data: data)
        #expect((task["notes"] as? String)?.count == 8_000)
        #expect(task["notes_truncated"] as? Bool == true)
    }

    @Test func allNotesAreListedNewestFirstWithoutTheirText() async throws {
        var library = Sample.library
        let older = Note(body: "Köhnə qeyd\nuydurma mətn", createdAt: Sample.now.addingTimeInterval(-86_400))
        library.notes.append(older)
        let data = FakeAgentData(Sample.snapshot(library))
        let (json, activity) = await run("list_notes", "{}", data: data)
        #expect(json["count"] as? Int == 2)
        let notes = try #require(json["notes"] as? [[String: Any]])
        #expect(notes.map { $0["title"] as? String } == ["Görüş qeydləri", "Köhnə qeyd"])
        #expect(notes.first?["tags"] as? [String] == ["zəng"])
        #expect(notes.allSatisfy { $0["text"] == nil })
        #expect(activity?.items.map(\.ref) == [.note(Sample.meetingNote.id), .note(older.id)])
        let (byTag, _) = await run("list_notes", #"{"tag":"ZENG"}"#, data: data)
        #expect(byTag["count"] as? Int == 1)
        #expect(byTag["tag"] as? String == "zəng")
        let (unknown, failed) = await run("list_notes", #"{"tag":"yoxdur"}"#, data: data)
        #expect(unknown["error"] is String)
        #expect(failed?.failed == true)
    }

    @Test func projectsAndTagsWithTheirOpenTasks() async throws {
        let (json, activity) = await run("list_projects_and_tags", "")
        let projects = try #require(json["projects"] as? [[String: Any]])
        #expect(projects.first?["name"] as? String == "Rüblük plan")
        #expect(projects.first?["open_tasks"] as? Int == 1)
        let tags = try #require(json["tags"] as? [[String: Any]])
        #expect(tags.first?["name"] as? String == "zəng")
        #expect(tags.first?["open_tasks"] as? Int == 2)
        #expect(activity?.items.isEmpty == true)
    }

    @Test func brokenArgumentsAndUnknownToolsAreReported() async {
        let (broken, brokenActivity) = await run("list_tasks", "[1, 2]")
        #expect(broken["error"] is String)
        #expect(brokenActivity?.failed == true)
        let (unknown, unknownActivity) = await run("delete_task", "{}")
        #expect(unknown["error"] is String)
        #expect(unknownActivity == nil)
    }
}

/// Plan 011, step 4: a long note is read in parts.
extension AgentToolTests {
    func book(_ count: Int = 20_000, locked: Bool = false) -> (Note, FakeAgentData) {
        // "ə" is one character for the model, two bytes in UTF-8: positions count characters.
        let body = "Kitab\n" + String(repeating: "ə", count: count - 6)
        var note = Note(body: body, createdAt: Sample.now)
        note.isLocked = locked
        var library = Sample.library
        library.notes.append(note)
        return (note, FakeAgentData(Sample.snapshot(library)))
    }

    @Test func aLongNoteIsReadInParts() async throws {
        let (note, data) = book()
        let id = note.id.uuidString
        let (first, _) = await run("get_note", #"{"id":"\#(id)"}"#, data: data)
        #expect((first["text"] as? String)?.count == 8_000)
        #expect((first["text"] as? String)?.hasPrefix("Kitab\n") == true)
        #expect(first["text_truncated"] as? Bool == true)
        #expect(first["start"] as? Int == 0)
        #expect(first["length"] as? Int == 20_000)
        #expect(first["next_start"] as? Int == 8_000)

        let (middle, _) = await run("get_note", #"{"id":"\#(id)","start":8000}"#, data: data)
        #expect((middle["text"] as? String)?.count == 8_000)
        #expect(middle["next_start"] as? Int == 16_000)

        // The last part: written as text, as some models do.
        let (last, _) = await run("get_note", #"{"id":"\#(id)","start":"16000"}"#, data: data)
        #expect((last["text"] as? String)?.count == 4_000)
        #expect(last["text_truncated"] == nil)
        #expect(last["next_start"] == nil)
        #expect(last["start"] as? Int == 16_000)
        #expect(last["length"] as? Int == 20_000)
    }

    @Test func aShortNoteHasNoParts() async throws {
        let (json, _) = await run("get_note", #"{"id":"\#(Sample.meetingNote.id.uuidString)","start":0}"#)
        #expect(json["text"] as? String == "Görüş qeydləri\nMövzu: büdcə")
        #expect(json["start"] == nil && json["length"] == nil && json["next_start"] == nil)
    }

    @Test func aStartOutsideTheTextIsReported() async throws {
        let (note, data) = book()
        for start in ["20000", "-1", "\"abc\"", "1.5"] {
            let (json, activity) = await run("get_note", #"{"id":"\#(note.id.uuidString)","start":\#(start)}"#, data: data)
            #expect(json["error"] is String, "\(start)")
            #expect(activity?.failed == true)
        }
    }

    @Test func aLockedNoteGivesNoPartsAndNoLength() async throws {
        let (note, data) = book(locked: true)
        let (json, _) = await run("get_note", #"{"id":"\#(note.id.uuidString)"}"#, data: data)
        #expect(json["text"] == nil)
        #expect(json["length"] == nil && json["next_start"] == nil)
        let (later, _) = await run("get_note", #"{"id":"\#(note.id.uuidString)","start":8000}"#, data: data)
        #expect(later["error"] is String)
    }
}
