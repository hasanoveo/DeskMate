import Core
import Foundation

/// How each section is shown: title, sidebar symbol and empty-state line.
extension AppSection {
    /// Section title, resolved in the app's launch language (menus).
    var titleResource: LocalizedStringResource {
        switch self {
        case .today: "Today"
        case .upcoming: "Upcoming"
        case .all: "All"
        case .completed: "Completed"
        case .notes: "Notes"
        case .graph: "Graph"
        }
    }

    /// Section title in the given language (window content and title).
    func title(in locale: Locale) -> String {
        var resource = titleResource
        resource.locale = locale
        return String(localized: resource)
    }

    var systemImage: String {
        switch self {
        case .today: "sun.max"
        case .upcoming: "calendar"
        case .all: "tray"
        case .completed: "checkmark.circle"
        case .notes: "note.text"
        case .graph: "point.3.connected.trianglepath.dotted"
        }
    }

    var emptyMessage: LocalizedStringResource {
        switch self {
        case .today: "No tasks for today"
        case .upcoming: "No upcoming tasks"
        case .all: "No tasks yet"
        case .completed: "No completed tasks"
        case .notes: "No notes yet"
        case .graph: "No links yet"
        }
    }

    /// Empty-state line in the given language.
    func emptyMessage(in locale: Locale) -> String {
        var resource = emptyMessage
        resource.locale = locale
        return String(localized: resource)
    }
}
