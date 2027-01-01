import Foundation

/// A tool as an MCP client is told about it (plan 025).
public struct MCPToolDescriptor: Sendable, Equatable {
    public var name: String
    public var description: String
    /// The input's JSON Schema, as JSON text (an object schema).
    public var inputSchema: String
    /// The tool only reads; it changes nothing.
    public var readOnly: Bool
    /// The tool may replace or remove what is there (a whole text, a link), not only add.
    public var destructive: Bool

    public init(name: String, description: String, inputSchema: String, readOnly: Bool, destructive: Bool) {
        self.name = name
        self.description = description
        self.inputSchema = inputSchema
        self.readOnly = readOnly
        self.destructive = destructive
    }
}

/// What a tool call gives back: text for the client and whether the tool failed.
public struct MCPToolResult: Sendable, Equatable {
    public var text: String
    public var isError: Bool

    public init(text: String, isError: Bool = false) {
        self.text = text
        self.isError = isError
    }
}

/// The tools an `MCPServer` offers. Both are asked anew for every request: what is offered may
/// change between two requests (the user changes the level in Settings).
public protocol MCPToolbox: Sendable {
    func tools() async -> [MCPToolDescriptor]
    /// Carries out the tool named `name` with `arguments` (a JSON object as text); `nil` when no
    /// offered tool has this name.
    func call(_ name: String, arguments: String) async -> MCPToolResult?
}

/// The Model Context Protocol over newline-delimited JSON-RPC 2.0, for a server with tools only
/// (plan 025, Q9): `initialize`, `ping`, `tools/list`, `tools/call`. It keeps no state between
/// messages, so every message can be handled on its own, in any order.
public struct MCPServer: Sendable {
    /// Protocol versions understood, newest first; a client asking for another gets the newest.
    public static let protocolVersions = ["2025-11-25", "2025-06-18", "2025-03-26"]

    public let name: String
    public let version: String
    /// What the client's model is told about the server as a whole.
    public let instructions: String?
    public let toolbox: any MCPToolbox

    public init(name: String, version: String, instructions: String? = nil, toolbox: any MCPToolbox) {
        self.name = name
        self.version = version
        self.instructions = instructions
        self.toolbox = toolbox
    }

    /// JSON-RPC error codes.
    enum ErrorCode: Int {
        case parse = -32700
        case invalidRequest = -32600
        case methodNotFound = -32601
        case invalidParams = -32602
    }

    /// Handles one message; returns the response line, or `nil` for a notification (no answer).
    public func handle(_ line: String) async -> String? {
        let text = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        guard let parsed = try? JSONSerialization.jsonObject(with: Data(text.utf8)) else {
            return Self.error(id: nil, .parse, "The message is not JSON.")
        }
        guard let message = parsed as? [String: Any], message["jsonrpc"] as? String == "2.0" else {
            return Self.error(id: nil, .invalidRequest, "The message must be one JSON-RPC 2.0 object.")
        }
        let id = Self.requestID(message["id"])
        guard let method = message["method"] as? String else {
            // A response from the client (to nothing this server asked) needs no answer.
            if message["result"] != nil || message["error"] != nil { return nil }
            return Self.error(id: id, .invalidRequest, "\"method\" is missing.")
        }
        // A notification: nothing is answered, also when it is unknown.
        guard let id else { return nil }
        let params = message["params"] as? [String: Any] ?? [:]
        switch method {
        case "initialize":
            return Self.result(id: id, initializeResult(params))
        case "ping":
            return Self.result(id: id, [String: Any]())
        case "tools/list":
            let tools = await toolbox.tools().map(Self.object(of:))
            return Self.result(id: id, ["tools": tools])
        case "tools/call":
            guard let name = params["name"] as? String, !name.isEmpty else {
                return Self.error(id: id, .invalidParams, "\"name\" is missing.")
            }
            let arguments = params["arguments"] ?? [String: Any]()
            guard arguments is [String: Any], let data = try? JSONSerialization.data(withJSONObject: arguments),
                  let json = String(data: data, encoding: .utf8)
            else {
                return Self.error(id: id, .invalidParams, "\"arguments\" must be an object.")
            }
            guard let result = await toolbox.call(name, arguments: json) else {
                return Self.error(id: id, .invalidParams, "Unknown tool: \(name)")
            }
            return Self.result(id: id, [
                "content": [["type": "text", "text": result.text]],
                "isError": result.isError,
            ])
        default:
            return Self.error(id: id, .methodNotFound, "Method not found: \(method)")
        }
    }

    private func initializeResult(_ params: [String: Any]) -> [String: Any] {
        let asked = params["protocolVersion"] as? String
        let version = asked.flatMap { Self.protocolVersions.contains($0) ? $0 : nil } ?? Self.protocolVersions[0]
        var result: [String: Any] = [
            "protocolVersion": version,
            "capabilities": ["tools": [String: Any]()],
            "serverInfo": ["name": name, "version": self.version],
        ]
        if let instructions { result["instructions"] = instructions }
        return result
    }

    // MARK: JSON

    /// A request id as JSON-RPC allows it: a string or a number. `nil` for a notification.
    private static func requestID(_ value: Any?) -> Any? {
        switch value {
        case let text as String: text
        case let number as NSNumber where CFGetTypeID(number) != CFBooleanGetTypeID(): number
        default: nil
        }
    }

    private static func object(of tool: MCPToolDescriptor) -> [String: Any] {
        let schema = (try? JSONSerialization.jsonObject(with: Data(tool.inputSchema.utf8))) as? [String: Any]
        return [
            "name": tool.name,
            "description": tool.description,
            "inputSchema": schema ?? ["type": "object"],
            "annotations": [
                "readOnlyHint": tool.readOnly,
                "destructiveHint": tool.destructive,
                "idempotentHint": tool.readOnly,
                "openWorldHint": false,
            ],
        ]
    }

    private static func result(id: Any, _ result: Any) -> String {
        line(["jsonrpc": "2.0", "id": id, "result": result])
    }

    private static func error(id: Any?, _ code: ErrorCode, _ message: String) -> String {
        line(["jsonrpc": "2.0", "id": id ?? NSNull(), "error": ["code": code.rawValue, "message": message]])
    }

    /// One JSON line; keys sorted, so the same answer is always the same text.
    private static func line(_ object: [String: Any]) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys, .withoutEscapingSlashes]),
              let text = String(data: data, encoding: .utf8)
        else { return #"{"error":{"code":-32603,"message":"Internal error"},"id":null,"jsonrpc":"2.0"}"# }
        return text
    }
}
