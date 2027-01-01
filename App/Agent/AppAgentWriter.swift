import Agent
import AppKit
import Core
import Observation
import Storage

/// The agent's writes in the app (plan 010, T2, T3): every change goes through `TaskEditor`, as the
/// user's own do, and everything of one answer becomes one undo step in the main window ("Agent
/// Changes"). Without a database nothing can be written.
@MainActor
@Observable
final class AppAgentWriter: AgentWriter, AgentMemoryKeeper {
    @ObservationIgnored private let store: TaskStore?
    /// The agent's memory (plan 011); its changes join the answer's undo step.
    @ObservationIgnored private let memoryStore: AgentMemoryStore?
    /// The main window's undo manager; the window hands it over when it appears.
    @ObservationIgnored weak var undoManager: UndoManager?
    /// The writes of the answer being written.
    @ObservationIgnored private var batch: UndoBatch?
    /// The task or note whose text the user is typing in; the detail views report it (T22).
    @ObservationIgnored var editing: ItemRef?
    /// The undo step's name: the agent's answer, or an outside app's call (plan 025).
    @ObservationIgnored private let action: TaskAction
    /// The agent's writer, when this one writes for an outside app (plan 025): it knows the main
    /// window's undo manager and what the user is typing in.
    @ObservationIgnored private weak var main: AppAgentWriter?

    init(store: TaskStore?, memoryStore: AgentMemoryStore? = nil) {
        self.store = store
        self.memoryStore = memoryStore
        action = .agentChanges
    }

    /// A writer for an outside app's calls (plan 025, Q6): its own undo steps, named apart from the
    /// agent's, so one call is never mixed into an answer the agent is writing at the same time.
    init(store: TaskStore?, externalBeside main: AppAgentWriter) {
        self.store = store
        memoryStore = nil
        action = .externalChanges
        self.main = main
    }

    struct Unavailable: Error {}

    /// The undo recorder of the answer being written.
    private var recorder: UndoManager {
        let batch = self.batch ?? UndoBatch()
        self.batch = batch
        return batch.recorder
    }

    // MARK: Memory (plan 011)

    var memories: [AgentMemory] { memoryStore?.memories ?? [] }

    func remember(_ text: String) throws -> AgentMemory {
        guard let memoryStore else { throw Unavailable() }
        return try memoryStore.add(text, source: .agent, undoManager: recorder)
    }

    func forget(_ id: UUID) throws -> AgentMemory {
        guard let memoryStore else { throw Unavailable() }
        return try memoryStore.delete(id, undoManager: recorder)
    }

    // MARK: Tasks and notes

