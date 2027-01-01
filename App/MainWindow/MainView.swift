import Agent
import Core
import DesignSystem
import SwiftUI

/// The main window: sidebar · list · detail (DESIGN.md §2).
///
/// The split view itself has two columns (sidebar, content). The content area holds
/// the list and the detail side by side and drops the detail when it gets too narrow,
/// so the window can shrink below the width of all three columns.
struct MainView: View {
    @Environment(\.locale) private var locale
    @Environment(\.undoManager) private var undoManager
    @Environment(AppAgentWriter.self) private var agentWriter
    @Environment(\.taskStore) private var taskStore
    @Environment(\.navigator) private var navigator
    @Environment(\.openSettings) private var openSettings
    @Environment(\.openWindow) private var openWindow
    /// The selected task's commands, offered in the palette (Q4).
    @FocusedValue(\.selectedTask) private var selectedTask
    /// The selected note's commands, offered in the palette.
    @FocusedValue(\.selectedNote) private var selectedNote
    /// Several selected notes' commands (plan 024).
    @FocusedValue(\.selectedNotes) private var selectedNotes
    @FocusedValue(\.selectedItems) private var selectedItems
    @FocusedValue(\.aiEditTarget) private var aiEditTarget
    @FocusedValue(\.noteHeadings) private var noteHeadings
    @AppStorage(StateKey.selectedSection) private var storedSelection: String = AppSection.today.rawValue
    /// Whether the new-task row is open at the top of the list.
    @State private var isAddingTask = false
    /// Whether the new-project row is open in the sidebar.
    @State private var isAddingProject = false
    @State private var columnVisibility: NavigationSplitViewVisibility = .automatic

    /// The stored selection; before plan 003 it was a section's raw value (T6).
    private var storedItem: SidebarItem {
        SidebarItem(storageString: storedSelection) ?? .section(.today)
    }

    /// The item shown: a deleted project or tag falls back to All once the data is read.
    private var currentItem: SidebarItem {
        guard let taskStore, taskStore.hasLoaded else { return storedItem }
        return storedItem.resolved(in: taskStore.library)
    }

