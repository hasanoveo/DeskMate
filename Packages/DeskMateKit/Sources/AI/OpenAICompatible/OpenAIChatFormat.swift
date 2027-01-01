import Foundation

/// The OpenAI-compatible chat format: how a request is written and how answers and errors are read.
/// Pure — no network.
enum OpenAIChatFormat {
    // MARK: Request

    /// A streaming chat request. No token limit is sent: a model that thinks before it answers would
    /// spend the limit on thinking and return nothing. Tools are sent only when there are any.
    /// - Parameter reasoningOff: sends `reasoning_effort: "none"` — only for a server that asked for it
    ///   (`asksToTurnOffReasoning`).
    static func urlRequest(
        endpoint: AIEndpoint, model: String, key: String?, request: AIRequest, reasoningOff: Bool = false
    ) -> URLRequest {
        var urlRequest = URLRequest(url: endpoint.chatCompletionsURL)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        if let key = key?.trimmingCharacters(in: .whitespacesAndNewlines), !key.isEmpty {
            urlRequest.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        }
        var body: [String: Any] = [
            "model": model.trimmingCharacters(in: .whitespacesAndNewlines),
            "messages": request.messages.map(message),
            "stream": true,
        ]
        if !request.tools.isEmpty {
            body["tools"] = request.tools.map(tool)
        }
        if reasoningOff {
            body["reasoning_effort"] = "none"
        }
        urlRequest.httpBody = try? JSONSerialization.data(withJSONObject: body, options: [.withoutEscapingSlashes])
        return urlRequest
    }

    /// One message: an assistant's tool calls and a tool result carry their own fields.
    private static func message(_ message: AIMessage) -> [String: Any] {
        var object: [String: Any] = ["role": message.role.rawValue]
        switch message.role {
        case .assistant where !message.toolCalls.isEmpty:
            object["content"] = message.content.isEmpty ? NSNull() : message.content
            object["tool_calls"] = message.toolCalls.map { call in
                [
                    "id": call.id,
                    "type": "function",
                    "function": ["name": call.name, "arguments": call.arguments],
                ] as [String: Any]
            }
        case .tool:
            object["content"] = message.content
            object["tool_call_id"] = message.toolCallID ?? ""
        default:
            object["content"] = message.content
        }
        return object
    }

    /// One tool as a function. Its parameters are JSON text; text that is not a JSON object becomes
    /// an empty object schema instead of breaking the request.
    private static func tool(_ tool: AITool) -> [String: Any] {
        let parameters = (try? JSONSerialization.jsonObject(with: Data(tool.parameters.utf8))) as? [String: Any]
        return [
            "type": "function",
            "function": [
                "name": tool.name,
                "description": tool.description,
                "parameters": parameters ?? ["type": "object", "properties": [String: Any]()],
            ] as [String: Any],
        ]
    }

    // MARK: Answer

    /// One piece of a streamed answer, or a whole answer from a server that did not stream.
    struct Chunk: Decodable {
        struct Choice: Decodable {
            struct Content: Decodable {
                let content: String?
                let reasoningContent: String?
                let reasoning: String?
                let toolCalls: [ToolCallPart]?

                private enum CodingKeys: String, CodingKey {
                    case content
                    case reasoningContent = "reasoning_content"
                    case reasoning
                    case toolCalls = "tool_calls"
                }

                init(from decoder: any Decoder) throws {
                    let container = try decoder.container(keyedBy: CodingKeys.self)
                    // Each field on its own: an unexpected shape of one must not hide the others.
                    content = try? container.decode(String.self, forKey: .content)
                    reasoningContent = try? container.decode(String.self, forKey: .reasoningContent)
                    reasoning = try? container.decode(String.self, forKey: .reasoning)
                    toolCalls = try? container.decode([ToolCallPart].self, forKey: .toolCalls)
                }
            }

            let delta: Content?
            let message: Content?
            let finishReason: String?

            private enum CodingKeys: String, CodingKey {
                case delta, message
                case finishReason = "finish_reason"
            }

            init(from decoder: any Decoder) throws {
                let container = try decoder.container(keyedBy: CodingKeys.self)
                delta = try? container.decode(Content.self, forKey: .delta)
                message = try? container.decode(Content.self, forKey: .message)
                finishReason = try? container.decode(String.self, forKey: .finishReason)
            }
        }

        /// A tool call, or a piece of one in a stream: the id and the name come first, the arguments
        /// may arrive in many pieces. `index` says which call a piece belongs to.
        struct ToolCallPart: Decodable {
            struct Function: Decodable {
                let name: String?
                let arguments: String?

                init(from decoder: any Decoder) throws {
                    let container = try decoder.container(keyedBy: CodingKeys.self)
                    name = try? container.decode(String.self, forKey: .name)
                    // Some servers send the arguments as an object instead of JSON text.
                    if let text = try? container.decode(String.self, forKey: .arguments) {
                        arguments = text
                    } else if let object = try? container.decode(JSONObject.self, forKey: .arguments) {
                        arguments = object.text
                    } else {
                        arguments = nil
                    }
                }

                private enum CodingKeys: String, CodingKey {
                    case name, arguments
                }
            }

            let index: Int?
            let id: String?
            let function: Function?

