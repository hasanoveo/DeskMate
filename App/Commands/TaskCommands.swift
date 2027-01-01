import AppKit
import SwiftUI

/// Starts something new in the main window: the new-task row, the new-project row or,
/// in Notes, a new note (⌘N creates what the window is showing, Q4).
struct NewTaskAction {
    /// Whether this creates a note; the menu item and the toolbar button are named after it.
    let createsNote: Bool
    let perform: () -> Void

    init(createsNote: Bool = false, _ perform: @escaping () -> Void) {
        self.createsNote = createsNote
        self.perform = perform
    }

    func callAsFunction() { perform() }
}

/// Commands for the task selected in the main window's list.
struct SelectedTaskActions {
    let isCompleted: Bool
    let isHighPriority: Bool
    let toggleCompleted: () -> Void
    let editDeadline: () -> Void
    let editProject: () -> Void
    /// Takes the task out of its project; `nil` when it has none (plan 012, Q8).
    let removeFromProject: (() -> Void)?
    let editTags: () -> Void
    /// The task's people (plan 029).
    let editPeople: () -> Void
    let addSubtask: () -> Void
    let editLinks: () -> Void
    /// Opens the save panel for the task's PDF (plan 006).
    let savePDF: () -> Void
    /// Opens a new mail message with the task; `nil` when the system has no mail service.
    let sendByMail: (() -> Void)?
    let toggleHighPriority: () -> Void
    let delete: () -> Void
}

/// The task actions shared by the Task menu and a row's context menu.
struct TaskActionItems: View {
    let actions: SelectedTaskActions

    var body: some View {
        Button(actions.isCompleted ? "Mark as Not Completed" : "Mark as Completed", action: actions.toggleCompleted)
        Button("Deadline…", action: actions.editDeadline)
        Toggle("High priority", isOn: Binding(
            get: { actions.isHighPriority },
            set: { _ in actions.toggleHighPriority() }
        ))
        Button("Project…", action: actions.editProject)
        if let removeFromProject = actions.removeFromProject {
            Button("Remove from Project", action: removeFromProject)
        }
        Button("Tags…", action: actions.editTags)
        Button("People…", action: actions.editPeople)
        Button("Add Subtask", action: actions.addSubtask)
        Button("Link…", action: actions.editLinks)
        Divider()
        Button("Send by Mail…") { actions.sendByMail?() }
            .disabled(actions.sendByMail == nil)
        Button("Save as PDF…", action: actions.savePDF)
        Divider()
        Button("Delete Task", action: actions.delete)
    }
}

/// Commands for several items selected together in a task view (plan 031): tasks, or in a
/// project's or tag's view tasks and notes. Only what works on all of them at once; the rest
/// needs one item. With notes among them only the shared commands are offered: the task-only ones
/// are `nil`.
struct SelectedItemsActions {
    let taskCount: Int
    let noteCount: Int
    /// Whether all of them are completed tasks: the command then reopens them.
    let areCompleted: Bool
    /// Completes all, or reopens all when all are completed; `nil` with notes among them.
    let toggleCompleted: (() -> Void)?
    /// Opens the deadline picker for all of them; `nil` with notes among them.
    let editDeadline: (() -> Void)?
    /// Whether all of them are of high priority: the toggle is then on.
    let isHighPriority: Bool
    /// Gives all of them high priority, or takes it off when all have it; `nil` with notes.
    let toggleHighPriority: (() -> Void)?
    /// Opens the project picker for all of them.
    let editProject: () -> Void
    /// Takes them out of their projects; `nil` when none has a project.
    let removeFromProject: (() -> Void)?
    /// Opens the tag picker that adds a tag to all of them.
    let addTags: () -> Void
    /// Opens the people picker that adds a person to all of them; `nil` with notes among them.
    let addPeople: (() -> Void)?
    let delete: () -> Void

    var count: Int { taskCount + noteCount }
    var hasNotes: Bool { noteCount > 0 }
}

/// The picker opened for several selected items (plan 031): shown beside the topmost of them,
/// since there is no detail to anchor it.
enum SeveralItemsPicker: Hashable {
    case deadline
    case project
    case tags
    case people
}

/// The context menu of several selected items (plan 031).
struct ItemsActionItems: View {
    let actions: SelectedItemsActions

