import AppKit
import Core
import Storage
import SwiftUI

/// Requests to show something in the main window, from the ⌘K palette and, later, from
/// notifications (T6). The main window carries a request out and marks it finished.
@MainActor
@Observable
final class AppNavigator {
    enum Target: Hashable {
        /// A section, project or tag.
        case item(SidebarItem)
        /// A task: selected in the current view when it lists the task, otherwise in All
        /// (Completed for a completed task); opened in place in a narrow window.
        case task(UUID)
        /// A note: selected in the current view when it lists the note, otherwise in Notes;
        /// opened in place in a narrow window (plan 005, T9).
        case note(UUID)
        /// Exactly this view and selection: where a followed link came from (T10).
        case place(Place)
    }

    /// A view of the main window and what is selected in it.
    struct Place: Hashable {
        let item: SidebarItem
        let selection: ItemRef?
    }

    struct Request: Hashable {
        let target: Target
        /// Whether the cursor goes into the note's text (a new note).
        var focusesEditor = false
        /// Whether the list opens its new-task row (a widget's "+", plan 032).
        var startsNewTask = false
        /// Tells two requests for the same target apart.
        let serial: Int
    }

    /// The request not carried out yet.
    private(set) var request: Request?
    /// Where the link that was followed last came from: Back (⌘[) returns there, once (T10).
    /// Any other move — the sidebar, the palette, a selection in the list — forgets it.
    private(set) var origin: Place?
    /// Where that link led; the origin holds only while the window still shows this.
    @ObservationIgnored private var originDestination: Place?
    /// The place a link is being followed from, until the window has arrived.
    @ObservationIgnored private var pendingOrigin: Place?
    /// What the window shows, as it last said.
    @ObservationIgnored private var currentPlace: Place?
    /// The ⌘K palette of the main window.
    let palette = PaletteModel()
    /// The agent panel on the right of the main window (plan 009).
    let agent = AgentPanelModel()
    /// The graph of links (plan 023): kept here so it stays as it was — zoom, place, selection —
    /// while another section is shown.
    let graph = GraphModel()
    /// Opens (or brings forward) the main window; kept by the main window when it first
    /// appears, so a notification can reopen it after it was closed.
    @ObservationIgnored var openMainWindow: (() -> Void)?

    @ObservationIgnored private var serial = 0

    func go(to target: Target, focusingEditor: Bool = false, startingNewTask: Bool = false) {
        forgetOrigin()
        pendingOrigin = nil
        serial += 1
        request = Request(target: target, focusesEditor: focusingEditor, startsNewTask: startingNewTask, serial: serial)
    }

    /// Goes to a linked task or note and remembers where from (a click in "Links").
    func follow(_ ref: ItemRef, from place: Place) {
        switch ref {
        case let .task(id): go(to: .task(id))
        case let .note(id): go(to: .note(id))
        }
        pendingOrigin = place
    }

    /// Opens the graph of links with a note selected and in the middle ("Show in Graph").
    func showInGraph(_ ref: ItemRef) {
        graph.pendingFocus = ref
        go(to: .item(.section(.graph)))
    }

    /// Opens the graph of links narrowed to `filter` — one project or tag, from the sidebar
    /// (plan 028). The filter that was on is replaced.
    func showInGraph(only filter: GraphFilter) {
        graph.pendingFocus = nil
        graph.setFilter(filter)
        go(to: .item(.section(.graph)))
    }

    /// Opens the graph narrowed to one person, with the people layer on (plan 029, P22): from the
    /// people popup, which closes.
    func showInGraph(person id: UUID) {
        palette.dismiss()
        graph.setLayers(graph.layers.union(.people))
        showInGraph(only: GraphFilter(people: [id]))
    }

    /// Returns to where the last link was followed from; that place is then forgotten.
    func goBack() {
        guard let origin else { return }
        go(to: .place(origin))
    }

    /// Marks `request` as carried out, unless a newer one came meanwhile.
    func finish(_ request: Request) {
        guard self.request == request else { return }
        self.request = nil
        pendingOrigin = nil
    }

    /// The window shows what `request` asked for, at `place`. A followed link can now be
    /// gone back from.
    func arrived(_ request: Request, at place: Place) {
        guard self.request == request else { return }
        currentPlace = place
        if let pendingOrigin {
            origin = pendingOrigin
            originDestination = place
        }
        finish(request)
    }

    /// Opens a task or note from the people popup (plan 029, A5): like following a link, so
    /// Back (⌘[) returns to what the window showed.
    func open(_ ref: ItemRef) {
        if let currentPlace { return follow(ref, from: currentPlace) }
        switch ref {
        case let .task(id): go(to: .task(id))
        case let .note(id): go(to: .note(id))
        }
    }

    /// Opens a person, tag or project of the graph (plan 029): a person in the people popup, a
    /// tag or project in its own view — like following a link, so Back (⌘[) returns to the graph.
    func open(_ center: GraphCenter, from place: Place) {
        switch center {
        case let .person(id):
            palette.presentPeople(person: id)
        case let .tag(id):
            go(to: .place(Place(item: .tag(id), selection: nil)))
            pendingOrigin = place
        case let .project(id):
            go(to: .place(Place(item: .project(id), selection: nil)))
            pendingOrigin = place
        }
    }

    /// The window shows another view or selection. Unless that is where the followed link
    /// led, there is nothing to go back to any more.
    func placeChanged(to place: Place) {
        currentPlace = place
        guard request == nil, origin != nil, place != originDestination else { return }
        forgetOrigin()
    }

