import Foundation

/// A command the ⌘K palette can run (Q4). The app gives each one its localized title
/// and decides which are available right now.
public enum PaletteCommand: String, CaseIterable, Hashable, Sendable {
    case newTask
    case newNote
    case newProject
    case settings
    /// Opens the picker that narrows the graph of links to projects and tags (plan 028);
    /// offered in the Graph section.
    case filterGraph
    /// Turn the graph's layers of people, tags and projects on or off (plan 029); offered in the
    /// Graph section.
    case showGraphPeople
    case showGraphTags
    case showGraphProjects
    // Commands for the selected task.
    case toggleCompleted
    case editDeadline
    case toggleHighPriority
    case editProject
    case editTags
    /// The selected task's people (plan 029).
    case editPeople
    case addSubtask
    case editLinks
    /// Opens a new mail message with the selected task (plan 006).
    case shareByMail
    /// Saves the selected task as a PDF (plan 006).
    case exportPDF
    case deleteTask
    // Commands for the selected note (plan 005).
    /// The selected note's project (plan 012).
    case editNoteProject
    case editNoteTags
    /// The selected note's people (plan 029).
    case editNotePeople
    case editNoteLinks
    /// Opens the graph of links on the selected note (plan 023).
    case showNoteInGraph
    /// Locks or unlocks the selected note (plan 015).
    case toggleNoteLock
    case deleteNote
    // Commands for the text of the selected task or note (plan 008).
    /// Opens "Edit with AI" on the selected item's text.
    case editWithAI
    /// Suggests a title from the selected task's notes or the selected note's text.
    case suggestTitle
    /// The headings of the note on screen, to go to one (plan 019).
    case showHeadings
    /// The people popup (plan 029, A4).
    case showPeople

    /// Whether the command acts on the selected task or note. These are only offered
    /// while typing (Q3, Q4).
    public var actsOnSelection: Bool {
        switch self {
        case .newTask, .newNote, .newProject, .settings, .filterGraph, .showGraphPeople, .showGraphTags,
             .showGraphProjects, .showPeople: false
        case .toggleCompleted, .editDeadline, .toggleHighPriority, .editProject, .editTags, .editPeople, .addSubtask,
             .editLinks, .shareByMail, .exportPDF, .deleteTask, .editNoteProject, .editNoteTags, .editNotePeople,
             .editNoteLinks, .deleteNote,
             .showNoteInGraph, .toggleNoteLock, .editWithAI, .suggestTitle, .showHeadings: true
        }
    }
}

/// One row of the palette.
public enum PaletteItem: Hashable, Sendable {
    case task(UUID)
    case note(UUID)
    case navigation(SidebarItem)
    /// A person: opens the people popup on them (plan 029, A5).
    case person(UUID)
    case command(PaletteCommand)
    /// Asks the agent the typed text (plan 009, T13).
    case askAgent(String)
}

/// A titled group of rows, in display order: tasks, notes, people, navigation, commands.
public struct PaletteGroup: Hashable, Sendable {
    public enum Kind: Hashable, Sendable {
        case tasks
        case notes
        /// People whose names match (plan 029, A5).
        case people
        case navigation
        case commands
        /// The last row: asking the agent.
        case agent
    }

    public let kind: Kind
    public let items: [PaletteItem]

    public init(kind: Kind, items: [PaletteItem]) {
        self.kind = kind
        self.items = items
    }
}

/// What the ⌘K palette shows for the text typed so far (DESIGN §6, plan 004).
/// Pure logic: the app passes the index hits and the localized names it shows.
public struct PaletteResults: Hashable, Sendable {
    public static let maxTasks = 7
    public static let maxNotes = 5
    public static let maxNavigation = 5
    public static let maxPeople = 5

    /// Non-empty groups in display order.
    public let groups: [PaletteGroup]

    public init(groups: [PaletteGroup]) {
        self.groups = groups.filter { !$0.items.isEmpty }
    }

    /// Every row, top to bottom, for moving the highlight with ↑/↓.
    public var items: [PaletteItem] {
        groups.flatMap(\.items)
    }

