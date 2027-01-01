import Foundation

/// Everything at one moment: tasks, projects, tags, which task has which tags, each
/// task's subtasks, (plan 005) notes with their tags and their links to tasks, and (plan 023)
/// the links between notes. Read
/// in one go so the list, sidebar and detail always show the same state (T9).
public struct TaskLibrary: Hashable, Sendable {
    /// Every task, oldest first.
    public var tasks: [TaskItem]
    public var projects: [Project]
    public var tags: [Tag]
    /// Tag ids per task id; tasks without tags are missing.
    public var tagIDsByTask: [UUID: Set<UUID>]
    /// Subtasks per task id, in order; tasks without subtasks are missing.
    public var subtasksByTask: [UUID: [Subtask]]
    /// Every note, oldest first.
    public var notes: [Note]
    /// Tag ids per note id; notes without tags are missing.
    public var tagIDsByNote: [UUID: Set<UUID>]
    /// Linked note ids per task id; tasks without notes are missing. A link has no
    /// direction: the note's tasks are read from the same map.
    public var noteIDsByTask: [UUID: Set<UUID>]
    /// Linked note ids per note id (plan 023); notes without linked notes are missing. A link
    /// has no direction: it is in the map under both of its notes.
    public var noteIDsByNote: [UUID: Set<UUID>]
    /// Every person (plan 029), oldest first.
    public var people: [Person]
    /// Person ids per task id; tasks without people are missing.
    public var personIDsByTask: [UUID: Set<UUID>]
    /// Person ids per note id; notes without people are missing.
    public var personIDsByNote: [UUID: Set<UUID>]
    /// When each person was last added to a task or a note — what "recently used" goes by
    /// (P3); people on nothing are missing.
    public var personLinkedAt: [UUID: Date]

    public init(
        tasks: [TaskItem] = [],
        projects: [Project] = [],
        tags: [Tag] = [],
        tagIDsByTask: [UUID: Set<UUID>] = [:],
        subtasksByTask: [UUID: [Subtask]] = [:],
        notes: [Note] = [],
        tagIDsByNote: [UUID: Set<UUID>] = [:],
        noteIDsByTask: [UUID: Set<UUID>] = [:],
        noteIDsByNote: [UUID: Set<UUID>] = [:],
        people: [Person] = [],
        personIDsByTask: [UUID: Set<UUID>] = [:],
        personIDsByNote: [UUID: Set<UUID>] = [:],
        personLinkedAt: [UUID: Date] = [:]
    ) {
        self.people = people
        self.personIDsByTask = personIDsByTask
        self.personIDsByNote = personIDsByNote
        self.personLinkedAt = personLinkedAt
        self.tasks = tasks
        self.projects = projects
        self.tags = tags
        self.tagIDsByTask = tagIDsByTask
        self.subtasksByTask = subtasksByTask
        self.notes = notes
        self.tagIDsByNote = tagIDsByNote
        self.noteIDsByTask = noteIDsByTask
        self.noteIDsByNote = noteIDsByNote
    }

    /// The map of note ↔ note links for these pairs: each pair is entered under both notes.
    public static func noteLinks(_ pairs: [(UUID, UUID)]) -> [UUID: Set<UUID>] {
        var map: [UUID: Set<UUID>] = [:]
        for (first, second) in pairs where first != second {
            map[first, default: []].insert(second)
            map[second, default: []].insert(first)
        }
        return map
    }

    public static let empty = TaskLibrary()
}

/// How far a task's checklist is: "2/5".
public struct SubtaskProgress: Hashable, Sendable {
    public let done: Int
    public let total: Int

    public init(done: Int, total: Int) {
        self.done = done
        self.total = total
    }
}

extension TaskLibrary {
    public func project(id: UUID) -> Project? {
        projects.first { $0.id == id }
    }

    public func tag(id: UUID) -> Tag? {
        tags.first { $0.id == id }
    }

    /// Projects in alphabetical order for the sidebar, by the rules of `locale`.
    public func sortedProjects(locale: Locale) -> [Project] {
        projects.sorted { Self.alphabetical($0.name, $1.name, locale: locale, ids: ($0.id, $1.id)) }
    }

    /// Tags in alphabetical order for the sidebar, by the rules of `locale`.
    public func sortedTags(locale: Locale) -> [Tag] {
        tags.sorted { Self.alphabetical($0.name, $1.name, locale: locale, ids: ($0.id, $1.id)) }
    }

    /// A task's tags in alphabetical order.
    public func tags(ofTask taskID: UUID, locale: Locale) -> [Tag] {
        let ids = tagIDsByTask[taskID] ?? []
        return sortedTags(locale: locale).filter { ids.contains($0.id) }
    }

