import Foundation

/// The widgets' words in the app's language (plan 032, V11): the language is a setting of the app,
/// not the Mac's, so the widget extension cannot rely on its own bundle's choice.
public struct WidgetStrings: Sendable {
    public let locale: Locale

    public init(locale: Locale) {
        self.locale = locale
    }

    /// The name of Today or Upcoming; a project or tag is named by its own name.
    public func listName(_ source: WidgetTaskSource) -> String? {
        switch source {
        case .today: text("widget.list.today")
        case .upcoming: text("widget.list.upcoming")
        case .project, .tag: nil
        }
    }

    /// The one line of an empty list.
    public func empty(_ source: WidgetTaskSource) -> String {
        switch source {
        case .today: text("widget.empty.today")
        case .upcoming: text("widget.empty.upcoming")
        case .project: text("widget.empty.project")
        case .tag: text("widget.empty.tag")
        }
    }

    /// "and 3 more".
    public func more(_ count: Int) -> String { text("widget.more \(count)") }
    public var newTask: String { text("widget.newTask") }
    public var openApp: String { text("widget.openApp") }
    public var complete: String { text("widget.complete") }
    public var completed: String { text("widget.completed") }
    public var highPriority: String { text("widget.highPriority") }
    /// The Note widget: a note without text, no notes at all, and the lock's spoken name.
    public var untitledNote: String { text("widget.note.untitled") }
    public var noNotes: String { text("widget.note.none") }
    public var locked: String { text("widget.note.locked") }

    /// The Notes widget (plan 033): the name of all notes; a project or tag is named by its own name.
    public func notesListName(_ source: WidgetNoteSource) -> String? {
        switch source {
        case .all: text("widget.notes.all")
        case .project, .tag: nil
        }
    }

    /// The one line of an empty Notes widget (N9).
    public func notesEmpty(_ source: WidgetNoteSource) -> String {
        switch source {
        case .all: noNotes
        case .project: text("widget.notes.empty.project")
        case .tag: text("widget.notes.empty.tag")
        }
    }

    public var newNote: String { text("widget.newNote") }

    private func text(_ key: String.LocalizationValue) -> String {
        var resource = LocalizedStringResource(key, bundle: .atURL(Bundle.module.bundleURL))
        resource.locale = locale
        return String(localized: resource)
    }
}
