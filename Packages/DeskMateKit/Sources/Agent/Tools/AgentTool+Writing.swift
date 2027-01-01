import AI
import Core
import Foundation
import Synchronization

/// How many writes one answer may still make (plan 010, T9). A deleted item counts as one write.
public final class AgentWriteBudget: Sendable {
    public static let perAnswer = 20
    private let left: Mutex<Int>

    public init(limit: Int = AgentWriteBudget.perAnswer) {
        left = Mutex(limit)
    }

    /// Takes `count` writes; `false` when that many are no longer left.
    func spend(_ count: Int = 1) -> Bool {
        left.withLock { left in
            guard left >= count else { return false }
            left -= count
            return true
        }
    }
}

extension AgentTool {
    /// One call of a writing tool: its arguments are checked against the library first; only a
    /// valid call reaches the writer (plan 010, T4–T9).
    struct Write {
        let tool: AgentTool
        let arguments: ToolArguments
        let snapshot: AgentSnapshot
        let data: any AgentDataSource
        let writer: any AgentWriter
        let budget: AgentWriteBudget?
        let confirm: AgentConfirmer?
        /// What this answer has read in full: a text is replaced only after that (plan 021, Q2).
        let reads: AgentReadLog?

        /// A failed check: the message goes back to the model.
        struct Rejection: Error {
            let message: String
            init(_ message: String) { self.message = message }
        }

        func run() async -> AgentToolResult {
            do {
                switch tool {
                case .createTask: return try await createTask()
                case .updateTask: return try await updateTask()
                case .createNote: return try await createNote()
                case .updateNote: return try await updateNote()
                case .linkTaskAndNote: return try await link()
                case .linkNotes: return try await linkNotes()
                case .deleteItems: return try await delete()
                default: return tool.failure("Not a writing tool.")
                }
            } catch let rejection as Rejection {
                return tool.failure(rejection.message)
            } catch {
                return tool.failure("The change could not be saved.")
            }
        }

        // MARK: Tasks

        private func createTask() async throws -> AgentToolResult {
            guard let title = arguments.string("title") else { throw Rejection("\"title\" is required.") }
            var new = NewTask(title: title)
            if arguments.has("deadline") {
                guard let text = arguments.string("deadline") else { throw Rejection("\"deadline\" is empty; leave it out.") }
                new.deadline = try deadline(text)
            }
            if arguments.has("priority") { new.priority = try priority() }
            if let name = arguments.string("project") { new.projectID = try project(named: name).id }
            new.tagNames = try tagNames("tags")
            new.personNames = try personNames("people")
            new.notes = arguments.text("notes") ?? ""
            new.checklist = try list("checklist")
            try spend()
            guard let id = try await writer.perform(.createTask(new)) else { throw Rejection("The task was not created.") }
            let after = await data.snapshot()
            guard let task = after.library.task(id: id) else { throw Rejection("The task was not created.") }
            reads?.saw(task)
            let item = AgentItem(ref: .task(id), title: task.title)
            return result(.init(result: "created", changed: nil, task: ToolOutput(after).details(of: task)), changes: [AgentChange(.created, item)])
        }

