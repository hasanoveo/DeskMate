import AI
import Core
import DesignSystem
import SwiftUI

/// The selected note (DESIGN.md §4): its text and, under it, a calm row of properties.
/// The title is the first line, so there is no name field; everything saves itself.
struct NoteDetailView: View {
    let note: Note
    let store: TaskStore
    @Bindable var draft: NoteDraft
    /// The property popover to show (also from the Note menu).
    @Binding var detailRequest: NoteDetailRequest?
    /// The note whose editor should take the keyboard (a new note, Return in the list).
    @Binding var focusRequest: UUID?
    /// Escape in the editor: back to the list.
    let onEscape: () -> Void
    /// Goes to a linked note or task.
    let onOpenLink: (ItemRef) -> Void

    @Environment(\.undoManager) private var undoManager
    @Environment(\.locale) private var locale
    @Environment(\.openSettings) private var openSettings
    @Environment(AIService.self) private var ai
    @Environment(SettingsRouter.self) private var settingsRouter
    @Environment(AppAgentWriter.self) private var agentWriter
    /// Whether locked notes are open (plan 015).
    @Environment(NoteLock.self) private var noteLock
    /// Opens "Edit with AI" on the text (⌘J, ⌘K).
    @State private var editorHandle = MarkdownEditorHandle()
    /// Changes when the editor should take the keyboard.
    @State private var editorFocusRequest = 0
    /// Whether the cursor is in the text: Edit → Bold and Italic are enabled.
    @State private var isEditing = false
    /// Whether the text has headings: Note → Headings… is enabled (plan 019).
    @State private var hasHeadings = false

    /// The VoiceOver name of the text, in the interface language.
    private var accessibilityLabel: String {
        var resource: LocalizedStringResource = "Note text"
        resource.locale = locale
        return String(localized: resource)
    }

    /// What the note is linked to: notes first (the one changed last on top), then tasks
    /// (open ones, then completed ones) — plan 023.
    private var linkItems: [LinksSection.Item] {
        let notes = store.library.notes(linkedToNote: note.id).map { other in
            LinksSection.Item(
                ref: .note(other.id),
                title: Text(verbatim: other.displayTitle(in: locale)),
                kind: .note(isLocked: other.isLocked)
            )
        }
        let tasks = store.library.tasks(ofNote: note.id).map { task in
            LinksSection.Item(
                ref: .task(task.id),
                title: Text(verbatim: task.title),
                kind: .task(isCompleted: task.isCompleted)
            )
        }
        return notes + tasks
    }

    /// Links to other notes in the text (plan 023, C): the notes to pick from, where a link
    /// goes, and the link between the two notes that putting one into the text makes.
    private var noteLinks: MarkdownNoteLinks {
        let store = store, noteID = note.id, locale = locale, undoManager = undoManager, open = onOpenLink
        return MarkdownNoteLinks(
            locale: locale,
            options: {
                store.library.sortedNotes.filter { $0.id != noteID }.map { .init(id: $0.id, name: $0.displayTitle(in: locale)) }
            },
            title: { id in store.library.note(id: id)?.displayTitle(in: locale) },
            open: { id in open(.note(id)) },
            linked: { id in try? store.editor.link(noteID: noteID, toNote: id, undoManager: undoManager) },
            create: { name in
                (try? store.editor.createNote(body: name, linkedToNote: noteID, undoManager: undoManager))?.id
            }
        )
    }

