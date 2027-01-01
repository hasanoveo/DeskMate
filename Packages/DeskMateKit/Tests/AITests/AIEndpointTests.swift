import Foundation
import Testing
@testable import AI

@Suite struct AIEndpointTests {
    func base(_ address: String) throws -> String {
        try AIEndpoint(address: address).baseURL.absoluteString
    }

    func problem(_ address: String) -> AIEndpoint.Problem? {
        do {
            _ = try AIEndpoint(address: address)
            return nil
        } catch {
            return error
        }
    }

    @Test func addressWithoutPathGetsV1() throws {
        #expect(try base("https://server.example") == "https://server.example/v1")
        #expect(try base("https://server.example/") == "https://server.example/v1")
        #expect(try base("  https://server.example  ") == "https://server.example/v1")
    }

    @Test func addressWithPathIsKeptAsWritten() throws {
        #expect(try base("https://server.example/v1") == "https://server.example/v1")
        #expect(try base("https://server.example/api/openai/v2/") == "https://server.example/api/openai/v2")
        #expect(try base("https://server.example:8443/llm//") == "https://server.example:8443/llm")
    }

    @Test func schemeAndHostAreLowercasedAndExtrasDropped() throws {
        #expect(try base("HTTPS://Server.Example/V1?x=1#top") == "https://server.example/V1")
    }

    @Test func chatAddressAndNames() throws {
        let endpoint = try AIEndpoint(address: "http://localhost:11434")
        #expect(endpoint.chatCompletionsURL.absoluteString == "http://localhost:11434/v1/chat/completions")
        #expect(endpoint.identity == "http://localhost:11434/v1")
        #expect(endpoint.displayName == "localhost:11434")
        #expect(try AIEndpoint(address: "https://server.example/v1").displayName == "server.example")
    }

    @Test(arguments: [
        "http://localhost:8080", "http://127.0.0.1:8080", "http://192.168.1.20", "http://10.0.0.5:1234",
        "http://172.16.4.4", "http://169.254.10.1", "http://mac-mini.local:8080", "http://gpubox:8000",
        "http://[::1]:8080", "http://[fe80::1]:8080", "http://[fd12:3456::1]",
    ])
    func plainHTTPIsAcceptedForLocalAddresses(address: String) {
        #expect(problem(address) == nil)
    }

    @Test(arguments: [
        "http://server.example", "http://8.8.8.8", "http://172.32.0.1", "http://192.169.1.1",
        "http://[2001:db8::1]", "http://local.example",
    ])
    func plainHTTPIsRejectedElsewhere(address: String) {
        #expect(problem(address) == .plainHTTPNotLocal)
    }

    @Test(arguments: [
        "", "   ", "server.example", "localhost:8080", "ftp://server.example", "https://", "just some text",
        "https://name:secret@server.example", "https://server .example",
    ])
    func otherTextIsNotAnAddress(address: String) {
        #expect(problem(address) == .notAnAddress)
    }

    @Test func sameServerWrittenDifferentlyHasOneIdentity() throws {
        let identities = try Set(["https://server.example", "https://SERVER.example/", "https://server.example/v1/"]
            .map { try AIEndpoint(address: $0).identity })
        #expect(identities == ["https://server.example/v1"])
    }
}
