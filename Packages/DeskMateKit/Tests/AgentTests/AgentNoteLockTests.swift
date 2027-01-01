import AI
import Core
import Foundation
import Testing
@testable import Agent

/// Plan 015, step 5: a locked note's text never reaches the model, and the agent neither changes
/// nor deletes the note. Its title, project and tags stay readable.
@MainActor
@Suite struct AgentNoteLockTests {
    static let secret = Note(body: "Bank kodları\nuydurma gizli mətn 1234", createdAt: Sample.now, isLocked: true)

    static var library: TaskLibrary {
        var library = Sample.library
        library.notes.append(secret)
        library.noteIDsByTask[Sample.book.id] = [secret.id]
        return library
    }

    let store = LibraryAgentStore(library: Self.library, now: Sample.now, timeZone: Sample.timeZone, locale: Locale(identifier: "az"))

    func run(_ name: String, _ arguments: String) async -> (content: String, json: [String: Any], changes: [AgentChange]) {
        let result = await AgentTool.run(AIToolCall(id: "c", name: name, arguments: arguments), data: store, writer: store, budget: nil)
        let json = (try? JSONSerialization.jsonObject(with: Data(result.content.utf8))) as? [String: Any] ?? [:]
        return (result.content, json, result.changes)
    }

    @Test func readingALockedNoteGivesNoText() async throws {
        let (content, json, _) = await run("get_note", #"{"id":"\#(Self.secret.id.uuidString)"}"#)
        #expect(!content.contains("gizli") && !content.contains("1234"))
        #expect(json["text"] == nil)
        let note = try #require(json["note"] as? [String: Any])
        #expect(note["title"] as? String == "Bank kodları")
        #expect(note["locked"] as? Bool == true)
    }

    @Test func listsAndLinkedNotesShowOnlyTheTitle() async {
        let (list, _, _) = await run("list_notes", "{}")
        #expect(list.contains("Bank kodları") && list.contains(#""locked":true"#))
        #expect(!list.contains("gizli"))
        let (task, _, _) = await run("get_task", #"{"id":"\#(Sample.book.id.uuidString)"}"#)
        #expect(task.contains("Bank kodları") && !task.contains("gizli"))
        // An unlocked note is read as before.
        let (open, _, _) = await run("get_note", #"{"id":"\#(Sample.meetingNote.id.uuidString)"}"#)
        #expect(open.contains("Mövzu: büdcə") && !open.contains("locked"))
    }

    @Test func aLockedNoteIsNeitherChangedNorDeleted() async {
        let id = Self.secret.id.uuidString
        let (_, update, updateChanges) = await run("update_note", #"{"id":"\#(id)","append_text":"əlavə","add_tags":["x"]}"#)
        #expect((update["error"] as? String)?.contains("locked") == true)
        #expect(updateChanges.isEmpty)
        let (_, delete, deleteChanges) = await run("delete_items", #"{"note_ids":["\#(id)"]}"#)
        #expect((delete["error"] as? String)?.contains("locked") == true)
        #expect(deleteChanges.isEmpty)
        #expect(store.library.note(id: Self.secret.id)?.body == Self.secret.body)
    }
}
