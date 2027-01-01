import AI
import Core
import DesignSystem
import SwiftUI

/// The selected task in full (DESIGN.md §3 "Detail"): title → notes → subtasks → a calm
/// row of properties. Everything saves itself; there is no Save button.
struct TaskDetailView: View {
    let task: TaskItem
    let store: TaskStore
    /// The property popover to show or the subtask field to open (also from the Task menu).
    @Binding var detailRequest: TaskDetailRequest?
    /// Goes to a linked note.
    let onOpenLink: (ItemRef) -> Void

    @Environment(\.locale) private var locale
    @Environment(\.undoManager) private var undoManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openSettings) private var openSettings
    @Environment(AIService.self) private var ai
    @Environment(SettingsRouter.self) private var settingsRouter
    @Environment(AppAgentWriter.self) private var agentWriter

    /// Opens "Edit with AI" on the notes (⌘J, ⌘K).
    @State private var notesHandle = MarkdownEditorHandle()
    /// What is selected in the title field, for "Edit with AI".
    @State private var titleSelection: TextSelection?
    /// "Edit with AI" opened on the title.
    @State private var titleAIEdit: TitleAIEdit?
    @State private var title: String
    @State private var notes: String
    /// Which text field is being typed in, and the task as it was when that began.
    @State private var session: TextEditSession
    @FocusState private var titleIsFocused: Bool
    /// Changes when the notes should take the keyboard (Return in the title).
    @State private var notesFocusRequest = 0
    /// Whether the cursor is in the notes: Edit → Bold and Italic are enabled.
    @State private var isEditingNotes = false

    fileprivate enum Field { case title, notes }

    init(
        task: TaskItem,
        store: TaskStore,
        detailRequest: Binding<TaskDetailRequest?>,
        onOpenLink: @escaping (ItemRef) -> Void
    ) {
        self.task = task
        self.store = store
        self.onOpenLink = onOpenLink
        _detailRequest = detailRequest
        _title = State(initialValue: task.title)
        _notes = State(initialValue: task.notes)
        _session = State(initialValue: TextEditSession(savedNotes: task.notes))
    }

    /// The VoiceOver name of the notes, in the interface language.
    private var notesAccessibilityLabel: String {
        var resource: LocalizedStringResource = "detail.notesPlaceholder"
        resource.locale = locale
        return String(localized: resource)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
                CompletionCircle(isCompleted: task.isCompleted) {
                    store.toggleCompleted(id: task.id, undoManager: undoManager, reduceMotion: reduceMotion)
                }
                .font(Typography.title)
                // macOS draws an unfocused multi-line field cut to one line, so a long title
                // is shown as plain wrapping text until the field is focused (click or Tab).
                ZStack(alignment: .topLeading) {
                    TextField(text: $title, selection: $titleSelection, axis: .vertical) {
                        Text("Title")
                    }
                    .textFieldStyle(.plain)
                    .focused($titleIsFocused)
                    .onSubmit { notesFocusRequest += 1 }
                    .opacity(titleIsFocused ? 1 : 0)
                    if !titleIsFocused {
                        Text(verbatim: title)
                            .contentShape(Rectangle())
                            .onTapGesture { titleIsFocused = true }
                            .accessibilityHidden(true)
                    }
                }
                .font(Typography.title)
                .foregroundStyle(task.isCompleted ? Palette.textSecondary : Palette.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .popover(item: $titleAIEdit, arrowEdge: .bottom) { edit in
                    AIEditPopover(
                        context: edit.context,
                        ai: ai,
                        run: edit.run,
                        onAccept: { action, proposal in acceptTitle(proposal, for: action, in: edit) },
                        onOpenSettings: openAgentSettings,
                        onClose: { titleAIEdit = nil }
                    )
                }
            }
            // In a short window the notes give way, not the title.
            .fixedSize(horizontal: false, vertical: true)

            ZStack(alignment: .topLeading) {
                if notes.isEmpty {
                    Text("detail.notesPlaceholder")
                        // The size the typed text will have (Settings → General, plan 018).
                        .font(Font(Typography.Editor.body as CTFont))
                        .foregroundStyle(Palette.textTertiary)
                        // The text view insets its text by a few points; follow it.
                        .padding(.leading, MarkdownEditor.textInset)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                // The same editor as a note's (Q2): Markdown is styled while it is written.
                MarkdownEditor(
                    text: $notes,
                    accessibilityLabel: notesAccessibilityLabel,
                    focusRequest: notesFocusRequest,
                    onFocusChange: { focused in
                        isEditingNotes = focused
                        // The keyboard can also leave while views are being updated, when a
                        // state change is dropped: say it again afterwards.
                        if !focused { DispatchQueue.main.async { isEditingNotes = false } }
                        if focused {
                            beginTextEditing(.notes)
                        } else {
                            endTextEditing(.notes)
                        }
                    },
                    handle: notesHandle,
                    aiEdit: notesAIEdit,
                    noteLinks: noteLinks
                )
            }
            .frame(maxHeight: .infinity, alignment: .top)

            SubtaskList(task: task, store: store, request: $detailRequest)

            LinksSection(
                items: store.library.notes(ofTask: task.id).map { note in
                    .init(
                        ref: .note(note.id),
                        title: Text(verbatim: note.displayTitle(in: locale)),
                        kind: .note(isLocked: note.isLocked)
                    )
                },
                onOpen: onOpenLink,
                onRemove: { ref in
                    guard case let .note(noteID) = ref else { return }
                    try? store.editor.unlink(taskID: task.id, noteID: noteID, undoManager: undoManager)
                }
            )

            TaskPropertiesRow(task: task, store: store, detailRequest: $detailRequest)
        }
        .padding(Spacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        // Save while typing, a moment after the last key press.
        .task(id: title) { await saveDraft(after: .milliseconds(400)) }
        .task(id: notes) { await saveDraft(after: MarkdownTextEditor.savePause(for: notes)) }
        .onChange(of: titleIsFocused) { _, focused in
            if focused {
                beginTextEditing(.title)
            } else {
                endTextEditing(.title)
            }
        }
        .onDisappear {
            if let field = session.field { endTextEditing(field) }
        }
        // Changes made elsewhere (undo, the list) show up unless the user is typing here.
        .onChange(of: task.title) { _, newTitle in if !titleIsFocused { title = newTitle } }
        .onChange(of: task.notes) { _, newNotes in storedNotesChanged(to: newNotes) }
        .focusedSceneValue(\.markdownEditorIsActive, isEditingNotes ? true : nil)
        .focusedSceneValue(\.aiEditTarget, aiEditTarget)
    }

    // MARK: - Edit with AI

    private var notesHaveText: Bool {
        notes.contains { !$0.isWhitespace }
    }

    private var titleHasText: Bool {
        title.contains { !$0.isWhitespace }
    }

    /// What ⌘J acts on: the title while the cursor is in it; otherwise the notes — or, when
    /// there are none, the title.
    private var aiEditTarget: AIEditTarget {
        AIEditTarget(
            isAvailable: titleIsFocused || !notesHaveText ? titleHasText : true,
            open: {
                // Decided when the command runs: where the cursor is now.
                if titleIsFocused || !notesHaveText {
                    openTitleEdit()
                } else {
                    notesHandle.editWithAI()
                }
            },
            // Under the title, where the suggestion will go.
            suggestTitle: notesHaveText ? { openTitleEdit(.suggestTitle) } : nil
        )
    }

    private func openAgentSettings() {
        settingsRouter.pane = .ai
        openSettings()
    }

    /// Opens "Edit with AI" on the title: on what is selected in it, otherwise on all of it.
    private func openTitleEdit(_ initialAction: TextEditAction? = nil) {
        let whole = title as NSString
        var range = NSRange(location: 0, length: whole.length)
        var scope = AIEditContext.Scope.wholeText
        if titleIsFocused, case .selection(let selected)? = titleSelection?.indices, !selected.isEmpty,
           selected.upperBound <= title.endIndex {
            let candidate = NSRange(selected, in: title)
            if whole.substring(with: candidate).contains(where: { !$0.isWhitespace }) {
                range = candidate
                scope = .selection
            }
        }
        let original = whole.substring(with: range)
        let service = ai
        titleAIEdit = TitleAIEdit(
            context: AIEditContext(
                text: original,
                scope: scope,
                titleSource: notesHaveText ? notes : nil,
                titleScope: .allNotes,
                initialAction: initialAction
            ),
            run: TextEditRun { () throws(AIError) -> any AIProvider in try service.provider() },
            range: range,
            original: original
        )
    }

    /// Takes a proposal for the title; `false` when the title has changed since it was asked for.
    private func acceptTitle(_ proposal: String, for action: TextEditAction, in edit: TitleAIEdit) -> Bool {
        // A title is one line, whatever the model sent.
        let oneLine = proposal.split(whereSeparator: \.isNewline).joined(separator: " ")
        let newTitle: String
        if action == .suggestTitle {
            newTitle = oneLine
        } else {
            let current = title as NSString
            guard NSMaxRange(edit.range) <= current.length, current.substring(with: edit.range) == edit.original
            else { return false }
            newTitle = current.replacingCharacters(in: edit.range, with: oneLine)
        }
        titleAIEdit = nil
        // After the popover has closed: a change of view state made while it closes would be dropped.
        DispatchQueue.main.async { applyTitle(newTitle) }
        return true
    }

    /// Links to notes in the task's notes (plan 023, C): putting one into the text links the
    /// note to the task.
    private var noteLinks: MarkdownNoteLinks {
        let store = store, taskID = task.id, locale = locale, undoManager = undoManager, open = onOpenLink
        return MarkdownNoteLinks(
            locale: locale,
            options: { store.library.sortedNotes.map { .init(id: $0.id, name: $0.displayTitle(in: locale)) } },
            title: { id in store.library.note(id: id)?.displayTitle(in: locale) },
            open: { id in open(.note(id)) },
            linked: { id in try? store.editor.link(taskID: taskID, noteID: id, undoManager: undoManager) },
            create: { name in
                (try? store.editor.createNote(body: name, linkedToTask: taskID, undoManager: undoManager))?.id
            }
        )
    }

    /// "Edit with AI" for the notes: a title suggested from them replaces the task's title.
    private var notesAIEdit: MarkdownAIEdit {
        var menuTitle: LocalizedStringResource = "Edit with AI…"
        menuTitle.locale = locale
        return MarkdownAIEdit(
            service: ai,
            menuTitle: String(localized: menuTitle),
            locale: locale,
            titleScope: .allNotes,
            onTitle: { applyTitle($0) },
            openSettings: openAgentSettings
        )
    }

    /// Replaces the title as one undo step of its own.
    private func applyTitle(_ newTitle: String) {
        guard newTitle.contains(where: { !$0.isWhitespace }) else { return }
        if let field = session.field { endTextEditing(field) }
        session.field = .title
        session.start = store.task(id: task.id)
        title = newTitle
        endTextEditing(.title)
    }

    private func saveDraft(after delay: Duration) async {
        guard (try? await Task.sleep(for: delay)) != nil else { return }
        saveDrafts()
    }

    private func saveDrafts() {
        // What was typed in long notes and not handed over yet (plan 019).
        notesHandle.flushText()
        if title != task.title { try? store.editor.saveTitleDraft(title, id: task.id) }
        if notes != session.savedNotes {
            try? store.editor.saveNotesDraft(notes, id: task.id)
            session.savedNotes = notes
        }
    }

    /// A text field got the keyboard. The field typed in before it is finished first: the
    /// notes report from AppKit at once, the title a moment later.
    private func beginTextEditing(_ field: Field) {
        guard session.field != field else { return }
        if let previous = session.field { endTextEditing(previous) }
        session.field = field
        session.start = store.task(id: task.id)
        // The agent leaves this task alone while its text is typed in (plan 010, T22).
        agentWriter.editing = .task(task.id)
    }

    /// A text field lost the keyboard: saves what was typed and records it as one undo
    /// step. An emptied title goes back.
    private func endTextEditing(_ field: Field) {
        guard session.field == field else { return }
        session.field = nil
        agentWriter.stoppedEditing(.task(task.id))
        saveDrafts()
        if field == .title, title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            title = store.task(id: task.id)?.title ?? task.title
        }
        guard let start = session.start else { return }
        session.start = nil
        try? store.editor.finishTextEditing(
            from: start,
            action: field == .title ? .editTitle : .editNotes,
            undoManager: undoManager
        )
    }

    /// The stored notes changed elsewhere (undo, redo): show them, unless something typed
    /// here is not stored yet — that stays and is stored next.
    private func storedNotesChanged(to stored: String) {
        guard stored != session.savedNotes else { return }
        let hasUnsavedTyping = notes != session.savedNotes || notesHandle.hasPendingText
        session.savedNotes = stored
        guard !hasUnsavedTyping else { return }
        notes = stored
        // Typing goes on from the new text: the next undo step goes back to it.
        if session.field == .notes { session.start = store.task(id: task.id) }
    }
}