    func perform(_ edit: AgentEdit) throws -> UUID? {
        guard let editor = store?.editor else { throw Unavailable() }
        let undo = recorder
        switch edit {
        case .createTask(let new):
            guard let task = try editor.create(
                title: new.title, deadline: new.deadline, priority: new.priority, projectID: new.projectID, undoManager: undo
            ) else { return nil }
            for name in new.tagNames { try editor.addTag(named: name, toTask: task.id, undoManager: undo) }
            for name in new.personNames { try editor.addPerson(named: name, toTask: task.id, undoManager: undo) }
            if !new.notes.isEmpty { try editor.appendToNotes(new.notes, ofTask: task.id, undoManager: undo) }
            for title in new.checklist { try editor.addSubtask(title: title, toTask: task.id, undoManager: undo) }
            return task.id
        case .updateTask(let id, let changes):
            if let title = changes.title { try editor.setTitle(title, id: id, undoManager: undo) }
            switch changes.deadline {
            case .set(let deadline): try editor.setDeadline(deadline, id: id, undoManager: undo)
            case .remove: try editor.setDeadline(nil, id: id, undoManager: undo)
            case nil: break
            }
            if let priority = changes.priority { try editor.setPriority(priority, id: id, undoManager: undo) }
            switch changes.project {
            case .set(let projectID): try editor.setProject(projectID, id: id, undoManager: undo)
            case .remove: try editor.setProject(nil, id: id, undoManager: undo)
            case nil: break
            }
            for name in changes.addTagNames { try editor.addTag(named: name, toTask: id, undoManager: undo) }
            for tagID in changes.removeTagIDs { try editor.removeTag(id: tagID, fromTask: id, undoManager: undo) }
            for name in changes.addPersonNames { try editor.addPerson(named: name, toTask: id, undoManager: undo) }
            for personID in changes.removePersonIDs { try editor.removePerson(id: personID, fromTask: id, undoManager: undo) }
            if let completed = changes.completed { try editor.setCompleted(completed, id: id, undoManager: undo) }
            if let text = changes.notes { try editor.replaceNotes(text, ofTask: id, undoManager: undo) }
            if let text = changes.appendNotes { try editor.appendToNotes(text, ofTask: id, undoManager: undo) }
            for title in changes.addChecklist { try editor.addSubtask(title: title, toTask: id, undoManager: undo) }
            for subtaskID in changes.check { try editor.setSubtaskCompleted(true, id: subtaskID, undoManager: undo) }
            for subtaskID in changes.uncheck { try editor.setSubtaskCompleted(false, id: subtaskID, undoManager: undo) }
            return nil
        case .createNote(let new):
            let note: Note? = if let taskID = new.taskID {
                try editor.createNote(body: new.text, linkedToTask: taskID, undoManager: undo)
            } else {
                try editor.createNote(body: new.text, undoManager: undo)
            }
            guard let note else { return nil }
            // An explicit project wins over the task's (plan 012, T9).
            if let projectID = new.projectID { try editor.setProject(projectID, noteID: note.id, undoManager: undo) }
            for name in new.tagNames { try editor.addTag(named: name, toNote: note.id, undoManager: undo) }
            for name in new.personNames { try editor.addPerson(named: name, toNote: note.id, undoManager: undo) }
            return note.id
        case .updateNote(let id, let changes):
            if let text = changes.text { try editor.replaceNoteText(text, id: id, undoManager: undo) }
            if let text = changes.appendText { try editor.appendToNote(text, id: id, undoManager: undo) }
            switch changes.project {
            case .set(let projectID): try editor.setProject(projectID, noteID: id, undoManager: undo)
            case .remove: try editor.setProject(nil, noteID: id, undoManager: undo)
            case nil: break
            }
            for name in changes.addTagNames { try editor.addTag(named: name, toNote: id, undoManager: undo) }
            for tagID in changes.removeTagIDs { try editor.removeTag(id: tagID, fromNote: id, undoManager: undo) }
            for name in changes.addPersonNames { try editor.addPerson(named: name, toNote: id, undoManager: undo) }
            for personID in changes.removePersonIDs { try editor.removePerson(id: personID, fromNote: id, undoManager: undo) }
            return nil
        case .link(let taskID, let noteID, let linked):
            if linked {
                try editor.link(taskID: taskID, noteID: noteID, undoManager: undo)
            } else {
                try editor.unlink(taskID: taskID, noteID: noteID, undoManager: undo)
            }
            return nil
        case .linkNotes(let noteID, let otherID, let linked):
            if linked {
                try editor.link(noteID: noteID, toNote: otherID, undoManager: undo)
            } else {
                try editor.unlink(noteID: noteID, fromNote: otherID, undoManager: undo)
            }
            return nil
        case .delete(let taskIDs, let noteIDs):
            for id in taskIDs { try editor.delete(id: id, undoManager: undo) }
            for id in noteIDs { try editor.deleteNote(id: id, undoManager: undo) }
            return nil
        }
    }

    func isBeingEdited(_ item: ItemRef) -> Bool {
        (main ?? self).editing == item
    }

    /// The user stopped typing in `item` (when it is still the one reported).
    func stoppedEditing(_ item: ItemRef) {
        if editing == item { editing = nil }
    }

    func finishAnswer(onUndo: @escaping @MainActor (Bool) -> Void) {
        guard let batch else { return }
        self.batch = nil
        batch.register(on: undoManager ?? main?.undoManager, actionName: String(localized: action.undoName), onChange: onUndo)
    }
}
