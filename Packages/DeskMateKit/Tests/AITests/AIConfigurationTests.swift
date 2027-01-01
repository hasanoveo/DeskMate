import Foundation
import Testing
@testable import AI

@Suite struct AIConfigurationTests {
    @Test func withoutAnAddressOrAModelNothingIsConfigured() {
        #expect(AIConfiguration(serverAddress: "", model: "").state == .notConfigured)
        #expect(AIConfiguration(serverAddress: "  \n", model: "sample-model").state == .notConfigured)
        let noModel = AIConfiguration(serverAddress: "https://server.example", model: "  ")
        #expect(noModel.state == .notConfigured)
        #expect(!noModel.isReady)
        // The server is known all the same: its key can already be saved.
        #expect(noModel.endpoint?.identity == "https://server.example/v1")
    }

    @Test func aWrittenButUnusableAddressIsSaidSo() {
        #expect(AIConfiguration(serverAddress: "server.example", model: "m").state == .invalidAddress(.notAnAddress))
        let plain = AIConfiguration(serverAddress: "http://server.example", model: "m")
        #expect(plain.state == .invalidAddress(.plainHTTPNotLocal))
        #expect(plain.endpoint == nil)
        #expect(!plain.isReady)
    }

    @Test func addressAndModelTogetherAreReady() throws {
        let configuration = AIConfiguration(serverAddress: " https://server.example/ ", model: " sample-model ")
        let endpoint = try AIEndpoint(address: "https://server.example")
        #expect(configuration.state == .ready(endpoint: endpoint, model: "sample-model"))
        #expect(configuration.isReady)
        #expect(configuration.endpoint == endpoint)
    }

    @Test func noProviderUntilConfigured() {
        let secrets = InMemorySecretStore()
        for configuration in [
            AIConfiguration(serverAddress: "", model: ""),
            AIConfiguration(serverAddress: "https://server.example", model: ""),
            AIConfiguration(serverAddress: "http://server.example", model: "m"),
        ] {
            #expect(throws: AIError.notConfigured) { try configuration.makeProvider(secrets: secrets) }
        }
    }

    func firstAuthorization(host: String, secrets: any SecretStore) async throws -> String? {
        StubURLProtocol.set(.init(steps: [.send(OpenAIStreamReaderTests.event("ok"))]), for: host)
        let session = OpenAICompatibleProvider.makeSession(protocolClasses: [StubURLProtocol.self])
        let provider = try AIConfiguration(serverAddress: "https://\(host)", model: "sample-model")
            .makeProvider(secrets: secrets, session: session)
        _ = await AIConnectionCheck.run(provider)
        let record = StubURLProtocol.record(for: host)
        #expect(record.started == 1)
        return record.authorization.first ?? nil
    }

    @Test func theProviderUsesTheKeySavedForItsAddress() async throws {
        let secrets = InMemorySecretStore()
        try secrets.setKey("invented-key", for: try AIEndpoint(address: "https://own.config.example"))
        #expect(try await firstAuthorization(host: "own.config.example", secrets: secrets) == "Bearer invented-key")
        // Another address: the saved key stays where it is.
        #expect(try await firstAuthorization(host: "other.config.example", secrets: secrets) == nil)
    }

    @Test func aKeyThatCannotBeReadStopsTheRequestBeforeItIsMade() throws {
        let secrets = CountingSecretStore()
        secrets.failReads(with: .denied)
        let configuration = AIConfiguration(serverAddress: "https://denied.config.example", model: "sample-model")
        #expect(throws: AIError.keyUnavailable) { try configuration.makeProvider(secrets: secrets) }
        #expect(StubURLProtocol.record(for: "denied.config.example").started == 0)
    }
}

@Suite struct AIConnectionCheckTests {
    @Test func succeedsAtTheFirstPieceAndStopsThere() async {
        let provider = FakeAIProvider(.text("OK"), .hang, .text("heç vaxt"))
        let result = await AIConnectionCheck.run(provider)
        guard case .success(let duration) = result else {
            Issue.record("expected success, got \(result)")
            return
        }
        #expect(duration >= .zero)
        while provider.terminations < 1 { await Task.yield() }
        #expect(provider.delivered == 1)
        #expect(provider.requests.count == 1)
        #expect(provider.requests.first?.messages.count == 1)
    }

    @Test(arguments: [
        AIError.unreachable, .unauthorized, .modelNotFound, .timedOut, .server(status: 500), .server(status: nil),
        .emptyResponse,
    ])
    func reportsWhatWentWrong(error: AIError) async {
        let provider = FakeAIProvider(.fail(error))
        #expect(await AIConnectionCheck.run(provider) == .failure(error))
        #expect(provider.requests.count == 1)
    }

    @Test func anAnswerThatEndsWithoutTextIsAnEmptyAnswer() async {
        #expect(await AIConnectionCheck.run(FakeAIProvider()) == .failure(.emptyResponse))
    }

    @Test func aModelThatStartsThinkingAlreadyWorks() async {
        // The answer itself may be far away: the check does not wait for it.
        let provider = FakeAIProvider(.thinking, .hang, .text("OK"))
        guard case .success = await AIConnectionCheck.run(provider) else {
            Issue.record("a thinking model should pass the check")
            return
        }
        while provider.terminations < 1 { await Task.yield() }
        #expect(provider.delivered == 0)
    }

    @Test func aCheckThatOutlastsItsDeadlineIsATimeoutAndStopsTheRequest() async {
        let provider = FakeAIProvider(.hang)
        #expect(await AIConnectionCheck.run(provider, deadline: .milliseconds(150)) == .failure(.timedOut))
        while provider.terminations < 1 { await Task.yield() }
        #expect(provider.requests.count == 1)
    }

    @Test func cancellingTheCheckStopsTheRequest() async {
        let provider = FakeAIProvider(.hang)
        let check = Task { await AIConnectionCheck.run(provider) }
        while provider.requests.isEmpty { await Task.yield() }
        check.cancel()
        _ = await check.value
        while provider.terminations < 1 { await Task.yield() }
    }
}