    private func forgetOrigin() {
        if origin != nil { origin = nil }
        originDestination = nil
    }
}

/// The ⌘K palette's state: whether it shows, what is typed, which row is highlighted and
/// what the index found.
@MainActor
@Observable
final class PaletteModel {
    private(set) var isPresented = false
    var text = "" {
        didSet {
            guard text != oldValue else { return }
            highlighted = 0
            if headings == nil, people == nil { search() }
        }
    }
    /// The palette is the people popup instead of searching (plan 029, A4–A5).
    private(set) var people: PeopleMode?

    /// Where the people popup is: the list, or one person.
    struct PeopleMode: Equatable {
        /// The person shown; `nil` for the list.
        var person: UUID?
        /// It opened right on this person (⌘K's People group): Escape closes it.
        var openedOnPerson = false
        /// What was typed in the list, given back on returning from a person.
        var listText = ""
    }
    /// The palette shows the headings of the note on screen instead of searching (plan 019).
    private(set) var headings: Headings?

    /// A note's headings, as they were when the palette opened, and its editor to go to one.
    struct Headings {
        let all: [MarkdownHeading]
        let editor: MarkdownEditorHandle
        /// The heading the note was being read under when the palette opened.
        let current: Int?
    }
    /// Index of the highlighted row among all rows, top to bottom.
    var highlighted = 0
    /// The index's hits for `hitsText`.
    private(set) var hits: [SearchHit] = []
    /// The text the current hits were found for; "No results" waits until it matches `text`.
    private(set) var hitsText = ""

    /// Set by the main window once the database is open.
    @ObservationIgnored var searchRepository: SearchRepository?
    @ObservationIgnored private var searchTask: Task<Void, Never>?
    /// Where keyboard focus was before the palette opened; it goes back there on close.
    @ObservationIgnored private weak var previousWindow: NSWindow?
    @ObservationIgnored private weak var previousResponder: NSResponder?

    func toggle() {
        isPresented ? dismiss() : present()
    }

    func present() {
        guard !isPresented else { return }
        previousWindow = NSApp.keyWindow
        previousResponder = NSApp.keyWindow?.firstResponder
        headings = nil
        people = nil
        text = ""
        hits = []
        hitsText = ""
        highlighted = 0
        isPresented = true
    }

    /// Shows the people popup (plan 029): the list, or right on `person`. From the palette
    /// itself it stays open, and the keyboard still goes back to where it was.
    func presentPeople(person: UUID? = nil) {
        if !isPresented {
            previousWindow = NSApp.keyWindow
            previousResponder = NSApp.keyWindow?.firstResponder
        }
        searchTask?.cancel()
        headings = nil
        people = PeopleMode(person: person, openedOnPerson: person != nil)
        text = ""
        hits = []
        hitsText = ""
        highlighted = 0
        isPresented = true
    }

    /// Goes from the list to one person.
    func openPerson(_ id: UUID) {
        guard var mode = people else { return }
        mode.listText = text
        mode.person = id
        people = mode
        highlighted = 0
    }

    /// Goes back from a person to the list, with what was typed there; when the popup opened
    /// right on the person, it closes.
    func leavePerson() {
        guard var mode = people else { return }
        guard !mode.openedOnPerson else { return dismiss() }
        mode.person = nil
        people = mode
        text = mode.listText
        highlighted = 0
    }

    /// Shows the headings of the note in `editor` (plan 019), the one being read highlighted.
    /// From the palette itself it stays open, and the keyboard still goes back to where it was.
    func presentHeadings(of editor: MarkdownEditorHandle) {
        let found = editor.headings()
        if !isPresented {
            previousWindow = NSApp.keyWindow
            previousResponder = NSApp.keyWindow?.firstResponder
        }
        searchTask?.cancel()
        people = nil
        headings = Headings(all: found.all, editor: editor, current: found.current)
        text = ""
        hits = []
        hitsText = ""
        highlighted = found.current ?? 0
        isPresented = true
    }

    /// Goes to a heading of the note shown in the palette: the palette closes; the cursor goes to
    /// the heading when the keyboard was in the note's text.
    func go(to heading: MarkdownHeading) {
        guard let headings else { return }
        let wasInText = headings.editor.isText(previousResponder)
        dismiss()
        headings.editor.go(to: heading, placingCursor: wasInText)
    }

    /// Closes the palette. Focus goes back where it was, unless what was run takes it
    /// itself (a new-task row, a popover).
    func dismiss(restoringFocus: Bool = true) {
        guard isPresented else { return }
        isPresented = false
        headings = nil
        people = nil
        searchTask?.cancel()
        guard restoringFocus, let window = previousWindow, let responder = previousResponder else { return }
        // Once the palette's field is gone; a responder no longer in the window is skipped.
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(50))
            if window.isVisible { window.makeFirstResponder(responder) }
        }
    }

    private func search() {
        searchTask?.cancel()
        let text = text
        guard let repository = searchRepository, let query = SearchQuery(text) else {
            hits = []
            hitsText = text
            return
        }
        searchTask = Task { [weak self] in
            let found = (try? await repository.search(
                query,
                taskLimit: PaletteResults.maxTasks,
                noteLimit: PaletteResults.maxNotes
            )) ?? []
            guard !Task.isCancelled, let self else { return }
            hits = found
            hitsText = text
        }
    }
}

extension EnvironmentValues {
    /// Navigation requests for the main window; `nil` in previews.
    @Entry var navigator: AppNavigator? = nil
}
