import Foundation
import Testing
@testable import AI

@Suite struct OpenAIChatFormatTests {
    let endpoint = try! AIEndpoint(address: "https://server.example")
    let request = AIRequest(messages: [
        AIMessage(role: .system, content: "Yalnız nəticəni qaytar."),
        AIMessage(role: .user, content: "Görüş sabah saat üçdədir 🙂"),
    ])

    func body(_ urlRequest: URLRequest) throws -> [String: Any] {
        let data = try #require(urlRequest.httpBody)
        return try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    @Test func requestGoesToChatCompletionsAsAStream() throws {
        let urlRequest = OpenAIChatFormat.urlRequest(endpoint: endpoint, model: " sample-model ", key: nil, request: request)
        #expect(urlRequest.httpMethod == "POST")
        #expect(urlRequest.url?.absoluteString == "https://server.example/v1/chat/completions")
        #expect(urlRequest.value(forHTTPHeaderField: "Content-Type") == "application/json")
        let body = try body(urlRequest)
        #expect(body["stream"] as? Bool == true)
        #expect(body["model"] as? String == "sample-model")
        #expect(body["max_tokens"] == nil)
        #expect(Set(body.keys) == ["model", "messages", "stream"])
        let messages = try #require(body["messages"] as? [[String: String]])
        #expect(messages == [
            ["role": "system", "content": "Yalnız nəticəni qaytar."],
            ["role": "user", "content": "Görüş sabah saat üçdədir 🙂"],
        ])
    }

    @Test func keyIsSentOnlyWhenThereIsOne() {
        let with = OpenAIChatFormat.urlRequest(endpoint: endpoint, model: "m", key: " invented-key\n", request: request)
        #expect(with.value(forHTTPHeaderField: "Authorization") == "Bearer invented-key")
        for key in [nil, "", "   "] as [String?] {
            let without = OpenAIChatFormat.urlRequest(endpoint: endpoint, model: "m", key: key, request: request)
            #expect(without.value(forHTTPHeaderField: "Authorization") == nil)
        }
    }

    @Test func statusCodesBecomePlainErrors() {
        let empty = Data()
        #expect(OpenAIChatFormat.error(status: 401, body: empty) == .unauthorized)
        #expect(OpenAIChatFormat.error(status: 403, body: Data("Forbidden".utf8)) == .unauthorized)
        #expect(OpenAIChatFormat.error(status: 500, body: empty) == .server(status: 500))
        #expect(OpenAIChatFormat.error(status: 429, body: empty) == .server(status: 429))
        #expect(OpenAIChatFormat.error(status: 504, body: empty) == .timedOut)
        // A wrong path also answers 404: without the server saying "model", it is not blamed on the model.
        #expect(OpenAIChatFormat.error(status: 404, body: Data("<html>Not Found</html>".utf8)) == .server(status: 404))
    }

    @Test func unknownModelIsRecognizedFromTheServersWords() {
        let bodies = [
            #"{"error":{"message":"The model `sample-model` does not exist","type":"invalid_request_error","code":"model_not_found"}}"#,
            #"{"error":{"message":"Invalid model name passed in model=sample-model","code":400}}"#,
            #"{"error":"model 'sample-model' not found"}"#,
        ]
        for (status, body) in zip([404, 400, 404], bodies) {
            #expect(OpenAIChatFormat.error(status: status, body: Data(body.utf8)) == .modelNotFound)
        }
        let other = #"{"error":{"message":"messages must not be empty","type":"invalid_request_error"}}"#
        #expect(OpenAIChatFormat.error(status: 400, body: Data(other.utf8)) == .server(status: 400))
    }

    @Test func rejectedKeyIsRecognizedWithoutA401() {
        let body = #"{"error":{"message":"Incorrect API key provided","code":"invalid_api_key"}}"#
        #expect(OpenAIChatFormat.error(status: 400, body: Data(body.utf8)) == .unauthorized)
    }
}
