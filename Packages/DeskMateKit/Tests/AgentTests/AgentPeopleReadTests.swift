import AI
import Core
import Foundation
import Testing
@testable import Agent

/// Plan 030, step 2: the reading tools show the people of tasks and notes by name, never their
/// mail addresses, and list them with the projects and tags.
@MainActor
@Suite struct AgentPeopleReadTests {
    static let leyla = Person(name: "Leyla Əliyeva", email: "leyla@example.com", createdAt: Sample.now)
    static let nigar = Person(name: "Nigar Səfərova", email: "nigar@example.com", createdAt: Sample.now)
    static let orxan = Person(name: "Orxan", createdAt: Sample.now)

    let store: LibraryAgentStore

    init() {
        var library = Sample.library
        library.people = [Self.nigar, Self.orxan, Self.leyla]
        library.personIDsByTask = [Sample.report.id: [Self.leyla.id, Self.nigar.id], Sample.meeting.id: [Self.leyla.id], Sample.done.id: [Self.leyla.id]]
        library.personIDsByNote = [Sample.meetingNote.id: [Self.nigar.id]]
        store = LibraryAgentStore(library: library, now: Sample.now, timeZone: Sample.timeZone, locale: Locale(identifier: "az"))
    }

    func run(_ name: String, _ arguments: String) async -> (text: String, json: [String: Any]) {
        let result = await AgentTool.run(AIToolCall(id: "c", name: name, arguments: arguments), data: store)
        let json = (try? JSONSerialization.jsonObject(with: Data(result.content.utf8))) as? [String: Any] ?? [:]
        return (result.content, json)
    }

    @Test func itemsShowTheirPeopleByName() async {
        let task = await run("get_task", #"{"id":"\#(Sample.report.id.uuidString)"}"#)
        #expect((task.json["task"] as? [String: Any])?["people"] as? [String] == ["Leyla Əliyeva", "Nigar Səfərova"])
        let note = await run("get_note", #"{"id":"\#(Sample.meetingNote.id.uuidString)"}"#)
        #expect((note.json["note"] as? [String: Any])?["people"] as? [String] == ["Nigar Səfərova"])
        // A task without people has no field at all.
        let book = await run("get_task", #"{"id":"\#(Sample.book.id.uuidString)"}"#)
        #expect((book.json["task"] as? [String: Any])?["people"] == nil)
    }

    @Test func listsAreFilteredByAPerson() async {
        let tasks = await run("list_tasks", #"{"view":"all","person":"leyla əliyeva"}"#)
        #expect(tasks.json["person"] as? String == "Leyla Əliyeva")
        let titles = (tasks.json["tasks"] as? [[String: Any]] ?? []).compactMap { $0["title"] as? String }
        #expect(Set(titles) == [Sample.report.title, Sample.meeting.title]) // the completed one is not in "all"
        let done = await run("list_tasks", #"{"view":"completed","person":"Leyla Əliyeva"}"#)
        #expect(done.json["count"] as? Int == 1)

        let notes = await run("list_notes", #"{"person":"Nigar Səfərova"}"#)
        #expect(notes.json["count"] as? Int == 1)
        let none = await run("list_notes", #"{"person":"Orxan"}"#)
        #expect(none.json["count"] as? Int == 0)

        let unknown = await run("list_tasks", #"{"view":"all","person":"Kamran"}"#)
        #expect((unknown.json["error"] as? String)?.contains("No person is named \"Kamran\"") == true)
    }

    @Test func peopleAreListedWithProjectsAndTags() async {
        let groups = await run("list_projects_and_tags", "{}")
        let people = groups.json["people"] as? [[String: Any]] ?? []
        #expect(people.compactMap { $0["name"] as? String } == ["Leyla Əliyeva", "Nigar Səfərova", "Orxan"])
        #expect(people.compactMap { $0["open_tasks"] as? Int } == [2, 1, 0])
    }

    @Test func noMailAddressEverGoesOut() async {
        let calls: [(String, String)] = [
            ("get_task", #"{"id":"\#(Sample.report.id.uuidString)"}"#),
            ("get_note", #"{"id":"\#(Sample.meetingNote.id.uuidString)"}"#),
            ("list_tasks", #"{"view":"all"}"#),
            ("list_tasks", #"{"view":"completed"}"#),
            ("list_notes", "{}"),
            ("list_projects_and_tags", "{}"),
        ]
        for (name, arguments) in calls {
            let output = await run(name, arguments)
            #expect(!output.text.contains("@"), "\(name)")
            #expect(!output.text.contains("example.com"), "\(name)")
        }
    }

    @Test func theDescriptionsMentionPeople() throws {
        func properties(_ tool: AgentTool) throws -> [String: Any] {
            let definition = try #require(AgentTool.definitions(of: [tool]).first)
            let schema = try #require(try JSONSerialization.jsonObject(with: Data(definition.parameters.utf8)) as? [String: Any])
            return schema["properties"] as? [String: Any] ?? [:]
        }
        #expect(try properties(.listTasks)["person"] != nil)
        #expect(try properties(.listNotes)["person"] != nil)
        let list = try #require(AgentTool.definitions(of: [.listProjectsAndTags]).first)
        #expect(list.description.contains("people"))
    }
}