    var body: some View {
        if !actions.hasNotes {
            Button(actions.areCompleted ? "Reopen \(actions.count) Tasks" : "Complete \(actions.count) Tasks") {
                actions.toggleCompleted?()
            }
            Button("Deadline…") { actions.editDeadline?() }
            Toggle("High priority", isOn: Binding(
                get: { actions.isHighPriority },
                set: { _ in actions.toggleHighPriority?() }
            ))
            Divider()
        }
        Button("Project…", action: actions.editProject)
        if let removeFromProject = actions.removeFromProject {
            Button("Remove from Project", action: removeFromProject)
        }
        Button("Add Tag…", action: actions.addTags)
        if let addPeople = actions.addPeople {
            Button("Add Person…", action: addPeople)
        }
        Divider()
        if actions.hasNotes {
            Button("Delete \(actions.count) Items", action: actions.delete)
        } else {
            Button("Delete \(actions.count) Tasks", action: actions.delete)
        }
    }
}

/// What the task detail is asked to show: a property popover, or the field that adds
/// a subtask.
enum TaskDetailRequest: Hashable {
    case deadline
    case project
    case tags
    /// The people picker (plan 029).
    case people
    case newSubtask
    /// The picker of linked notes.
    case links
}

/// ⌘⌫ while the sidebar has focus: deletes the selected project or tag (A3).
struct SidebarDeletion {
    /// `nil` when there is nothing to delete or a name is being typed.
    let delete: (() -> Void)?
}

/// Moving between the list and a task shown in its place (narrow window only).
struct TaskNavigation {
    /// Opens the given task in place of the list; `nil` when the window shows a detail column.
    let open: ((UUID) -> Void)?
    /// Goes back: to where a link was followed from, otherwise to the list; `nil` when
    /// there is nowhere to go back to.
    let back: (() -> Void)?
}

extension FocusedValues {
    @Entry var newTask: NewTaskAction?
    /// Opens the new-project row in the sidebar.
    @Entry var newProject: NewTaskAction?
    @Entry var selectedTask: SelectedTaskActions?
    /// Several items selected together in a task view (plan 031).
    @Entry var selectedItems: SelectedItemsActions?
    @Entry var taskNavigation: TaskNavigation?
    @Entry var selectedTaskID: UUID?
    /// Set only while the sidebar has focus.
    @Entry var sidebarDeletion: SidebarDeletion?
}

/// The Task menu.
struct TaskCommands: Commands {
    @FocusedValue(\.newTask) private var newTask
    @FocusedValue(\.newProject) private var newProject
    @FocusedValue(\.selectedTask) private var selectedTask
    /// Several selected items (plan 031): the items below that work on all of them act on them.
    @FocusedValue(\.selectedItems) private var selectedItems
    @FocusedValue(\.taskNavigation) private var navigation
    @FocusedValue(\.selectedTaskID) private var selectedTaskID
    /// The checklist step being typed in: complete and delete act on it instead of the task.
    @FocusedValue(\.focusedSubtask) private var subtask
    @FocusedValue(\.sidebarDeletion) private var sidebarDeletion
    /// Set while the people popup is open (plan 029): ⌘⌫ is its own.
    @FocusedValue(\.peopleDeletion) private var peopleDeletion
    /// The cursor is on a checklist line of a note or a task's notes: ⌘↩ checks its box (plan 013, T9).
    @FocusedValue(\.markdownCursor) private var markdownCursor

    /// What ⌘⌫ deletes right now; `nil` when nothing.
    private var deleteFocusedAction: (() -> Void)? {
        if let peopleDeletion { return peopleDeletion.delete }
        if let subtask { return subtask.delete }
        // The sidebar has focus: never the list's task, even when nothing there can go.
        if let sidebarDeletion { return sidebarDeletion.delete }
        return selectedTask?.delete ?? selectedItems?.delete
    }

    private func deleteFocused() { deleteFocusedAction?() }

    /// Whether the complete command reopens: the selected task, or all the selected ones, are done.
    private var isCompleted: Bool {
        selectedTask?.isCompleted ?? selectedItems?.areCompleted ?? false
    }

