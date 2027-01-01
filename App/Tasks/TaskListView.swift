import Core
import DesignSystem
import SwiftUI

/// The list column of a task view: rows from the database, kept live. A tag's view also
/// lists the notes with that tag, under the tasks (Q3).
struct TaskListView: View {
    let view: TaskView
    /// The line shown when the view has no tasks.
    let emptyMessage: String
    let store: TaskStore
    /// The selected tasks and, in a project's or tag's view, notes: one, several (plan 031) or none.
    @Binding var selection: Set<ItemRef>
    /// The task whose title is being edited in its row.
    @Binding var renaming: UUID?
    /// Whether the new-task row is open.
    @Binding var isAdding: Bool
    let newTask: NewTaskAction?
    /// Makes a note: offered on the list's empty space in a project's or tag's view (A6).
    var newNote: NewTaskAction? = nil
    let actions: (UUID) -> SelectedTaskActions?
    /// Opens a task in place of the list; `nil` when the window shows a detail column.
    let openTask: ((UUID) -> Void)?
    /// Changes when the list should take the keyboard (Escape in a note's text).
    let focusRequest: Int
    /// Commands for one note: the row's context menu and the Delete key.
    let noteActions: (UUID) -> SelectedNoteActions?
    /// Commands for several selected items (plan 031): the context menu and the Delete key.
    var severalActions: (Set<ItemRef>) -> SelectedItemsActions? = { _ in nil }
    /// The picker open for the selected items: shown beside the topmost of them (plan 031).
    @Binding var picker: SeveralItemsPicker?
    /// Return or a double-click on a note: the cursor goes into its text.
    let onEditNote: (UUID) -> Void

    @Environment(\.locale) private var locale
    @Environment(\.undoManager) private var undoManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Keyboard focus on the list, so ↑/↓ work right after the new-task row closes.
    @FocusState private var isListFocused: Bool

    var body: some View {
        let rules = store.rules
        let now = store.now
        let formatting = LocalizedFormatting(locale: .formatting(language: locale), timeZone: rules.calendar.timeZone)
        let tasks = rules.tasks(store.placedTasks, in: view, now: now, tagIDsByTask: store.library.tagIDsByTask)
        // A tag's view and a project's view also list their notes, under the tasks (Q3).
        let notes: [Note] = if let tagID = view.tagIDs.first {
            store.library.notes(withTag: tagID)
        } else if let projectID = view.projectID {
            store.library.notes(inProject: projectID)
        } else {
            []
        }

        if tasks.isEmpty && notes.isEmpty && !isAdding {
            EmptyState(
                Text(verbatim: emptyMessage),
                action: view == .completed ? nil : newTask.map { action in
                    EmptyState.Action(Text("New Task"), perform: action.callAsFunction)
                }
            )
        } else {
            VStack(spacing: 0) {
                // The new-task field sits above the list, not inside it: a text field
                // inside a macOS List does not reliably receive key events.
                if isAdding {
                    newTaskRow(rules: rules, now: now)
                }
                list(tasks: tasks, notes: notes, rules: rules, now: now, formatting: formatting)
            }
        }
    }

