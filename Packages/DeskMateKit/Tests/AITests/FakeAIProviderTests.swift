import Foundation
import Testing
@testable import AI

@Suite struct FakeAIProviderTests {
    let request = AIRequest(messages: [AIMessage(role: .user, content: "Salam")])

    @Test func deliversPiecesInOrder() async throws {
        let provider = FakeAIProvider(.text("Bir"), .text(" iki"), .text(" üç"))
        var pieces: [AIStreamEvent] = []
        for try await event in provider.stream(request) {
            pieces.append(event)
        }
        #expect(pieces == [.text("Bir"), .text(" iki"), .text(" üç")])
        #expect(provider.requests == [request])
    }

    @Test func endsWithTheScriptedError() async {
        let provider = FakeAIProvider(.text("Bir"), .fail(.unauthorized))
        var pieces: [AIStreamEvent] = []
        var failure: AIError?
        do {
            for try await event in provider.stream(request) {
                pieces.append(event)
            }
        } catch {
            failure = AIError(error)
        }
        #expect(pieces == [.text("Bir")])
        #expect(failure == .unauthorized)
    }

    @Test func stopsWhenTheReaderIsCancelled() async {
        let provider = FakeAIProvider(.text("Bir"), .hang, .text("heç vaxt"))
        let reader = Task {
            var pieces: [AIStreamEvent] = []
            for try await event in provider.stream(request) {
                pieces.append(event)
            }
            return pieces
        }
        while provider.delivered < 1 { await Task.yield() }
        reader.cancel()
        let pieces = (try? await reader.value) ?? []
        #expect(pieces == [.text("Bir")])
        while provider.terminations < 1 { await Task.yield() }
        #expect(provider.delivered == 1)
    }

    @Test func eachCallPlaysTheNextScript() async throws {
        let provider = FakeAIProvider(scripts: [[.text("birinci")], [.text("ikinci")]])
        var answers: [String] = []
        for _ in 0..<3 {
            var answer = ""
            for try await case .text(let piece) in provider.stream(request) {
                answer += piece
            }
            answers.append(answer)
        }
        #expect(answers == ["birinci", "ikinci", "ikinci"])
    }

    @Test func deliversToolCallsBetweenText() async throws {
        let call = AIToolCall(id: "call-1", name: "list_tasks", arguments: #"{"view":"today"}"#)
        let provider = FakeAIProvider(.thinking, .toolCall(call), .text("Hazırdır"))
        let tools = [AITool(name: "list_tasks", description: "Lists tasks.", parameters: #"{"type":"object"}"#)]
        let request = AIRequest(messages: request.messages, tools: tools)
        var events: [AIStreamEvent] = []
        for try await event in provider.stream(request) {
            events.append(event)
        }
        #expect(events == [.thinking, .toolCall(call), .text("Hazırdır")])
        #expect(provider.requests.first?.tools == tools)
    }

    @Test func messagesCarryToolCallsAndResults() {
        let call = AIToolCall(id: "call-7", name: "get_task", arguments: #"{"id":"x"}"#)
        let assistant = AIMessage.assistant("", toolCalls: [call])
        let result = AIMessage.toolResult(#"{"title":"Uydurma"}"#, for: call)
        #expect(assistant.role == .assistant)
        #expect(assistant.toolCalls == [call])
        #expect(assistant.toolCallID == nil)
        #expect(result.role == .tool)
        #expect(result.toolCallID == "call-7")
        #expect(result.toolCalls.isEmpty)
        // Existing callers keep working: a plain message has neither.
        let plain = AIMessage(role: .user, content: "Salam")
        #expect(plain.toolCalls.isEmpty && plain.toolCallID == nil)
        #expect(AIRequest(messages: [plain]).tools.isEmpty)
    }

    @Test func anyOtherErrorCountsAsUnreachable() {
        #expect(AIError(URLError(.cannotFindHost)) == .unreachable)
        #expect(AIError(AIError.server(status: 500)) == .server(status: 500))
    }
}
