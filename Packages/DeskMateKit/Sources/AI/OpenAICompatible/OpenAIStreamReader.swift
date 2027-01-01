import Foundation

/// Reads a streamed answer (server-sent events) byte by byte and returns the answer text as it completes.
///
/// Thinking is dropped. Tool calls are put together from their pieces and handed out once complete.
/// A server that ignored `stream` and sent one JSON answer is read at the end.
struct OpenAIStreamReader {
    private static let newline = UInt8(ascii: "\n")
    private static let carriageReturn = UInt8(ascii: "\r")
    /// How much of a body that is not an event stream is kept for reading at the end.
    private static let plainBodyLimit = 4 * 1024 * 1024

    private var line: [UInt8] = []
    private var plainBody: [UInt8] = []
    private var filter = ThinkingFilter()
    private var producedText = false
    private var sawThinking = false
    private var reportedThinking = false
    private var toolCalls = ToolCallAssembler()
    /// The server said the answer is complete.
    private(set) var isDone = false

    /// Takes the next byte; returns text when a line completed a piece of the answer.
    mutating func consume(_ byte: UInt8) throws -> String? {
        guard byte == Self.newline else {
            line.append(byte)
            return nil
        }
        defer { line.removeAll(keepingCapacity: true) }
        return try read(line: line)
    }

    /// True once, the first time the model is seen thinking before any answer text.
    mutating func takeThinking() -> Bool {
        guard sawThinking, !reportedThinking, !producedText else { return false }
        reportedThinking = true
        return true
    }

    /// The tool calls, once they are complete (the server said so, or the answer ended); each call is
    /// handed out once.
    mutating func takeToolCalls() -> [AIToolCall] {
        toolCalls.takeCompleted()
    }

    /// Takes a block of bytes; returns the pieces of text it completed.
    mutating func consume(_ data: Data) throws -> [String] {
        var pieces: [String] = []
        for byte in data {
            if let piece = try consume(byte) { pieces.append(piece) }
        }
        return pieces
    }

    /// Ends the answer: returns the last text, or throws when there was none at all.
    mutating func finish() throws -> String? {
        var tail = ""
        if !line.isEmpty {
            tail += try read(line: line) ?? ""
            line.removeAll()
        }
        tail += filter.finish()
        if !producedText, !toolCalls.hasCalls, !plainBody.isEmpty,
           let chunk = OpenAIChatFormat.chunk(from: Data(plainBody)) {
            if let error = chunk.error {
                throw OpenAIChatFormat.error(status: nil, details: error)
            }
            var whole = ThinkingFilter()
            tail += whole.filter(chunk.text ?? "") + whole.finish()
            toolCalls.add(chunk.toolCallParts)
        }
        toolCalls.complete()
        if tail.contains(where: { !$0.isWhitespace }) { producedText = true }
        // An answer that only calls tools is not empty.
        guard producedText || toolCalls.hasCalls else { throw AIError.emptyResponse }
        return tail.isEmpty ? nil : tail
    }

    private mutating func read(line bytes: [UInt8]) throws -> String? {
        var bytes = bytes[...]
        if bytes.last == Self.carriageReturn { bytes.removeLast() }
        guard !isDone, !bytes.isEmpty else { return nil }
        let text = String(decoding: bytes, as: UTF8.self)
        guard text.hasPrefix("data:") else {
            let isField = text.hasPrefix(":") || ["event:", "id:", "retry:"].contains { text.hasPrefix($0) }
            if !isField, plainBody.count + bytes.count < Self.plainBodyLimit {
                plainBody.append(contentsOf: bytes)
                plainBody.append(Self.newline)
            }
            return nil
        }
        let payload = text.dropFirst("data:".count).trimmingCharacters(in: .whitespaces)
        if payload == "[DONE]" {
            isDone = true
            return nil
        }
        guard let chunk = OpenAIChatFormat.chunk(from: Data(payload.utf8)) else { return nil }
        if let error = chunk.error {
            throw OpenAIChatFormat.error(status: nil, details: error)
        }
        toolCalls.add(chunk.toolCallParts)
        if chunk.finishedForTools { toolCalls.complete() }
        guard let piece = chunk.text, !piece.isEmpty else {
            if chunk.isThinking { sawThinking = true }
            return nil
        }
        let visible = filter.filter(piece)
        if visible.contains(where: { !$0.isWhitespace }) { producedText = true }
        // Text that was all dropped was a thinking block inside the answer.
        if visible.isEmpty { sawThinking = true }
        return visible.isEmpty ? nil : visible
    }
}

/// Puts tool calls together from the pieces a stream sends: `index` says which call a piece belongs
/// to; the id and the name arrive once, the arguments in pieces.
struct ToolCallAssembler {
    private struct Partial {
        var id = ""
        var name = ""
        var arguments = ""
    }

    private var partials: [Int: Partial] = [:]
    private var order: [Int] = []
    private var isComplete = false
    private var handedOut = false

    var hasCalls: Bool { partials.values.contains { !$0.name.isEmpty } }

    mutating func add(_ parts: [OpenAIChatFormat.Chunk.ToolCallPart]) {
        for part in parts {
            // A server that leaves out the index sends each call whole: its place in the list is enough.
            let index = part.index ?? ((partials.keys.max() ?? -1) + 1)
            if partials[index] == nil {
                partials[index] = Partial()
                order.append(index)
            }
            if let id = part.id, !id.isEmpty, partials[index]!.id.isEmpty { partials[index]!.id = id }
            // The name comes whole; some servers repeat it in every piece.
            if let name = part.function?.name, !name.isEmpty, partials[index]!.name.isEmpty {
                partials[index]!.name = name
            }
            if let arguments = part.function?.arguments { partials[index]!.arguments += arguments }
        }
    }

    /// No more pieces will come.
    mutating func complete() {
        isComplete = true
    }

    /// The calls, once complete and only the first time. A call without a name is dropped; a call
    /// without an id gets one; no arguments means an empty object.
    mutating func takeCompleted() -> [AIToolCall] {
        guard isComplete, !handedOut else { return [] }
        handedOut = true
        return order.compactMap { index in
            guard let partial = partials[index], !partial.name.isEmpty else { return nil }
            let arguments = partial.arguments.trimmingCharacters(in: .whitespacesAndNewlines)
            return AIToolCall(
                id: partial.id.isEmpty ? "call_\(index)" : partial.id,
                name: partial.name,
                arguments: arguments.isEmpty ? "{}" : arguments
            )
        }
    }
}