    private func list(
        tasks: [TaskItem],
        notes: [Note],
        rules: TaskViewRules,
        now: Date,
        formatting: LocalizedFormatting
    ) -> some View {
        let anchor = topmostSelected(tasks: tasks, notes: notes, rules: rules, now: now)
        return ScrollViewReader { proxy in
            List(selection: listSelection) {
                if view == .upcoming {
                    ForEach(rules.upcomingGroups(store.placedTasks, now: now), id: \.day) { group in
                        Section {
                            ForEach(entries(group.tasks), id: \.key) { entry in
                                row(entry.task, formatting: formatting, rules: rules, now: now, anchor: anchor)
                            }
                        } header: {
                            Text(verbatim: formatting.dayHeading(group.day, now: now))
                        }
                        .listSectionSeparator(.hidden)
                    }
                } else {
                    ForEach(entries(tasks), id: \.key) { entry in
                        row(entry.task, formatting: formatting, rules: rules, now: now, anchor: anchor)
                    }
                    if !notes.isEmpty {
                        notesSection(notes, formatting: formatting, now: now, anchor: anchor)
                    }
                }
            }
            .modifier(ItemListDrag())
            .contextMenu(forSelectionType: ListRowKey.self) { keys in
                let refs = Set(keys.map(\.ref))
                if refs.isEmpty {
                    // The list's empty space (A6).
                    if let newTask, view != .completed { Button("New Task", action: newTask.callAsFunction) }
                    if let newNote { Button("New Note", action: newNote.callAsFunction) }
                } else if refs.count > 1 {
                    if let actions = severalActions(refs) { ItemsActionItems(actions: actions) }
                } else if refs.count == 1, let ref = refs.first {
                    switch ref {
                    case let .task(id):
                        if let actions = actions(id) { TaskActionItems(actions: actions) }
                    case let .note(id):
                        if let actions = noteActions(id) { NoteActionItems(actions: actions) }
                    }
                }
            } primaryAction: { keys in
                guard keys.count == 1, let ref = keys.first?.ref else { return }
                switch ref {
                case let .task(id):
                    // Double-click: in a narrow window it opens the task, otherwise it edits the title.
                    if let openTask { openTask(id) } else { renaming = id }
                case let .note(id):
                    onEditNote(id)
                }
            }
            .onKeyPress(.return) {
                guard renaming == nil, let single else { return .ignored }
                switch single {
                case let .task(id): renaming = id
                case let .note(id): onEditNote(id)
                }
                return .handled
            }
            .onDeleteCommand {
                switch single {
                case let .task(id): actions(id)?.delete()
                case let .note(id): noteActions(id)?.delete()
                case nil: if selection.count > 1 { severalActions(selection)?.delete() }
                }
            }
            .focused($isListFocused)
            .onChange(of: focusRequest) { isListFocused = true }
            // A task or note picked elsewhere (⌘K) may be off screen.
            .onChange(of: selection) { _, selection in
                switch selection.count == 1 ? selection.first : nil {
                case let .task(id): if let task = store.task(id: id) { proxy.scrollTo(ListRowKey.task(rowID(task))) }
                case let .note(id): proxy.scrollTo(ListRowKey.note(id))
                case nil: break
                }
            }
        }
    }

    /// The topmost of several selected rows, where their picker opens; `nil` unless several are selected.
    private func topmostSelected(tasks: [TaskItem], notes: [Note], rules: TaskViewRules, now: Date) -> ItemRef? {
        guard selection.count > 1 else { return nil }
        let ordered = view == .upcoming
            ? rules.upcomingGroups(store.placedTasks, now: now).flatMap(\.tasks)
            : tasks
        let refs = ordered.map { ItemRef.task($0.id) } + notes.map { ItemRef.note($0.id) }
        return refs.first(where: selection.contains)
    }

    private func severalPickers(at ref: ItemRef, anchor: ItemRef?) -> SeveralItemsPickers {
        SeveralItemsPickers(store: store, refs: selection, picker: $picker, isAnchor: ref == anchor)
    }

    /// The selection as the list's rows are identified: a drag container only takes the selection
    /// along when the list selects by the rows' own ids (plan 031). A task's id changes with its
    /// second line (T11); the selection itself stays by item.
    private var listSelection: Binding<Set<ListRowKey>> {
        Binding {
            Set(selection.compactMap { ref in
                switch ref {
                case let .task(id): store.task(id: id).map { .task(rowID($0)) }
                case let .note(id): .note(id)
                }
            })
        } set: { keys in
            selection = Set(keys.map(\.ref))
        }
    }

    /// The selected item when exactly one is selected.
    private var single: ItemRef? {
        selection.count == 1 ? selection.first : nil
    }