    private var selection: Binding<SidebarItem?> {
        Binding(
            get: { currentItem },
            set: { if let item = $0 { storedSelection = item.storageString } }
        )
    }

    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            SidebarView(selection: selection, isAddingProject: $isAddingProject)
                .navigationSplitViewColumnWidth(
                    min: Layout.Sidebar.minWidth,
                    ideal: Layout.Sidebar.idealWidth,
                    max: Layout.Sidebar.maxWidth
                )
        } detail: {
            ContentArea(item: currentItem, isAddingTask: $isAddingTask, newTask: newTaskAction, newNote: newNoteAction)
        }
        .frame(minHeight: Layout.Window.minHeight)
        .overlay(alignment: .top) { palette }
        .focusedSceneValue(\.newTask, newTaskAction)
        .focusedSceneValue(\.newProject, newProjectAction)
        .focusedSceneValue(\.newNote, newNoteAction)
        .onChange(of: currentItem) { _, item in
            if item.taskView == nil { isAddingTask = false }
        }
        // The agent's answers become undo steps of this window (plan 010, T3). The window's undo
        // manager reaches the environment only once the window exists.
        .onChange(of: undoManager.map(ObjectIdentifier.init), initial: true) {
            agentWriter.undoManager = undoManager
        }
        .onAppear {
            navigator?.palette.searchRepository = taskStore?.search
            navigator?.openMainWindow = { [openWindow] in openWindow(id: WindowID.main) }
        }
        .onChange(of: navigator?.request, initial: true) { _, request in
            if let request { carryOut(request) }
        }
        // A request that came before the tasks were read (a notification that launched the app).
        .onChange(of: taskStore?.hasLoaded) {
            if let request = navigator?.request { carryOut(request) }
        }
    }

    /// The ⌘K palette over the window; a click beside it closes it.
    @ViewBuilder private var palette: some View {
        if let navigator, navigator.palette.isPresented {
            ZStack(alignment: .top) {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { navigator.palette.dismiss() }
                    .accessibilityHidden(true)
                CommandPaletteView(palette: navigator.palette, store: taskStore, commands: paletteCommands) { item in
                    run(item, navigator: navigator)
                }
                .padding(.top, Layout.Palette.topInset)
                .padding(.horizontal, Spacing.l)
            }
        }
    }

    /// The commands the palette offers now, with their titles: the general ones, then the
    /// selected task's or note's (Q4).
    private var paletteCommands: [(PaletteCommand, String)] {
        var commands: [PaletteCommand] = []
        // In Notes the new-task action makes a note: that is "New Note" below.
        if let newTaskAction, !newTaskAction.createsNote { commands.append(.newTask) }
        if newNoteAction != nil { commands.append(.newNote) }
        if newProjectAction != nil { commands.append(.newProject) }
        commands.append(.settings)
        if taskStore?.loadFailed == false { commands.append(.showPeople) }
        if navigator?.graph.canFilter == true {
            commands += [.filterGraph, .showGraphPeople, .showGraphTags, .showGraphProjects]
        }
        if selectedTask != nil {
            commands += [
                .toggleCompleted, .editDeadline, .toggleHighPriority, .editProject, .editTags, .editPeople, .addSubtask,
                .editLinks, .exportPDF, .deleteTask,
            ]
            if selectedTask?.sendByMail != nil {
                commands.insert(.shareByMail, at: commands.count - 2)
            }
        }
        if let selectedNote {
            commands += [.editNoteProject, .editNoteTags, .editNotePeople, .editNoteLinks]
            if selectedNote.showInGraph != nil { commands.append(.showNoteInGraph) }
            if selectedNote.toggleLock != nil { commands.append(.toggleNoteLock) }
            if selectedNote.sendByMail != nil { commands.append(.shareByMail) }
            if selectedNote.savePDF != nil { commands.append(.exportPDF) }
            commands.append(.deleteNote)
        }
        // Several items of a task view (plan 031): what works on all of them.
        if let selectedItems {
            if selectedItems.toggleCompleted != nil { commands += [.toggleCompleted, .editDeadline, .toggleHighPriority] }
            commands += [.editProject, .editTags]
            if selectedItems.addPeople != nil { commands.append(.editPeople) }
            commands.append(.deleteTask)
        }
        if let selectedNotes {
            commands.append(.editNoteProject)
            if selectedNotes.toggleLock != nil { commands.append(.toggleNoteLock) }
            commands.append(.deleteNote)
        }
        // The text of the task or note on screen (plan 008): only when there is text to work on.
        if aiEditTarget?.isAvailable == true { commands.append(.editWithAI) }
        if aiEditTarget?.suggestTitle != nil { commands.append(.suggestTitle) }
        if noteHeadings != nil { commands.append(.showHeadings) }
        return commands.map {
            ($0, $0.title(
                in: locale,
                isCompleted: selectedTask?.isCompleted ?? selectedItems?.areCompleted ?? false,
                isLocked: selectedNote?.isLocked == true || selectedNotes?.areLocked == true,
                isSeveral: selectedNotes != nil,
                items: selectedItems.map { ($0.count, $0.hasNotes) },
                layers: navigator?.graph.layers ?? []
            ))
        }
    }

    private func run(_ item: PaletteItem, navigator: AppNavigator) {
        switch item {
        case let .task(id):
            navigator.palette.dismiss()
            navigator.go(to: .task(id))
        case let .note(id):
            navigator.palette.dismiss()
            navigator.go(to: .note(id))
        case let .navigation(destination):
            navigator.palette.dismiss()
            navigator.go(to: .item(destination))
        case let .askAgent(text):
            // Once the palette has given the keyboard back, so the panel remembers where it was.
            navigator.palette.dismiss()
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(100))
                navigator.agent.ask(text)
            }
        case let .person(id):
            // The palette stays, showing the person (plan 029, A5).
            navigator.palette.presentPeople(person: id)
        case .command(.showPeople):
            navigator.palette.presentPeople()
        case .command(.showHeadings):
            // The palette stays, showing the note's headings (plan 019).
            if let noteHeadings { navigator.palette.presentHeadings(of: noteHeadings.editor) }
        case let .command(command):
            // The command takes focus itself (a new row, a popover, Settings) — except
            // sharing, which works beside the window: the keyboard goes back to where it was.
            navigator.palette.dismiss(restoringFocus: command == .exportPDF || command == .shareByMail)
            run(command)
        }
    }

    private func run(_ command: PaletteCommand) {
        switch command {
        case .newTask: newTaskAction?()
        case .newProject: newProjectAction?()
        case .settings: openSettings()
        case .toggleCompleted: selectedTask?.toggleCompleted() ?? selectedItems?.toggleCompleted?()
        case .editDeadline: selectedTask?.editDeadline() ?? selectedItems?.editDeadline?()
        case .toggleHighPriority: selectedTask?.toggleHighPriority() ?? selectedItems?.toggleHighPriority?()
        case .editProject: selectedTask?.editProject() ?? selectedItems?.editProject()
        case .editTags: selectedTask?.editTags() ?? selectedItems?.addTags()
        case .editPeople: selectedTask?.editPeople() ?? selectedItems?.addPeople?()
        case .addSubtask: selectedTask?.addSubtask()
        case .editLinks: selectedTask?.editLinks()
        case .exportPDF: if let selectedTask { selectedTask.savePDF() } else { selectedNote?.savePDF?() }
        case .shareByMail: if let selectedTask { selectedTask.sendByMail?() } else { selectedNote?.sendByMail?() }
        case .deleteTask: selectedTask?.delete() ?? selectedItems?.delete()
        case .newNote: newNoteAction?()
        case .editNoteProject: selectedNote?.editProject() ?? selectedNotes?.editProject()
        case .editNoteTags: selectedNote?.editTags()
        case .editNotePeople: selectedNote?.editPeople()
        case .editNoteLinks: selectedNote?.editLinks()
        case .showNoteInGraph: selectedNote?.showInGraph?()
        // Once the palette is gone: the picker opens from the toolbar behind it.
        case .filterGraph: DispatchQueue.main.async { navigator?.graph.presentFilter() }
        case .showGraphPeople, .showGraphTags, .showGraphProjects:
            if let layer = command.graphLayer { navigator?.graph.toggle(layer) }
        case .deleteNote: selectedNote?.delete() ?? selectedNotes?.delete()
        case .toggleNoteLock: (selectedNote?.toggleLock ?? selectedNotes?.toggleLock)?()
        // Once the palette is gone: the popover opens on the text behind it.
        case .editWithAI: DispatchQueue.main.async { aiEditTarget?.open() }
        case .suggestTitle: DispatchQueue.main.async { aiEditTarget?.suggestTitle?() }
        case .showHeadings: if let noteHeadings { navigator?.palette.presentHeadings(of: noteHeadings.editor) }
        case .showPeople: navigator?.palette.presentPeople()
        }
    }

    /// Goes to the requested item. For a task, switches to a view that lists it (T6); the
    /// content area selects the task once it shows that view.
    private func carryOut(_ request: AppNavigator.Request) {
        switch request.target {
        case let .item(item):
            storedSelection = item.storageString
            if request.startsNewTask { isAddingTask = true }
            navigator?.finish(request)
        case let .task(id):
            guard let taskStore, taskStore.hasLoaded else { return }
            guard let task = taskStore.task(id: id) else {
                // Deleted meanwhile (an old notification): All instead.
                storedSelection = AppSection.all.rawValue
                navigator?.finish(request)
                return
            }
            if let destination = PaletteResults.destination(
                for: task,
                currentView: currentItem.taskView,
                library: taskStore.library,
                rules: taskStore.rules,
                now: taskStore.now
            ) {
                storedSelection = destination.storageString
            }
        case let .note(id):
            guard let taskStore, taskStore.hasLoaded else { return }
            guard let note = taskStore.note(id: id) else {
                // Deleted meanwhile: Notes instead.
                storedSelection = AppSection.notes.rawValue
                navigator?.finish(request)
                return
            }
            if let destination = PaletteResults.destination(for: note, current: currentItem, library: taskStore.library) {
                storedSelection = destination.storageString
            }
        case let .place(place):
            guard let taskStore, taskStore.hasLoaded else { return }
            // A project or tag deleted meanwhile: All, with nothing selected.
            let item = place.item.resolved(in: taskStore.library)
            storedSelection = item.storageString
            if item != place.item { navigator?.finish(request) }
        }
    }

    /// What ⌘N, the toolbar "+" and the empty state start: the new-task row or, in Notes,
    /// a new note (Q4). Completed has no new tasks, so it switches to All first.
    private var newTaskAction: NewTaskAction? {
        if currentItem == .section(.notes) { return newNoteAction }
        // The graph, like Completed, has no new-task row of its own: All gets it (plan 023).
        guard taskStore != nil, currentItem.taskView != nil || currentItem == .section(.graph) else { return nil }
        return NewTaskAction {
            if currentItem == .section(.completed) || currentItem == .section(.graph) {
                storedSelection = AppSection.all.rawValue
            }
            isAddingTask = true
        }
    }

    /// Creates a note and opens it with the cursor in its text (⌥⌘N from anywhere). In a
    /// project's view the note goes into that project and opens right there (plan 012, Q3);
    /// elsewhere it opens in Notes.
    private var newNoteAction: NewTaskAction? {
        guard let taskStore, let navigator, !taskStore.loadFailed else { return nil }
        let projectID: UUID? = if case let .project(id) = currentItem { id } else { nil }
        return NewTaskAction(createsNote: true) {
            guard let note = taskStore.createNote(projectID: projectID) else { return }
            navigator.go(to: .note(note.id), focusingEditor: true)
        }
    }

    /// Opens the new-project row in the sidebar (⇧⌘N), showing the sidebar if it is hidden.
    private var newProjectAction: NewTaskAction? {
        guard taskStore != nil else { return nil }
        return NewTaskAction {
            columnVisibility = .all
            isAddingProject = true
        }
    }
}

