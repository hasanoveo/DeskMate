import Core
import Foundation

/// How a palette command is shown: its title in the interface language and the
/// keyboard shortcut of the same menu item.
extension PaletteCommand {
    /// The title; `isCompleted` picks the wording of the complete/reopen command, `isLocked`
    /// that of the lock command, `isSeveral` the note commands' wording for several selected
    /// notes (plan 024), `items` how many items are selected together in a task view and whether
    /// notes are among them (plan 031), `layers` the wording of the graph's layer commands (plan 029).
    func title(
        in locale: Locale, isCompleted: Bool = false, isLocked: Bool = false, isSeveral: Bool = false,
        items: (count: Int, hasNotes: Bool)? = nil, layers: GraphLayers = []
    ) -> String {
        if let items, let resource = severalTitle(count: items.count, hasNotes: items.hasNotes, isCompleted: isCompleted) {
            var resource = resource
            resource.locale = locale
            return String(localized: resource)
        }
        var resource: LocalizedStringResource = switch self {
        case .newTask: "New Task"
        case .newNote: "New Note"
        case .newProject: "New Project"
        case .settings: "Settings…"
        case .filterGraph: "Filter Graph…"
        case .showGraphPeople: layers.contains(.people) ? "Hide People in Graph" : "Show People in Graph"
        case .showGraphTags: layers.contains(.tags) ? "Hide Tags in Graph" : "Show Tags in Graph"
        case .showGraphProjects: layers.contains(.projects) ? "Hide Projects in Graph" : "Show Projects in Graph"
        case .toggleCompleted: isCompleted ? "Mark as Not Completed" : "Mark as Completed"
        case .editDeadline: "Deadline…"
        case .toggleHighPriority: "High priority"
        case .editProject, .editNoteProject: "Project…"
        case .editTags: "Tags…"
        case .editPeople, .editNotePeople: "People…"
        case .addSubtask: "Add Subtask"
        case .editLinks, .editNoteLinks: "Link…"
        case .exportPDF: "Save as PDF…"
        case .shareByMail: "Send by Mail…"
        case .deleteTask: "Delete Task"
        case .editNoteTags: "Tags…"
        case .deleteNote: isSeveral ? "Delete Notes" : "Delete Note"
        case .toggleNoteLock:
            switch (isSeveral, isLocked) {
            case (false, true): "Remove Lock"
            case (false, false): "Lock Note"
            case (true, true): "Remove Locks"
            case (true, false): "Lock Notes"
            }
        case .editWithAI: "Edit with AI…"
        case .suggestTitle: "Suggest Title"
        case .showHeadings: "Headings…"
        case .showNoteInGraph: "Show in Graph"
        case .showPeople: "People"
        }
        resource.locale = locale
        return String(localized: resource)
    }

    /// The wording for several selected items, as in their context menu (plan 031); `nil` where it
    /// is the one item's.
    private func severalTitle(count: Int, hasNotes: Bool, isCompleted: Bool) -> LocalizedStringResource? {
        switch self {
        case .toggleCompleted: isCompleted ? "Reopen \(count) Tasks" : "Complete \(count) Tasks"
        case .editTags: "Add Tag…"
        case .editPeople: "Add Person…"
        case .deleteTask: hasNotes ? "Delete \(count) Items" : "Delete \(count) Tasks"
        default: nil
        }
    }

    /// The graph's layer a command turns on or off; `nil` for the other commands.
    var graphLayer: GraphLayers? {
        switch self {
        case .showGraphPeople: .people
        case .showGraphTags: .tags
        case .showGraphProjects: .projects
        default: nil
        }
    }

    /// The menu shortcut, shown at the end of the row. Key symbols are not translated.
    var shortcut: String {
        switch self {
        case .newTask: "⌘N"
        case .newNote: "⌥⌘N"
        case .newProject: "⇧⌘N"
        case .settings: "⌘,"
        case .toggleCompleted: "⌘↩"
        case .editDeadline: "⇧⌘D"
        case .toggleHighPriority: "⇧⌘P"
        case .editProject, .editNoteProject: "⇧⌘M"
        case .editTags, .editNoteTags: "⇧⌘T"
        case .editPeople, .editNotePeople: "⇧⌘A"
        case .editLinks, .editNoteLinks: "⇧⌘L"
        case .exportPDF: "⇧⌘E"
        case .shareByMail: "⇧⌘I"
        case .addSubtask: "⇧⌘C"
        case .deleteTask, .deleteNote: "⌘⌫"
        case .editWithAI: "⌘J"
        case .showHeadings: "⇧⌘O"
        case .filterGraph: "⌥⌘F"
        case .showPeople: "⌥⌘A"
        case .suggestTitle, .toggleNoteLock, .showNoteInGraph, .showGraphPeople, .showGraphTags, .showGraphProjects: ""
        }
    }
}
