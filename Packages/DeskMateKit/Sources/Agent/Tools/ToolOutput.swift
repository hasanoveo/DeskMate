import Core
import Foundation

/// What the tools return to the model: compact JSON with ids, so the model can read an item next
/// (plan 009, T5). Days are `YYYY-MM-DD`, times `HH:mm`, in the Mac's time zone. Empty values are left out.
struct ToolOutput {
    let snapshot: AgentSnapshot

    init(_ snapshot: AgentSnapshot) {
        self.snapshot = snapshot
    }

    // MARK: Payloads

    struct TaskSummary: Encodable {
        let id: String
        let title: String
        let deadline: String?
        let deadlineTime: String?
        let overdue: Bool?
        let priority: String?
        let project: String?
        let tags: [String]?
        /// The names of the task's people (plan 030, R5); never their mail addresses (R7).
        let people: [String]?
        let completed: String?
        let checklist: String?
        let hasNotes: Bool?

        enum CodingKeys: String, CodingKey {
            case id, title, deadline, overdue, priority, project, tags, people, completed, checklist
            case deadlineTime = "deadline_time"
            case hasNotes = "has_notes"
        }
    }

    struct TaskDetails: Encodable {
        struct Step: Encodable {
            let id: String
            let title: String
            let done: Bool
        }

        let task: TaskSummary
        let notes: String?
        let notesTruncated: Bool?
        let checklist: [Step]?
        let linkedNotes: [Reference]?

        enum CodingKeys: String, CodingKey {
            case task, notes, checklist
            case notesTruncated = "notes_truncated"
            case linkedNotes = "linked_notes"
        }
    }

    struct NoteSummary: Encodable {
        let id: String
        let title: String
        /// The note's project (plan 012, T9).
        let project: String?
        let tags: [String]?
        /// The names of the note's people (plan 030, R5).
        let people: [String]?
        let updated: String
        /// `true` for a locked note, whose text the assistant never gets (plan 015).
        let locked: Bool?
    }

    struct NoteDetails: Encodable {
        let note: NoteSummary
        /// `nil` for a locked note (plan 015).
        let text: String?
        let textTruncated: Bool?
        /// For a text longer than one part (plan 011, Q9): where this part starts, the whole length in
        /// characters, and where the next part starts.
        let start: Int?
        let length: Int?
        let nextStart: Int?
        /// The notes linked to this one (plan 023).
        let linkedNotes: [Reference]?
        let linkedTasks: [Reference]?

        enum CodingKeys: String, CodingKey {
            case note, text, start, length
            case textTruncated = "text_truncated"
            case nextStart = "next_start"
            case linkedNotes = "linked_notes"
            case linkedTasks = "linked_tasks"
        }
    }

    struct Reference: Encodable {
        let id: String
        let title: String
    }

    struct TaskList: Encodable {
        let view: String
        let project: String?
        let tag: String?
        let person: String?
        /// All matching tasks, even when fewer are listed.
        let count: Int
        let tasks: [TaskSummary]
        let truncated: Bool?
    }

    struct NoteList: Encodable {
        let project: String?
        let tag: String?
        let person: String?
        /// All matching notes, even when fewer are listed.
        let count: Int
        let notes: [NoteSummary]
        let truncated: Bool?
    }

    struct SearchResult: Encodable {
        enum Hit: Encodable {
            case task(TaskSummary)
            case note(NoteSummary)

            private enum CodingKeys: String, CodingKey {
                case type, task, note
            }

            func encode(to encoder: any Encoder) throws {
                var container = encoder.container(keyedBy: CodingKeys.self)
                switch self {
                case .task(let task):
                    try container.encode("task", forKey: .type)
                    try container.encode(task, forKey: .task)
                case .note(let note):
                    try container.encode("note", forKey: .type)
                    try container.encode(note, forKey: .note)
                }
            }
        }

        let query: String
        let results: [Hit]
    }

    struct Group: Encodable {
        let name: String
        let openTasks: Int

        enum CodingKeys: String, CodingKey {
            case name
            case openTasks = "open_tasks"
        }
    }

    struct Groups: Encodable {
        let projects: [Group]
        let tags: [Group]
        /// Names only, also with "write only" access (plan 030, R4).
        let people: [Group]
    }

    /// What a writing tool did (plan 010, T9): the item as it is now.
    struct TaskWrite: Encodable {
        /// created · updated · unchanged
        let result: String
        let changed: [String]?
        let task: TaskDetails
    }

    struct NoteWrite: Encodable {
        /// created · updated · unchanged
        let result: String
        let changed: [String]?
        let note: NoteDetails
    }

    struct LinkWrite: Encodable {
        /// linked · unlinked · unchanged
        let result: String
        let task: Reference
        let note: Reference
    }

    /// A note linked to several notes in one call (plan 023, D1).
    struct NoteLinksWrite: Encodable {
        struct Other: Encodable {
            let id: String
            let title: String
            /// linked · unlinked · unchanged
            let result: String
        }

        let note: Reference
        let otherNotes: [Other]

        enum CodingKeys: String, CodingKey {
            case note
            case otherNotes = "other_notes"
        }
    }