    private func newTaskRow(rules: TaskViewRules, now: Date) -> some View {
        NewTaskRow { title in
            _ = try? store.editor.create(
                title: title,
                deadline: rules.defaultDeadline(for: view, now: now),
                projectID: view.projectID,
                tagIDs: view.tagIDs,
                undoManager: undoManager
            )
        } onFinish: { byKeyboard in
            isAdding = false
            // Closed from the keyboard: back to the list, so ↑/↓ work without a Tab first.
            // A click elsewhere keeps its own focus. Focus once the row is gone.
            guard byKeyboard else { return }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(50))
                isListFocused = true
            }
        }
        // Lines the field up with the titles of the list rows below.
        .padding(.horizontal, Spacing.l)
        .padding(.top, Spacing.s)
    }

    /// The notes of a tag's or project's view, under its tasks.
    private func notesSection(_ notes: [Note], formatting: LocalizedFormatting, now: Date, anchor: ItemRef?) -> some View {
        // A project's own view does not repeat the project's name.
        let showsProject = view.projectID == nil
        return Section {
            ForEach(notes, id: \.listRowKey) { note in
                noteRow(note, showsProject: showsProject, formatting: formatting, now: now)
                    .modifier(severalPickers(at: .note(note.id), anchor: anchor))
            }
        } header: {
            Text("Notes")
        }
        .listSectionSeparator(.hidden)
    }

    private func noteRow(_ note: Note, showsProject: Bool, formatting: LocalizedFormatting, now: Date) -> some View {
        NoteRow(
            note: note,
            projectName: showsProject ? store.projectName(of: note) : nil,
            formatting: formatting,
            now: now
        )
        .tag(ListRowKey.note(note.id))
        .listRowHover(isSelected: selection.contains(.note(note.id)))
        .modifier(ItemRowDrag(key: .note(note.id)))
    }

    /// The row's identity: a row that gains or loses its second line is made anew (T11).
    private func rowID(_ task: TaskItem) -> TaskRowID {
        let shown = store.task(id: task.id) ?? task
        let hasSecondLine = TaskRowParts.for(view).hasSecondLine(
            shown,
            hasSubtasks: store.library.subtaskProgress(ofTask: task.id) != nil,
            hasNotes: store.library.hasNotes(task: task.id)
        )
        return TaskRowID(id: task.id, hasSecondLine: hasSecondLine)
    }

    private func entries(_ tasks: [TaskItem]) -> [TaskRowEntry] {
        tasks.map { TaskRowEntry(id: rowID($0), task: $0) }
    }

    private func row(
        _ task: TaskItem,
        formatting: LocalizedFormatting,
        rules: TaskViewRules,
        now: Date,
        anchor: ItemRef?
    ) -> some View {
        // Placed by its previous state while lingering, drawn with its real one.
        let shown = store.task(id: task.id) ?? task
        return TaskRow(
            task: shown,
            parts: TaskRowParts.for(view),
            projectName: shown.projectID.flatMap { store.library.project(id: $0) }?.name,
            progress: store.library.subtaskProgress(ofTask: task.id),
            hasNotes: store.library.hasNotes(task: task.id),
            formatting: formatting,
            rules: rules,
            now: now,
            isSelected: selection.contains(.task(task.id)),
            isRenaming: renaming == task.id,
            onRename: { title in
                renaming = nil
                guard let title, let original = store.task(id: task.id) else { return }
                try? store.editor.saveTitleDraft(title, id: task.id)
                try? store.editor.finishTextEditing(from: original, action: .editTitle, undoManager: undoManager)
            }
        ) {
            store.toggleCompleted(id: task.id, undoManager: undoManager, reduceMotion: reduceMotion)
        }
        .tag(ListRowKey.task(rowID(task)))
        .listRowHover(isSelected: selection.contains(.task(task.id)))
        .modifier(ItemRowDrag(key: .task(rowID(task)), title: shown.title))
        .modifier(severalPickers(at: .task(task.id), anchor: anchor))
    }
}

/// Dragging a row of a task view. On macOS 27 dragging a selected row takes all selected items
/// (plan 031, as for notes in plan 024); on macOS 26 a row drags only its own item (D-187).
private struct ItemRowDrag: ViewModifier {
    let key: ListRowKey
    /// A task's title, shown under the pointer on macOS 26 as before.
    var title: String? = nil

    func body(content: Content) -> some View {
        if #available(macOS 27, *) {
            content.draggable(containerItemID: key)
        } else if let title {
            content.draggable(DraggedItem(key.ref)) {
                Text(verbatim: title)
                    .font(Typography.body)
                    .padding(Spacing.s)
            }
        } else {
            content.draggable(DraggedItem(key.ref))
        }
    }
}

/// The task view's drag container, for `ItemRowDrag` on macOS 27 (D-187).
private struct ItemListDrag: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 27, *) {
            content
                .dragContainer(for: DraggedRow.self, itemID: \.key) { (keys: [ListRowKey]) in
                    keys.map(DraggedRow.init)
                }
        } else {
            content
        }
    }
}

/// How a row of a task view is identified in its list. A drag container only works when its item
/// ids are the rows' own (plan 031): a task's identity also says whether it has a second line (T11).
enum ListRowKey: Hashable, Sendable {
    case task(TaskRowID)
    case note(UUID)

    var ref: ItemRef {
        switch self {
        case let .task(row): .task(row.id)
        case let .note(id): .note(id)
        }
    }
}

/// A row handed to the drag container: it leaves as a `DraggedItem`, which the sidebar takes.
private struct DraggedRow: Transferable {
    let key: ListRowKey

    static var transferRepresentation: some TransferRepresentation {
        ProxyRepresentation(exporting: { DraggedItem($0.key.ref) })
    }
}

private extension TaskRowEntry {
    var key: ListRowKey { .task(id) }
}

private extension Note {
    var listRowKey: ListRowKey { .note(id) }
}

extension Locale {
    /// Locale for dates and times: the app's language with the Mac's region and
    /// 12/24-hour preference, so "3 PM" or "15:00" follows the system setting.
    static func formatting(language: Locale) -> Locale {
        var components = Locale.Components(locale: .current)
        components.languageComponents = Locale.Language.Components(language: language.language)
        return Locale(components: components)
    }
}