        private func updateTask() async throws -> AgentToolResult {
            let old = try task(arguments.string("id"))
            try await notBeingEdited(.task(old.id), title: old.title)
            var changes = TaskChanges()
            if arguments.has("title") {
                guard let title = arguments.string("title") else { throw Rejection("\"title\" cannot be empty.") }
                changes.title = title
            }
            if arguments.has("deadline") {
                let text = arguments.text("deadline") ?? ""
                changes.deadline = text.isEmpty ? .remove : .set(try deadline(text))
            }
            if arguments.has("priority") { changes.priority = try priority() }
            if arguments.has("project") {
                let name = arguments.text("project") ?? ""
                changes.project = name.isEmpty ? .remove : .set(try project(named: name).id)
            }
            changes.addTagNames = try tagNames("add_tags")
            let tagsOfTask = snapshot.library.tags(ofTask: old.id, locale: snapshot.locale)
            changes.removeTagIDs = try tagNames("remove_tags").map { name in
                guard let tag = tagsOfTask.first(where: { $0.nameKey == ItemName.key(name) }) else {
                    throw Rejection("The task has no tag \"\(name)\".")
                }
                return tag.id
            }
            changes.addPersonNames = try personNames("add_people")
            changes.removePersonIDs = try personIDs(
                "remove_people", of: snapshot.library.people(ofTask: old.id, locale: snapshot.locale), on: "task"
            )
            if arguments.has("completed") {
                guard let completed = arguments.bool("completed") else { throw Rejection("\"completed\" must be true or false.") }
                changes.completed = completed
            }
            if arguments.has("notes") {
                guard !arguments.has("append_notes") else {
                    throw Rejection("Give notes (to replace the notes) or append_notes (to add to them), not both.")
                }
                guard let notes = arguments.text("notes") else { throw Rejection("\"notes\" must be a text.") }
                guard old.notes.count <= AgentTool.textLimit else {
                    throw Rejection("The task's notes are too long to replace. Add to them with append_notes, or ask the user.")
                }
                guard reads?.hasSeen(old.id, text: old.notes) == true else {
                    throw Rejection(
                        "Read the task with get_task first: its notes are replaced only after you have read them as they are now."
                    )
                }
                changes.notes = notes
            }
            changes.appendNotes = arguments.string("append_notes")
            changes.addChecklist = try list("add_checklist")
            let steps = snapshot.library.subtasks(ofTask: old.id).map(\.id)
            changes.check = try subtaskIDs("check", of: steps)
            changes.uncheck = try subtaskIDs("uncheck", of: steps)
            guard changes != TaskChanges() else { throw Rejection("Give at least one field to change.") }
            try spend()
            _ = try await writer.perform(.updateTask(id: old.id, changes))
            let after = await data.snapshot()
            guard let new = after.library.task(id: old.id) else { throw Rejection("The task is gone.") }
            reads?.saw(new)
            let done = AgentChange.task(from: old, to: new, before: snapshot.library, after: after.library)
            let fields = done.flatMap { change -> [String] in
                switch change.kind {
                case .changed(let fields): fields.map(\.rawValue)
                case .completed, .reopened: ["completed"]
                default: []
                }
            }
            return result(
                .init(result: done.isEmpty ? "unchanged" : "updated", changed: fields.isEmpty ? nil : fields, task: ToolOutput(after).details(of: new)),
                changes: done
            )
        }

        // MARK: Notes

        private func createNote() async throws -> AgentToolResult {
            guard let text = arguments.string("text") else { throw Rejection("\"text\" is required.") }
            var new = NewNote(text: text, tagNames: try tagNames("tags"), personNames: try personNames("people"))
            if let name = arguments.string("project") { new.projectID = try project(named: name).id }
            var linkedTask: TaskItem?
            if arguments.has("task_id") {
                linkedTask = try task(arguments.string("task_id"), key: "task_id")
                new.taskID = linkedTask?.id
            }
            try spend()
            guard let id = try await writer.perform(.createNote(new)) else { throw Rejection("The note was not created.") }
            let after = await data.snapshot()
            guard let note = after.library.note(id: id) else { throw Rejection("The note was not created.") }
            reads?.saw(note)
            let item = AgentItem(ref: .note(id), title: note.title)
            var changes = [AgentChange(.created, item)]
            if let linkedTask { changes.append(AgentChange(.linked(AgentItem(ref: .task(linkedTask.id), title: linkedTask.title)), item)) }
            return noteResult(.init(result: "created", changed: nil, note: ToolOutput(after).details(of: note)), changes: changes)
        }

