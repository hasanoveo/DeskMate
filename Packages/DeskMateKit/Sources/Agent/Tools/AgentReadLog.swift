import Core
import Foundation
import Synchronization

/// What the agent has seen in full during one answer (plan 021, Q2). A task's notes or a note's text
/// is replaced only after the agent read all of it, as it is now: a rewrite from part of a text, or
/// from an older one, would lose the user's words.
public final class AgentReadLog: Sendable {
    private struct State {
        /// The whole text last seen, per task or note.
        var texts: [UUID: String] = [:]
        /// How far a long note has been read, part after part, from its start.
        var noteProgress: [UUID: Int] = [:]
    }

    private let state = Mutex(State())

    public init() {}

    /// The agent saw `task` as its tools show it: the notes count when they were not cut.
    func saw(_ task: TaskItem) {
        guard task.notes.count <= AgentTool.textLimit else { return }
        state.withLock { $0.texts[task.id] = task.notes }
    }

    /// The agent saw the part of `note` from `start`. Its text counts once the parts read one after
    /// the other from the start reach the end.
    func saw(_ note: Note, start: Int = 0) {
        guard !note.isLocked else { return }
        let length = note.body.count
        let end = min(start + AgentTool.textLimit, length)
        state.withLock { state in
            guard start == 0 || state.noteProgress[note.id] == start else {
                state.noteProgress[note.id] = nil
                return
            }
            if end >= length {
                state.texts[note.id] = note.body
                state.noteProgress[note.id] = nil
            } else {
                state.noteProgress[note.id] = end
            }
        }
    }

    /// Whether `text` of the item `id` is what the agent last saw in full.
    func hasSeen(_ id: UUID, text: String) -> Bool {
        state.withLock { $0.texts[id] == text }
    }
}
