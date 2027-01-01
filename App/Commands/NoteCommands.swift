import SwiftUI

/// Commands for the note selected in the main window's list.
struct SelectedNoteActions {
    let editProject: () -> Void
    /// Takes the note out of its project; `nil` when it has none (plan 012, Q8).
    let removeFromProject: (() -> Void)?
    let editTags: () -> Void
    /// The note's people (plan 029).
    let editPeople: () -> Void
    let editLinks: () -> Void
    /// Opens the graph of links with this note selected and in the middle (plan 023); `nil`
    /// for a note without links — it is not in the graph.
    let showInGraph: (() -> Void)?
    /// Whether the note is locked (plan 015): the lock command's title.
    let isLocked: Bool
    /// Locks or unlocks the note; `nil` when it cannot be locked — it has no text, or the Mac
    /// has no password.
    let toggleLock: (() -> Void)?
    /// Opens the save panel for the note's PDF (plan 017); `nil` for a note without text.
    let savePDF: (() -> Void)?
    /// Opens a new mail message with the note; `nil` without text or without a mail service.
    let sendByMail: (() -> Void)?
    let delete: () -> Void
}

extension SelectedNoteActions {
    /// The lock command's title: what it will do.
    var lockTitle: LocalizedStringKey { isLocked ? "Remove Lock" : "Lock Note" }
}

/// Commands for several notes selected together in Notes (plan 024): only what works on all
/// of them at once; the rest of the Note menu needs one note.
struct SelectedNotesActions {
    let count: Int
    /// Opens the project picker for all of them.
    let editProject: () -> Void
    /// Takes them out of their projects; `nil` when none has a project.
    let removeFromProject: (() -> Void)?
    /// Whether all of them are locked: the lock command then removes the locks.
    let areLocked: Bool
    /// Locks the ones that can be locked, or unlocks all; `nil` when there is nothing to do.
    let toggleLock: (() -> Void)?
    let delete: () -> Void
}

extension SelectedNotesActions {
    var lockTitle: LocalizedStringKey { areLocked ? "Remove Locks" : "Lock Notes" }
}

/// The context menu of several selected notes (plan 024).
struct NotesActionItems: View {
    let actions: SelectedNotesActions

    var body: some View {
        Button("Project…", action: actions.editProject)
        if let removeFromProject = actions.removeFromProject {
            Button("Remove from Project", action: removeFromProject)
        }
        Divider()
        Button(actions.lockTitle) { actions.toggleLock?() }
            .disabled(actions.toggleLock == nil)
        Divider()
        Button("Delete \(actions.count) Notes", action: actions.delete)
    }
}

/// The note actions shared by a note row's context menu, wherever the row is listed.
struct NoteActionItems: View {
    let actions: SelectedNoteActions

    var body: some View {
        Button("Project…", action: actions.editProject)
        Button("Tags…", action: actions.editTags)
        Button("People…", action: actions.editPeople)
        Button("Link…", action: actions.editLinks)
        Button("Show in Graph") { actions.showInGraph?() }
            .disabled(actions.showInGraph == nil)
        if let removeFromProject = actions.removeFromProject {
            Button("Remove from Project", action: removeFromProject)
        }
        Divider()
        Button(actions.lockTitle) { actions.toggleLock?() }
            .disabled(actions.toggleLock == nil)
        Divider()
        Button("Send by Mail…") { actions.sendByMail?() }
            .disabled(actions.sendByMail == nil)
        Button("Save as PDF…") { actions.savePDF?() }
            .disabled(actions.savePDF == nil)
        Divider()
        Button("Delete Note", action: actions.delete)
    }
}

/// What the note detail is asked to show: a popover of its properties row.
enum NoteDetailRequest: Hashable {
    /// The project picker (plan 012).
    case project
    case tags
    /// The people picker (plan 029).
    case people
    /// The picker of linked tasks.
    case links
}

/// Moving between the list and a note shown in its place (narrow window only).
struct NoteNavigation {
    /// Opens the selected note in place of the list; `nil` when there is nothing to open.
    let open: (() -> Void)?
    /// Goes back: to where a link was followed from, otherwise to the list; `nil` when
    /// there is nowhere to go back to.
    let back: (() -> Void)?
}

/// The table of contents of the note on screen (plan 019): its headings and going to one.
struct NoteHeadingsTarget {
    let editor: MarkdownEditorHandle
}

