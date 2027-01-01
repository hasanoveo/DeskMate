import Core
import Foundation

/// Tasks and notes kept in memory, read and written like the app's own (plan 010, T2): for tests and
/// for the model check, which must never touch the user's data. The rules follow `TaskEditor`: a
/// new tag is created on use and goes when no task or note has it any more; a new person is created
/// on use and stays; subtasks are added at the end. There is no undo — `finishAnswer` only counts answers.
@MainActor
public final class LibraryAgentStore: AgentDataSource, AgentWriter {
    public private(set) var library: TaskLibrary
    public var now: Date
    public let timeZone: TimeZone
    public let locale: Locale
    /// How many answers were finished (`finishAnswer`).
    public private(set) var finishedAnswers = 0
    /// Every edit performed, in order.
    public private(set) var edits: [AgentEdit] = []
    /// The item the "user" is typing in (tests set it).
    public var editing: ItemRef?
    /// What each finished answer asked to be told on undo and redo (tests call them).
    public private(set) var undoHandlers: [@MainActor (Bool) -> Void] = []

    public init(library: TaskLibrary, now: Date, timeZone: TimeZone, locale: Locale = Locale(identifier: "en")) {
        self.library = library
        self.now = now
        self.timeZone = timeZone
        self.locale = locale
    }

    // MARK: Reading

    public func snapshot() async -> AgentSnapshot {
        AgentSnapshot(library: library, now: now, timeZone: timeZone, locale: locale)
    }

    /// Every word must start a word of the title or text, as in the app's index (D-042).
    public func search(_ query: SearchQuery, taskLimit: Int, noteLimit: Int) async throws -> [SearchHit] {
        func matches(_ text: String) -> Bool {
            let words = SearchText.words(text)
            return query.words.allSatisfy { word in words.contains { $0.hasPrefix(word) } }
        }
        let tasks = library.tasks.filter { matches($0.title + " " + $0.notes) }.prefix(taskLimit)
        let notes = library.notes.filter { matches($0.body) }.prefix(noteLimit)
        return tasks.map { SearchHit(kind: .task, id: $0.id) } + notes.map { SearchHit(kind: .note, id: $0.id) }
    }

    // MARK: Writing

    public func perform(_ edit: AgentEdit) throws -> UUID? {
        edits.append(edit)
        switch edit {
        case .createTask(let new):
            let task = TaskItem(
                title: new.title, notes: new.notes, deadline: new.deadline, priority: new.priority,
                projectID: new.projectID, createdAt: now
            )
            library.tasks.append(task)
            for name in new.tagNames { addTag(named: name, toTask: task.id) }
            for name in new.personNames { addPerson(named: name, toTask: task.id) }
            addSubtasks(new.checklist, toTask: task.id)
            return task.id
        case .updateTask(let id, let changes):
            update(id, changes)
            return nil
        case .createNote(let new):
            let taskProject = new.taskID.flatMap { id in library.tasks.first { $0.id == id } }?.projectID
            let note = Note(body: new.text, createdAt: now, projectID: new.projectID ?? taskProject)
            library.notes.append(note)
            for name in new.tagNames { addTag(named: name, toNote: note.id) }
            for name in new.personNames { addPerson(named: name, toNote: note.id) }
            if let taskID = new.taskID { library.noteIDsByTask[taskID, default: []].insert(note.id) }
            return note.id
        case .updateNote(let id, let changes):
            if let text = changes.text, let index = library.notes.firstIndex(where: { $0.id == id }) {
                library.notes[index].body = text.trimmingCharacters(in: .whitespacesAndNewlines)
                library.notes[index].updatedAt = now
            }
            if let text = changes.appendText, let index = library.notes.firstIndex(where: { $0.id == id }) {
                library.notes[index].body = AgentText.appending(text, to: library.notes[index].body)
                library.notes[index].updatedAt = now
            }
            if let project = changes.project, let index = library.notes.firstIndex(where: { $0.id == id }) {
                switch project {
                case .set(let projectID): library.notes[index].projectID = projectID
                case .remove: library.notes[index].projectID = nil
                }
            }
            for name in changes.addTagNames { addTag(named: name, toNote: id) }
            for tagID in changes.removeTagIDs {
                library.tagIDsByNote[id]?.remove(tagID)
                if library.tagIDsByNote[id]?.isEmpty == true { library.tagIDsByNote[id] = nil }
                removeTagIfUnused(tagID)
            }
            for name in changes.addPersonNames { addPerson(named: name, toNote: id) }
            for personID in changes.removePersonIDs {
                library.personIDsByNote[id]?.remove(personID)
                if library.personIDsByNote[id]?.isEmpty == true { library.personIDsByNote[id] = nil }
            }
            return nil
        case .link(let taskID, let noteID, let linked):
            if linked {
                library.noteIDsByTask[taskID, default: []].insert(noteID)
            } else {
                library.noteIDsByTask[taskID]?.remove(noteID)
                if library.noteIDsByTask[taskID]?.isEmpty == true { library.noteIDsByTask[taskID] = nil }
            }
            return nil
        case .linkNotes(let noteID, let otherID, let linked):
            for (one, other) in [(noteID, otherID), (otherID, noteID)] {
                if linked {
                    library.noteIDsByNote[one, default: []].insert(other)
                } else {
                    library.noteIDsByNote[one]?.remove(other)
                    if library.noteIDsByNote[one]?.isEmpty == true { library.noteIDsByNote[one] = nil }
                }
            }
            return nil
        case .delete(let taskIDs, let noteIDs):
            for id in taskIDs { deleteTask(id) }
            for id in noteIDs { deleteNote(id) }
            return nil
        }
    }