        private func updateNote() async throws -> AgentToolResult {
            let old = try note(arguments.string("id"), key: "id")
            try notLocked(old)
            try await notBeingEdited(.note(old.id), title: old.title)
            var changes = NoteChanges()
            if arguments.has("text") {
                guard !arguments.has("append_text") else {
                    throw Rejection("Give text (to replace the note's text) or append_text (to add to it), not both.")
                }
                guard let text = arguments.string("text") else {
                    throw Rejection("\"text\" cannot be empty: a note's first line is its title.")
                }
                guard reads?.hasSeen(old.id, text: old.body) == true else {
                    throw Rejection(
                        "Read all of the note with get_note first (every part, when it comes in parts): its text is "
                            + "replaced only after you have read it as it is now."
                    )
                }
                changes.text = text
            }
            changes.appendText = arguments.string("append_text")
            if arguments.has("project") {
                let name = arguments.text("project") ?? ""
                changes.project = name.isEmpty ? .remove : .set(try project(named: name).id)
            }
            changes.addTagNames = try tagNames("add_tags")
            let tagsOfNote = snapshot.library.tags(ofNote: old.id, locale: snapshot.locale)
            changes.removeTagIDs = try tagNames("remove_tags").map { name in
                guard let tag = tagsOfNote.first(where: { $0.nameKey == ItemName.key(name) }) else {
                    throw Rejection("The note has no tag \"\(name)\".")
                }
                return tag.id
            }
            changes.addPersonNames = try personNames("add_people")
            changes.removePersonIDs = try personIDs(
                "remove_people", of: snapshot.library.people(ofNote: old.id, locale: snapshot.locale), on: "note"
            )
            guard changes != NoteChanges() else {
                throw Rejection("Give text, append_text, project, add_tags, remove_tags, add_people or remove_people.")
            }
            try spend()
            _ = try await writer.perform(.updateNote(id: old.id, changes))
            let after = await data.snapshot()
            guard let new = after.library.note(id: old.id) else { throw Rejection("The note is gone.") }
            reads?.saw(new)
            let done = AgentChange.note(from: old, to: new, before: snapshot.library, after: after.library)
            let fields = done.flatMap { change -> [String] in
                if case .changed(let fields) = change.kind { fields.map(\.rawValue) } else { [] }
            }
            return noteResult(
                .init(result: done.isEmpty ? "unchanged" : "updated", changed: fields.isEmpty ? nil : fields, note: ToolOutput(after).details(of: new)),
                changes: done
            )
        }

        private func link() async throws -> AgentToolResult {
            let task = try task(arguments.string("task_id"), key: "task_id")
            let note = try note(arguments.string("note_id"), key: "note_id")
            var linked = true
            if arguments.has("unlink") {
                guard let unlink = arguments.bool("unlink") else { throw Rejection("\"unlink\" must be true or false.") }
                linked = !unlink
            }
            let taskItem = AgentItem(ref: .task(task.id), title: task.title)
            let noteItem = AgentItem(ref: .note(note.id), title: note.title)
            let isLinked = snapshot.library.taskIDs(ofNote: note.id).contains(task.id)
            var changes: [AgentChange] = []
            if isLinked != linked {
                try spend()
                _ = try await writer.perform(.link(taskID: task.id, noteID: note.id, linked: linked))
                changes = [AgentChange(linked ? .linked(noteItem) : .unlinked(noteItem), taskItem)]
            }
            let output = ToolOutput.LinkWrite(
                result: changes.isEmpty ? "unchanged" : (linked ? "linked" : "unlinked"),
                task: .init(id: task.id.uuidString, title: task.title),
                note: .init(id: note.id.uuidString, title: note.title)
            )
            return AgentToolResult(content: ToolOutput.encode(output), activity: AgentActivity(tool: tool), changes: changes)
        }

        /// Links a note to one or more notes, or removes those links (plan 023). A link has no
        /// direction, so the ids may come in either order; a note is not linked to itself. Every id is
        /// checked before anything is written, so a wrong one changes nothing.
        private func linkNotes() async throws -> AgentToolResult {
            let note = try note(arguments.string("note_id"), key: "note_id")
            let many = try list("other_note_ids")
            var ids = many
            if let one = arguments.string("other_note_id") { ids.insert(one, at: 0) }
            guard !ids.isEmpty else { throw Rejection("Give other_note_id, or other_note_ids for several notes.") }
            let key = many.isEmpty ? "other_note_id" : "other_note_ids"
            let others = try unique(ids).map { try self.note($0, key: key) }
            guard !others.contains(where: { $0.id == note.id }) else {
                throw Rejection("A note cannot be linked to itself: give different notes.")
            }
            var linked = true
            if arguments.has("unlink") {
                guard let unlink = arguments.bool("unlink") else { throw Rejection("\"unlink\" must be true or false.") }
                linked = !unlink
            }
            let noteItem = AgentItem(ref: .note(note.id), title: note.title)
            let current = snapshot.library.noteIDs(linkedToNote: note.id)
            let changing = others.filter { current.contains($0.id) != linked }
            try spend(changing.count)
            var changes: [AgentChange] = []
            for other in changing {
                _ = try await writer.perform(.linkNotes(noteID: note.id, otherID: other.id, linked: linked))
                let otherItem = AgentItem(ref: .note(other.id), title: other.title)
                changes.append(AgentChange(linked ? .linked(otherItem) : .unlinked(otherItem), noteItem))
            }
            let changed = Set(changing.map(\.id))
            func result(_ other: Note) -> String { changed.contains(other.id) ? (linked ? "linked" : "unlinked") : "unchanged" }
            let content = if many.isEmpty, let other = others.first {
                ToolOutput.encode(ToolOutput.NoteLinkWrite(
                    result: result(other),
                    note: .init(id: note.id.uuidString, title: note.title),
                    otherNote: .init(id: other.id.uuidString, title: other.title)
                ))
            } else {
                ToolOutput.encode(ToolOutput.NoteLinksWrite(
                    note: .init(id: note.id.uuidString, title: note.title),
                    otherNotes: others.map { .init(id: $0.id.uuidString, title: $0.title, result: result($0)) }
                ))
            }
            return AgentToolResult(content: content, activity: AgentActivity(tool: tool), changes: changes)
        }

