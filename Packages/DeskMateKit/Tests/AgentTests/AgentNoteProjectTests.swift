import AI
import Core
import Foundation
import Testing
@testable import Agent

/// A note's project in the agent's tools (plan 012, step 15, T9), over an invented library.
@MainActor
@Suite struct AgentNoteProjectTests {
    let store = LibraryAgentStore(library: Self.library, now: Sample.now, timeZone: Sample.timeZone, locale: Locale(identifier: "az"))

    /// The sample library with the meeting note in the sample project and a second, loose note.
    static let looseNote = Note(body: "Oxunacaqlar\nuydurma siyahı", createdAt: Sample.now.addingTimeInterval(-60))
    static var library: TaskLibrary {
        var library = Sample.library
        library.notes = library.notes.map { note in
            var note = note
            if note.id == Sample.meetingNote.id { note.projectID = Sample.project.id }
            return note
        }
        library.notes.append(looseNote)
        return library
    }

    func run(_ name: String, _ arguments: String) async -> (json: [String: Any], result: AgentToolResult) {
        let result = await AgentTool.run(AIToolCall(id: "c", name: name, arguments: arguments), data: store, writer: store)
        let json = (try? JSONSerialization.jsonObject(with: Data(result.content.utf8))) as? [String: Any] ?? [:]
        return (json, result)
    }

    func noteID(_ json: [String: Any]) throws -> UUID {
        let id = try #require(((json["note"] as? [String: Any])?["note"] as? [String: Any])?["id"] as? String)
        return try #require(UUID(uuidString: id))
    }

    // MARK: Reading

    @Test func getNoteAndListsNameTheProject() async throws {
        let (note, _) = await run("get_note", #"{"id":"\#(Sample.meetingNote.id.uuidString)"}"#)
        #expect((note["note"] as? [String: Any])?["project"] as? String == "Rüblük plan")

        let (list, _) = await run("list_notes", "{}")
        let notes = try #require(list["notes"] as? [[String: Any]])
        #expect(notes.map { $0["project"] as? String } == ["Rüblük plan", nil])
    }

    @Test func listNotesByProject() async throws {
        let (json, result) = await run("list_notes", #"{"project":"RUBLUK PLAN"}"#)
        #expect(json["project"] as? String == "Rüblük plan")
        #expect(json["count"] as? Int == 1)
        #expect(result.activity?.items.map(\.ref) == [.note(Sample.meetingNote.id)])
        // With a tag too: both must hold.
        let (both, _) = await run("list_notes", #"{"project":"Rüblük plan","tag":"zəng"}"#)
        #expect(both["count"] as? Int == 1)

        let (unknown, failed) = await run("list_notes", #"{"project":"Ofis köçü"}"#)
        #expect((unknown["error"] as? String)?.contains("Ofis köçü") == true)
        #expect(failed.activity?.failed == true)
    }

    // MARK: Writing

    @Test func createsANoteInAProject() async throws {
        let (json, result) = await run("create_note", #"{"text":"Plan qeydi","project":"rubluk plan"}"#)
        let id = try noteID(json)
        #expect(store.library.note(id: id)?.projectID == Sample.project.id)
        #expect(((json["note"] as? [String: Any])?["note"] as? [String: Any])?["project"] as? String == "Rüblük plan")
        #expect(result.changes.first?.kind == .created)
    }

    @Test func aMissingProjectCreatesNoNote() async {
        let before = store.library.notes.count
        let (json, result) = await run("create_note", #"{"text":"Mebel qeydi","project":"Ofis köçü"}"#)
        let error = json["error"] as? String ?? ""
        #expect(error.contains("Rüblük plan"))
        #expect(error.contains("ask the user"))
        #expect(result.changes.isEmpty)
        #expect(store.library.notes.count == before)
    }

    @Test func aNoteForATaskGetsTheTasksProject() async throws {
        let report = Sample.report.id.uuidString
        let (json, _) = await run("create_note", #"{"text":"Hesabat qeydi","task_id":"\#(report)"}"#)
        #expect(store.library.note(id: try noteID(json))?.projectID == Sample.project.id)

        let book = Sample.book.id.uuidString
        let (loose, _) = await run("create_note", #"{"text":"Kitab qeydi","task_id":"\#(book)"}"#)
        #expect(store.library.note(id: try noteID(loose))?.projectID == nil)
    }

    @Test func updateNoteSetsAndRemovesTheProject() async throws {
        let id = Self.looseNote.id.uuidString
        let (set, setResult) = await run("update_note", #"{"id":"\#(id)","project":"Rüblük plan"}"#)
        #expect(set["result"] as? String == "updated")
        #expect(set["changed"] as? [String] == ["project"])
        #expect(store.library.note(id: Self.looseNote.id)?.projectID == Sample.project.id)
        #expect(setResult.changes.map(\.kind) == [.changed([.project])])

        let (removed, _) = await run("update_note", #"{"id":"\#(id)","project":""}"#)
        #expect(removed["changed"] as? [String] == ["project"])
        #expect(store.library.note(id: Self.looseNote.id)?.projectID == nil)

        let (unknown, _) = await run("update_note", #"{"id":"\#(id)","project":"Ofis köçü"}"#)
        #expect((unknown["error"] as? String)?.contains("No project") == true)
    }
}