    private func deleteTask(_ id: UUID) {
        library.tasks.removeAll { $0.id == id }
        library.subtasksByTask[id] = nil
        library.noteIDsByTask[id] = nil
        library.personIDsByTask[id] = nil
        let tagIDs = library.tagIDsByTask.removeValue(forKey: id) ?? []
        tagIDs.forEach(removeTagIfUnused)
    }

    private func deleteNote(_ id: UUID) {
        library.notes.removeAll { $0.id == id }
        for taskID in library.noteIDsByTask.keys {
            library.noteIDsByTask[taskID]?.remove(id)
            if library.noteIDsByTask[taskID]?.isEmpty == true { library.noteIDsByTask[taskID] = nil }
        }
        for other in library.noteIDsByNote.removeValue(forKey: id) ?? [] {
            library.noteIDsByNote[other]?.remove(id)
            if library.noteIDsByNote[other]?.isEmpty == true { library.noteIDsByNote[other] = nil }
        }
        library.personIDsByNote[id] = nil
        let tagIDs = library.tagIDsByNote.removeValue(forKey: id) ?? []
        tagIDs.forEach(removeTagIfUnused)
    }

    public func isBeingEdited(_ item: ItemRef) -> Bool {
        editing == item
    }

    public func finishAnswer(onUndo: @escaping @MainActor (Bool) -> Void) {
        finishedAnswers += 1
        undoHandlers.append(onUndo)
    }