        // MARK: Deleting

        /// Asks the user first (T7); writes only after a yes.
        private func delete() async throws -> AgentToolResult {
            let tasks = try unique(list("task_ids")).map { try task($0, key: "task_ids") }
            let notes = try unique(list("note_ids")).map { try note($0, key: "note_ids") }
            for note in notes { try notLocked(note) }
            guard !tasks.isEmpty || !notes.isEmpty else { throw Rejection("Give task_ids or note_ids.") }
            for task in tasks { try await notBeingEdited(.task(task.id), title: task.title) }
            for note in notes { try await notBeingEdited(.note(note.id), title: note.title) }
            guard let confirm else { throw Rejection("Deleting needs the user's confirmation, which is not possible here.") }
            let items = tasks.map { AgentItem(ref: .task($0.id), title: $0.title) }
                + notes.map { AgentItem(ref: .note($0.id), title: $0.title) }
            try spend(items.count)
            guard await confirm(AgentConfirmation(action: .delete, items: items)) else {
                let output = ToolOutput.DeleteWrite(
                    result: "declined", message: "The user declined; nothing was deleted.", tasks: nil, notes: nil
                )
                return AgentToolResult(content: ToolOutput.encode(output), activity: AgentActivity(tool: tool))
            }
            try Task.checkCancellation()
            _ = try await writer.perform(.delete(taskIDs: tasks.map(\.id), noteIDs: notes.map(\.id)))
            let output = ToolOutput.DeleteWrite(
                result: "deleted",
                message: nil,
                tasks: tasks.isEmpty ? nil : tasks.map { .init(id: $0.id.uuidString, title: $0.title) },
                notes: notes.isEmpty ? nil : notes.map { .init(id: $0.id.uuidString, title: $0.title) }
            )
            return AgentToolResult(
                content: ToolOutput.encode(output),
                activity: AgentActivity(tool: tool),
                changes: items.map { AgentChange(.deleted, $0) }
            )
        }

        private func unique(_ texts: [String]) -> [String] {
            var seen = Set<String>()
            return texts.filter { seen.insert($0.lowercased()).inserted }
        }

        // MARK: Checks

        /// The user is typing in this item: it is left alone (T22).
        private func notBeingEdited(_ item: ItemRef, title: String) async throws {
            guard await writer.isBeingEdited(item) else { return }
            throw Rejection(
                "The user is editing \"\(title)\" right now, so nothing was changed. Tell them to finish editing it "
                    + "(leave its text) and ask again."
            )
        }

        /// The task with this id; a note's id or an unknown one is rejected.
        private func task(_ text: String?, key: String = "id") throws -> TaskItem {
            guard let text, let id = UUID(uuidString: text) else { throw Rejection("\"\(key)\" must be a task id.") }
            if let task = snapshot.library.task(id: id) { return task }
            if snapshot.library.note(id: id) != nil { throw Rejection("\"\(key)\" is a note's id, not a task's.") }
            throw Rejection("No task has the id in \"\(key)\".")
        }