    struct NoteLinkWrite: Encodable {
        /// linked · unlinked · unchanged
        let result: String
        let note: Reference
        let otherNote: Reference

        enum CodingKeys: String, CodingKey {
            case result, note
            case otherNote = "other_note"
        }
    }

    struct DeleteWrite: Encodable {
        /// deleted · declined
        let result: String
        let message: String?
        let tasks: [Reference]?
        let notes: [Reference]?
    }

    struct Failure: Encodable {
        let error: String
    }

    // MARK: Building

    func summary(of task: TaskItem) -> TaskSummary {
        let library = snapshot.library
        let tags = library.tags(ofTask: task.id, locale: snapshot.locale).map(\.name)
        let people = library.people(ofTask: task.id, locale: snapshot.locale).map(\.name)
        let overdue = !task.isCompleted
            && task.deadline.map { snapshot.rules.status(of: $0, now: snapshot.now) == .overdue } == true
        return TaskSummary(
            id: task.id.uuidString,
            title: task.title,
            deadline: task.deadline?.day.storageString,
            deadlineTime: task.deadline?.time?.storageString,
            overdue: overdue ? true : nil,
            priority: task.priority == .high ? "high" : nil,
            project: task.projectID.flatMap(library.project(id:))?.name,
            tags: tags.isEmpty ? nil : tags,
            people: people.isEmpty ? nil : people,
            completed: task.completedAt.map(day(of:)),
            checklist: library.subtaskProgress(ofTask: task.id).map { "\($0.done)/\($0.total)" },
            hasNotes: task.notes.contains(where: { !$0.isWhitespace }) ? true : nil
        )
    }

    func details(of task: TaskItem) -> TaskDetails {
        let library = snapshot.library
        let notes = Self.limited(task.notes)
        let steps = library.subtasks(ofTask: task.id).map { TaskDetails.Step(id: $0.id.uuidString, title: $0.title, done: $0.isCompleted) }
        let linked = library.notes(ofTask: task.id).map { Reference(id: $0.id.uuidString, title: $0.title) }
        return TaskDetails(
            task: summary(of: task),
            notes: notes.text.contains(where: { !$0.isWhitespace }) ? notes.text : nil,
            notesTruncated: notes.truncated ? true : nil,
            checklist: steps.isEmpty ? nil : steps,
            linkedNotes: linked.isEmpty ? nil : linked
        )
    }

    func summary(of note: Note) -> NoteSummary {
        let tags = snapshot.library.tags(ofNote: note.id, locale: snapshot.locale).map(\.name)
        let people = snapshot.library.people(ofNote: note.id, locale: snapshot.locale).map(\.name)
        let project = note.projectID.flatMap { snapshot.library.project(id: $0) }?.name
        return NoteSummary(
            id: note.id.uuidString, title: note.title, project: project, tags: tags.isEmpty ? nil : tags,
            people: people.isEmpty ? nil : people, updated: day(of: note.updatedAt),
            locked: note.isLocked ? true : nil
        )
    }

    /// A locked note's text is left out, also while the user has locked notes open (plan 015): it
    /// would go to the chosen AI provider.
    ///
    /// A long text is read in parts of `AgentTool.textLimit` characters from `start` (plan 011, Q9).
    func details(of note: Note, start: Int = 0) -> NoteDetails {
        let body = note.isLocked ? "" : note.body
        let length = body.count
        let from = body.index(body.startIndex, offsetBy: min(max(start, 0), length))
        let part = Self.limited(String(body[from...]))
        let paged = length > AgentTool.textLimit || start > 0
        let next = start + part.text.count
        let linked = snapshot.library.tasks(ofNote: note.id).map { Reference(id: $0.id.uuidString, title: $0.title) }
        let linkedNotes = snapshot.library.notes(linkedToNote: note.id).map { Reference(id: $0.id.uuidString, title: $0.title) }
        return NoteDetails(
            note: summary(of: note),
            text: note.isLocked ? nil : part.text,
            textTruncated: part.truncated ? true : nil,
            start: paged && !note.isLocked ? start : nil,
            length: paged && !note.isLocked ? length : nil,
            nextStart: part.truncated && !note.isLocked ? next : nil,
            linkedNotes: linkedNotes.isEmpty ? nil : linkedNotes,
            linkedTasks: linked.isEmpty ? nil : linked
        )
    }

    private func day(of date: Date) -> String {
        LocalDay(date, calendar: snapshot.calendar).storageString
    }

    /// Text up to the limit; longer text is cut and the cut is reported.
    static func limited(_ text: String) -> (text: String, truncated: Bool) {
        guard text.count > AgentTool.textLimit else { return (text, false) }
        return (String(text.prefix(AgentTool.textLimit)), true)
    }

    // MARK: JSON

    static func encode(_ value: some Encodable) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        guard let data = try? encoder.encode(value) else { return #"{"error":"The result could not be written."}"# }
        return String(decoding: data, as: UTF8.self)
    }

    static func error(_ message: String) -> String {
        encode(Failure(error: message))
    }
}