    private func removeLink(_ ref: ItemRef) {
        switch ref {
        case let .task(taskID):
            try? store.editor.unlink(taskID: taskID, noteID: note.id, undoManager: undoManager)
        case let .note(otherID):
            try? store.editor.unlink(noteID: note.id, fromNote: otherID, undoManager: undoManager)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            Group {
                if noteLock.mayShow(locked: note.isLocked) {
                    editor
                } else {
                    LockedNotePlaceholder { Task { await noteLock.open() } }
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)

            // Under the text and in line with it: the same column as the editor's (plan 018).
            VStack(alignment: .leading, spacing: Spacing.m) {
                LinksSection(items: linkItems, onOpen: onOpenLink, onRemove: removeLink)

                NotePropertiesRow(note: note, store: store, detailRequest: $detailRequest)
            }
            .inTextColumn()
        }
        .padding(Spacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        // Save while typing, a moment after the last key press.
        .task(id: draft.text) {
            guard (try? await Task.sleep(for: MarkdownTextEditor.savePause(for: draft.text))) != nil else { return }
            draft.save()
        }
        // Saving and leaving take the editor's text first (a long one arrives after a pause, plan 019).
        .onAppear { draft.editor = editorHandle }
        .onChange(of: focusRequest, initial: true) { _, request in
            guard request == note.id else { return }
            focusRequest = nil
            // Once the editor is in the window.
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(50))
                editorFocusRequest += 1
            }
        }
        // Changes made elsewhere (undo, redo) show up unless the user is typing here.
        .onChange(of: note.body) { _, body in draft.storedTextChanged(to: body) }
        .onDisappear {
            draft.endEditing(undoManager: undoManager)
            agentWriter.stoppedEditing(.note(draft.noteID))
        }
        .focusedSceneValue(\.markdownEditorIsActive, isEditing ? true : nil)
        // The note's table of contents (plan 019): only while its text is shown and has headings.
        .focusedSceneValue(\.noteHeadings, hasHeadings && noteLock.mayShow(locked: note.isLocked) ? NoteHeadingsTarget(editor: editorHandle) : nil)
        .focusedSceneValue(\.aiEditTarget, AIEditTarget(
            isAvailable: hasTextForAI,
            open: { editorHandle.editWithAI() },
            suggestTitle: hasTextForAI ? { editorHandle.editWithAI(.suggestTitle) } : nil
        ))
    }

    /// Whether "Edit with AI" may work on the text: a locked note's text never goes to a model,
    /// also while it is open (plan 015).
    private var hasTextForAI: Bool {
        !note.isLocked && draft.text.contains { !$0.isWhitespace }
    }

    /// "Edit with AI" for a note: a suggested title becomes a new first line of the text.
    private var aiEdit: MarkdownAIEdit {
        var title: LocalizedStringResource = "Edit with AI…"
        title.locale = locale
        return MarkdownAIEdit(
            service: ai,
            menuTitle: String(localized: title),
            locale: locale,
            titleScope: .wholeText,
            onTitle: nil,
            openSettings: {
                settingsRouter.pane = .ai
                openSettings()
            }
        )
    }

    private var editor: some View {
        ZStack(alignment: .topLeading) {
            if draft.text.isEmpty {
                Text("note.placeholder")
                    .font(Font(Typography.Editor.body as CTFont))
                    .foregroundStyle(Palette.textTertiary)
                    // The text view insets its text by a few points; follow it.
                    .padding(.leading, MarkdownEditor.textInset)
                    .inTextColumn()
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            MarkdownEditor(
                text: $draft.text,
                accessibilityLabel: accessibilityLabel,
                focusRequest: editorFocusRequest,
                onFocusChange: { focused in
                    isEditing = focused
                    // The keyboard can also leave while views are being updated, when a
                    // state change is dropped: say it again afterwards.
                    if !focused { DispatchQueue.main.async { isEditing = false } }
                    if focused {
                        draft.beginEditing()
                        // The agent leaves this note alone while it is typed in (plan 010, T22).
                        agentWriter.editing = .note(draft.noteID)
                    } else {
                        draft.endEditing(undoManager: undoManager)
                        agentWriter.stoppedEditing(.note(draft.noteID))
                    }
                },
                onEscape: onEscape,
                handle: editorHandle,
                aiEdit: note.isLocked ? nil : aiEdit,
                noteLinks: noteLinks,
                limitsLineLength: true,
                readingPlace: MarkdownReadingPlaceKeeper(load: draft.readingPlace, keep: draft.keepReadingPlace),
                onHeadingsChange: { hasHeadings = $0 }
            )
        }
    }
}

/// Puts a view into the column a note's text is in (plan 018): as wide as the pane up to the
/// text's widest, then centered like the text. The column follows the text size of Settings.
private struct TextColumn: ViewModifier {
    @Environment(SettingsStore.self) private var settings