        /// The note with this id; a task's id or an unknown one is rejected.
        private func note(_ text: String?, key: String) throws -> Note {
            guard let text, let id = UUID(uuidString: text) else { throw Rejection("\"\(key)\" must be a note id.") }
            if let note = snapshot.library.note(id: id) { return note }
            if snapshot.library.task(id: id) != nil { throw Rejection("\"\(key)\" is a task's id, not a note's.") }
            throw Rejection("No note has the id in \"\(key)\".")
        }

        /// A locked note is the user's alone: the agent neither changes nor deletes it (plan 015).
        private func notLocked(_ note: Note) throws {
            guard note.isLocked else { return }
            throw Rejection("The note \"\(note.title)\" is locked. Only the user can change or delete it.")
        }

        /// An existing project; the agent never creates one (T4).
        private func project(named name: String) throws -> Project {
            let key = ItemName.key(name)
            if let project = snapshot.library.projects.first(where: { $0.nameKey == key }) { return project }
            let names = snapshot.library.sortedProjects(locale: snapshot.locale).map(\.name)
            let known = names.isEmpty ? "There are no projects." : "The projects are: \(names.joined(separator: ", "))."
            throw Rejection("No project is named \"\(name)\". \(known) Tasks and notes go only into an existing project; ask the user.")
        }

        /// The app's own reading of a deadline (T8): the user's words, or YYYY-MM-DD [HH:mm].
        private func deadline(_ text: String) throws -> Deadline {
            let normalized = text.replacingOccurrences(
                of: #"^(\d{4}-\d{2}-\d{2})[T ](\d{1,2}:\d{2})(:\d{2})?\S*$"#,
                with: "$1 $2",
                options: .regularExpression
            )
            guard let deadline = DeadlineParser(timeZone: snapshot.timeZone).parse(normalized, now: snapshot.now) else {
                throw Rejection("Could not read the deadline \"\(text)\"; write it as YYYY-MM-DD or YYYY-MM-DD HH:mm.")
            }
            return deadline
        }

        private func priority() throws -> TaskPriority {
            switch arguments.string("priority")?.lowercased() {
            case "normal": .normal
            case "high": .high
            default: throw Rejection("\"priority\" must be normal or high.")
            }
        }

        private func list(_ key: String) throws -> [String] {
            guard arguments.has(key) else { return [] }
            guard let list = arguments.strings(key) else { throw Rejection("\"\(key)\" must be a list of texts.") }
            return list
        }

        private func tagNames(_ key: String) throws -> [String] {
            try list(key).compactMap(ItemName.cleanedTag)
        }

        /// Names of people, cleaned like the app cleans them; empty ones are dropped (plan 030, R1).
        private func personNames(_ key: String) throws -> [String] {
            try list(key).compactMap(ItemName.cleaned)
        }

        /// The ids of the named people, who must be on the item; mail addresses are never named
        /// in the message (R7).
        private func personIDs(_ key: String, of people: [Person], on kind: String) throws -> [UUID] {
            try personNames(key).map { name in
                guard let person = people.first(where: { $0.nameKey == ItemName.key(name) }) else {
                    let names = people.map(\.name)
                    let known = names.isEmpty ? "It has no people." : "Its people are: \(names.joined(separator: ", "))."
                    throw Rejection("The \(kind) has no person \"\(name)\". \(known)")
                }
                return person.id
            }
        }

        private func subtaskIDs(_ key: String, of steps: [UUID]) throws -> [UUID] {
            try list(key).map { text in
                guard let id = UUID(uuidString: text), steps.contains(id) else {
                    throw Rejection("\"\(key)\" must hold ids of this task's checklist items (see get_task).")
                }
                return id
            }
        }

        private func spend(_ count: Int = 1) throws {
            guard budget?.spend(count) ?? true else {
                throw Rejection("Too many changes in one answer (at most \(AgentWriteBudget.perAnswer)). Tell the user what is left.")
            }
        }

        private func result(_ output: ToolOutput.TaskWrite, changes: [AgentChange]) -> AgentToolResult {
            AgentToolResult(content: ToolOutput.encode(output), activity: AgentActivity(tool: tool), changes: changes)
        }

        private func noteResult(_ output: ToolOutput.NoteWrite, changes: [AgentChange]) -> AgentToolResult {
            AgentToolResult(content: ToolOutput.encode(output), activity: AgentActivity(tool: tool), changes: changes)
        }
    }
}