/// Keys for UI state that is restored on the next launch (not user settings).
enum StateKey {
    static let selectedSection = "mainWindow.selectedSection"
    static let tagsExpanded = "sidebar.tagsExpanded"
    /// When the last backup was made (Settings → Data); a state, not a setting (T13).
    static let lastBackupAt = "data.lastBackupAt"
}

/// List and detail side by side; the detail is hidden when the area is narrow.
/// The list keeps its ideal width while the detail is shown.
private struct ContentArea: View {
    let item: SidebarItem
    @Binding var isAddingTask: Bool
    let newTask: NewTaskAction?
    let newNote: NewTaskAction?
    @Environment(\.locale) private var locale
    @Environment(\.taskStore) private var taskStore
    @Environment(SettingsStore.self) private var settings
    @Environment(\.undoManager) private var undoManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.navigator) private var navigator
    /// Whether locked notes are open (plan 015).
    @Environment(NoteLock.self) private var noteLock
    /// The content area's width: decides which columns fit (D-015; with the agent panel, plan 009 T11).
    @State private var areaWidth: CGFloat = .greatestFiniteMagnitude
    /// In a narrow window: the selected task or note is shown in place of the list (Q8).
    @State private var showsDetailInPlace = false
    /// The selected task or note. Change it with `select(_:)`, which leaves the open note first.
    @State private var selection: ItemRef?
    /// Several notes selected in Notes (plan 024); empty otherwise. While it holds more than one
    /// note, `selection` is `nil`: no note is open. Read it through `selectedNoteIDs`.
    @State private var noteSelection: Set<UUID> = []
    /// Several items selected in a task view (plan 031); empty otherwise. While it holds more
    /// than one, `selection` is `nil`: no item is open. Read it through `selectedItems`.
    @State private var itemSelection: Set<ItemRef> = []
    /// The picker open for the selected items (plan 031).
    @State private var itemsPicker: SeveralItemsPicker?
    /// The project picker of the selected notes is open (plan 024).
    @State private var isPickingNotesProject = false
    /// The selected note's text while it is open.
    @State private var noteDraft: NoteDraft?
    /// The note whose editor should take the keyboard (a new note, Return in the list).
    @State private var noteFocusRequest: UUID?
    /// Changes when the note list should take the keyboard (Escape in the editor).
    @State private var noteListFocusRequest = 0
    /// What the detail is asked to show: a property popover or the new-subtask field.
    @State private var detailRequest: TaskDetailRequest?
    /// The popover the note detail is asked to show.
    @State private var noteDetailRequest: NoteDetailRequest?
    /// The task whose title is being edited in the list (↩ or double-click).
    @State private var renamingTaskID: UUID?

    private var selectedTaskID: UUID? { selection?.taskID }

    /// The notes selected together, in the list's order; empty unless there are at least two
    /// (plan 024). Notes deleted meanwhile (by the agent, say) are left out.
    private var selectedNoteIDs: [UUID] {
        guard noteSelection.count > 1, let taskStore else { return [] }
        let ids = taskStore.library.sortedNotes.map(\.id).filter(noteSelection.contains)
        return ids.count > 1 ? ids : []
    }

    /// The items selected together in a task view, those still there; empty unless there are at
    /// least two (plan 031).
    private var selectedItems: Set<ItemRef> {
        guard itemSelection.count > 1, let taskStore, item.taskView != nil else { return [] }
        let refs = itemSelection.filter { ref in
            switch ref {
            case let .task(id): taskStore.task(id: id) != nil
            case let .note(id): taskStore.note(id: id) != nil
            }
        }
        return refs.count > 1 ? refs : []
    }

    /// A task view's selection: one item is `selection`, several are `itemSelection`.
    private var taskListSelection: Binding<Set<ItemRef>> {
        Binding {
            itemSelection.count > 1 ? itemSelection : Set([selection].compactMap { $0 })
        } set: { refs in
            if refs.count > 1 {
                select(nil)
                itemSelection = refs
            } else {
                select(refs.first)
            }
        }
    }

    /// The note list's selection: one note is `selection`, several are `noteSelection`.
    private var noteListSelection: Binding<Set<UUID>> {
        Binding {
            noteSelection.count > 1 ? noteSelection : Set(selection?.noteID.map { [$0] } ?? [])
        } set: { ids in
            if ids.count > 1 {
                select(nil)
                noteSelection = ids
            } else {
                select(ids.first.map(ItemRef.note))
            }
        }
    }

    /// The project of the selected note; `nil` also when no note is selected.
    private var selectedNoteProjectID: UUID? {
        selection?.noteID.flatMap { taskStore?.note(id: $0) }?.projectID
    }

    private var isAgentOpen: Bool { navigator?.agent.isPresented == true }

    /// Whether the detail has its own column: the list and the detail fit — and the agent panel too,
    /// when it is open.
    private var showsDetail: Bool {
        areaWidth >= (isAgentOpen ? Layout.agentBesideDetailThreshold : Layout.detailVisibilityThreshold)
    }

    /// The selected task or note, as the agent is told about it: kind, id and title only (plan 009, Q4).
    private var agentScreenItem: AgentItem? {
        guard let selection, let taskStore else { return nil }
        switch selection {
        case let .task(id): return taskStore.task(id: id).map { AgentItem(ref: selection, title: $0.title) }
        case let .note(id): return taskStore.note(id: id).map { AgentItem(ref: selection, title: $0.title) }
        }
    }

    /// The open agent panel takes the whole content area when even the list does not fit beside it.
    private var agentTakesArea: Bool {
        isAgentOpen && areaWidth < Layout.agentBesideListThreshold
    }

    /// What the Task and Note menus act on: the selection and the moves between list and detail.
    private var menuTargets: MenuTargets {
        MenuTargets(
            selectedTask: selectedTaskActions,
            taskNavigation: isShowingNotes ? nil : TaskNavigation(open: openTaskAction, back: backAction),
            selectedTaskID: item.taskView == nil ? nil : selectedTaskID,
            selectedNote: selectedNoteActions,
            selectedNotes: selectedNotesActions,
            selectedItems: itemsActions(for: selectedItems),
            noteNavigation: isShowingNotes ? NoteNavigation(open: openNoteAction, back: backAction) : nil
        )
    }

    var body: some View {
        HStack(spacing: 0) {
            if !agentTakesArea {
                listAndDetail
            }
            if let navigator, navigator.agent.isPresented {
                if !agentTakesArea { Divider() }
                AgentPanel(model: navigator.agent, screenItem: agentScreenItem, showsDetail: showsDetail)
                    .frame(width: agentTakesArea ? nil : Layout.Agent.width)
                    .frame(maxWidth: agentTakesArea ? .infinity : nil)
            }
        }
        // The smallest height is the window's own (`Layout.Window.minHeight`), not the selected
        // task's: the split view asks for the detail's smallest size at its narrowest width,
        // where a long title wraps and the properties stack up. A column that reports more
        // than the window has is laid out taller than the window and slides under the toolbar.
        .frame(minWidth: Layout.List.minWidth, minHeight: 0)
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { width in
            areaWidth = width
        }
        // Wide again (or the agent panel closed): the detail has its own column, the list comes back.
        .onChange(of: showsDetail) { _, shows in
            if shows { showsDetailInPlace = false }
        }
        .navigationTitle(item.title(in: locale, library: taskStore?.library ?? .empty))
        .onChange(of: graphCanFilter, initial: true) { _, canFilter in navigator?.graph.setCanFilter(canFilter) }
        .onChange(of: item) {
            select(nil)
            showsDetailInPlace = false
            selectRequestedItem()
            reportPlace()
        }
        .onChange(of: navigator?.request) { selectRequestedItem() }
        .onChange(of: taskStore?.hasLoaded) { selectRequestedItem() }
        .onChange(of: navigator?.palette.isPresented) { _, isPresented in
            // An open property popover would keep the keyboard from the palette.
            if isPresented == true {
                detailRequest = nil
                noteDetailRequest = nil
            }
        }
        // A note moved out of the project shown leaves its list: nothing stays selected (plan 012).
        .onChange(of: selectedNoteProjectID) { _, projectID in
            if case let .project(shown) = item, selection?.noteID != nil, projectID != shown { select(nil) }
        }
        .onChange(of: selection) { _, selection in
            detailRequest = nil
            noteDetailRequest = nil
            if selection == nil { showsDetailInPlace = false }
            reportPlace()
        }
        // What the window shows from the start: the people popup opens items from here (plan 029).
        .onAppear { reportPlace() }
        // The window closes: the open note is left like any other time.
        .onDisappear { select(nil) }
        // A restore is about to replace everything (Settings → Data): let go of what is open.
        .onReceive(NotificationCenter.default.publisher(for: .dataWillBeReplaced)) { _ in
            renamingTaskID = nil
            isAddingTask = false
            select(nil)
        }
        // Quitting within a moment of the last key press: store it first.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
            noteDraft?.save()
        }
        .modifier(menuTargets)
        .toolbar {
            if backAction != nil {
                ToolbarItem(placement: .navigation) {
                    let title: LocalizedStringKey = returnsToOrigin ? "Back" : "Back to List"
                    Button {
                        backAction?()
                    } label: {
                        Label(title, systemImage: "chevron.left")
                    }
                    .help(Text(title))
                }
            }
            // The graph's layers and filter (plans 028, 031): only in the Graph section, before the
            // buttons every section has, so those keep their places. Their own group, like the
            // agent's button: the filter turns tinted while it is on.
            if item == .section(.graph), let taskStore, let navigator, !taskStore.loadFailed {
                ToolbarItem(placement: .primaryAction) {
                    GraphLayersMenu(model: navigator.graph)
                }
                ToolbarItem(placement: .primaryAction) {
                    GraphFilterButton(model: navigator.graph, library: taskStore.library)
                }
                ToolbarSpacer(.fixed, placement: .primaryAction)
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    navigator?.palette.toggle()
                } label: {
                    Label("Search", systemImage: "magnifyingglass")
                }
                .help(Text("Search (⌘K)"))
                .disabled(navigator == nil)
            }
            // Share: mail and PDF under one button (DESIGN.md §3), for the selected task or note
            // (plan 017).
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    if let selectedTaskActions {
                        Button("Send by Mail…") { selectedTaskActions.sendByMail?() }
                            .disabled(selectedTaskActions.sendByMail == nil)
                        Button("Save as PDF…") { selectedTaskActions.savePDF() }
                    } else {
                        Button("Send by Mail…") { selectedNoteActions?.sendByMail?() }
                            .disabled(selectedNoteActions?.sendByMail == nil)
                        Button("Save as PDF…") { selectedNoteActions?.savePDF?() }
                            .disabled(selectedNoteActions?.savePDF == nil)
                    }
                } label: {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
                .menuIndicator(.hidden)
                .help(Text("Share"))
                .disabled(selectedTaskActions == nil && selectedNoteActions?.savePDF == nil)
            }
            // The agent panel (plan 009, Q6): shown as selected while it is open. A button, not a
            // toggle: a toolbar toggle has no name for VoiceOver.
            // Its own group, so the toolbar does not shift when it turns tinted.
            ToolbarSpacer(.fixed, placement: .primaryAction)
            ToolbarItem(placement: .primaryAction) {
                AgentToolbarButton(isOpen: isAgentOpen) { navigator?.agent.toggle() }
                    .disabled(navigator == nil)
            }
            ToolbarSpacer(.fixed, placement: .primaryAction)
            ToolbarItem(placement: .primaryAction) {
                let title: LocalizedStringKey = newTask?.createsNote == true ? "New Note" : "New Task"
                Button {
                    newTask?()
                } label: {
                    Label(title, systemImage: "plus")
                }
                .help(Text(title))
                .disabled(newTask == nil)
            }
        }
    }

    /// Whether the graph's filter has something to offer (plan 028): the Graph section is shown
    /// and an item the graph can show has a project, a tag or a person — something to filter by
    /// or a layer to turn on (plan 029) — or a filter or layer is on and can be let go of.
    private var graphCanFilter: Bool {
        guard item == .section(.graph), let taskStore, let navigator, !taskStore.loadFailed else { return false }
        return !navigator.graph.filter.isEmpty || !navigator.graph.layers.isEmpty
            || !GraphFilter.choices(in: taskStore.library, layers: .all).isEmpty
    }

    /// The list and the detail side by side, or the selected item in place of the list.
    @ViewBuilder private var listAndDetail: some View {
        if item == .section(.graph) {
            graphArea
        } else {
            listOrItem
            if showsDetail {
                Divider()
                detail(for: selection)
            }
        }
    }

    /// The graph of links takes the whole area: no list, no detail (plan 023).
    @ViewBuilder private var graphArea: some View {
        if let taskStore, let navigator, !taskStore.loadFailed {
            GraphSectionView(store: taskStore, model: navigator.graph, isCovered: navigator.palette.isPresented) { id in
                switch id {
                case let .item(ref): navigator.follow(ref, from: .init(item: item, selection: nil))
                case let .center(center): navigator.open(center, from: .init(item: item, selection: nil))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            DetailPlaceholder()
        }
    }

    @ViewBuilder private var listOrItem: some View {
        if let shown = inPlaceSelection {
            detail(for: shown)
                .frame(maxWidth: .infinity)
        } else {
            SectionListView(
                item: item,
                selection: taskListSelection,
                noteSelection: noteListSelection,
                renamingTaskID: $renamingTaskID,
                isAddingTask: $isAddingTask,
                noteListFocusRequest: noteListFocusRequest,
                newTask: newTask,
                newNote: newNote,
                actions: actions(for:),
                openTask: openTaskAction,
                noteActions: noteActions(for:),
                severalNoteActions: notesActions(for:),
                severalItemActions: itemsActions(for:),
                itemsPicker: $itemsPicker,
                isPickingNotesProject: $isPickingNotesProject,
                editNote: editNote
            )
            .frame(width: showsDetail ? Layout.List.idealWidth : nil)
            .frame(maxWidth: showsDetail ? nil : .infinity)
        }
    }

    /// The detail of a task or a note; a calm empty surface when there is none.
    @ViewBuilder
    private func detail(for ref: ItemRef?) -> some View {
        if let taskStore, case let .task(id) = ref, item.taskView != nil, let task = taskStore.task(id: id) {
            TaskDetailView(task: task, store: taskStore, detailRequest: $detailRequest, onOpenLink: follow)
                .id(id)
        } else if let taskStore, case let .note(id) = ref, let draft = noteDraft, draft.noteID == id,
                  let note = taskStore.note(id: id) {
            NoteDetailView(
                note: note,
                store: taskStore,
                draft: draft,
                detailRequest: $noteDetailRequest,
                focusRequest: $noteFocusRequest,
                onEscape: leaveNoteEditor,
                onOpenLink: follow
            )
            .id(id)
        } else if ref == nil, !selectedNoteIDs.isEmpty {
            // Several notes: no note is open, one calm line says how many (plan 024).
            EmptyState(Text("\(selectedNoteIDs.count) notes selected"))
        } else if ref == nil, !selectedItems.isEmpty {
            // Several items of a task view: one calm line says how many (plan 031).
            EmptyState(selectionSummary(selectedItems))
        } else {
            DetailPlaceholder()
        }
    }

    /// "3 tasks selected", "2 tasks, 1 note selected" or, in a project's view, "2 notes selected".
    private func selectionSummary(_ refs: Set<ItemRef>) -> Text {
        let tasks = refs.count { $0.taskID != nil }
        let notes = refs.count - tasks
        if notes == 0 { return Text("\(tasks) tasks selected") }
        if tasks == 0 { return Text("\(notes) notes selected") }
        return Text("\(tasks) tasks, \(notes) notes selected")
    }

    /// Whether the selection, when there is one, is a note: the Note menu acts instead of the Task menu.
    private var isShowingNotes: Bool {
        item == .section(.notes) || selection?.noteID != nil
    }

    /// Changes the selection. The note that was open is left first: its text is stored and,
    /// when it is empty, it is removed (T7).
    private func select(_ ref: ItemRef?) {
        // Choosing one item, or nothing, ends a selection of several notes (plan 024) or items (plan 031).
        noteSelection = []
        itemSelection = []
        itemsPicker = nil
        isPickingNotesProject = false
        guard ref != selection else { return }
        noteDraft?.leave(undoManager: undoManager)
        noteDraft = nil
        selection = ref
        if case let .note(id) = ref, let taskStore, let note = taskStore.storedNote(id: id) {
            noteDraft = NoteDraft(note: note, store: taskStore)
        }
    }

    /// Selects the task or note a navigation request asks for, once this view lists it (T6, T9).
    private func selectRequestedItem() {
        guard let navigator, let request = navigator.request, let taskStore else { return }
        switch request.target {
        case .item:
            return
        case let .place(place):
            // The main window switches to the view first.
            guard place.item == item else { return }
            if let ref = place.selection, isListed(ref) {
                select(ref)
                // A new note from a Notes widget's "+" (plan 033, N8): the cursor goes into its text.
                if request.focusesEditor, case let .note(id) = ref { noteFocusRequest = id }
                if !showsDetail { showsDetailInPlace = true }
            }
            // Arrived: a project or tag opened from the graph can be gone back from (plan 029).
            navigator.arrived(request, at: .init(item: item, selection: selection))
            return
        case let .task(id):
            guard let task = taskStore.task(id: id),
                  PaletteResults.destination(
                      for: task,
                      currentView: item.taskView,
                      library: taskStore.library,
                      rules: taskStore.rules,
                      now: taskStore.now
                  ) == nil
            else { return }
            select(.task(id))
        case let .note(id):
            guard let note = taskStore.note(id: id),
                  PaletteResults.destination(for: note, current: item, library: taskStore.library) == nil
            else { return }
            select(.note(id))
            if request.focusesEditor { noteFocusRequest = id }
        }
        if !showsDetail { showsDetailInPlace = true }
        navigator.arrived(request, at: .init(item: item, selection: selection))
    }

    /// Whether a task or note can be shown in this view's detail.
    private func isListed(_ ref: ItemRef) -> Bool {
        switch ref {
        case let .task(id): item.taskView != nil && taskStore?.task(id: id) != nil
        case let .note(id): taskStore?.note(id: id) != nil
        }
    }

    /// Goes to a linked task or note (a click in "Links"); Back returns here, once (T10).
    private func follow(_ ref: ItemRef) {
        navigator?.follow(ref, from: .init(item: item, selection: selection))
    }

    /// Tells the navigator what the window shows now: any move other than following a
    /// link forgets where Back would return to.
    private func reportPlace() {
        navigator?.placeChanged(to: .init(item: item, selection: selection))
    }

    /// Whether Back returns to where a link was followed from.
    private var returnsToOrigin: Bool {
        navigator?.origin != nil
    }

    /// The task or note shown in place of the list, when the window is narrow.
    private var inPlaceSelection: ItemRef? {
        guard !showsDetail, showsDetailInPlace, let selection, let taskStore else { return nil }
        switch selection {
        case let .task(id): return item.taskView != nil && taskStore.task(id: id) != nil ? selection : nil
        case let .note(id): return taskStore.note(id: id) != nil ? selection : nil
        }
    }

    /// Opens a task in place of the list (⌘↓, double-click); only in a narrow window.
    private var openTaskAction: ((UUID) -> Void)? {
        guard !showsDetail, !showsDetailInPlace else { return nil }
        return { id in
            select(.task(id))
            showsDetailInPlace = true
        }
    }

    /// Opens the selected note in place of the list (⌘↓); only in a narrow window.
    private var openNoteAction: (() -> Void)? {
        guard !showsDetail, !showsDetailInPlace, let id = selection?.noteID else { return nil }
        return { showsDetailInPlace = true; noteFocusRequest = id }
    }

    /// Back (⌘[, toolbar): to where a link was followed from; otherwise, in a narrow
    /// window, from the task or note to the list.
    private var backAction: (() -> Void)? {
        if let navigator, navigator.origin != nil {
            return { navigator.goBack() }
        }
        return backToListAction
    }

    /// Back from the task or note shown in place of the list to the list.
    private var backToListAction: (() -> Void)? {
        guard let shown = inPlaceSelection else { return nil }
        return {
            showsDetailInPlace = false
            if shown.noteID != nil { focusNoteList() }
        }
    }
}

extension ContentArea {
    /// Menu commands for the selected task; `nil` when nothing is selected.
    private var selectedTaskActions: SelectedTaskActions? {
        selectedTaskID.flatMap(actions(for:))
    }

    /// Commands for one task, used by the Task menu (selected task) and by a row's context menu.
    private func actions(for id: UUID) -> SelectedTaskActions? {
        guard item.taskView != nil, let taskStore, let task = taskStore.task(id: id) else { return nil }
        return SelectedTaskActions(
            isCompleted: task.isCompleted,
            isHighPriority: task.priority == .high,
            toggleCompleted: {
                taskStore.toggleCompleted(id: id, undoManager: undoManager, reduceMotion: reduceMotion)
            },
            editDeadline: { open(.deadline, for: id) },
            editProject: { open(.project, for: id) },
            removeFromProject: task.projectID == nil ? nil : {
                try? taskStore.editor.setProject(nil, id: id, undoManager: undoManager)
            },
            editTags: { open(.tags, for: id) },
            editPeople: { open(.people, for: id) },
            addSubtask: { open(.newSubtask, for: id) },
            editLinks: { open(.links, for: id) },
            savePDF: { TaskSharing.savePDF(of: task, in: taskStore.library, settings: settings) },
            sendByMail: TaskSharing.canSendMail
                ? { TaskSharing.sendByMail(task, in: taskStore.library, settings: settings) }
                : nil,
            toggleHighPriority: {
                try? taskStore.editor.setPriority(task.priority == .high ? .normal : .high, id: id, undoManager: undoManager)
            },
            delete: {
                if selectedTaskID == id { select(nil) }
                try? taskStore.editor.delete(id: id, undoManager: undoManager)
            }
        )
    }
}

extension ContentArea {
    /// Shows a property popover or the subtask field for a task (Task menu, context menu). The task is shown
    /// first when it is not: selected in a wide window, in place of the list in a narrow one.
    fileprivate func open(_ kind: TaskDetailRequest, for id: UUID) {
        if showsDetail, selectedTaskID == id {
            detailRequest = kind
            return
        }
        if !showsDetail { showsDetailInPlace = true }
        select(.task(id))
        // The detail appears first; a popover opened in the same update would have no anchor.
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(100))
            detailRequest = kind
        }
    }
}

