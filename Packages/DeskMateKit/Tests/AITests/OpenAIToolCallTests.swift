import Foundation
import Testing
@testable import AI

/// Tool calls in the OpenAI-compatible format: how they are written and how a stream's pieces are put
/// together. Invented tools and data only.
@Suite struct OpenAIToolCallTests {
    let endpoint = try! AIEndpoint(address: "https://server.example")
    static let listTasks = AITool(
        name: "list_tasks",
        description: "Lists the tasks of a view.",
        parameters: #"{"type":"object","properties":{"view":{"type":"string","enum":["today","all"]}},"required":["view"]}"#
    )

    func body(_ request: AIRequest) throws -> [String: Any] {
        let urlRequest = OpenAIChatFormat.urlRequest(endpoint: endpoint, model: "m", key: nil, request: request)
        let data = try #require(urlRequest.httpBody)
        return try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    /// One event line with tool call pieces (and optionally a finish reason).
    static func toolEvent(_ parts: String, finish: String? = nil) -> String {
        let reason = finish.map { #","finish_reason":"\#($0)""# } ?? ""
        return #"data: {"choices":[{"index":0,"delta":{"tool_calls":[\#(parts)]}\#(reason)}]}"# + "\n\n"
    }

    static func finishEvent(_ reason: String) -> String {
        #"data: {"choices":[{"index":0,"delta":{},"finish_reason":"\#(reason)"}]}"# + "\n\n"
    }

    struct Read: Equatable {
        var text = ""
        var calls: [AIToolCall] = []
        var thinking = false
    }

    /// Reads the blocks as the provider does: text and calls in order, or the error the answer ended with.
    func read(_ blocks: [String]) -> Result<Read, AIError> {
        var reader = OpenAIStreamReader()
        var result = Read()
        do {
            for block in blocks {
                result.text += try reader.consume(Data(block.utf8)).joined()
                if reader.takeThinking() { result.thinking = true }
                result.calls += reader.takeToolCalls()
            }
            result.text += try reader.finish() ?? ""
            result.calls += reader.takeToolCalls()
            return .success(result)
        } catch {
            return .failure(AIError(error))
        }
    }

    // MARK: Request

    @Test func toolsAreSentAsFunctionsWithTheirSchema() throws {
        let body = try body(AIRequest(messages: [AIMessage(role: .user, content: "Bu gün nə var?")], tools: [Self.listTasks]))
        #expect(Set(body.keys) == ["model", "messages", "stream", "tools"])
        let tools = try #require(body["tools"] as? [[String: Any]])
        #expect(tools.count == 1)
        #expect(tools[0]["type"] as? String == "function")
        let function = try #require(tools[0]["function"] as? [String: Any])
        #expect(function["name"] as? String == "list_tasks")
        #expect(function["description"] as? String == "Lists the tasks of a view.")
        let parameters = try #require(function["parameters"] as? [String: Any])
        #expect(parameters["type"] as? String == "object")
        #expect(parameters["required"] as? [String] == ["view"])
    }

    @Test func aRequestWithoutToolsHasNoToolsField() throws {
        let body = try body(AIRequest(messages: [AIMessage(role: .user, content: "Salam")]))
        #expect(body["tools"] == nil)
    }

    @Test func parametersThatAreNotAnObjectBecomeAnEmptySchema() throws {
        let broken = AITool(name: "x", description: "y", parameters: "not json")
        let body = try body(AIRequest(messages: [], tools: [broken]))
        let tools = try #require(body["tools"] as? [[String: Any]])
        let function = try #require(tools[0]["function"] as? [String: Any])
        let parameters = try #require(function["parameters"] as? [String: Any])
        #expect(parameters["type"] as? String == "object")
    }

    @Test func callsAndResultsAreWrittenBackInTheirOwnFields() throws {
        let call = AIToolCall(id: "call-1", name: "list_tasks", arguments: #"{"view":"today"}"#)
        let request = AIRequest(messages: [
            AIMessage(role: .user, content: "Bu gün nə var?"),
            .assistant("", toolCalls: [call]),
            .toolResult(#"[{"title":"Uydurma hesabat"}]"#, for: call),
            .assistant("Bir task var."),
        ], tools: [Self.listTasks])
        let messages = try #require(try body(request)["messages"] as? [[String: Any]])
        #expect(messages.count == 4)
        let asking = messages[1]
        #expect(asking["role"] as? String == "assistant")
        #expect(asking["content"] is NSNull)
        let calls = try #require(asking["tool_calls"] as? [[String: Any]])
        #expect(calls.first?["id"] as? String == "call-1")
        #expect(calls.first?["type"] as? String == "function")
        let function = try #require(calls.first?["function"] as? [String: Any])
        #expect(function["name"] as? String == "list_tasks")
        #expect(function["arguments"] as? String == #"{"view":"today"}"#)
        let result = messages[2]
        #expect(result["role"] as? String == "tool")
        #expect(result["tool_call_id"] as? String == "call-1")
        #expect(result["content"] as? String == #"[{"title":"Uydurma hesabat"}]"#)
        // A plain assistant message stays plain.
        #expect(messages[3]["tool_calls"] == nil)
        #expect(messages[3]["content"] as? String == "Bir task var.")
    }

    // MARK: Stream

    @Test func aCallSentInPiecesIsPutTogether() {
        let stream = Self.toolEvent(#"{"index":0,"id":"call-a","type":"function","function":{"name":"list_tasks","arguments":""}}"#)
            + Self.toolEvent(#"{"index":0,"function":{"arguments":"{\"vi"}}"#)
            + Self.toolEvent(#"{"index":0,"function":{"arguments":"ew\":\"to"}}"#)
            + Self.toolEvent(#"{"index":0,"function":{"arguments":"day\"}"}}"#)
            + Self.finishEvent("tool_calls")
            + "data: [DONE]\n\n"
        let call = AIToolCall(id: "call-a", name: "list_tasks", arguments: #"{"view":"today"}"#)
        #expect(read([stream]) == .success(Read(calls: [call])))
    }

    @Test func callsAreHandedOutWhenTheServerSaysSoNotBefore() throws {
        var reader = OpenAIStreamReader()
        _ = try reader.consume(Data(Self.toolEvent(#"{"index":0,"id":"c","function":{"name":"get_task","arguments":"{}"}}"#).utf8))
        #expect(reader.takeToolCalls().isEmpty)
        _ = try reader.consume(Data(Self.finishEvent("tool_calls").utf8))
        #expect(reader.takeToolCalls().map(\.name) == ["get_task"])
        // Only once.
        _ = try reader.finish()
        #expect(reader.takeToolCalls().isEmpty)
    }

    @Test func twoCallsInterleavedByIndex() {
        let stream = Self.toolEvent(#"{"index":0,"id":"c0","function":{"name":"get_task","arguments":"{\"id\":"}}"#)
            + Self.toolEvent(#"{"index":1,"id":"c1","function":{"name":"get_note","arguments":"{\"id\":"}}"#)
            + Self.toolEvent(#"{"index":0,"function":{"arguments":"\"t1\"}"}}"#)
            + Self.toolEvent(#"{"index":1,"function":{"arguments":"\"n1\"}"}}"#, finish: "tool_calls")
            + "data: [DONE]\n\n"
        #expect(read([stream]) == .success(Read(calls: [
            AIToolCall(id: "c0", name: "get_task", arguments: #"{"id":"t1"}"#),
            AIToolCall(id: "c1", name: "get_note", arguments: #"{"id":"n1"}"#),
        ])))
    }

    @Test func aStreamThatEndsWithoutDoneOrFinishReasonStillGivesItsCalls() {
        let stream = Self.toolEvent(#"{"index":0,"id":"c","function":{"name":"list_projects_and_tags","arguments":"{}"}}"#)
        let call = AIToolCall(id: "c", name: "list_projects_and_tags", arguments: "{}")
        #expect(read([stream]) == .success(Read(calls: [call])))
    }

    @Test func textAndACallInTheSameAnswer() {
        let stream = OpenAIStreamReaderTests.event("Baxıram…")
            + Self.toolEvent(#"{"index":0,"id":"c","function":{"name":"search","arguments":"{\"query\":\"hesabat\"}"}}"#)
            + Self.finishEvent("tool_calls")
        #expect(read([stream]) == .success(Read(
            text: "Baxıram…",
            calls: [AIToolCall(id: "c", name: "search", arguments: #"{"query":"hesabat"}"#)]
        )))
    }

    @Test func thinkingThenACallIsNotAnEmptyAnswer() {
        let thinking = #"data: {"choices":[{"index":0,"delta":{"reasoning_content":"uydurma fikir"}}]}"# + "\n\n"
        let stream = thinking
            + Self.toolEvent(#"{"index":0,"id":"c","function":{"name":"list_tasks","arguments":"{\"view\":\"all\"}"}}"#)
            + Self.finishEvent("tool_calls") + "data: [DONE]\n\n"
        #expect(read([stream]) == .success(Read(
            calls: [AIToolCall(id: "c", name: "list_tasks", arguments: #"{"view":"all"}"#)],
            thinking: true
        )))
    }

    @Test func aServerThatDidNotStreamIsReadWithItsCalls() {
        let whole = #"{"choices":[{"message":{"role":"assistant","content":null,"tool_calls":[{"id":"c9","type":"function","function":{"name":"get_task","arguments":"{\"id\":\"t9\"}"}}]},"finish_reason":"tool_calls"}]}"#
        #expect(read([whole]) == .success(Read(calls: [AIToolCall(id: "c9", name: "get_task", arguments: #"{"id":"t9"}"#)])))
        // Arguments sent as an object instead of JSON text.
        let asObject = #"{"choices":[{"message":{"tool_calls":[{"id":"c1","function":{"name":"search","arguments":{"query":"plan"}}}]}}]}"#
        #expect(read([asObject]) == .success(Read(calls: [AIToolCall(id: "c1", name: "search", arguments: #"{"query":"plan"}"#)])))
    }

    @Test func missingIdNameRepeatsAndEmptyArgumentsAreHandled() {
        let stream = Self.toolEvent(#"{"index":0,"function":{"name":"list_projects_and_tags"}}"#)
            + Self.toolEvent(#"{"index":0,"function":{"name":"list_projects_and_tags"}}"#)
            + Self.toolEvent(#"{"index":1,"id":"","function":{"arguments":"{}"}}"#)
            + Self.finishEvent("tool_calls")
        // The nameless second call is dropped; the first gets an id and an empty object.
        #expect(read([stream]) == .success(Read(calls: [
            AIToolCall(id: "call_0", name: "list_projects_and_tags", arguments: "{}"),
        ])))
    }

    @Test func lettersInArgumentsSurviveAnyCut() {
        let line = Self.toolEvent(#"{"index":0,"id":"c","function":{"name":"search","arguments":"{\"query\":\"gələn həftə ğüşıöçə\"}"}}"#)
        let bytes = Array(line.utf8)
        for cut in stride(from: 1, to: bytes.count, by: 7) {
            let first = String(decoding: bytes[..<cut], as: UTF8.self)
            let second = String(decoding: bytes[cut...], as: UTF8.self)
            // Cut inside a letter: the reader gets bytes, so feed them as bytes.
            var reader = OpenAIStreamReader()
            var calls: [AIToolCall] = []
            _ = try? reader.consume(Data(bytes[..<cut]))
            _ = try? reader.consume(Data(bytes[cut...]))
            _ = try? reader.finish()
            calls += reader.takeToolCalls()
            #expect(calls.first?.arguments == #"{"query":"gələn həftə ğüşıöçə"}"#, "cut at \(cut): \(first.count)+\(second.count)")
        }
    }

    @Test func theProviderYieldsCallsFromTheStream() async throws {
        let host = "tools.stub.example"
        StubURLProtocol.set(StubURLProtocol.Stub(status: 200, steps: [
            .send(Self.toolEvent(#"{"index":0,"id":"c","function":{"name":"list_tasks","arguments":"{\"view\":"}}"#)),
            .send(Self.toolEvent(#"{"index":0,"function":{"arguments":"\"today\"}"}}"#, finish: "tool_calls")),
            .send("data: [DONE]\n\n"),
        ]), for: host)
        let session = OpenAICompatibleProvider.makeSession(idleTimeout: .seconds(5), protocolClasses: [StubURLProtocol.self])
        let provider = OpenAICompatibleProvider(
            endpoint: try AIEndpoint(address: "https://\(host)"), model: "sample-model", key: nil, session: session
        )
        var events: [AIStreamEvent] = []
        for try await event in provider.stream(AIRequest(messages: [AIMessage(role: .user, content: "Bu gün?")], tools: [Self.listTasks])) {
            events.append(event)
        }
        #expect(events == [.toolCall(AIToolCall(id: "c", name: "list_tasks", arguments: #"{"view":"today"}"#))])
    }
}
