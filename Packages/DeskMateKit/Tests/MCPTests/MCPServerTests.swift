import Agent
import Foundation
import Testing
@testable import MCP

/// Plan 025, step 2: the MCP messages a tools-only server answers.
@Suite struct MCPServerTests {
    /// Offers one invented tool that echoes its arguments, and fails on `{"fail":true}`.
    struct EchoToolbox: MCPToolbox {
        func tools() async -> [MCPToolDescriptor] {
            [MCPToolDescriptor(
                name: "echo", description: "Echoes.", inputSchema: #"{"type":"object","properties":{"text":{"type":"string"}}}"#,
                readOnly: true, destructive: false
            )]
        }

        func call(_ name: String, arguments: String) async -> MCPToolResult? {
            guard name == "echo" else { return nil }
            return MCPToolResult(text: arguments, isError: arguments.contains("\"fail\":true"))
        }
    }

    let server = MCPServer(name: "deskmate", version: "1.0", instructions: "Invented instructions.", toolbox: EchoToolbox())

    func answer(_ line: String) async throws -> [String: Any] {
        let text = try #require(await server.handle(line))
        #expect(!text.contains("\n"))
        return try #require(try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
    }

    func errorCode(_ json: [String: Any]) -> Int? {
        (json["error"] as? [String: Any])?["code"] as? Int
    }

    @Test func initializeEchoesAKnownVersion() async throws {
        let json = try await answer(
            #"{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"test","version":"0"}}}"#
        )
        #expect(json["id"] as? Int == 1)
        let result = try #require(json["result"] as? [String: Any])
        #expect(result["protocolVersion"] as? String == "2025-06-18")
        #expect((result["capabilities"] as? [String: Any])?["tools"] != nil)
        #expect((result["serverInfo"] as? [String: Any])?["name"] as? String == "deskmate")
        #expect(result["instructions"] as? String == "Invented instructions.")
    }

    @Test func initializeAnswersTheNewestForAnUnknownVersion() async throws {
        let json = try await answer(#"{"jsonrpc":"2.0","id":"a","method":"initialize","params":{"protocolVersion":"1999-01-01"}}"#)
        #expect(json["id"] as? String == "a")
        #expect((json["result"] as? [String: Any])?["protocolVersion"] as? String == MCPServer.protocolVersions[0])
    }

    @Test func notificationsAreNotAnswered() async {
        #expect(await server.handle(#"{"jsonrpc":"2.0","method":"notifications/initialized"}"#) == nil)
        #expect(await server.handle(#"{"jsonrpc":"2.0","method":"notifications/unknown"}"#) == nil)
        #expect(await server.handle("   ") == nil)
    }

    @Test func pingAnswersAnEmptyResult() async throws {
        let json = try await answer(#"{"jsonrpc":"2.0","id":7,"method":"ping"}"#)
        #expect((json["result"] as? [String: Any])?.isEmpty == true)
    }

    @Test func listsTheToolboxTools() async throws {
        let json = try await answer(#"{"jsonrpc":"2.0","id":2,"method":"tools/list"}"#)
        let tools = try #require((json["result"] as? [String: Any])?["tools"] as? [[String: Any]])
        #expect(tools.count == 1)
        #expect(tools[0]["name"] as? String == "echo")
        #expect((tools[0]["inputSchema"] as? [String: Any])?["type"] as? String == "object")
        let annotations = try #require(tools[0]["annotations"] as? [String: Any])
        #expect(annotations["readOnlyHint"] as? Bool == true)
        #expect(annotations["destructiveHint"] as? Bool == false)
    }

    @Test func callsATool() async throws {
        let json = try await answer(#"{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"echo","arguments":{"text":"salam"}}}"#)
        let result = try #require(json["result"] as? [String: Any])
        #expect(result["isError"] as? Bool == false)
        let content = try #require(result["content"] as? [[String: Any]])
        #expect(content[0]["type"] as? String == "text")
        #expect(content[0]["text"] as? String == #"{"text":"salam"}"#)
    }

    @Test func aCallWithoutArgumentsGetsAnEmptyObject() async throws {
        let json = try await answer(#"{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"echo"}}"#)
        let content = try #require((json["result"] as? [String: Any])?["content"] as? [[String: Any]])
        #expect(content[0]["text"] as? String == "{}")
    }

    @Test func aFailedToolIsAnErrorResult() async throws {
        let json = try await answer(#"{"jsonrpc":"2.0","id":5,"method":"tools/call","params":{"name":"echo","arguments":{"fail":true}}}"#)
        #expect((json["result"] as? [String: Any])?["isError"] as? Bool == true)
    }

    @Test func protocolErrors() async throws {
        #expect(errorCode(try await answer(#"{"jsonrpc":"2.0","id":6,"method":"tools/call","params":{"name":"nope"}}"#)) == -32602)
        #expect(errorCode(try await answer(#"{"jsonrpc":"2.0","id":6,"method":"tools/call","params":{}}"#)) == -32602)
        #expect(errorCode(try await answer(#"{"jsonrpc":"2.0","id":6,"method":"tools/call","params":{"name":"echo","arguments":[1]}}"#)) == -32602)
        #expect(errorCode(try await answer(#"{"jsonrpc":"2.0","id":6,"method":"resources/list"}"#)) == -32601)
        #expect(errorCode(try await answer(#"{"jsonrpc":"2.0","id":6}"#)) == -32600)
        #expect(errorCode(try await answer("not json")) == -32700)
        #expect(errorCode(try await answer(#"[{"jsonrpc":"2.0","id":1,"method":"ping"}]"#)) == -32600)
        #expect(errorCode(try await answer(#"{"id":1,"method":"ping"}"#)) == -32600)
    }

    @Test func aClientResponseIsNotAnswered() async {
        #expect(await server.handle(#"{"jsonrpc":"2.0","id":9,"result":{}}"#) == nil)
    }

    @Test func agentToolsKeepTheirNameAndKind() {
        let create = MCPToolDescriptor(.createTask)
        #expect(create.name == "create_task")
        #expect(!create.readOnly && !create.destructive)
        #expect(create.inputSchema.contains("\"title\""))
        let update = MCPToolDescriptor(.updateNote)
        #expect(!update.readOnly && update.destructive)
        let search = MCPToolDescriptor(.search)
        #expect(search.readOnly && !search.destructive)
    }
}
