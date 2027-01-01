import Core
import Foundation

/// Where the agent's memory is kept (plan 011, step 3). The app keeps it in the database, with its
/// changes in the answer's undo step; tests keep it in memory.
public protocol AgentMemoryKeeper: AnyObject, Sendable {
    /// What the agent remembers now, oldest first.
    @MainActor var memories: [AgentMemory] { get }
    /// Keeps `text` (already within the limits). Throws `AgentMemoryError`.
    @MainActor func remember(_ text: String) throws -> AgentMemory
    /// Forgets one memory and returns it. Throws `AgentMemoryError.notFound`.
    @MainActor func forget(_ id: UUID) throws -> AgentMemory
}

/// What one memory tool call did, as the panel shows it: "Remembered: “…”" / "Forgot: “…”".
public struct AgentMemoryChange: Hashable, Sendable, Codable {
    public enum Kind: String, Hashable, Sendable, Codable {
        case remembered
        case forgot
    }

    public let kind: Kind
    public let text: String

    public init(_ kind: Kind, _ text: String) {
        self.kind = kind
        self.text = text
    }
}

/// A memory that lives only in memory: for tests and previews.
@MainActor
public final class InMemoryAgentMemory: AgentMemoryKeeper {
    public private(set) var memories: [AgentMemory]

    public init(_ memories: [AgentMemory] = []) {
        self.memories = memories
    }

    public func remember(_ text: String) throws -> AgentMemory {
        guard let text = AgentMemoryLimits.cleaned(text) else { throw AgentMemoryError.empty }
        guard text.count <= AgentMemoryLimits.length else { throw AgentMemoryError.tooLong }
        guard memories.count < AgentMemoryLimits.count else { throw AgentMemoryError.full }
        let memory = AgentMemory(text: text, source: .agent, createdAt: .now)
        memories.append(memory)
        return memory
    }

    public func forget(_ id: UUID) throws -> AgentMemory {
        guard let index = memories.firstIndex(where: { $0.id == id }) else { throw AgentMemoryError.notFound }
        return memories.remove(at: index)
    }
}

extension AgentTool {
    /// `remember` and `forget` (plan 011, Q1): the memory changes at once, and the panel shows it.
    @MainActor
    func changeMemory(_ arguments: ToolArguments, memory: any AgentMemoryKeeper, budget: AgentWriteBudget?) -> AgentToolResult {
        if let budget, !budget.spend() {
            return failure("Too many changes in one answer. Stop and tell the user what was done.")
        }
        do {
            switch self {
            case .remember:
                guard let raw = arguments.string("text"), let text = AgentMemoryLimits.cleaned(raw) else {
                    return failure("\"text\" is required.")
                }
                let key = ItemName.key(text)
                if memory.memories.contains(where: { ItemName.key($0.text) == key }) {
                    return AgentToolResult(content: ToolOutput.encode(MemoryResult(result: "already_remembered", id: nil, text: text)), activity: nil)
                }
                let saved = try memory.remember(text)
                return AgentToolResult(
                    content: ToolOutput.encode(MemoryResult(result: "remembered", id: saved.id.uuidString, text: saved.text)),
                    activity: nil,
                    memoryChanges: [AgentMemoryChange(.remembered, saved.text)]
                )
            case .forget:
                guard let id = arguments.uuid("id") else { return failure("\"id\" must be a memory id from the memory list.") }
                let forgotten = try memory.forget(id)
                return AgentToolResult(
                    content: ToolOutput.encode(MemoryResult(result: "forgotten", id: nil, text: forgotten.text)),
                    activity: nil,
                    memoryChanges: [AgentMemoryChange(.forgot, forgotten.text)]
                )
            default:
                return failure("Unknown tool.")
            }
        } catch AgentMemoryError.full {
            return failure(
                "The memory is full (\(AgentMemoryLimits.count) entries). Nothing was saved. Tell the user to delete "
                    + "some entries in Settings → Agent → Memory."
            )
        } catch AgentMemoryError.tooLong {
            return failure("Too long: write one short sentence of at most \(AgentMemoryLimits.length) characters.")
        } catch AgentMemoryError.notFound {
            return failure("No memory entry has this id.")
        } catch {
            return failure("The memory could not be changed.")
        }
    }

    private struct MemoryResult: Encodable {
        let result: String
        let id: String?
        let text: String
    }
}