// MARK: - Notes

extension ContentArea {
    /// Menu commands for the selected note; `nil` when no note is selected.
    private var selectedNoteActions: SelectedNoteActions? {
        selection?.noteID.flatMap(noteActions(for:))
    }

    /// Commands for one note, used by the Note menu (selected note) and by a row's context menu.
    private func noteActions(for id: UUID) -> SelectedNoteActions? {
        guard let taskStore, let note = taskStore.note(id: id) else { return nil }
        return SelectedNoteActions(
            editProject: { open(.project, forNote: id) },
            removeFromProject: note.projectID == nil ? nil : {
                try? taskStore.editor.setProject(nil, noteID: id, undoManager: undoManager)
            },
            editTags: { open(.tags, forNote: id) },
            editPeople: { open(.people, forNote: id) },
            editLinks: { open(.links, forNote: id) },
            showInGraph: taskStore.library.hasLinks(note: id) ? { navigator?.showInGraph(.note(id)) } : nil,
            isLocked: note.isLocked,
            toggleLock: note.isLocked || (!note.isBlank && noteLock.isAvailable) ? { toggleLock(id) } : nil,
            savePDF: note.isBlank ? nil : { shareNote(id) { TaskSharing.savePDF(of: $0, settings: settings) } },
            sendByMail: note.isBlank || !TaskSharing.canSendMail
                ? nil : {
                    shareNote(id) { document in
                        let recipients = taskStore.library.mailAddresses(ofNote: id, locale: settings.language.locale)
                        TaskSharing.sendByMail(document, to: recipients, settings: settings)
                    }
                },
            delete: { deleteNote(id) }
        )
    }

