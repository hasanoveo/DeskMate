import Agent
import Core
import Foundation
import Synchronization
import Testing
@testable import MCP

/// Plan 025, step 3: what an MCP client may do at each access level, over invented data.
@MainActor
@Suite struct AgentToolboxTests {
    static let timeZone = TimeZone(identifier: "Asia/Baku")!
    static let now = Date(timeIntervalSince1970: 1_795_000_000)
    static let project = Project(name: "Ev", createdAt: now)
    static let note = Note(body: "Alış-veriş\nçörək, süd", createdAt: now)

    /// The level, changeable during a test as the user changes it in Settings.
    final class Level: Sendable {
        let value: Mutex<MCPAccess>
        init(_ access: MCPAccess) { value = Mutex(access) }
        func get() -> MCPAccess { value.withLock { $0 } }
        func set(_ access: MCPAccess) { value.withLock { $0 = access } }
    }

    let level = Level(.off)
    let store = LibraryAgentStore(
        library: TaskLibrary(projects: [project], notes: [note]), now: now, timeZone: timeZone, locale: Locale(identifier: "az")
    )
    var toolbox: AgentToolbox {
        let level = level
        return AgentToolbox(access: { level.get() }, data: store, writer: store, reads: AgentReadLog())
    }

    func names(_ toolbox: AgentToolbox) async -> Set<String> {
        Set(await toolbox.tools().map(\.name))
    }

    @Test func offOffersNothingAndRefuses() async throws {
        #expect(await names(toolbox).isEmpty)
        let result = try #require(await toolbox.call("create_task", arguments: #"{"title":"Süd al"}"#))
        #expect(result.isError)
        #expect(result.text.contains("turned this off"))
        #expect(store.library.tasks.isEmpty)
    }

    @Test func writeOffersWritingAndNamesOnly() async throws {
        level.set(.write)
        let toolbox = toolbox
        #expect(await names(toolbox) == [
            "create_task", "update_task", "create_note", "update_note", "link_task_and_note", "link_notes", "list_projects_and_tags",
        ])
        let created = try #require(await toolbox.call("create_task", arguments: #"{"title":"Süd al","project":"Ev","tags":["bazar"]}"#))
        #expect(!created.isError)
        #expect(store.library.tasks.map(\.title) == ["Süd al"])
        #expect(store.library.tasks[0].projectID == Self.project.id)
        #expect(store.finishedAnswers == 1)
        let search = try #require(await toolbox.call("search", arguments: #"{"query":"çörək"}"#))
        #expect(search.isError)
        #expect(search.text.contains("not read them"))
        let names = try #require(await toolbox.call("list_projects_and_tags", arguments: "{}"))
        #expect(!names.isError && names.text.contains("Ev"))
    }

    @Test func readAndWriteAlsoReads() async throws {
        level.set(.readAndWrite)
        let toolbox = toolbox
        #expect(await names(toolbox).isSuperset(of: ["search", "list_tasks", "get_task", "get_note", "list_notes"]))
        let search = try #require(await toolbox.call("search", arguments: #"{"query":"çörək"}"#))
        #expect(!search.isError && search.text.contains("Alış-veriş"))
        #expect(store.finishedAnswers == 0)
    }

    @Test func deletingAndMemoryAreNeverOffered() async {
        level.set(.readAndWrite)
        let toolbox = toolbox
        for name in ["delete_items", "remember", "forget", "no_such_tool"] {
            #expect(await toolbox.call(name, arguments: "{}") == nil)
            #expect(!(await names(toolbox)).contains(name))
        }
        #expect(Set(MCPAccess.neverOffered) == [.deleteItems, .remember, .forget])
    }

    @Test func aReplacedTextNeedsAnEarlierFullRead() async throws {
        level.set(.readAndWrite)
        let toolbox = toolbox
        let id = Self.note.id.uuidString
        let blind = try #require(await toolbox.call("update_note", arguments: #"{"id":"\#(id)","text":"Alış-veriş\nyalnız su"}"#))
        #expect(blind.isError)
        _ = await toolbox.call("get_note", arguments: #"{"id":"\#(id)"}"#)
        let informed = try #require(await toolbox.call("update_note", arguments: #"{"id":"\#(id)","text":"Alış-veriş\nyalnız su"}"#))
        #expect(!informed.isError)
        #expect(store.library.notes[0].body == "Alış-veriş\nyalnız su")
    }

    @Test func badArgumentsAreAnErrorResult() async throws {
        level.set(.write)
        let result = try #require(await toolbox.call("create_task", arguments: "{}"))
        #expect(result.isError)
    }

    @Test func theLevelIsReadOnEveryCall() async throws {
        let toolbox = toolbox
        level.set(.write)
        #expect(!(await names(toolbox)).isEmpty)
        level.set(.off)
        #expect(await names(toolbox).isEmpty)
        #expect(try #require(await toolbox.call("create_note", arguments: #"{"text":"Qeyd"}"#)).isError)
    }

    /// Plan 030, R4: with "write only", people's names come with the projects and tags, so Claude
    /// can pick the right one; their mail addresses never do, and items are still not read.
    @Test func writeShowsPeoplesNamesOnly() async throws {
        let leyla = Person(name: "Leyla Əliyeva", email: "leyla@example.com", createdAt: Self.now)
        var library = TaskLibrary(projects: [Self.project], notes: [Self.note])
        library.people = [leyla]
        let store = LibraryAgentStore(library: library, now: Self.now, timeZone: Self.timeZone, locale: Locale(identifier: "az"))
        let level = Level(.write)
        let toolbox = AgentToolbox(access: { level.get() }, data: store, writer: store, reads: AgentReadLog())
        let names = try #require(await toolbox.call("list_projects_and_tags", arguments: "{}"))
        #expect(names.text.contains("Leyla Əliyeva"))
        #expect(!names.text.contains("@"))
        let created = try #require(await toolbox.call("create_task", arguments: #"{"title":"Hesabat","people":["leyla əliyeva","Kamran"]}"#))
        #expect(!created.isError)
        #expect(!created.text.contains("@"))
        let task = try #require(store.library.tasks.first)
        #expect(store.library.people(ofTask: task.id, locale: Locale(identifier: "az")).map(\.name) == ["Kamran", "Leyla Əliyeva"])
        #expect(store.finishedAnswers == 1)
        let list = try #require(await toolbox.call("list_tasks", arguments: #"{"view":"all","person":"Kamran"}"#))
        #expect(list.isError)
    }
}