    func body(content: Content) -> some View {
        // Read here so the column is laid out again when the text size changes.
        let _ = settings.noteTextSize
        content
            .frame(maxWidth: MarkdownEditor.columnWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
    }
}

extension View {
    fileprivate func inTextColumn() -> some View {
        modifier(TextColumn())
    }
}

/// In place of a locked note's text while locked notes are closed (plan 015): the lock, one
/// line and "Open", which asks for Touch ID or the Mac password. A cancelled check leaves it so.
private struct LockedNotePlaceholder: View {
    let open: () -> Void

    var body: some View {
        VStack(spacing: Spacing.m) {
            Image(systemName: "lock.fill")
                .font(Typography.title)
                .foregroundStyle(Palette.textTertiary)
                .accessibilityHidden(true)
            Text("This note is locked")
                .font(Typography.secondary)
                .foregroundStyle(Palette.textSecondary)
            Button("Open", action: open)
                .keyboardShortcut(.defaultAction)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .contain)
    }
}

/// The note's project, tags and people — only those it has — and one quiet "+" to add what is
/// missing. One line when it fits; otherwise they stack up, like a task's (plan 029).
private struct NotePropertiesRow: View {
    let note: Note
    let store: TaskStore
    @Binding var detailRequest: NoteDetailRequest?

    @Environment(\.locale) private var locale
    @Environment(\.undoManager) private var undoManager

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Spacing.l) { items }
            VStack(alignment: .leading, spacing: Spacing.s) { items }
        }
        .font(Typography.secondary)
        .foregroundStyle(Palette.textSecondary)
        .labelStyle(.titleAndIcon)
        .lineLimit(1)
        .popover(isPresented: isOpen(.people), arrowEdge: .top) {
            PeoplePicker(
                library: store.library,
                chosen: store.library.personIDsByNote[note.id] ?? [],
                onAdd: { try? store.editor.addPerson(id: $0, toNote: note.id, undoManager: undoManager) },
                onRemove: { try? store.editor.removePerson(id: $0, fromNote: note.id, undoManager: undoManager) },
                onCreate: { _ = try? store.editor.addPerson(named: $0, toNote: note.id, undoManager: undoManager) },
                onClose: { detailRequest = nil }
            )
        }
        .modifier(NotePropertyPickers(note: note, store: store, detailRequest: $detailRequest))
    }

    @ViewBuilder
    private var items: some View {
        let tags = store.library.tags(ofNote: note.id, locale: locale)
        if let project = note.projectID.flatMap({ store.library.project(id: $0) }) {
            Button {
                detailRequest = .project
            } label: {
                Label {
                    Text(verbatim: project.name)
                        .truncationMode(.tail)
                } icon: {
                    Image(systemName: "folder")
                }
            }
            .buttonStyle(.plain)
            .help(Text("Change Project"))
        }
        if !tags.isEmpty {
            Button {
                detailRequest = .tags
            } label: {
                Label {
                    Text(verbatim: tags.map(\.name).joined(separator: ", "))
                } icon: {
                    Image(systemName: "tag")
                }
            }
            .buttonStyle(.plain)
            .help(Text("Change Tags"))
        }
        PeopleProperty(people: store.library.people(ofNote: note.id, locale: locale)) { detailRequest = .people }
        Menu {
            Button("Project…") { detailRequest = .project }
            Button("Tags…") { detailRequest = .tags }
            Button("People…") { detailRequest = .people }
            Button("Link…") { detailRequest = .links }
        } label: {
            Image(systemName: "plus")
                .foregroundStyle(Palette.textTertiary)
        }
        .menuStyle(.button)
        .buttonStyle(.borderless)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(Text("Add to Note"))
        .accessibilityLabel(Text("Add to Note"))
    }

    private func isOpen(_ kind: NoteDetailRequest) -> Binding<Bool> {
        Binding(get: { detailRequest == kind }, set: { if !$0, detailRequest == kind { detailRequest = nil } })
    }
}

