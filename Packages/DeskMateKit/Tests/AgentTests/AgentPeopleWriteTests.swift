import AI
import Core
import Foundation
import Testing
@testable import Agent

/// Plan 030, step 1: people on the tasks and notes the agent and Claude write, by name.
@MainActor
@Suite struct AgentPeopleWriteTests {
    static let leyla = Person(name: "Leyla Əliyeva", email: "leyla@example.com", createdAt: Sample.now)
    static let nigar = Person(name: "Nigar Səfərova", createdAt: Sample.now)

    let store: LibraryAgentStore
    let az = Locale(identifier: "az")

    init() {
        var library = Sample.library
        library.people = [Self.leyla, Self.nigar]
        library.personIDsByTask = [Sample.report.id: [Self.leyla.id]]
        library.personIDsByNote = [Sample.meetingNote.id: [Self.nigar.id]]
        store = LibraryAgentStore(library: library, now: Sample.now, timeZone: Sample.timeZone, locale: az)
    }

    func write(_ name: String, _ arguments: String) async -> (json: [String: Any], changes: [AgentChange]) {
        let result = await AgentTool.run(AIToolCall(id: "c", name: name, arguments: arguments), data: store, writer: store)
        let json = (try? JSONSerialization.jsonObject(with: Data(result.content.utf8))) as? [String: Any] ?? [:]
        return (json, result.changes)
    }

    func createdID(_ json: [String: Any], _ key: String) -> UUID? {
        // The item as get_task / get_note shows it: {"task": {"task": {...}, ...}}.
        let outer = json[key] as? [String: Any]
        guard let text = ((outer?[key] as? [String: Any]) ?? outer)?["id"] as? String else { return nil }
        return UUID(uuidString: text)
    }

    func names(ofTask id: UUID) -> [String] { store.library.people(ofTask: id, locale: az).map(\.name) }
    func names(ofNote id: UUID) -> [String] { store.library.people(ofNote: id, locale: az).map(\.name) }

    @Test func aNewTaskTakesAnExistingPersonByNameAndANewOne() async throws {
        let (json, _) = await write("create_task", #"{"title":"Hesabatı göndər","people":["  leyla əliyeva ","Kamran Quliyev",""]}"#)
        #expect(json["result"] as? String == "created")
        let id = try #require(createdID(json, "task"))
        #expect(names(ofTask: id) == ["Kamran Quliyev", "Leyla Əliyeva"])
        // Leyla is reused, Kamran is new and has no mail address.
        #expect(store.library.people.count == 3)
        #expect(store.library.people.first { $0.name == "Kamran Quliyev" }?.email == "")
    }

    @Test func aNewNoteTakesPeople() async throws {
        let (json, _) = await write("create_note", #"{"text":"Zəng qeydi","people":["Nigar Səfərova"]}"#)
        let id = try #require(createdID(json, "note"))
        #expect(names(ofNote: id) == ["Nigar Səfərova"])
        #expect(store.library.people.count == 2)
    }

    @Test func updatingATaskAddsAndTakesOffPeople() async {
        let id = Sample.report.id.uuidString
        let (json, changes) = await write("update_task", #"{"id":"\#(id)","add_people":["Nigar Səfərova"],"remove_people":["LEYLA ƏLİYEVA"]}"#)
        #expect(json["result"] as? String == "updated")
        #expect(json["changed"] as? [String] == ["people"])
        #expect(names(ofTask: Sample.report.id) == ["Nigar Səfərova"])
        // Taken off a task, a person stays in the list (plan 029, P1).
        #expect(store.library.people.contains { $0.id == Self.leyla.id })
        #expect(changes == [AgentChange(.changed([.people]), AgentItem(ref: .task(Sample.report.id), title: Sample.report.title))])
    }

    @Test func updatingANoteAddsAndTakesOffPeople() async {
        let id = Sample.meetingNote.id.uuidString
        let (json, _) = await write("update_note", #"{"id":"\#(id)","add_people":["Leyla Əliyeva"],"remove_people":["Nigar Səfərova"]}"#)
        #expect(json["result"] as? String == "updated")
        #expect(json["changed"] as? [String] == ["people"])
        #expect(names(ofNote: Sample.meetingNote.id) == ["Leyla Əliyeva"])
    }

    @Test func addingSomeoneWhoIsThereChangesNothing() async {
        let id = Sample.report.id.uuidString
        let (json, changes) = await write("update_task", #"{"id":"\#(id)","add_people":["Leyla Əliyeva"]}"#)
        #expect(json["result"] as? String == "unchanged")
        #expect(changes.isEmpty)
    }

    @Test func takingOffSomeoneWhoIsNotThereIsRejected() async {
        let task = Sample.report.id.uuidString
        let (json, _) = await write("update_task", #"{"id":"\#(task)","remove_people":["Nigar Səfərova"]}"#)
        let error = json["error"] as? String ?? ""
        #expect(error.contains("no person \"Nigar Səfərova\""))
        #expect(error.contains("Leyla Əliyeva"))
        // The person's mail address is never in the message (R7).
        #expect(!error.contains("@"))

        let note = Sample.meetingNote.id.uuidString
        let (noteJSON, _) = await write("update_note", #"{"id":"\#(note)","remove_people":["Leyla Əliyeva"]}"#)
        #expect((noteJSON["error"] as? String)?.contains("The note has no person") == true)

        let book = Sample.book.id.uuidString
        let (bookJSON, _) = await write("update_task", #"{"id":"\#(book)","remove_people":["Leyla Əliyeva"]}"#)
        #expect((bookJSON["error"] as? String)?.contains("It has no people.") == true)
        #expect(store.edits.isEmpty)
    }

    @Test func theToolsOfferPeopleFields() throws {
        func properties(_ tool: AgentTool) throws -> [String: Any] {
            let definition = try #require(AgentTool.definitions(of: [tool]).first)
            let schema = try #require(try JSONSerialization.jsonObject(with: Data(definition.parameters.utf8)) as? [String: Any])
            return schema["properties"] as? [String: Any] ?? [:]
        }
        #expect(try properties(.createTask)["people"] != nil)
        #expect(try properties(.createNote)["people"] != nil)
        for tool in [AgentTool.updateTask, .updateNote] {
            #expect(try properties(tool)["add_people"] != nil)
            #expect(try properties(tool)["remove_people"] != nil)
        }
    }
}