/// "Edit with AI" opened on the title: what it was asked about, to check before a proposal is applied.
private struct TitleAIEdit: Identifiable {
    let id = UUID()
    let context: AIEditContext
    let run: TextEditRun
    /// The part of the title the proposal replaces, and the text it held.
    let range: NSRange
    let original: String
}

/// What the detail's text fields are in the middle of. A class: the notes editor reports
/// the keyboard from AppKit, also while views are being updated, when a change of view
/// state would be dropped.
@MainActor
private final class TextEditSession {
    /// The field being typed in.
    var field: TaskDetailView.Field?
    /// The task as it was when the field got the keyboard: the undo step goes back to it.
    var start: TaskItem?
    /// The notes as they were last stored.
    var savedNotes: String

    init(savedNotes: String) {
        self.savedNotes = savedNotes
    }
}

/// Deadline, priority, project, tags and completion day — each only when it has a value — and
/// one quiet "+" to add what is missing (Q7).
private struct TaskPropertiesRow: View {
    let task: TaskItem
    let store: TaskStore
    @Binding var detailRequest: TaskDetailRequest?

    @Environment(\.locale) private var locale
    @Environment(\.undoManager) private var undoManager

    var body: some View {
        let rules = store.rules
        let formatting = LocalizedFormatting(locale: .formatting(language: locale), timeZone: rules.calendar.timeZone)
        // One line when it fits; otherwise the properties stack up instead of being cut off.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Spacing.l) { items(rules: rules, formatting: formatting) }
            VStack(alignment: .leading, spacing: Spacing.s) { items(rules: rules, formatting: formatting) }
        }
        .font(Typography.secondary)
        .foregroundStyle(Palette.textSecondary)
        .labelStyle(.titleAndIcon)
        .lineLimit(1)
        .popover(isPresented: isOpen(.deadline), arrowEdge: .top) {
            DeadlineEditor(
                deadline: task.deadline,
                formatting: LocalizedFormatting(locale: .formatting(language: locale), timeZone: store.rules.calendar.timeZone)
            ) { deadline in
                try? store.editor.setDeadline(deadline, id: task.id, undoManager: undoManager)
            } onClose: {
                detailRequest = nil
            }
        }
        .popover(isPresented: isOpen(.project), arrowEdge: .top) {
            PickerPopover(
                mode: .single,
                prompt: Text("Find or create a project"),
                options: store.library.sortedProjects(locale: locale).map { .init(id: $0.id, name: $0.name) },
                chosen: Set([task.projectID].compactMap { $0 }),
                cleanName: ItemName.cleaned
            ) { projectID in
                try? store.editor.setProject(projectID, id: task.id, undoManager: undoManager)
            } onCreate: { name in
                try? store.editor.setProject(named: name, id: task.id, undoManager: undoManager)
            } onClose: {
                detailRequest = nil
            }
        }
        .popover(isPresented: isOpen(.tags), arrowEdge: .top) {
            let chosen = store.library.tagIDsByTask[task.id] ?? []
            PickerPopover(
                mode: .multiple,
                prompt: Text("Find or create a tag"),
                options: store.library.sortedTags(locale: locale).map { .init(id: $0.id, name: $0.name) },
                chosen: chosen,
                cleanName: ItemName.cleanedTag
            ) { tagID in
                guard let tagID else { return }
                if chosen.contains(tagID) {
                    try? store.editor.removeTag(id: tagID, fromTask: task.id, undoManager: undoManager)
                } else {
                    try? store.editor.addTag(id: tagID, toTask: task.id, undoManager: undoManager)
                }
            } onCreate: { name in
                _ = try? store.editor.addTag(named: name, toTask: task.id, undoManager: undoManager)
            } onClose: {
                detailRequest = nil
            }
        }
        .popover(isPresented: isOpen(.people), arrowEdge: .top) {
            PeoplePicker(
                library: store.library,
                chosen: store.library.personIDsByTask[task.id] ?? [],
                onAdd: { try? store.editor.addPerson(id: $0, toTask: task.id, undoManager: undoManager) },
                onRemove: { try? store.editor.removePerson(id: $0, fromTask: task.id, undoManager: undoManager) },
                onCreate: { _ = try? store.editor.addPerson(named: $0, toTask: task.id, undoManager: undoManager) },
                onClose: { detailRequest = nil }
            )
        }
        .popover(isPresented: isOpen(.links), arrowEdge: .top) {
            let chosen = store.library.noteIDsByTask[task.id] ?? []
            PickerPopover(
                mode: .multiple,
                prompt: Text("Find or create a note"),
                options: store.library.sortedNotes.map { .init(id: $0.id, name: $0.displayTitle(in: locale)) },
                chosen: chosen,
                cleanName: { name in
                    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                    return trimmed.isEmpty ? nil : trimmed
                },
                onPick: { noteID in
                    guard let noteID else { return }
                    if chosen.contains(noteID) {
                        try? store.editor.unlink(taskID: task.id, noteID: noteID, undoManager: undoManager)
                    } else {
                        try? store.editor.link(taskID: task.id, noteID: noteID, undoManager: undoManager)
                    }
                },
                onCreate: { text in
                    // A new note that starts with the typed line, linked at once (T14).
                    _ = try? store.editor.createNote(body: text, linkedToTask: task.id, undoManager: undoManager)
                },
                onClose: { detailRequest = nil },
                emptyText: Text("No notes")
            )
        }
    }

    private func isOpen(_ kind: TaskDetailRequest) -> Binding<Bool> {
        Binding(get: { detailRequest == kind }, set: { if !$0, detailRequest == kind { detailRequest = nil } })
    }

    @ViewBuilder
    private func items(rules: TaskViewRules, formatting: LocalizedFormatting) -> some View {
        if let deadline = task.deadline {
            Button {
                detailRequest = .deadline
            } label: {
                Label {
                    // A completed task is no longer late: show its deadline as a plain date.
                    Text(verbatim: task.isCompleted
                        ? formatting.shortDate(deadline.day.startDate(in: rules.calendar), now: store.now)
                        : formatting.deadline(deadline, now: store.now))
                } icon: {
                    Image(systemName: "calendar")
                }
                .foregroundStyle(task.isCompleted ? Palette.textSecondary : color(for: rules.status(of: deadline, now: store.now)))
            }
            .buttonStyle(.plain)
            .help(Text("deadline.help"))
        }
        if task.priority == .high {
            Label("High priority", systemImage: "exclamationmark")
        }
        if let projectID = task.projectID, let project = store.library.project(id: projectID) {
            Button {
                detailRequest = .project
            } label: {
                Label {
                    Text(verbatim: project.name)
                } icon: {
                    Image(systemName: "folder")
                }
            }
            .buttonStyle(.plain)
            .help(Text("Change Project"))
        }
        let tags = store.library.tags(ofTask: task.id, locale: locale)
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
        PeopleProperty(people: store.library.people(ofTask: task.id, locale: locale)) { detailRequest = .people }
        if let completedAt = task.completedAt {
            Label {
                Text("Completed \(formatting.completedDay(completedAt, now: store.now))")
            } icon: {
                Image(systemName: "checkmark.circle")
            }
        }
        Menu {
            Button("Deadline…") { detailRequest = .deadline }
            Toggle("High priority", isOn: Binding(
                get: { task.priority == .high },
                set: { try? store.editor.setPriority($0 ? .high : .normal, id: task.id, undoManager: undoManager) }
            ))
            Button("Project…") { detailRequest = .project }
            Button("Tags…") { detailRequest = .tags }
            Button("People…") { detailRequest = .people }
            Button("Subtask") { detailRequest = .newSubtask }
            Button("Link…") { detailRequest = .links }
        } label: {
            Image(systemName: "plus")
                .foregroundStyle(Palette.textTertiary)
        }
        .menuStyle(.button)
        .buttonStyle(.borderless)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(Text("Add to Task"))
        .accessibilityLabel(Text("Add to Task"))
    }

    private func color(for status: DeadlineStatus) -> Color {
        switch status {
        case .overdue: Palette.statusOverdue
        case .today: Palette.statusToday
        case .later: Palette.textSecondary
        }
    }
}
