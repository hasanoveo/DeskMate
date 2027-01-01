import AppKit
import Core
import os

/// Opens the app's own addresses (plan 032, V19): what a click in a widget shows — a task, a note,
/// a list, or a list's new-task row. A link only shows; it never changes data, except the Notes
/// widget's "+", which makes an empty note as ⌥⌘N does (plan 033, N8). An unknown address, or a
/// task, note, project or tag that no longer exists, only brings the app forward.
@MainActor
final class LinkResponder {
    static let shared = LinkResponder()

    private var store: TaskStore?
    private var navigator: AppNavigator?
    private var noteLock: NoteLock?

    private static let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "DeskMate", category: "links")

    /// Called from the app's initializer, before launching finishes.
    func configure(store: TaskStore?, navigator: AppNavigator, noteLock: NoteLock) {
        self.store = store
        self.navigator = navigator
        self.noteLock = noteLock
    }

    func open(_ urls: [URL]) {
        for url in urls { open(url) }
    }

    private func open(_ url: URL) {
        let link = WidgetLink(url: url)
        Self.logger.notice("Opening a link: \(link.map(Self.kind) ?? "unknown", privacy: .public)")
        if let link, let navigator, let library = store?.libraryNow() {
            switch link {
            case let .task(id) where library.task(id: id) != nil:
                navigator.go(to: .task(id))
            case let .note(id):
                guard let note = library.note(id: id) else { break }
                navigator.go(to: .note(id))
                // The text was asked for: the check comes at once instead of after one more click.
                if note.isLocked, let noteLock { Task { await noteLock.open() } }
            case let .list(source) where Self.exists(source, in: library):
                navigator.go(to: .item(source.sidebarItem))
            case let .newTask(source) where Self.exists(source, in: library):
                navigator.go(to: .item(source.sidebarItem), startingNewTask: true)
            case let .notes(source) where Self.exists(source, in: library):
                navigator.go(to: .item(source.sidebarItem))
            case let .newNote(source) where Self.exists(source, in: library):
                // In a project's list the note joins the project and opens there; otherwise in Notes.
                guard let note = store?.createNote(projectID: source.newNoteProjectID) else { break }
                let item: SidebarItem = source.newNoteProjectID.map { .project($0) } ?? .section(.notes)
                navigator.go(to: .place(.init(item: item, selection: .note(note.id))), focusingEditor: true)
            default:
                break
            }
        }
        NSApp.activate()
        navigator?.openMainWindow?()
    }

    private static func exists(_ source: WidgetTaskSource, in library: TaskLibrary) -> Bool {
        switch source {
        case .today, .upcoming: true
        case let .project(id): library.project(id: id) != nil
        case let .tag(id): library.tag(id: id) != nil
        }
    }

    private static func exists(_ source: WidgetNoteSource, in library: TaskLibrary) -> Bool {
        switch source {
        case .all: true
        case let .project(id): library.project(id: id) != nil
        case let .tag(id): library.tag(id: id) != nil
        }
    }

    private static func kind(_ link: WidgetLink) -> String {
        switch link {
        case .task: "task"
        case .note: "note"
        case .list: "list"
        case .newTask: "new task"
        case .notes: "notes"
        case .newNote: "new note"
        }
    }
}