extension FocusedValues {
    /// Creates a note and opens it for typing, from anywhere in the main window.
    @Entry var newNote: NewTaskAction?
    /// The note on screen has headings (plan 019).
    @Entry var noteHeadings: NoteHeadingsTarget?
    @Entry var selectedNote: SelectedNoteActions?
    /// Several notes selected together (plan 024); `selectedNote` is then `nil`.
    @Entry var selectedNotes: SelectedNotesActions?
    @Entry var noteNavigation: NoteNavigation?
}

/// The Note menu (plan 005). Its shortcuts are the Task menu's: whichever is selected,
/// a task or a note, has its items enabled.
struct NoteCommands: Commands {
    let navigator: AppNavigator
    @FocusedValue(\.newNote) private var newNote
    @FocusedValue(\.noteHeadings) private var headings
    @FocusedValue(\.selectedNote) private var selectedNote
    @FocusedValue(\.selectedNotes) private var selectedNotes
    @FocusedValue(\.noteNavigation) private var navigation
    @FocusedValue(\.sidebarDeletion) private var sidebarDeletion
    @FocusedValue(\.peopleDeletion) private var peopleDeletion

    var body: some Commands {
        CommandMenu(Text("Note")) {
            Button("New Note") { newNote?() }
                .keyboardShortcut("n", modifiers: [.command, .option])
                .disabled(newNote == nil)
            Divider()
            // ⇧⌘M as in the Task menu: whichever is selected (D-059).
            // With several notes selected: Project…, the lock and Delete act on all of them (plan 024).
            Button("Project…") { selectedNote?.editProject() ?? selectedNotes?.editProject() }
                .keyboardShortcut("m", modifiers: [.command, .shift])
                .disabled(selectedNote == nil && selectedNotes == nil)
            Button("Tags…") { selectedNote?.editTags() }
                .keyboardShortcut("t", modifiers: [.command, .shift])
                .disabled(selectedNote == nil)
            // ⇧⌘A as in the Task menu; not for several notes, like Tags… (P15).
            Button("People…") { selectedNote?.editPeople() }
                .keyboardShortcut("a", modifiers: [.command, .shift])
                .disabled(selectedNote == nil)
            Button("Link…") { selectedNote?.editLinks() }
                .keyboardShortcut("l", modifiers: [.command, .shift])
                .disabled(selectedNote == nil)
            // The palette with this note's headings (plan 019).
            Button("Headings…") { if let headings { navigator.palette.presentHeadings(of: headings.editor) } }
                .keyboardShortcut("o", modifiers: [.command, .shift])
                .disabled(headings == nil)
            Button("Show in Graph") { selectedNote?.showInGraph?() }
                .disabled(selectedNote?.showInGraph == nil)
            // No shortcut, so the title may follow the note (D-056 applies to keys that are not letters).
            Button(selectedNote?.lockTitle ?? selectedNotes?.lockTitle ?? "Lock Note") {
                (selectedNote?.toggleLock ?? selectedNotes?.toggleLock)?()
            }
            .disabled(selectedNote?.toggleLock == nil && selectedNotes?.toggleLock == nil)
            Divider()
            // The Task menu's shortcuts (D-059): only the selected item's are enabled (plan 017).
            Button("Send by Mail…") { selectedNote?.sendByMail?() }
                .keyboardShortcut("i", modifiers: [.command, .shift])
                .disabled(selectedNote?.sendByMail == nil)
            Button("Save as PDF…") { selectedNote?.savePDF?() }
                .keyboardShortcut("e", modifiers: [.command, .shift])
                .disabled(selectedNote?.savePDF == nil)
            Divider()
            Button("Open Note") { navigation?.open?() }
                .keyboardShortcut(.downArrow, modifiers: .command)
                .disabled(navigation?.open == nil)
            // One fixed title, also when it returns to where a link was followed from (T10):
            // an item that is retitled or made later loses this shortcut on keyboard layouts
            // where "[" is another key — it is remapped for the layout only at launch.
            Button("Back to List") { navigation?.back?() }
                .keyboardShortcut("[", modifiers: .command)
                .disabled(navigation?.back == nil)
            Divider()
            // With the sidebar focused, ⌘⌫ belongs to the sidebar (Task menu, A3); in the people
            // popup, to the popup (plan 029).
            Button("Delete Note") { selectedNote?.delete() ?? selectedNotes?.delete() }
                .keyboardShortcut(.delete, modifiers: .command)
                .disabled((selectedNote == nil && selectedNotes == nil) || sidebarDeletion != nil || peopleDeletion != nil)
        }
    }
}
