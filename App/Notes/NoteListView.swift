import Core
import DesignSystem
import SwiftUI

/// The list column of Notes (DESIGN.md §4): one row per note, the one changed last first.
struct NoteListView: View {
    let store: TaskStore
    /// One note, several (plan 024) or none.
    @Binding var selection: Set<UUID>
    /// Changes when the list should take the keyboard (Escape in the editor).
    let focusRequest: Int
    let newNote: NewTaskAction?
    /// Return or a double-click: the cursor goes into the note's text.
    let onEdit: (UUID) -> Void
    /// Commands for one note: the row's context menu and the Delete key.
    let actions: (UUID) -> SelectedNoteActions?
    /// Commands for several notes: the context menu and the Delete key with more than one selected.
    let severalActions: ([UUID]) -> SelectedNotesActions?
    /// The project picker for the selected notes (plan 024): shown beside the topmost of them,
    /// since there is no detail to anchor it while several are selected.
    @Binding var isPickingProject: Bool

    @Environment(\.locale) private var locale
    @Environment(\.undoManager) private var undoManager
    @FocusState private var isListFocused: Bool

    var body: some View {
        let notes = store.library.sortedNotes
        if notes.isEmpty {
            EmptyState(
                Text("No notes yet"),
                action: newNote.map { action in
                    EmptyState.Action(Text("New Note"), perform: action.callAsFunction)
                }
            )
        } else {
            let formatting = LocalizedFormatting(locale: .formatting(language: locale), timeZone: store.rules.calendar.timeZone)
            ScrollViewReader { proxy in
                List(selection: $selection) {
                    ForEach(notes) { note in
                        NoteRow(note: note, projectName: store.projectName(of: note), formatting: formatting, now: store.now)
                            .tag(note.id)
                            .listRowHover(isSelected: selection.contains(note.id))
                            .popover(isPresented: projectPicker(at: note.id, in: notes), arrowEdge: .trailing) {
                                // A popover of a list row does not inherit the app's language.
                                projectPicker(notes: notes)
                                    .environment(\.locale, locale)
                            }
                            .modifier(NoteRowDrag(id: note.id))
                    }
                }
                .listRowsHaveTwoLines()
                .modifier(NoteListDrag())
                .contextMenu(forSelectionType: UUID.self) { ids in
                    if ids.count == 1, let id = ids.first, let actions = actions(id) {
                        NoteActionItems(actions: actions)
                    } else if ids.count > 1, let actions = severalActions(Array(ids)) {
                        NotesActionItems(actions: actions)
                    }
                } primaryAction: { ids in
                    if ids.count == 1, let id = ids.first { onEdit(id) }
                }
                .onKeyPress(.return) {
                    guard let id = single else { return .ignored }
                    onEdit(id)
                    return .handled
                }
                .onDeleteCommand {
                    if let id = single {
                        actions(id)?.delete()
                    } else if selection.count > 1 {
                        severalActions(Array(selection))?.delete()
                    }
                }
                .focused($isListFocused)
                .onChange(of: focusRequest) { isListFocused = true }
                // A note picked elsewhere may be off screen; a note being typed in moves to the top.
                .onChange(of: selection) { _, ids in
                    if ids.count == 1, let id = ids.first { proxy.scrollTo(id) }
                }
            }
        }
    }

    /// Whether the project picker of the selected notes is shown at this row: the topmost selected one.
    private func projectPicker(at id: UUID, in notes: [Note]) -> Binding<Bool> {
        Binding {
            isPickingProject && selection.count > 1 && notes.first { selection.contains($0.id) }?.id == id
        } set: { isPickingProject = $0 }
    }

    /// The project picker for all selected notes: a project they all share is checked.
    private func projectPicker(notes: [Note]) -> some View {
        let ids = notes.map(\.id).filter(selection.contains)
        let projects = Set(notes.filter { selection.contains($0.id) }.map(\.projectID))
        let shared = projects.count == 1 ? projects.first ?? nil : nil
        return PickerPopover(
            mode: .single,
            prompt: Text("Find or create a project"),
            options: store.library.sortedProjects(locale: locale).map { .init(id: $0.id, name: $0.name) },
            chosen: Set([shared].compactMap { $0 }),
            cleanName: ItemName.cleaned
        ) { projectID in
            try? store.editor.setProject(projectID, noteIDs: ids, undoManager: undoManager)
        } onCreate: { name in
            try? store.editor.setProject(named: name, noteIDs: ids, undoManager: undoManager)
        } onClose: {
            isPickingProject = false
        }
    }

    /// The selected note when exactly one is selected.
    private var single: UUID? {
        selection.count == 1 ? selection.first : nil
    }
}

/// Dragging a note row. On macOS 27 dragging a selected row takes all selected notes (plan 024).
/// On macOS 26 a row with `draggable(containerItemID:)` swallows clicks on its content, so the
/// list never selects (D-187): there a row drags only its own note, as before plan 024.
private struct NoteRowDrag: ViewModifier {
    let id: UUID

    func body(content: Content) -> some View {
        if #available(macOS 27, *) {
            content.draggable(containerItemID: id)
        } else {
            content.draggable(DraggedItem(.note(id)))
        }
    }
}

/// The note list's drag container, for `NoteRowDrag` on macOS 27 (D-187).
private struct NoteListDrag: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 27, *) {
            content.dragContainer(for: DraggedItem.self, itemID: \.id) { ids in
                ids.map { DraggedItem(.note($0)) }
            }
        } else {
            content
        }
    }
}

/// One note in a list (DESIGN.md §4, plan 020): always two lines, so a row never changes its
/// height — a macOS list keeps the height a row had when it was made (T11). First line: the
/// title, and a lock when the note is locked. Second line: when it last changed and the text
/// after the title on the left, the project on the right.
struct NoteRow: View {
    let note: Note
    /// The note's project, when it has one and the view shows it.
    var projectName: String? = nil
    let formatting: LocalizedFormatting
    let now: Date

    @Environment(NoteLock.self) private var noteLock

    var body: some View {
        let title = note.title
        // A locked note's text stays out of sight until locked notes are opened (plan 015).
        let preview = noteLock.mayShow(locked: note.isLocked) ? note.preview : ""
        ListRow(
            title: title.isEmpty
                ? Text("New Note").foregroundStyle(Palette.textSecondary)
                : Text(verbatim: title),
            accessory: {
                if note.isLocked {
                    Image(systemName: "lock.fill")
                        .foregroundStyle(Palette.textTertiary)
                        .accessibilityLabel(Text("Locked"))
                }
            },
            details: details(preview: preview)
        )
        // Rows are separated by spacing, not lines (DESIGN.md §9).
        .listRowSeparator(.hidden)
    }

    private func details(preview: String) -> some View {
        ListRowSplit {
            HStack(spacing: Spacing.s) {
                Text(verbatim: formatting.noteMoment(note.updatedAt, now: now))
                    .fixedSize()
                if !preview.isEmpty {
                    Text(verbatim: preview)
                        .truncationMode(.tail)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let projectName {
                Label {
                    Text(verbatim: projectName)
                } icon: {
                    Image(systemName: "folder")
                }
                .labelStyle(.titleAndIcon)
                .truncationMode(.tail)
                .accessibilityLabel(Text("Project: \(projectName)"))
            }
        }
    }
}