            private enum CodingKeys: String, CodingKey {
                case index, id, function
            }

            init(from decoder: any Decoder) throws {
                let container = try decoder.container(keyedBy: CodingKeys.self)
                index = try? container.decode(Int.self, forKey: .index)
                id = try? container.decode(String.self, forKey: .id)
                function = try? container.decode(Function.self, forKey: .function)
            }
        }

        /// Any JSON object, kept as JSON text.
        struct JSONObject: Decodable {
            let text: String

            init(from decoder: any Decoder) throws {
                let value = try decoder.singleValueContainer().decode(JSONValue.self)
                guard case .object = value else {
                    throw DecodingError.typeMismatch(JSONObject.self, .init(codingPath: decoder.codingPath, debugDescription: "not an object"))
                }
                let data = (try? JSONSerialization.data(withJSONObject: value.foundation, options: [.sortedKeys])) ?? Data("{}".utf8)
                text = String(decoding: data, as: UTF8.self)
            }
        }

        enum JSONValue: Decodable {
            case null, bool(Bool), number(Double), string(String), array([JSONValue]), object([String: JSONValue])

            init(from decoder: any Decoder) throws {
                let container = try decoder.singleValueContainer()
                if container.decodeNil() { self = .null }
                else if let value = try? container.decode(Bool.self) { self = .bool(value) }
                else if let value = try? container.decode(Double.self) { self = .number(value) }
                else if let value = try? container.decode(String.self) { self = .string(value) }
                else if let value = try? container.decode([JSONValue].self) { self = .array(value) }
                else { self = .object(try container.decode([String: JSONValue].self)) }
            }

            var foundation: Any {
                switch self {
                case .null: NSNull()
                case .bool(let value): value
                case .number(let value): value
                case .string(let value): value
                case .array(let values): values.map(\.foundation)
                case .object(let values): values.mapValues(\.foundation)
                }
            }
        }

        let choices: [Choice]?
        let error: ErrorBody?

        /// The answer text in this piece. What the model thinks is never part of it.
        var text: String? {
            choices?.first.flatMap { $0.delta?.content ?? $0.message?.content }
        }

        /// The tool calls (or pieces of them) in this piece.
        var toolCallParts: [ToolCallPart] {
            guard let choice = choices?.first else { return [] }
            return choice.delta?.toolCalls ?? choice.message?.toolCalls ?? []
        }

        /// The server says the model stopped to call tools.
        var finishedForTools: Bool {
            choices?.first?.finishReason == "tool_calls"
        }

        /// Whether this piece carries thinking instead of answer text.
        var isThinking: Bool {
            guard let delta = choices?.first?.delta else { return false }
            return !(delta.reasoningContent ?? "").isEmpty || !(delta.reasoning ?? "").isEmpty
        }
    }

    struct ErrorBody: Decodable {
        let message: String?
        let code: String?
        let type: String?
        /// The request field the server objects to, when it says.
        let param: String?

        private enum CodingKeys: String, CodingKey {
            case message, code, type, param
        }

        init(from decoder: any Decoder) throws {
            // Some servers send the error as plain text instead of an object.
            if let text = try? decoder.singleValueContainer().decode(String.self) {
                (message, code, type, param) = (text, nil, nil, nil)
                return
            }
            let container = try decoder.container(keyedBy: CodingKeys.self)
            message = try? container.decode(String.self, forKey: .message)
            param = try? container.decode(String.self, forKey: .param)
            type = try? container.decode(String.self, forKey: .type)
            // The code is text on some servers and a number on others.
            if let text = try? container.decode(String.self, forKey: .code) {
                code = text
            } else if let number = try? container.decode(Int.self, forKey: .code) {
                code = String(number)
            } else {
                code = nil
            }
        }
    }

    static func chunk(from data: Data) -> Chunk? {
        try? JSONDecoder().decode(Chunk.self, from: data)
    }

    // MARK: Errors

    /// Whether the server rejected the request because of the model's reasoning setting (plan 010,
    /// T19): some servers take tools only with `reasoning_effort: "none"` and say so in `param`.
    static func asksToTurnOffReasoning(status: Int, body: Data) -> Bool {
        status == 400 && chunk(from: body)?.error?.param == "reasoning_effort"
    }

    /// The error behind an HTTP status and its body.
    static func error(status: Int, body: Data) -> AIError {
        error(status: status, details: chunk(from: body)?.error)
    }

    /// The error behind a status (when there is one) and the server's own description.
    static func error(status: Int?, details: ErrorBody?) -> AIError {
        let text = [details?.code, details?.type, details?.message]
            .compactMap { $0?.lowercased() }
            .joined(separator: " ")
        let aboutModel = text.contains("model")
            && ["not found", "not_found", "does not exist", "not exist", "unknown", "invalid model"]
                .contains { text.contains($0) }
        let aboutKey = ["invalid_api_key", "invalid api key", "unauthorized", "authentication"]
            .contains { text.contains($0) }
        switch status {
        case 401, 403:
            return .unauthorized
        case 408, 504:
            return .timedOut
        case 400, 404, nil:
            if aboutModel { return .modelNotFound }
            if aboutKey { return .unauthorized }
            return .server(status: status)
        default:
            return .server(status: status)
        }
    }
}
