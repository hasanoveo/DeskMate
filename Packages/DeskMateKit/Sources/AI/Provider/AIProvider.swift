import Foundation

/// One message of the conversation sent to a model.
public struct AIMessage: Sendable, Equatable {
    public enum Role: String, Sendable {
        case system
        case user
        case assistant
        /// The result of a tool the model called; `toolCallID` says which call.
        case tool
    }

    public var role: Role
    public var content: String
    /// The tools an assistant message asked for (empty for other roles).
    public var toolCalls: [AIToolCall]
    /// For a tool message: the call it answers.
    public var toolCallID: String?

    public init(role: Role, content: String, toolCalls: [AIToolCall] = [], toolCallID: String? = nil) {
        self.role = role
        self.content = content
        self.toolCalls = toolCalls
        self.toolCallID = toolCallID
    }

    /// The model's turn: its text and the tools it called.
    public static func assistant(_ content: String, toolCalls: [AIToolCall] = []) -> AIMessage {
        AIMessage(role: .assistant, content: content, toolCalls: toolCalls)
    }

    /// What a tool returned for `call`.
    public static func toolResult(_ content: String, for call: AIToolCall) -> AIMessage {
        AIMessage(role: .tool, content: content, toolCallID: call.id)
    }
}

/// A tool the model may call: its name, what it does and the JSON Schema of its parameters.
public struct AITool: Sendable, Equatable {
    public var name: String
    public var description: String
    /// The parameters' JSON Schema, as JSON text (an object schema).
    public var parameters: String

    public init(name: String, description: String, parameters: String) {
        self.name = name
        self.description = description
        self.parameters = parameters
    }
}

/// One call of a tool, as the model asked for it.
public struct AIToolCall: Sendable, Hashable {
    /// The model's identifier of the call; the result is sent back with it.
    public var id: String
    public var name: String
    /// The arguments as JSON text, exactly as the model wrote them.
    public var arguments: String

    public init(id: String, name: String, arguments: String) {
        self.id = id
        self.name = name
        self.arguments = arguments
    }
}

/// What is asked of a model. The model itself belongs to the provider's configuration.
public struct AIRequest: Sendable, Equatable {
    public var messages: [AIMessage]
    /// The tools the model may call; none means a plain answer.
    public var tools: [AITool]

    public init(messages: [AIMessage], tools: [AITool] = []) {
        self.messages = messages
        self.tools = tools
    }
}

/// One piece of a model's answer as it arrives.
///
/// An enum so that later kinds do not change the provider interface.
public enum AIStreamEvent: Sendable, Equatable {
    case text(String)
    /// The model is working on its answer but has no text yet (it is thinking). Sent once per answer,
    /// and never carries what the model thinks.
    case thinking
    /// The model calls a tool. Sent once per call, when the call is complete.
    case toolCall(AIToolCall)
}

/// A model behind one interface: a request goes in, the answer comes back as a stream.
///
/// The stream fails with an `AIError`. Cancelling the task that reads it stops the request.
public protocol AIProvider: Sendable {
    func stream(_ request: AIRequest) -> AsyncThrowingStream<AIStreamEvent, any Error>
}
