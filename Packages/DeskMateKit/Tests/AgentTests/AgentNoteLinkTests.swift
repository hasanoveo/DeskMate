import AI
import Core
import Foundation
import Testing
@testable import Agent

/// Plan 023, step A7: the agent reads a note's linked notes and links or unlinks two notes.
@MainActor
@Suite struct AgentNoteLinkTests {
    static let ideas = Note(body: "İdeyalar\nuydurma siyahı", createdAt: Sample.now.addingTimeInterval(60))
    static let secret = Note(body: "Gizli plan\nuydurma mətn", createdAt: Sample.now.addingTimeInterval(120), isLocked: true)

    static var library: TaskLibrary {
        var library = Sample.library
        library.notes += [ideas, secret]
        return library
    }

    let store = LibraryAgentStore(library: Self.library, now: Sample.now, timeZone: Sample.timeZone, locale: Locale(identifier: "az"))

    func run(_ name: String, _ arguments: String) async -> (content: String, json: [String: Any], changes: [AgentChange]) {
        let result = await AgentTool.run(AIToolCall(id: "c", name: name, arguments: arguments), data: store, writer: store, budget: nil)
        let json = (try? JSONSerialization.jsonObject(with: Data(result.content.utf8))) as? [String: Any] ?? [:]
        return (result.content, json, result.changes)
    }

    var meeting: String { Sample.meetingNote.id.uuidString }
    var ideas: String { Self.ideas.id.uuidString }