    /// A task's subtasks, in order.
    public func subtasks(ofTask taskID: UUID) -> [Subtask] {
        subtasksByTask[taskID] ?? []
    }

    /// The task's checklist progress; `nil` when it has no subtasks.
    public func subtaskProgress(ofTask taskID: UUID) -> SubtaskProgress? {
        guard let subtasks = subtasksByTask[taskID], !subtasks.isEmpty else { return nil }
        return SubtaskProgress(done: subtasks.count { $0.isCompleted }, total: subtasks.count)
    }

    private static func alphabetical(_ lhs: String, _ rhs: String, locale: Locale, ids: (UUID, UUID)) -> Bool {
        switch lhs.compare(rhs, options: [.caseInsensitive], range: nil, locale: locale) {
        case .orderedAscending: true
        case .orderedDescending: false
        case .orderedSame: ids.0.uuidString < ids.1.uuidString
        }
    }
}

// MARK: - Notes (plan 005)

extension TaskLibrary {
    public func task(id: UUID) -> TaskItem? {
        tasks.first { $0.id == id }
    }

    public func note(id: UUID) -> Note? {
        notes.first { $0.id == id }
    }

    /// Notes for the list: the one changed last comes first (Q9).
    public var sortedNotes: [Note] {
        notes.sorted(by: Self.recentFirst)
    }

    /// The notes that have a tag, most recently changed first (the tag view, Q3).
    public func notes(withTag tagID: UUID) -> [Note] {
        sortedNotes.filter { tagIDsByNote[$0.id]?.contains(tagID) == true }
    }

    /// The notes in a project, most recently changed first (the project view, plan 012 T5).
    public func notes(inProject projectID: UUID) -> [Note] {
        sortedNotes.filter { $0.projectID == projectID }
    }

    /// A note's tags in alphabetical order.
    public func tags(ofNote noteID: UUID, locale: Locale) -> [Tag] {
        let ids = tagIDsByNote[noteID] ?? []
        return sortedTags(locale: locale).filter { ids.contains($0.id) }
    }

    /// The notes linked to a task, most recently changed first.
    public func notes(ofTask taskID: UUID) -> [Note] {
        let ids = noteIDsByTask[taskID] ?? []
        return sortedNotes.filter { ids.contains($0.id) }
    }

    /// Whether a task has a linked note (the small icon in its row, Q10).
    public func hasNotes(task taskID: UUID) -> Bool {
        noteIDsByTask[taskID]?.isEmpty == false
    }

    /// Ids of the tasks linked to a note.
    public func taskIDs(ofNote noteID: UUID) -> Set<UUID> {
        Set(noteIDsByTask.filter { $0.value.contains(noteID) }.keys)
    }

    /// The tasks linked to a note: open ones first, oldest first; then completed ones,
    /// the one completed last first.
    public func tasks(ofNote noteID: UUID) -> [TaskItem] {
        Self.openFirst(tasks.filter { noteIDsByTask[$0.id]?.contains(noteID) == true })
    }

    /// Ids of the notes linked to a note (plan 023).
    public func noteIDs(linkedToNote noteID: UUID) -> Set<UUID> {
        noteIDsByNote[noteID] ?? []
    }

    /// The notes linked to a note, most recently changed first (plan 023).
    public func notes(linkedToNote noteID: UUID) -> [Note] {
        let ids = noteIDs(linkedToNote: noteID)
        return ids.isEmpty ? [] : sortedNotes.filter { ids.contains($0.id) }
    }

    /// Whether a note is linked to a task or to another note.
    public func hasLinks(note noteID: UUID) -> Bool {
        noteIDsByNote[noteID]?.isEmpty == false || noteIDsByTask.values.contains { $0.contains(noteID) }
    }

    /// Every task in the order the link picker offers them: open ones first, oldest
    /// first; then completed ones, the one completed last first (T14).
    public var tasksOpenFirst: [TaskItem] {
        Self.openFirst(tasks)
    }

    private static func openFirst(_ tasks: [TaskItem]) -> [TaskItem] {
        let open = tasks.filter { !$0.isCompleted }
        let completed = tasks
            .filter(\.isCompleted)
            .sorted { ($0.completedAt ?? .distantPast, $1.id.uuidString) > ($1.completedAt ?? .distantPast, $0.id.uuidString) }
        return open + completed
    }

    private static func recentFirst(_ lhs: Note, _ rhs: Note) -> Bool {
        if lhs.updatedAt != rhs.updatedAt { return lhs.updatedAt > rhs.updatedAt }
        if lhs.createdAt != rhs.createdAt { return lhs.createdAt > rhs.createdAt }
        return lhs.id.uuidString < rhs.id.uuidString
    }
}
