import Foundation
import Testing
@testable import AI

@Suite struct OpenAICompatibleProviderTests {
    typealias Step = StubURLProtocol.Step

    let request = AIRequest(messages: [AIMessage(role: .user, content: "Görüş qeydlərini qısalt")])

    static func event(_ text: String) -> Step {
        .send(OpenAIStreamReaderTests.event(text))
    }

    /// A provider whose requests to `host` are answered by the stub.
    func provider(
        host: String,
        status: Int = 200,
        steps: [Step],
        key: String? = nil,
        idleTimeout: Duration = .seconds(5)
    ) throws -> OpenAICompatibleProvider {
        StubURLProtocol.set(StubURLProtocol.Stub(status: status, steps: steps), for: host)
        let session = OpenAICompatibleProvider.makeSession(
            idleTimeout: idleTimeout, protocolClasses: [StubURLProtocol.self]
        )
        return OpenAICompatibleProvider(
            endpoint: try AIEndpoint(address: "https://\(host)"), model: "sample-model", key: key, session: session
        )
    }

    func answer(from provider: OpenAICompatibleProvider) async -> Result<String, AIError> {
        var text = ""
        do {
            for try await case .text(let piece) in provider.stream(request) {
                text += piece
            }
            return .success(text)
        } catch {
            return .failure(AIError(error))
        }
    }

    @Test func aStreamedAnswerIsReadToTheEnd() async throws {
        let host = "answer.stub.example"
        let provider = try provider(
            host: host, steps: [Self.event("Görüş"), Self.event(" sabah"), Self.event("dır."), .send("data: [DONE]\n\n")]
        )
        #expect(await answer(from: provider) == .success("Görüş sabahdır."))
        #expect(StubURLProtocol.record(for: host).started == 1)
    }

    @Test func piecesArriveBeforeTheAnswerEndsAndCancellingStopsTheRequest() async throws {
        let host = "cancel.stub.example"
        let provider = try provider(host: host, steps: [Self.event("Bir"), .hang, Self.event("heç vaxt")])
        let (firstPiece, gotFirst) = AsyncStream.makeStream(of: String.self)
        let reader = Task {
            var pieces: [String] = []
            for try await case .text(let piece) in provider.stream(request) {
                pieces.append(piece)
                gotFirst.yield(piece)
            }
            return pieces
        }
        // The first piece is here while the server is still silent.
        var first = firstPiece.makeAsyncIterator()
        #expect(await first.next() == "Bir")
        #expect(StubURLProtocol.record(for: host).stopped == 0)

        reader.cancel()
        let pieces = (try? await reader.value) ?? ["cancelled"]
        #expect(pieces == ["Bir"] || pieces == ["cancelled"])
        while StubURLProtocol.record(for: host).stopped < 1 { try await Task.sleep(for: .milliseconds(5)) }
        let record = StubURLProtocol.record(for: host)
        #expect(record.started == 1)
        #expect(record.sent == 1)
    }

    @Test func aThinkingModelSaysSoBeforeItsText() async throws {
        let reasoning = #"data: {"choices":[{"delta":{"reasoning_content":"fikir"}}]}"# + "\n\n"
        let provider = try provider(
            host: "thinking.stub.example",
            steps: [.send(reasoning), .send(reasoning), Self.event("Cavab"), .send("data: [DONE]\n\n")]
        )
        var events: [AIStreamEvent] = []
        for try await event in provider.stream(request) { events.append(event) }
        #expect(events == [.thinking, .text("Cavab")])
    }

    @Test func aSilentServerIsATimeout() async throws {
        let before = try provider(host: "silent.stub.example", steps: [.hang], idleTimeout: .milliseconds(300))
        #expect(await answer(from: before) == .failure(.timedOut))
        #expect(StubURLProtocol.record(for: "silent.stub.example").started == 1)
    }

    @Test func aServerThatStopsMidAnswerIsATimeout() async throws {
        let host = "stalls.stub.example"
        let provider = try provider(host: host, steps: [Self.event("Bir"), .hang], idleTimeout: .milliseconds(300))
        #expect(await answer(from: provider) == .failure(.timedOut))
        #expect(StubURLProtocol.record(for: host).started == 1)
    }

    @Test(arguments: [
        URLError.Code.cannotConnectToHost, .cannotFindHost, .networkConnectionLost, .notConnectedToInternet,
        .secureConnectionFailed, .serverCertificateUntrusted, .appTransportSecurityRequiresSecureConnection,
    ])
    func connectionFailuresAreUnreachable(code: URLError.Code) async throws {
        let host = "fail\(code.rawValue).stub.example"
        let provider = try provider(host: host, steps: [.fail(code)])
        #expect(await answer(from: provider) == .failure(.unreachable))
        #expect(StubURLProtocol.record(for: host).started == 1)
    }

    @Test func aTimeoutReportedByTheSystemIsATimeout() async throws {
        let provider = try provider(host: "slow.stub.example", steps: [.fail(.timedOut)])
        #expect(await answer(from: provider) == .failure(.timedOut))
    }