    @Test func linksAndUnlinksTwoNotes() async throws {
        let linked = await run("link_notes", #"{"note_id":"\#(meeting)","other_note_id":"\#(ideas)"}"#)
        #expect(linked.json["result"] as? String == "linked")
        #expect((linked.json["other_note"] as? [String: Any])?["title"] as? String == "İdeyalar")
        #expect(store.library.noteIDs(linkedToNote: Sample.meetingNote.id) == [Self.ideas.id])
        #expect(store.library.noteIDs(linkedToNote: Self.ideas.id) == [Sample.meetingNote.id])
        #expect(linked.changes.map(\.item.ref) == [.note(Sample.meetingNote.id)])
        #expect(linked.changes.map(\.kind) == [.linked(AgentItem(ref: .note(Self.ideas.id), title: "İdeyalar"))])

        // The same pair the other way round is the same link.
        let again = await run("link_notes", #"{"note_id":"\#(ideas)","other_note_id":"\#(meeting)"}"#)
        #expect(again.json["result"] as? String == "unchanged")
        #expect(again.changes.isEmpty)

        let unlinked = await run("link_notes", #"{"note_id":"\#(ideas)","other_note_id":"\#(meeting)","unlink":true}"#)
        #expect(unlinked.json["result"] as? String == "unlinked")
        #expect(store.library.noteIDsByNote.isEmpty)
        #expect(store.edits.count == 2) // the repeated link wrote nothing
    }

    /// Plan 023, D1: "link this note to these four" is one call, so it does not use up the tool rounds.
    @Test func linksOneNoteToSeveralInOneCall() async throws {
        let secret = Self.secret.id.uuidString
        _ = await run("link_notes", #"{"note_id":"\#(meeting)","other_note_id":"\#(ideas)"}"#)
        let result = await run("link_notes", #"{"note_id":"\#(meeting)","other_note_ids":["\#(ideas)","\#(secret)","\#(secret)"]}"#)
        let others = try #require(result.json["other_notes"] as? [[String: Any]])
        #expect(others.map { $0["title"] as? String } == ["İdeyalar", "Gizli plan"])
        #expect(others.map { $0["result"] as? String } == ["unchanged", "linked"])
        #expect(result.changes.map(\.kind) == [.linked(AgentItem(ref: .note(Self.secret.id), title: "Gizli plan"))])
        #expect(store.library.noteIDs(linkedToNote: Sample.meetingNote.id) == [Self.ideas.id, Self.secret.id])

        let unlinked = await run("link_notes", #"{"note_id":"\#(meeting)","other_note_ids":["\#(ideas)","\#(secret)"],"unlink":true}"#)
        #expect((unlinked.json["other_notes"] as? [[String: Any]])?.map { $0["result"] as? String } == ["unlinked", "unlinked"])
        #expect(unlinked.changes.count == 2)
        #expect(store.library.noteIDsByNote.isEmpty)
    }

    @Test func severalLinksCountAgainstTheAnswersBudget() async throws {
        let budget = AgentWriteBudget(limit: 1)
        let call = AIToolCall(id: "c", name: "link_notes", arguments: #"{"note_id":"\#(meeting)","other_note_ids":["\#(ideas)","\#(Self.secret.id.uuidString)"]}"#)
        let result = await AgentTool.run(call, data: store, writer: store, budget: budget)
        #expect(result.content.contains("Too many changes"))
        #expect(store.edits.isEmpty)
    }

    @Test func aNoteShowsItsLinkedNotes() async throws {
        _ = await run("link_notes", #"{"note_id":"\#(meeting)","other_note_id":"\#(ideas)"}"#)
        let note = await run("get_note", #"{"id":"\#(meeting)"}"#)
        let linked = try #require(note.json["linked_notes"] as? [[String: Any]])
        #expect(linked.map { $0["title"] as? String } == ["İdeyalar"])
        #expect(linked.first?["id"] as? String == ideas)
        // Its tasks are still listed apart; a note without linked notes has no such list.
        #expect((note.json["linked_tasks"] as? [[String: Any]])?.count == 1)
        let unlinked = await run("get_note", #"{"id":"\#(Self.secret.id.uuidString)"}"#)
        #expect(unlinked.json["linked_notes"] == nil)
    }

    @Test func wrongTargetsAreRejected() async {
        let task = Sample.book.id.uuidString
        let cases: [(String, String)] = [
            (#"{"note_id":"\#(meeting)","other_note_id":"\#(meeting)"}"#, "itself"),
            (#"{"note_id":"\#(meeting)","other_note_id":"\#(task)"}"#, "a task's id"),
            (#"{"note_id":"\#(meeting)"}"#, "Give other_note_id"),
            (#"{"note_id":"\#(meeting)","other_note_ids":7}"#, "must be a list"),
            // One wrong id in the list changes nothing, not even the right ones.
            (#"{"note_id":"\#(meeting)","other_note_ids":["\#(ideas)","\#(task)"]}"#, "a task's id"),
            (#"{"note_id":"\#(meeting)","other_note_ids":["\#(ideas)","\#(meeting)"]}"#, "itself"),
            (#"{"note_id":"\#(meeting)","other_note_id":"\#(UUID().uuidString)"}"#, "No note has"),
            (#"{"note_id":"\#(meeting)","other_note_id":"\#(ideas)","unlink":"maybe"}"#, "true or false"),
        ]
        for (arguments, message) in cases {
            let result = await run("link_notes", arguments)
            #expect((result.json["error"] as? String)?.contains(message) == true, "\(arguments)")
            #expect(result.changes.isEmpty)
        }
        #expect(store.edits.isEmpty)
    }

    @Test func aLockedNoteIsLinkedByItsTitleOnly() async throws {
        // A link is not the note's text: it is made as for a task (plan 015 keeps the text away).
        let secret = Self.secret.id.uuidString
        let linked = await run("link_notes", #"{"note_id":"\#(meeting)","other_note_id":"\#(secret)"}"#)
        #expect(linked.json["result"] as? String == "linked")
        #expect(!linked.content.contains("uydurma mətn"))
        let note = await run("get_note", #"{"id":"\#(meeting)"}"#)
        #expect(note.content.contains("Gizli plan") && !note.content.contains("uydurma mətn"))
    }

    @Test func deletingANoteDropsItsNoteLinks() async throws {
        _ = await run("link_notes", #"{"note_id":"\#(meeting)","other_note_id":"\#(ideas)"}"#)
        _ = try await store.perform(.delete(taskIDs: [], noteIDs: [Self.ideas.id]))
        #expect(store.library.noteIDsByNote.isEmpty)
    }
}