    var body: some Commands {
        CommandMenu(Text("Task")) {
            // In Notes, ⌘N makes a note (Q4).
            Button(newTask?.createsNote == true ? "New Note" : "New Task") { newTask?() }
                .keyboardShortcut("n", modifiers: .command)
                .disabled(newTask == nil)
            Button("New Project") { newProject?() }
                .keyboardShortcut("n", modifiers: [.command, .shift])
                .disabled(newProject == nil)
            Divider()
            Group {
                if let subtask {
                    Button(subtask.isCompleted ? "Mark Subtask as Not Completed" : "Mark Subtask as Completed") {
                        subtask.toggleCompleted()
                    }
                } else if markdownCursor?.isOnCheckbox == true {
                    // The same item, so its name and shortcut stay (D-056): it checks the box.
                    Button(selectedTask?.isCompleted == true ? "Mark as Not Completed" : "Mark as Completed") {
                        NSApp.sendAction(#selector(MarkdownTextView.toggleCheckboxAtCursor(_:)), to: nil, from: nil)
                    }
                } else {
                    Button(isCompleted ? "Mark as Not Completed" : "Mark as Completed") {
                        selectedTask?.toggleCompleted() ?? selectedItems?.toggleCompleted?()
                    }
                    .disabled(selectedTask == nil && selectedItems?.toggleCompleted == nil)
                }
            }
            .keyboardShortcut(.return, modifiers: .command)
            Button("Deadline…") { selectedTask?.editDeadline() ?? selectedItems?.editDeadline?() }
                .keyboardShortcut("d", modifiers: [.command, .shift])
                .disabled(selectedTask == nil && selectedItems?.editDeadline == nil)
            Toggle("High priority", isOn: Binding(
                get: { selectedTask?.isHighPriority ?? selectedItems?.isHighPriority ?? false },
                set: { _ in selectedTask?.toggleHighPriority() ?? selectedItems?.toggleHighPriority?() }
            ))
            .keyboardShortcut("p", modifiers: [.command, .shift])
            .disabled(selectedTask == nil && selectedItems?.toggleHighPriority == nil)
            Button("Project…") { selectedTask?.editProject() ?? selectedItems?.editProject() }
                .keyboardShortcut("m", modifiers: [.command, .shift])
                .disabled(selectedTask == nil && selectedItems == nil)
            // With several selected, Tags… and People… only add (plan 031, A4).
            Button("Tags…") { selectedTask?.editTags() ?? selectedItems?.addTags() }
                .keyboardShortcut("t", modifiers: [.command, .shift])
                .disabled(selectedTask == nil && selectedItems == nil)
            Button("People…") { selectedTask?.editPeople() ?? selectedItems?.addPeople?() }
                .keyboardShortcut("a", modifiers: [.command, .shift])
                .disabled(selectedTask == nil && selectedItems?.addPeople == nil)
            Button("Add Subtask") { selectedTask?.addSubtask() }
                .keyboardShortcut("c", modifiers: [.command, .shift])
                .disabled(selectedTask == nil)
            Button("Link…") { selectedTask?.editLinks() }
                .keyboardShortcut("l", modifiers: [.command, .shift])
                .disabled(selectedTask == nil)
            Divider()
            Button("Send by Mail…") { selectedTask?.sendByMail?() }
                .keyboardShortcut("i", modifiers: [.command, .shift])
                .disabled(selectedTask?.sendByMail == nil)
            Button("Save as PDF…") { selectedTask?.savePDF() }
                .keyboardShortcut("e", modifiers: [.command, .shift])
                .disabled(selectedTask == nil)
            Divider()
            Button("Open Task") {
                if let selectedTaskID { navigation?.open?(selectedTaskID) }
            }
            .keyboardShortcut(.downArrow, modifiers: .command)
            .disabled(navigation?.open == nil || selectedTaskID == nil)
            // One fixed title, also when it returns to where a link was followed from (T10):
            // an item that is retitled or made later loses this shortcut on keyboard layouts
            // where "[" is another key — it is remapped for the layout only at launch.
            Button("Back to List") { navigation?.back?() }
                .keyboardShortcut("[", modifiers: .command)
                .disabled(navigation?.back == nil)
            Divider()
            // ⌘⌫ deletes what has focus: the subtask being typed in, the sidebar's project or
            // tag, or the selected task. Plain ⌫ works in the task list itself (not while
            // typing in a field). One fixed title: an item that is retitled or swapped while
            // the app runs loses its shortcut (D-056; plan 012 step 4).
            Button("Delete", action: deleteFocused)
                .keyboardShortcut(.delete, modifiers: .command)
                .disabled(deleteFocusedAction == nil)
        }
    }
}