    /// Menu commands for the notes selected together; `nil` unless there are several (plan 024).
    private var selectedNotesActions: SelectedNotesActions? {
        notesActions(for: selectedNoteIDs)
    }

    /// Commands for several notes at once: the Note menu and the context menu of a selection.
    private func notesActions(for ids: [UUID]) -> SelectedNotesActions? {
        guard let taskStore else { return nil }
        let notes = ids.compactMap { taskStore.note(id: $0) }
        guard notes.count > 1 else { return nil }
        let ids = notes.map(\.id)
        let areLocked = notes.allSatisfy(\.isLocked)
        let lockable = notes.contains { !$0.isLocked && !$0.isBlank }
        return SelectedNotesActions(
            count: notes.count,
            editProject: { isPickingNotesProject = true },
            removeFromProject: notes.allSatisfy { $0.projectID == nil } ? nil : {
                try? taskStore.editor.setProject(nil, noteIDs: ids, undoManager: undoManager)
            },
            areLocked: areLocked,
            toggleLock: areLocked || (lockable && noteLock.isAvailable) ? { toggleLocks(ids, unlock: areLocked) } : nil,
            delete: { deleteNotes(ids) }
        )
    }

    /// Commands for several items of a task view at once (plan 031): the Task menu, ⌘K and the
    /// context menu of a selection. `nil` unless at least two of them are still there.
    fileprivate func itemsActions(for refs: Set<ItemRef>) -> SelectedItemsActions? {
        guard let taskStore, refs.count > 1 else { return nil }
        let tasks = refs.compactMap(\.taskID).compactMap { taskStore.task(id: $0) }
        let notes = refs.compactMap(\.noteID).compactMap { taskStore.note(id: $0) }
        guard tasks.count + notes.count > 1 else { return nil }
        let taskIDs = tasks.map(\.id)
        let noteIDs = notes.map(\.id)
        let onlyTasks = notes.isEmpty
        let areCompleted = onlyTasks && tasks.allSatisfy(\.isCompleted)
        let isHighPriority = onlyTasks && tasks.allSatisfy { $0.priority == .high }
        let editor = taskStore.editor
        return SelectedItemsActions(
            taskCount: tasks.count,
            noteCount: notes.count,
            areCompleted: areCompleted,
            toggleCompleted: onlyTasks ? {
                // Done tasks leave most views (A8): nothing stays selected.
                select(nil)
                try? editor.setCompleted(!areCompleted, taskIDs: taskIDs, undoManager: undoManager)
            } : nil,
            editDeadline: onlyTasks ? { itemsPicker = .deadline } : nil,
            isHighPriority: isHighPriority,
            toggleHighPriority: onlyTasks ? {
                try? editor.setPriority(isHighPriority ? .normal : .high, taskIDs: taskIDs, undoManager: undoManager)
            } : nil,
            editProject: { itemsPicker = .project },
            removeFromProject: tasks.allSatisfy { $0.projectID == nil } && notes.allSatisfy { $0.projectID == nil } ? nil : {
                try? editor.setProject(nil, taskIDs: taskIDs, noteIDs: noteIDs, undoManager: undoManager)
            },
            addTags: { itemsPicker = .tags },
            addPeople: onlyTasks ? { itemsPicker = .people } : nil,
            delete: { deleteItems(taskIDs: taskIDs, noteIDs: noteIDs) }
        )
    }

