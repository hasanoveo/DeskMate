import Core
import Foundation

/// Where finished questions and answers are saved (plan 011, step 5). The app keeps them in the
/// database for the chosen retention — or not at all, when it is off.
public protocol AgentChatArchive: AnyObject, Sendable {
    /// Saves a finished or stopped question with its answer as the next turn of `chatID`.
    @MainActor func save(_ turn: SavedChatTurn, chatID: UUID)
    /// A saved conversation's turns, in order; empty when it is gone.
    @MainActor func turns(of chatID: UUID) -> [SavedChatTurn]
}

/// The lines under an answer as they are saved (Q7): what the panel showed — titles and ids of
/// what was read and changed — never the content the tools returned.
struct SavedTurnDetails: Codable, Equatable {
    struct Item: Codable, Equatable {
        /// "task" or "note".
        var kind: String
        var id: UUID
        var title: String

        init(_ item: AgentItem) {
            switch item.ref {
            case .task(let id): kind = "task"; self.id = id
            case .note(let id): kind = "note"; self.id = id
            }
            title = item.title
        }

        var item: AgentItem {
            AgentItem(ref: kind == "note" ? .note(id) : .task(id), title: title)
        }
    }

    struct Activity: Codable, Equatable {
        var tool: String
        var query: String?
        var items: [Item]
        var failed: Bool
    }

    struct Change: Codable, Equatable {
        /// created, changed, completed, reopened, linked, unlinked, deleted.
        var kind: String
        var fields: [String]?
        var other: Item?
        var item: Item
    }

    var activities: [Activity] = []
    var changes: [Change] = []
    var memory: [AgentMemoryChange] = []
    var changesUndone = false

    init(_ turn: AgentTurn) {
        activities = turn.activities.map {
            Activity(tool: $0.tool.rawValue, query: $0.query, items: $0.items.map(Item.init), failed: $0.failed)
        }
        changes = turn.changes.map { change in
            let item = Item(change.item)
            switch change.kind {
            case .created: return Change(kind: "created", item: item)
            case .changed(let fields): return Change(kind: "changed", fields: fields.map(\.rawValue), item: item)
            case .completed: return Change(kind: "completed", item: item)
            case .reopened: return Change(kind: "reopened", item: item)
            case .linked(let other): return Change(kind: "linked", other: Item(other), item: item)
            case .unlinked(let other): return Change(kind: "unlinked", other: Item(other), item: item)
            case .deleted: return Change(kind: "deleted", item: item)
            }
        }
        memory = turn.memoryChanges
        changesUndone = turn.changesUndone
    }

    var json: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return (try? encoder.encode(self)).map { String(decoding: $0, as: UTF8.self) } ?? ""
    }

    static func decoded(_ json: String) -> SavedTurnDetails? {
        try? JSONDecoder().decode(SavedTurnDetails.self, from: Data(json.utf8))
    }

    var agentActivities: [AgentActivity] {
        activities.compactMap { activity in
            AgentTool(rawValue: activity.tool).map {
                AgentActivity(tool: $0, query: activity.query, items: activity.items.map(\.item), failed: activity.failed)
            }
        }
    }

    var agentChanges: [AgentChange] {
        changes.compactMap { change in
            let item = change.item.item
            let kind: AgentChange.Kind? = switch change.kind {
            case "created": .created
            case "changed": .changed((change.fields ?? []).compactMap(AgentChange.Field.init(rawValue:)))
            case "completed": .completed
            case "reopened": .reopened
            case "linked": change.other.map { .linked($0.item) }
            case "unlinked": change.other.map { .unlinked($0.item) }
            case "deleted": .deleted
            default: nil
            }
            return kind.map { AgentChange($0, item) }
        }
    }
}

extension AgentTurn {
    /// The turn as it is saved.
    func saved(at date: Date) -> SavedChatTurn {
        SavedChatTurn(
            question: question, answer: answer, stopped: status == .stopped, details: SavedTurnDetails(self).json,
            createdAt: date
        )
    }

    /// A saved turn, as it is shown again.
    init(_ saved: SavedChatTurn) {
        self.init(question: saved.question, screenItem: nil)
        answer = saved.answer
        status = saved.stopped ? .stopped : .done
        if let details = SavedTurnDetails.decoded(saved.details) {
            activities = details.agentActivities
            changes = details.agentChanges
            memoryChanges = details.memory
            changesUndone = details.changesUndone
        }
    }
}