    /// - Parameters:
    ///   - text: What is typed in the field.
    ///   - hits: The index's hits for `text`, best first.
    ///   - library: Tasks, notes, people, projects and tags; hits for items that are gone are dropped.
    ///   - sectionTitle: A section's title in the interface language.
    ///   - commands: The commands available now, in the order to show them, with their titles.
    ///   - locale: For the alphabetical order of projects and tags.
    ///   - asksAgent: Whether typed text can be asked of the agent: the row comes last.
    public static func make(
        text: String,
        hits: [SearchHit],
        library: TaskLibrary,
        sectionTitle: (AppSection) -> String,
        commands: [(PaletteCommand, String)],
        locale: Locale,
        asksAgent: Bool = false
    ) -> PaletteResults {
        let destinations: [(SidebarItem, String)] =
            AppSection.allCases.map { (.section($0), sectionTitle($0)) }
            + library.sortedProjects(locale: locale).map { (.project($0.id), $0.name) }
            + library.sortedTags(locale: locale).map { (.tag($0.id), $0.name) }

        // An empty field: the sections and the general commands (Q3).
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return PaletteResults(groups: [
                PaletteGroup(
                    kind: .navigation,
                    items: AppSection.allCases.map { .navigation(.section($0)) }
                ),
                PaletteGroup(
                    kind: .commands,
                    items: commands.filter { !$0.0.actsOnSelection }.map { .command($0.0) }
                ),
            ])
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let agent = PaletteGroup(kind: .agent, items: asksAgent ? [.askAgent(trimmed)] : [])
        // Only symbols: nothing can match; the agent can still be asked.
        guard let query = SearchQuery(text) else { return PaletteResults(groups: [agent]) }

        let taskIDs = Set(library.tasks.map(\.id))
        let tasks = hits
            .filter { $0.kind == .task && taskIDs.contains($0.id) }
            .prefix(maxTasks)
            .map { PaletteItem.task($0.id) }
        let noteIDs = Set(library.notes.map(\.id))
        let notes = hits
            .filter { $0.kind == .note && noteIDs.contains($0.id) }
            .prefix(maxNotes)
            .map { PaletteItem.note($0.id) }
        let people = ranked(library.sortedPeople(locale: locale).map { ($0.id, $0.name) }, by: query)
            .prefix(maxPeople)
            .map { PaletteItem.person($0) }
        let navigation = ranked(destinations, by: query)
            .prefix(maxNavigation)
            .map { PaletteItem.navigation($0) }
        let matchingCommands = ranked(commands, by: query).map { PaletteItem.command($0) }

        return PaletteResults(groups: [
            PaletteGroup(kind: .tasks, items: Array(tasks)),
            PaletteGroup(kind: .notes, items: Array(notes)),
            PaletteGroup(kind: .people, items: Array(people)),
            PaletteGroup(kind: .navigation, items: Array(navigation)),
            PaletteGroup(kind: .commands, items: matchingCommands),
            agent,
        ])
    }

    /// The values whose names match `query`: names that start with the query's first word
    /// first, then the others; otherwise in the given order.
    static func ranked<Value>(_ named: [(Value, String)], by query: SearchQuery) -> [Value] {
        let matching = named.filter { query.matches($0.1) }
        let first = query.words[0]
        let leading = matching.filter { SearchText.words($0.1).first?.hasPrefix(first) == true }
        let rest = matching.filter { SearchText.words($0.1).first?.hasPrefix(first) != true }
        return (leading + rest).map(\.0)
    }
}

extension PaletteResults {
    /// Where to go to show a task picked in the palette or a notification (T6): `nil` when
    /// the current view lists it; otherwise All for an open task, Completed for a completed one.
    public static func destination(
        for task: TaskItem,
        currentView: TaskView?,
        library: TaskLibrary,
        rules: TaskViewRules,
        now: Date
    ) -> SidebarItem? {
        if let currentView {
            let shown = rules.tasks(library.tasks, in: currentView, now: now, tagIDsByTask: library.tagIDsByTask)
            if shown.contains(where: { $0.id == task.id }) { return nil }
        }
        return .section(task.isCompleted ? .completed : .all)
    }

    /// Where to go to show a note picked in the palette or from a link (T9): `nil` when the
    /// current view lists it — Notes, its project's view or the view of one of its tags —
    /// otherwise Notes.
    public static func destination(for note: Note, current: SidebarItem?, library: TaskLibrary) -> SidebarItem? {
        switch current {
        case .section(.notes): return nil
        case let .tag(id) where library.tagIDsByNote[note.id]?.contains(id) == true: return nil
        case let .project(id) where note.projectID == id: return nil
        default: return .section(.notes)
        }
    }
}
