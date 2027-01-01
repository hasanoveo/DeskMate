import AI
import Core
import Foundation
import Testing
@testable import Agent

/// Plan 010, steps 2–3: the writing tools over an invented library in memory.
@MainActor
@Suite struct AgentWriteToolTests {
    let store = LibraryAgentStore(library: Sample.library, now: Sample.now, timeZone: Sample.timeZone, locale: Locale(identifier: "az"))

    func write(_ name: String, _ arguments: String, budget: AgentWriteBudget? = nil) async -> (json: [String: Any], changes: [AgentChange]) {
        let result = await AgentTool.run(AIToolCall(id: "c", name: name, arguments: arguments), data: store, writer: store, budget: budget)
        let json = (try? JSONSerialization.jsonObject(with: Data(result.content.utf8))) as? [String: Any] ?? [:]
        return (json, result.changes)
    }

    func task(_ json: [String: Any]) -> [String: Any] {
        (json["task"] as? [String: Any])?["task"] as? [String: Any] ?? [:]
    }

    func createdTask(_ json: [String: Any]) throws -> TaskItem {
        let id = try #require((task(json)["id"] as? String).flatMap(UUID.init(uuidString:)))
        return try #require(store.library.task(id: id))
    }

    // MARK: Schemas

    /// T1: schemas a model of any provider can read.
    @Test func schemasUseOnlySimpleKeywords() throws {
        let allowed: Set<String> = ["type", "properties", "required", "enum", "items", "description"]
        func check(_ value: Any, isProperties: Bool = false) {
            if let object = value as? [String: Any] {
                for (key, child) in object {
                    if !isProperties { #expect(allowed.contains(key), "unexpected keyword \(key)") }
                    check(child, isProperties: !isProperties && key == "properties")
                }
            } else if let list = value as? [Any] {
                list.forEach { check($0) }
            }
        }
        for tool in AgentTool.definitions(of: AgentTool.allCases) {
            let schema = try #require(try JSONSerialization.jsonObject(with: Data(tool.parameters.utf8)) as? [String: Any])
            #expect(schema["type"] as? String == "object")
            check(schema)
        }
        #expect(AgentTool.writingTools.allSatisfy { $0.writes })
        #expect(AgentTool.readingTools.allSatisfy { !$0.writes })
    }

    // MARK: create_task

    @Test func createsATaskWithEverything() async throws {
        let (json, changes) = await write("create_task", ##"""
        {"title":"  Sifarişi təsdiqlə ","deadline":"sabah 15:00","priority":"high","project":"rubluk plan",
         "tags":["#iş","Zeng"],"notes":"## Qeyd","checklist":["Qiymət","Çatdırılma"]}
        """##)
        #expect(json["result"] as? String == "created")
        let task = try createdTask(json)
        #expect(task.title == "Sifarişi təsdiqlə")
        #expect(task.deadline == Deadline(day: Sample.today.adding(days: 1), time: TimeOfDay(hour: 15)))
        #expect(task.priority == .high)
        #expect(task.projectID == Sample.project.id)
        #expect(task.notes == "## Qeyd")
        let tags = store.library.tags(ofTask: task.id, locale: Locale(identifier: "az")).map(\.name)
        #expect(Set(tags) == ["iş", "zəng"])
        #expect(store.library.tags.count == 2) // "zəng" is reused, "iş" is new
        #expect(store.library.subtasks(ofTask: task.id).map(\.title) == ["Qiymət", "Çatdırılma"])
        #expect(changes == [AgentChange(.created, AgentItem(ref: .task(task.id), title: "Sifarişi təsdiqlə"))])
        // The result is the task as get_task shows it, with the checklist ids.
        let checklist = try #require((json["task"] as? [String: Any])?["checklist"] as? [[String: Any]])
        #expect(checklist.allSatisfy { $0["id"] is String })
    }

    @Test func aMissingProjectIsNeverCreated() async {
        let (json, changes) = await write("create_task", #"{"title":"Mebel sifarişi","project":"Ofis köçü"}"#)
        let error = json["error"] as? String ?? ""
        #expect(error.contains("Rüblük plan"))
        #expect(error.contains("ask the user"))
        #expect(changes.isEmpty)
        #expect(store.edits.isEmpty)
        #expect(store.library.projects.count == 1)
    }

    @Test(arguments: [
        ("2026-12-05", Deadline(day: LocalDay(year: 2026, month: 12, day: 5)!)),
        ("2026-12-05 09:30", Deadline(day: LocalDay(year: 2026, month: 12, day: 5)!, time: TimeOfDay(hour: 9, minute: 30))),
        ("2026-12-05T09:30:00", Deadline(day: LocalDay(year: 2026, month: 12, day: 5)!, time: TimeOfDay(hour: 9, minute: 30))),
        ("tomorrow", Deadline(day: LocalDay(year: 2026, month: 11, day: 29)!)),
        ("cüməyə", Deadline(day: LocalDay(year: 2026, month: 12, day: 4)!)),
    ])
    func readsDeadlinesLikeTheApp(text: String, expected: Deadline) async throws {
        let (json, _) = await write("create_task", #"{"title":"Sınaq","deadline":"\#(text)"}"#)
        #expect(try createdTask(json).deadline == expected)
    }

    @Test func rejectsWhatItCannotRead() async {
        let cases = [
            #"{"title":"Sınaq","deadline":"bir gün"}"#,
            #"{"title":"   "}"#,
            #"{"deadline":"sabah"}"#,
            #"{"title":"Sınaq","priority":"urgent"}"#,
            #"{"title":"Sınaq","tags":[1,2]}"#,
            #"not json"#,
        ]
        for arguments in cases {
            let (json, changes) = await write("create_task", arguments)
            #expect(json["error"] is String, "\(arguments)")
            #expect(changes.isEmpty)
        }
        #expect(store.edits.isEmpty)
    }

    @Test func aSingleTextCountsAsAList() async throws {
        let (json, _) = await write("create_task", #"{"title":"Sınaq","tags":"iş"}"#)
        let task = try createdTask(json)
        #expect(store.library.tags(ofTask: task.id, locale: Locale(identifier: "az")).map(\.name) == ["iş"])
    }

    @Test func withoutAWriterNothingIsWritten() async {
        let result = await AgentTool.run(AIToolCall(id: "c", name: "create_task", arguments: #"{"title":"Sınaq"}"#), data: store)
        #expect(result.content.contains("error"))
        #expect(store.edits.isEmpty)
    }

    @Test func theBudgetStopsAnAnswer() async {
        let budget = AgentWriteBudget(limit: 2)
        for index in 1...3 {
            let (json, _) = await write("create_task", #"{"title":"Sınaq \#(index)"}"#, budget: budget)
            #expect(((json["error"] as? String)?.contains("Too many") ?? false) == (index == 3))
        }
        #expect(store.edits.count == 2)
    }

    // MARK: update_task

    @Test func updatesEveryField() async throws {
        let report = Sample.report.id.uuidString
        let mətn = Sample.steps[1].id.uuidString
        let (json, changes) = await write("update_task", ##"""
        {"id":"\##(report)","title":"Hesabatı göndər","deadline":"","priority":"normal","project":"",
         "add_tags":["#təcili"],"remove_tags":["ZƏNG"],"append_notes":"- imzala","add_checklist":["Göndər"],
         "check":["\##(mətn)"]}
        """##)
        #expect(json["result"] as? String == "updated")
        let task = try #require(store.library.task(id: Sample.report.id))
        #expect(task.title == "Hesabatı göndər")
        #expect(task.deadline == nil)
        #expect(task.priority == .normal)
        #expect(task.projectID == nil)
        #expect(task.notes == "## Plan\n- rəqəmləri yoxla\n\n- imzala")
        #expect(store.library.tags(ofTask: task.id, locale: Locale(identifier: "az")).map(\.name) == ["təcili"])
        #expect(store.library.tags.map(\.name).contains("zəng")) // still on the meeting task and the note
        let steps = store.library.subtasks(ofTask: task.id)
        #expect(steps.map(\.title) == ["Cədvəl", "Mətn", "Göndər"])
        #expect(steps.map(\.isCompleted) == [true, true, false])
        let item = AgentItem(ref: .task(task.id), title: "Hesabatı göndər")
        #expect(changes == [AgentChange(.changed([.title, .deadline, .priority, .project, .tags, .notes, .checklist]), item)])
        #expect(Set(json["changed"] as? [String] ?? []) == ["title", "deadline", "priority", "project", "tags", "notes", "checklist"])
    }

    @Test func completesAndReopens() async throws {
        let id = Sample.book.id.uuidString
        let (done, doneChanges) = await write("update_task", #"{"id":"\#(id)","completed":true}"#)
        #expect(done["changed"] as? [String] == ["completed"])
        #expect(doneChanges.map(\.kind) == [.completed])
        #expect(store.library.task(id: Sample.book.id)?.isCompleted == true)
        let (open, openChanges) = await write("update_task", #"{"id":"\#(id)","completed":"false"}"#)
        #expect(open["result"] as? String == "updated")
        #expect(openChanges.map(\.kind) == [.reopened])
    }

    @Test func anUnneededChangeIsReportedAsUnchanged() async {
        let (json, changes) = await write("update_task", #"{"id":"\#(Sample.book.id.uuidString)","completed":false}"#)
        #expect(json["result"] as? String == "unchanged")
        #expect(changes.isEmpty)
    }

    @Test func rejectsWrongTargets() async {
        let note = Sample.meetingNote.id.uuidString
        let book = Sample.book.id.uuidString
        let cases: [(String, String)] = [
            (#"{"id":"\#(note)","completed":true}"#, "a note's id"),
            (#"{"id":"\#(UUID().uuidString)","completed":true}"#, "No task has"),
            (#"{"id":"Kitab oxu","completed":true}"#, "task id"),
            (#"{"id":"\#(book)"}"#, "at least one"),
            (#"{"id":"\#(book)","remove_tags":["zəng"]}"#, "no tag"),
            (#"{"id":"\#(book)","check":["\#(Sample.steps[0].id.uuidString)"]}"#, "checklist"),
            (#"{"id":"\#(book)","completed":"yes"}"#, "true or false"),
            (#"{"id":"\#(book)","title":""}"#, "empty"),
            (#"{"id":"\#(book)","project":"Yoxdur"}"#, "No project"),
        ]
        for (arguments, expected) in cases {
            let (json, _) = await write("update_task", arguments)
            #expect((json["error"] as? String)?.contains(expected) == true, "\(arguments)")
        }
        #expect(store.edits.isEmpty)
    }

    // MARK: Notes (step 3)

    func note(_ json: [String: Any]) throws -> Note {
        let id = try #require(((json["note"] as? [String: Any])?["note"] as? [String: Any])?["id"] as? String)
        let uuid = try #require(UUID(uuidString: id))
        return try #require(store.library.note(id: uuid))
    }

    @Test func createsANoteWithTagsAndALink() async throws {
        let report = Sample.report.id.uuidString
        let (json, changes) = await write("create_note", ##"{"text":"Zəng qeydi\n- qiymət soruş","tags":["#zəng","müştəri"],"task_id":"\##(report)"}"##)
        #expect(json["result"] as? String == "created")
        let note = try note(json)
        #expect(note.title == "Zəng qeydi")
        #expect(note.body == "Zəng qeydi\n- qiymət soruş")
        #expect(Set(store.library.tags(ofNote: note.id, locale: Locale(identifier: "az")).map(\.name)) == ["zəng", "müştəri"])
        #expect(store.library.taskIDs(ofNote: note.id) == [Sample.report.id])
        let item = AgentItem(ref: .note(note.id), title: "Zəng qeydi")
        #expect(changes == [
            AgentChange(.created, item),
            AgentChange(.linked(AgentItem(ref: .task(Sample.report.id), title: Sample.report.title)), item),
        ])
    }

    @Test func appendsToANoteWithoutReplacingIt() async throws {
        let id = Sample.meetingNote.id.uuidString
        let (json, changes) = await write("update_note", #"{"id":"\#(id)","append_text":"Qərar: büdcə təsdiqlənib","add_tags":["qərar"],"remove_tags":["zəng"]}"#)
        #expect(json["result"] as? String == "updated")
        let note = try #require(store.library.note(id: Sample.meetingNote.id))
        #expect(note.body == "Görüş qeydləri\nMövzu: büdcə\n\nQərar: büdcə təsdiqlənib")
        #expect(store.library.tags(ofNote: note.id, locale: Locale(identifier: "az")).map(\.name) == ["qərar"])
        #expect(changes.map(\.kind) == [.changed([.text, .tags])])
        // Its text is replaced only after reading it (plan 021; AgentReplaceTests).
        let (replace, _) = await write("update_note", #"{"id":"\#(id)","text":"Yeni mətn"}"#)
        #expect((replace["error"] as? String)?.contains("Read all of the note") == true)
    }

    @Test func linksAndUnlinks() async throws {
        let book = Sample.book.id.uuidString
        let note = Sample.meetingNote.id.uuidString
        let (linked, linkChanges) = await write("link_task_and_note", #"{"task_id":"\#(book)","note_id":"\#(note)"}"#)
        #expect(linked["result"] as? String == "linked")
        #expect(store.library.taskIDs(ofNote: Sample.meetingNote.id).contains(Sample.book.id))
        #expect(linkChanges.map(\.item.ref) == [.task(Sample.book.id)])
        let (again, againChanges) = await write("link_task_and_note", #"{"task_id":"\#(book)","note_id":"\#(note)"}"#)
        #expect(again["result"] as? String == "unchanged")
        #expect(againChanges.isEmpty)
        let (unlinked, unlinkChanges) = await write("link_task_and_note", #"{"task_id":"\#(book)","note_id":"\#(note)","unlink":true}"#)
        #expect(unlinked["result"] as? String == "unlinked")
        #expect(!store.library.taskIDs(ofNote: Sample.meetingNote.id).contains(Sample.book.id))
        #expect(unlinkChanges.map(\.kind) == [.unlinked(AgentItem(ref: .note(Sample.meetingNote.id), title: Sample.meetingNote.title))])
        #expect(store.edits.count == 2) // the repeated link wrote nothing
    }

    @Test func noteToolsRejectWrongTargets() async {
        let task = Sample.book.id.uuidString
        let note = Sample.meetingNote.id.uuidString
        let cases: [(String, String, String)] = [
            ("create_note", #"{"text":"  "}"#, "required"),
            ("create_note", #"{"text":"Qeyd","task_id":"\#(note)"}"#, "a note's id"),
            ("update_note", #"{"id":"\#(task)","append_text":"x"}"#, "a task's id"),
            ("update_note", #"{"id":"\#(UUID().uuidString)","append_text":"x"}"#, "No note has"),
            ("update_note", #"{"id":"\#(note)","remove_tags":["yoxdur"]}"#, "no tag"),
            ("link_task_and_note", #"{"task_id":"\#(note)","note_id":"\#(task)"}"#, "a note's id"),
            ("link_task_and_note", #"{"task_id":"\#(task)","note_id":"\#(note)","unlink":"maybe"}"#, "true or false"),
        ]
        for (name, arguments, expected) in cases {
            let (json, _) = await write(name, arguments)
            #expect((json["error"] as? String)?.contains(expected) == true, "\(name) \(arguments)")
        }
        #expect(store.edits.isEmpty)
    }

    @Test func noteWritesCountAgainstTheBudget() async {
        let budget = AgentWriteBudget(limit: 1)
        _ = await write("create_note", #"{"text":"Bir"}"#, budget: budget)
        let (json, _) = await write("create_note", #"{"text":"İki"}"#, budget: budget)
        #expect((json["error"] as? String)?.contains("Too many") == true)
        #expect(store.library.notes.count == 2)
    }
}

/// Plan 010, T22: an item the user is typing in is left alone.
@MainActor
@Suite struct AgentEditingTests {
    let store = LibraryAgentStore(library: Sample.library, now: Sample.now, timeZone: Sample.timeZone, locale: Locale(identifier: "az"))

    func run(_ name: String, _ arguments: String) async -> AgentToolResult {
        await AgentTool.run(AIToolCall(id: "c", name: name, arguments: arguments), data: store, writer: store, confirm: { _ in true })
    }

    @Test func theItemBeingEditedIsNotChanged() async {
        store.editing = .task(Sample.book.id)
        let update = await run("update_task", #"{"id":"\#(Sample.book.id.uuidString)","completed":true}"#)
        #expect(update.content.contains("editing \\\"Kitab oxu\\\" right now"))
        let delete = await run("delete_items", #"{"task_ids":["\#(Sample.book.id.uuidString)"]}"#)
        #expect(delete.content.contains("right now"))
        store.editing = .note(Sample.meetingNote.id)
        let append = await run("update_note", #"{"id":"\#(Sample.meetingNote.id.uuidString)","append_text":"x"}"#)
        #expect(append.content.contains("right now"))
        #expect(store.edits.isEmpty)
    }

    @Test func otherItemsCanStillBeChanged() async {
        store.editing = .task(Sample.book.id)
        let update = await run("update_task", #"{"id":"\#(Sample.meeting.id.uuidString)","completed":true}"#)
        #expect(update.changes.map(\.kind) == [.completed])
        let link = await run("link_task_and_note", #"{"task_id":"\#(Sample.book.id.uuidString)","note_id":"\#(Sample.meetingNote.id.uuidString)"}"#)
        #expect(link.changes.count == 1) // a link does not touch the text being typed
    }
}