/// The project, tag and link pickers of a note's properties row.
private struct NotePropertyPickers: ViewModifier {
    let note: Note
    let store: TaskStore
    @Binding var detailRequest: NoteDetailRequest?

    @Environment(\.locale) private var locale
    @Environment(\.undoManager) private var undoManager

    func body(content: Content) -> some View {
        content
            .popover(isPresented: isOpen(.project), arrowEdge: .top) {
                // The task's project picker (plan 012, Q4b).
                PickerPopover(
                    mode: .single,
                    prompt: Text("Find or create a project"),
                    options: store.library.sortedProjects(locale: locale).map { .init(id: $0.id, name: $0.name) },
                    chosen: Set([note.projectID].compactMap { $0 }),
                    cleanName: ItemName.cleaned
                ) { projectID in
                    try? store.editor.setProject(projectID, noteID: note.id, undoManager: undoManager)
                } onCreate: { name in
                    try? store.editor.setProject(named: name, noteID: note.id, undoManager: undoManager)
                } onClose: {
                    detailRequest = nil
                }
            }
            .popover(isPresented: isOpen(.tags), arrowEdge: .top) {
                let chosen = store.library.tagIDsByNote[note.id] ?? []
                PickerPopover(
                    mode: .multiple,
                    prompt: Text("Find or create a tag"),
                    options: store.library.sortedTags(locale: locale).map { .init(id: $0.id, name: $0.name) },
                    chosen: chosen,
                    cleanName: ItemName.cleanedTag
                ) { tagID in
                    guard let tagID else { return }
                    if chosen.contains(tagID) {
                        try? store.editor.removeTag(id: tagID, fromNote: note.id, undoManager: undoManager)
                    } else {
                        try? store.editor.addTag(id: tagID, toNote: note.id, undoManager: undoManager)
                    }
                } onCreate: { name in
                    _ = try? store.editor.addTag(named: name, toNote: note.id, undoManager: undoManager)
                } onClose: {
                    detailRequest = nil
                }
            }
            .popover(isPresented: isOpen(.links), arrowEdge: .top) {
                // Notes, then tasks (plan 023). "Create" makes a note; a task is not created from a
                // note (plan 005, Q6).
                let library = store.library
                let linkedNotes = library.noteIDs(linkedToNote: note.id)
                let linkedTasks = library.taskIDs(ofNote: note.id)
                PickerPopover(
                    mode: .multiple,
                    prompt: Text("Find a note or task"),
                    options: library.sortedNotes.filter { $0.id != note.id }.map {
                        .init(id: $0.id, name: $0.displayTitle(in: locale), group: 0)
                    } + library.tasksOpenFirst.map { .init(id: $0.id, name: $0.title, group: 1) },
                    chosen: linkedNotes.union(linkedTasks),
                    cleanName: { name in
                        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                        return trimmed.isEmpty ? nil : trimmed
                    },
                    onPick: { id in
                        guard let id else { return }
                        if library.note(id: id) != nil {
                            if linkedNotes.contains(id) {
                                try? store.editor.unlink(noteID: note.id, fromNote: id, undoManager: undoManager)
                            } else {
                                try? store.editor.link(noteID: note.id, toNote: id, undoManager: undoManager)
                            }
                        } else if linkedTasks.contains(id) {
                            try? store.editor.unlink(taskID: id, noteID: note.id, undoManager: undoManager)
                        } else {
                            try? store.editor.link(taskID: id, noteID: note.id, undoManager: undoManager)
                        }
                    },
                    onCreate: { text in
                        // A new note that starts with the typed line, linked at once.
                        _ = try? store.editor.createNote(body: text, linkedToNote: note.id, undoManager: undoManager)
                    },
                    onClose: { detailRequest = nil },
                    emptyText: Text("No notes or tasks"),
                    groupTitles: [Text("Notes"), Text("Tasks")],
                    createsInGroup: 0
                )
            }
    }

    private func isOpen(_ kind: NoteDetailRequest) -> Binding<Bool> {
        Binding(get: { detailRequest == kind }, set: { if !$0, detailRequest == kind { detailRequest = nil } })
    }
}