    private func update(_ id: UUID, _ changes: TaskChanges) {
        guard let index = library.tasks.firstIndex(where: { $0.id == id }) else { return }
        var task = library.tasks[index]
        if let title = changes.title { task.title = title }
        switch changes.deadline {
        case .set(let deadline): task.deadline = deadline
        case .remove: task.deadline = nil
        case nil: break
        }
        if let priority = changes.priority { task.priority = priority }
        switch changes.project {
        case .set(let projectID): task.projectID = projectID
        case .remove: task.projectID = nil
        case nil: break
        }
        if let completed = changes.completed, completed != task.isCompleted { task.completedAt = completed ? now : nil }
        if let text = changes.notes { task.notes = text.trimmingCharacters(in: .whitespacesAndNewlines) }
        if let text = changes.appendNotes { task.notes = AgentText.appending(text, to: task.notes) }
        if task != library.tasks[index] {
            task.updatedAt = now
            library.tasks[index] = task
        }
        for name in changes.addTagNames { addTag(named: name, toTask: id) }
        for tagID in changes.removeTagIDs { removeTag(tagID, fromTask: id) }
        for name in changes.addPersonNames { addPerson(named: name, toTask: id) }
        for personID in changes.removePersonIDs {
            library.personIDsByTask[id]?.remove(personID)
            if library.personIDsByTask[id]?.isEmpty == true { library.personIDsByTask[id] = nil }
        }
        addSubtasks(changes.addChecklist, toTask: id)
        setSubtasks(changes.check, completed: true, ofTask: id)
        setSubtasks(changes.uncheck, completed: false, ofTask: id)
    }

    private func addTag(named name: String, toTask taskID: UUID) {
        guard let tag = tag(named: name) else { return }
        library.tagIDsByTask[taskID, default: []].insert(tag.id)
    }

    private func addTag(named name: String, toNote noteID: UUID) {
        guard let tag = tag(named: name) else { return }
        library.tagIDsByNote[noteID, default: []].insert(tag.id)
    }

    /// The tag with this name, created when there is none.
    private func tag(named name: String) -> Tag? {
        guard let cleaned = ItemName.cleanedTag(name) else { return nil }
        if let existing = library.tags.first(where: { $0.nameKey == ItemName.key(cleaned) }) { return existing }
        let tag = Tag(name: cleaned, createdAt: now)
        library.tags.append(tag)
        return tag
    }

    private func addPerson(named name: String, toTask taskID: UUID) {
        guard let person = person(named: name) else { return }
        library.personIDsByTask[taskID, default: []].insert(person.id)
        library.personLinkedAt[person.id] = now
    }

    private func addPerson(named name: String, toNote noteID: UUID) {
        guard let person = person(named: name) else { return }
        library.personIDsByNote[noteID, default: []].insert(person.id)
        library.personLinkedAt[person.id] = now
    }

    /// The person with this name, created when there is none. Unlike a tag, a person stays when
    /// nothing has them (plan 029, P1).
    private func person(named name: String) -> Person? {
        guard let cleaned = ItemName.cleaned(name) else { return nil }
        if let existing = library.people.first(where: { $0.nameKey == ItemName.key(cleaned) }) { return existing }
        let person = Person(name: cleaned, createdAt: now)
        library.people.append(person)
        return person
    }

    private func removeTag(_ tagID: UUID, fromTask taskID: UUID) {
        library.tagIDsByTask[taskID]?.remove(tagID)
        if library.tagIDsByTask[taskID]?.isEmpty == true { library.tagIDsByTask[taskID] = nil }
        removeTagIfUnused(tagID)
    }

    /// A tag lives while a task or a note has it (D-030, D-051).
    private func removeTagIfUnused(_ tagID: UUID) {
        let inUse = library.tagIDsByTask.values.contains { $0.contains(tagID) }
            || library.tagIDsByNote.values.contains { $0.contains(tagID) }
        if !inUse { library.tags.removeAll { $0.id == tagID } }
    }

    private func addSubtasks(_ titles: [String], toTask taskID: UUID) {
        var steps = library.subtasksByTask[taskID] ?? []
        for title in titles {
            let position = (steps.map(\.position).max() ?? -1) + 1
            steps.append(Subtask(taskID: taskID, title: title, position: position, createdAt: now))
        }
        if !steps.isEmpty { library.subtasksByTask[taskID] = steps }
    }

    private func setSubtasks(_ ids: [UUID], completed: Bool, ofTask taskID: UUID) {
        guard var steps = library.subtasksByTask[taskID] else { return }
        for index in steps.indices where ids.contains(steps[index].id) && steps[index].isCompleted != completed {
            steps[index].completedAt = completed ? now : nil
        }
        library.subtasksByTask[taskID] = steps
    }
}
