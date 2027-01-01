import AI
import Core
import Foundation
import Testing
@testable import Agent

/// Plan 021, step 2: a task's notes and a note's text replaced whole — only after the agent read all
/// of it, as it is now, in the same answer.
@MainActor
@Suite struct AgentReplaceTests {
    static let locked = Note(body: "Bank kodları\nuydurma gizli mətn 1234", createdAt: Sample.now, isLocked: true)
    /// Longer than one part of `get_note` (two parts and a bit).
    static let long = Note(
        body: "Uzun not\n" + String(repeating: "uydurma mətn ", count: 1_500),
        createdAt: Sample.now
    )

    static var library: TaskLibrary {
        var library = Sample.library
        library.notes += [locked, long]
        return library
    }

    let store = LibraryAgentStore(library: Self.library, now: Sample.now, timeZone: Sample.timeZone, locale: Locale(identifier: "az"))
    /// One answer's log.
    let reads = AgentReadLog()

    func run(_ name: String, _ arguments: String) async -> (json: [String: Any], changes: [AgentChange]) {
        let result = await AgentTool.run(
            AIToolCall(id: "c", name: name, arguments: arguments), data: store, writer: store, budget: nil, reads: reads
        )
        let json = (try? JSONSerialization.jsonObject(with: Data(result.content.utf8))) as? [String: Any] ?? [:]
        return (json, result.changes)
    }

    func error(_ json: [String: Any]) -> String { json["error"] as? String ?? "" }

    @Test func taskNotesAreReplacedAfterReading() async throws {
        let id = Sample.report.id.uuidString
        let (unread, unreadChanges) = await run("update_task", #"{"id":"\#(id)","notes":"Yeni qeyd"}"#)
        #expect(error(unread).contains("Read the task with get_task first"))
        #expect(unreadChanges.isEmpty)

        _ = await run("get_task", #"{"id":"\#(id)"}"#)
        let (both, _) = await run("update_task", #"{"id":"\#(id)","notes":"Yeni","append_notes":"Əlavə"}"#)
        #expect(error(both).contains("not both"))

        let (json, changes) = await run("update_task", #"{"id":"\#(id)","notes":"  Məqsəd: hesabatı göndərmək.\n\n- Rəqəmləri yoxla ","add_tags":["hesabat"]}"#)
        #expect(json["result"] as? String == "updated")
        #expect(store.library.task(id: Sample.report.id)?.notes == "Məqsəd: hesabatı göndərmək.\n\n- Rəqəmləri yoxla")
        #expect(changes.map(\.kind) == [.changed([.tags, .notes])] || changes.map(\.kind) == [.changed([.notes, .tags])])

        // The result showed the new notes: they can be replaced again, and emptied.
        let (empty, _) = await run("update_task", #"{"id":"\#(id)","notes":""}"#)
        #expect(empty["result"] as? String == "updated")
        #expect(store.library.task(id: Sample.report.id)?.notes == "")
    }

    @Test func notesChangedSinceReadingAreNotReplaced() async throws {
        let id = Sample.report.id.uuidString
        _ = await run("get_task", #"{"id":"\#(id)"}"#)
        // The user adds to the notes meanwhile.
        var changes = TaskChanges()
        changes.appendNotes = "İstifadəçinin yeni sətri"
        _ = try store.perform(.updateTask(id: Sample.report.id, changes))
        let (json, _) = await run("update_task", #"{"id":"\#(id)","notes":"Köhnə oxunuşdan"}"#)
        #expect(error(json).contains("Read the task with get_task first"))
        #expect(store.library.task(id: Sample.report.id)?.notes.contains("İstifadəçinin yeni sətri") == true)
    }

    @Test func aNotesTextIsReplacedAfterReading() async throws {
        let id = Sample.meetingNote.id.uuidString
        _ = await run("get_note", #"{"id":"\#(id)"}"#)
        let (blank, _) = await run("update_note", #"{"id":"\#(id)","text":"  "}"#)
        #expect(error(blank).contains("cannot be empty"))
        let (both, _) = await run("update_note", #"{"id":"\#(id)","text":"Yeni","append_text":"Əlavə"}"#)
        #expect(error(both).contains("not both"))
        let (json, changes) = await run("update_note", #"{"id":"\#(id)","text":"Büdcə görüşü\n\n- Mövzu: büdcə"}"#)
        #expect(json["result"] as? String == "updated")
        #expect(store.library.note(id: Sample.meetingNote.id)?.body == "Büdcə görüşü\n\n- Mövzu: büdcə")
        #expect(changes.map(\.kind).count == 1)
    }

    @Test func aLongNoteIsReplacedOnlyWhenReadToTheEnd() async throws {
        let id = Self.long.id.uuidString
        // Only the last part, not from the start.
        let (lastOnly, _) = await run("get_note", #"{"id":"\#(id)","start":16000}"#)
        #expect(lastOnly["error"] == nil)
        let (skipped, _) = await run("update_note", #"{"id":"\#(id)","text":"Qısa"}"#)
        #expect(error(skipped).contains("Read all of the note"))

        let (first, _) = await run("get_note", #"{"id":"\#(id)"}"#)
        let (early, _) = await run("update_note", #"{"id":"\#(id)","text":"Qısa"}"#)
        #expect(error(early).contains("Read all of the note"))
        var next = first["next_start"] as? Int
        while let start = next {
            next = await run("get_note", #"{"id":"\#(id)","start":\#(start)}"#).json["next_start"] as? Int
        }
        let (json, _) = await run("update_note", #"{"id":"\#(id)","text":"Uzun not\nQısa"}"#)
        #expect(json["result"] as? String == "updated")
        #expect(store.library.note(id: Self.long.id)?.body == "Uzun not\nQısa")
    }

    @Test func aLockedNoteIsNeverReplaced() async {
        let id = Self.locked.id.uuidString
        _ = await run("get_note", #"{"id":"\#(id)"}"#)
        let (json, changes) = await run("update_note", #"{"id":"\#(id)","text":"Başqa mətn"}"#)
        #expect(error(json).contains("locked"))
        #expect(changes.isEmpty)
        #expect(store.library.note(id: Self.locked.id)?.body == Self.locked.body)
    }

    /// Without a log (no answer to keep one), nothing is replaced.
    @Test func withoutALogNothingIsReplaced() async {
        let id = Sample.report.id.uuidString
        _ = await AgentTool.run(AIToolCall(id: "r", name: "get_task", arguments: #"{"id":"\#(id)"}"#), data: store)
        let result = await AgentTool.run(
            AIToolCall(id: "c", name: "update_task", arguments: #"{"id":"\#(id)","notes":"Yeni"}"#), data: store, writer: store
        )
        #expect(result.content.contains("Read the task with get_task first"))
    }
}