    /// Deletes the selected items in one undo step; with a locked note among them, Touch ID or the
    /// password is asked once first, as for several notes (plan 024, Q6).
    private func deleteItems(taskIDs: [UUID], noteIDs: [UUID]) {
        guard let taskStore else { return }
        let hasLocked = noteIDs.contains { taskStore.note(id: $0)?.isLocked == true }
        let delete = {
            select(nil)
            try? taskStore.editor.deleteItems(taskIDs: taskIDs, noteIDs: noteIDs, undoManager: undoManager)
            focusNoteList()
        }
        guard hasLocked, !noteLock.mayShow(locked: true) else { return delete() }
        Task { @MainActor in
            if await noteLock.open() { delete() }
        }
    }

    /// Locks the notes that can be locked, at once; or, when all are locked, unlocks them after
    /// one Touch ID or password check (plan 024, Q6). Neither is an undo step (plan 015).
    private func toggleLocks(_ ids: [UUID], unlock: Bool) {
        guard let taskStore else { return }
        if unlock {
            Task { @MainActor in
                guard await noteLock.open() else { return }
                for id in ids { try? taskStore.editor.setLocked(false, noteID: id) }
            }
        } else {
            for id in ids { try? taskStore.editor.setLocked(true, noteID: id) }
        }
    }