    @Test func errorAnswersAreReadOnceAndNotRetried() async throws {
        let unknownModel = #"{"error":{"message":"The model `sample-model` does not exist","code":"model_not_found"}}"#
        let cases: [(Int, String, AIError)] = [
            (401, #"{"error":{"message":"Incorrect API key"}}"#, .unauthorized),
            (403, "Forbidden", .unauthorized),
            (404, unknownModel, .modelNotFound),
            (404, "<html>Not Found</html>", .server(status: 404)),
            (500, "", .server(status: 500)),
            (503, "busy", .server(status: 503)),
        ]
        for (index, (status, body, expected)) in cases.enumerated() {
            let host = "error\(index).stub.example"
            let provider = try provider(host: host, status: status, steps: body.isEmpty ? [] : [.send(body)])
            #expect(await answer(from: provider) == .failure(expected))
            #expect(StubURLProtocol.record(for: host).started == 1)
        }
    }

    @Test func anAnswerWithoutTextIsAnEmptyAnswer() async throws {
        let provider = try provider(host: "empty.stub.example", steps: [.send("data: [DONE]\n\n")])
        #expect(await answer(from: provider) == .failure(.emptyResponse))
        let nothing = try self.provider(host: "nothing.stub.example", steps: [])
        #expect(await answer(from: nothing) == .failure(.emptyResponse))
    }

    @Test func theKeyTravelsOnlyWhenThereIsOne() async throws {
        let steps = [Self.event("ok")]
        _ = await answer(from: try provider(host: "key.stub.example", steps: steps, key: "invented-key"))
        #expect(StubURLProtocol.record(for: "key.stub.example").authorization == ["Bearer invented-key"])
        _ = await answer(from: try provider(host: "nokey.stub.example", steps: steps, key: nil))
        #expect(StubURLProtocol.record(for: "nokey.stub.example").authorization == [nil])
    }

    @Test func theSessionKeepsNothing() {
        let configuration = OpenAICompatibleProvider.makeSession().configuration
        #expect(configuration.urlCache == nil)
        #expect(configuration.httpCookieStorage == nil)
        #expect(configuration.urlCredentialStorage == nil)
        #expect(configuration.requestCachePolicy == .reloadIgnoringLocalCacheData)
        #expect(configuration.timeoutIntervalForRequest == 60)
        #expect(!configuration.waitsForConnectivity)
    }

    // MARK: Reasoning turned off (plan 010, T19)

    static let reasoningRefusal = #"{"error":{"message":"Function tools with reasoning_effort are not supported for this model.","type":"invalid_request_error","param":"reasoning_effort","code":null}}"#

    @Test func aServerThatAsksForReasoningOffGetsTheRequestOnceMore() async throws {
        let host = "reasoning.stub.example"
        StubURLProtocol.set(
            StubURLProtocol.Stub(
                status: 400, steps: [.send(Self.reasoningRefusal)],
                whenBodyContains: [#""reasoning_effort":"none""#: .init(steps: [Self.event("Hazırdır"), .send("data: [DONE]\n\n")])]
            ),
            for: host
        )
        let session = OpenAICompatibleProvider.makeSession(protocolClasses: [StubURLProtocol.self])
        let provider = OpenAICompatibleProvider(endpoint: try AIEndpoint(address: "https://\(host)"), model: "sample-model", key: nil, session: session)
        #expect(await answer(from: provider) == .success("Hazırdır"))
        let first = StubURLProtocol.record(for: host)
        #expect(first.started == 2)
        #expect(!first.bodies[0].contains("reasoning_effort"))
        #expect(first.bodies[1].contains(#""reasoning_effort":"none""#))
        // The next request to the same server and model turns reasoning off at once.
        #expect(await answer(from: provider) == .success("Hazırdır"))
        #expect(StubURLProtocol.record(for: host).started == 3)
    }

    @Test func otherRefusalsAreNotSentAgain() async throws {
        let host = "refusal.stub.example"
        let other = #"{"error":{"message":"Bad request","type":"invalid_request_error","param":"messages"}}"#
        let provider = try provider(host: host, status: 400, steps: [.send(other)])
        #expect(await answer(from: provider) == .failure(.server(status: 400)))
        #expect(StubURLProtocol.record(for: host).started == 1)
    }

    @Test func aServerThatStillRefusesFailsAfterOneMoreTry() async throws {
        let host = "still-refusing.stub.example"
        let provider = try provider(host: host, status: 400, steps: [.send(Self.reasoningRefusal)])
        #expect(await answer(from: provider) == .failure(.server(status: 400)))
        #expect(StubURLProtocol.record(for: host).started == 2)
    }

    /// A model that refuses tools with reasoning and refuses "none" too: later requests (without
    /// tools, say) go as they were, not with "none".
    @Test func turningReasoningOffIsNotRememberedWhenItDidNotHelp() async throws {
        let host = "none-refused.stub.example"
        let noneRefused = #"{"error":{"message":"Unsupported value: 'reasoning_effort' does not support 'none' with this model.","param":"reasoning_effort","code":"unsupported_value"}}"#
        StubURLProtocol.set(
            StubURLProtocol.Stub(
                status: 400, steps: [.send(Self.reasoningRefusal)],
                whenBodyContains: [
                    #""reasoning_effort":"none""#: .init(status: 400, steps: [.send(noneRefused)]),
                    #""content":"Salam""#: .init(steps: [Self.event("Salam!"), .send("data: [DONE]\n\n")]),
                ]
            ),
            for: host
        )
        let session = OpenAICompatibleProvider.makeSession(protocolClasses: [StubURLProtocol.self])
        let provider = OpenAICompatibleProvider(endpoint: try AIEndpoint(address: "https://\(host)"), model: "sample-model", key: nil, session: session)
        #expect(await answer(from: provider) == .failure(.server(status: 400)))
        var plain = ""
        for try await case .text(let piece) in provider.stream(AIRequest(messages: [AIMessage(role: .user, content: "Salam")])) { plain += piece }
        #expect(plain == "Salam!")
        let bodies = StubURLProtocol.record(for: host).bodies
        #expect(bodies.count == 3)
        #expect(!bodies[2].contains("reasoning_effort"))
    }
}