    /// Deletes several notes in one undo step; with a locked one among them, Touch ID or the
    /// password is asked once first (plan 024, Q6).
    private func deleteNotes(_ ids: [UUID]) {
        guard let taskStore else { return }
        let hasLocked = ids.contains { taskStore.note(id: $0)?.isLocked == true }
        let delete = {
            noteSelection = []
            try? taskStore.editor.deleteNotes(ids: ids, undoManager: undoManager)
            focusNoteList()
        }
        guard hasLocked, !noteLock.mayShow(locked: true) else { return delete() }
        Task { @MainActor in
            if await noteLock.open() { delete() }
        }
    }

    /// Locks a note at once, without asking; unlocking asks for Touch ID or the password unless
    /// locked notes are open (plan 015). Neither is an undo step (Q1).
    fileprivate func toggleLock(_ id: UUID) {
        guard let taskStore, let note = taskStore.note(id: id) else { return }
        if note.isLocked {
            Task { @MainActor in
                guard await noteLock.open() else { return }
                try? taskStore.editor.setLocked(false, noteID: id)
            }
        } else {
            // What was typed a moment ago counts: an empty stored note is not locked.
            if noteDraft?.noteID == id { noteDraft?.save() }
            try? taskStore.editor.setLocked(true, noteID: id)
        }
    }

    /// Shares a note's document as it is stored now (plan 017); a locked note asks for Touch ID or
    /// the password first, as it leaves the app.
    private func shareNote(_ id: UUID, _ share: @escaping (TaskDocument) -> Void) {
        guard let taskStore else { return }
        if noteDraft?.noteID == id { noteDraft?.save() }
        whenOpen(id) {
            guard let note = taskStore.storedNote(id: id) else { return }
            share(TaskSharing.document(for: note, settings: settings))
        }
    }

    /// Runs `action` at once for a note that is not locked or while locked notes are open;
    /// otherwise after Touch ID or the password (plan 015, Q2).
    private func whenOpen(_ id: UUID, _ action: @escaping () -> Void) {
        guard let note = taskStore?.note(id: id), !noteLock.mayShow(locked: note.isLocked) else { return action() }
        Task { @MainActor in
            if await noteLock.open() { action() }
        }
    }

    /// Shows a popover of a note's properties row (Note menu, context menu). The note is shown
    /// first when it is not: selected in a wide window, in place of the list in a narrow one.
    fileprivate func open(_ kind: NoteDetailRequest, forNote id: UUID) {
        if showsDetail || showsDetailInPlace, selection == .note(id) {
            noteDetailRequest = kind
            return
        }
        if !showsDetail { showsDetailInPlace = true }
        select(.note(id))
        // The detail appears first; a popover opened in the same update would have no anchor.
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(100))
            noteDetailRequest = kind
        }
    }

    /// Puts the cursor into a note's text (Return or a double-click in the list); in a narrow
    /// window the note opens in place of the list first.
    fileprivate func editNote(_ id: UUID) {
        whenOpen(id) { editOpenNote(id) }
    }

    private func editOpenNote(_ id: UUID) {
        select(.note(id))
        if !showsDetail { showsDetailInPlace = true }
        noteFocusRequest = id
    }

    /// Deletes a note; undo brings it back. What was typed a moment ago is stored first, so
    /// undo restores all of it.
    fileprivate func deleteNote(_ id: UUID) {
        whenOpen(id) { deleteOpenNote(id) }
    }

    private func deleteOpenNote(_ id: UUID) {
        guard let taskStore else { return }
        if selection == .note(id) {
            noteDraft?.endEditing(undoManager: undoManager)
            noteDraft = nil
            selection = nil
        }
        try? taskStore.editor.deleteNote(id: id, undoManager: undoManager)
        focusNoteList()
    }

    /// Escape in a note's text: back to the list — in a narrow window the list replaces the note.
    fileprivate func leaveNoteEditor() {
        if let backToListAction {
            backToListAction()
        } else {
            focusNoteList()
        }
    }

    fileprivate func focusNoteList() {
        // Once the list is in the window again.
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(50))
            noteListFocusRequest += 1
        }
    }
}

/// Publishes the menus' targets to the scene; its own type keeps the content area's body small
/// enough for the compiler.
private struct MenuTargets: ViewModifier {
    let selectedTask: SelectedTaskActions?
    let taskNavigation: TaskNavigation?
    let selectedTaskID: UUID?
    let selectedNote: SelectedNoteActions?
    let selectedNotes: SelectedNotesActions?
    let selectedItems: SelectedItemsActions?
    let noteNavigation: NoteNavigation?

    func body(content: Content) -> some View {
        content
            .focusedSceneValue(\.selectedTask, selectedTask)
            .focusedSceneValue(\.taskNavigation, taskNavigation)
            .focusedSceneValue(\.selectedTaskID, selectedTaskID)
            .focusedSceneValue(\.selectedNote, selectedNote)
            .focusedSceneValue(\.selectedNotes, selectedNotes)
            .focusedSceneValue(\.selectedItems, selectedItems)
            .focusedSceneValue(\.noteNavigation, noteNavigation)
    }
}

/// List column for a sidebar item: tasks for the task views (a tag's view also lists its
/// notes), notes for Notes.
private struct SectionListView: View {
    let item: SidebarItem
    /// A task view's selection: one item or several (plan 031).
    @Binding var selection: Set<ItemRef>
    /// The selection of Notes' list: one note or several (plan 024).
    @Binding var noteSelection: Set<UUID>
    @Binding var renamingTaskID: UUID?
    @Binding var isAddingTask: Bool
    let noteListFocusRequest: Int
    let newTask: NewTaskAction?
    let newNote: NewTaskAction?
    let actions: (UUID) -> SelectedTaskActions?
    let openTask: ((UUID) -> Void)?
    let noteActions: (UUID) -> SelectedNoteActions?
    let severalNoteActions: ([UUID]) -> SelectedNotesActions?
    let severalItemActions: (Set<ItemRef>) -> SelectedItemsActions?
    @Binding var itemsPicker: SeveralItemsPicker?
    @Binding var isPickingNotesProject: Bool
    let editNote: (UUID) -> Void
    @Environment(\.locale) private var locale
    @Environment(\.taskStore) private var taskStore

    var body: some View {
        if let taskStore, !taskStore.loadFailed {
            if let view = item.taskView {
                TaskListView(
                    view: view,
                    emptyMessage: item.emptyMessage(in: locale),
                    store: taskStore,
                    selection: $selection,
                    renaming: $renamingTaskID,
                    isAdding: $isAddingTask,
                    newTask: newTask,
                    // On the empty space of a project's or tag's list (A6).
                    newNote: view.projectID != nil || !view.tagIDs.isEmpty ? newNote : nil,
                    actions: actions,
                    openTask: openTask,
                    focusRequest: noteListFocusRequest,
                    noteActions: noteActions,
                    severalActions: severalItemActions,
                    picker: $itemsPicker,
                    onEditNote: editNote
                )
            } else {
                NoteListView(
                    store: taskStore,
                    selection: $noteSelection,
                    focusRequest: noteListFocusRequest,
                    newNote: newTask,
                    onEdit: editNote,
                    actions: noteActions,
                    severalActions: severalNoteActions,
                    isPickingProject: $isPickingNotesProject
                )
            }
        } else {
            EmptyState(Text(verbatim: String(localized: Self.databaseError(in: locale))))
        }
    }

    /// Shown in place of the list when the local database could not be opened.
    private static func databaseError(in locale: Locale) -> LocalizedStringResource {
        var resource: LocalizedStringResource = "DeskMate couldn’t open its data. Try reopening the app."
        resource.locale = locale
        return resource
    }
}

/// Detail column with nothing selected: a calm, empty surface on the same
/// background as the list, so the two columns read as one area in both modes.
private struct DetailPlaceholder: View {
    var body: some View {
        Color.clear
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityHidden(true)
    }
}

#Preview {
    MainView()
}

/// The toolbar button of the agent panel: tinted while the panel is open, named for VoiceOver.
private struct AgentToolbarButton: View {
    let isOpen: Bool
    let action: () -> Void

    var body: some View {
        if isOpen {
            button.buttonStyle(.borderedProminent)
        } else {
            button
        }
    }

    private var button: some View {
        Button(action: action) {
            Label("Agent", systemImage: "sparkles")
        }
        .help(Text("Agent (⇧⌘J)"))
        .accessibilityAddTraits(isOpen ? .isSelected : [])
    }
}
