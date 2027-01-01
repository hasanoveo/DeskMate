import Foundation

/// Where a click in a widget leads (plan 032, V5, V19): an address of the app's own scheme,
/// `deskmate://` by default. A link only shows something; it never changes data.
///
///     deskmate://task/<id>                 a task
///     deskmate://note/<id>                 a note
///     deskmate://list/today                a list: today, upcoming, project/<id>, tag/<id>
///     deskmate://new-task/today            the new-task row in a list
///     deskmate://notes/all                 a Notes widget's list: all, project/<id>, tag/<id> (plan 033)
///     deskmate://new-note/all              a new note, as ⌥⌘N makes it in that list (plan 033, N8)
public enum WidgetLink: Hashable, Sendable {
    case task(UUID)
    case note(UUID)
    case list(WidgetTaskSource)
    case newTask(WidgetTaskSource)
    case notes(WidgetNoteSource)
    case newNote(WidgetNoteSource)

    /// The link in `url`; `nil` for an address the widgets do not make. The scheme is not checked:
    /// the system only hands the app addresses of its own scheme.
    public init?(url: URL) {
        guard let host = url.host(), !host.isEmpty else { return nil }
        let parts = url.pathComponents.filter { $0 != "/" }
        switch (host, parts.count) {
        case ("task", 1):
            guard let id = UUID(uuidString: parts[0]) else { return nil }
            self = .task(id)
        case ("note", 1):
            guard let id = UUID(uuidString: parts[0]) else { return nil }
            self = .note(id)
        case ("list", _):
            guard let source = WidgetTaskSource(pathParts: parts) else { return nil }
            self = .list(source)
        case ("new-task", _):
            guard let source = WidgetTaskSource(pathParts: parts) else { return nil }
            self = .newTask(source)
        case ("notes", _):
            guard let source = WidgetNoteSource(pathParts: parts) else { return nil }
            self = .notes(source)
        case ("new-note", _):
            guard let source = WidgetNoteSource(pathParts: parts) else { return nil }
            self = .newNote(source)
        default:
            return nil
        }
    }

    /// The link as an address of `scheme`.
    public func url(scheme: String) -> URL {
        let path = switch self {
        case let .task(id): "task/\(id.uuidString)"
        case let .note(id): "note/\(id.uuidString)"
        case let .list(source): "list/\(source.pathParts.joined(separator: "/"))"
        case let .newTask(source): "new-task/\(source.pathParts.joined(separator: "/"))"
        case let .notes(source): "notes/\(source.identifier)"
        case let .newNote(source): "new-note/\(source.identifier)"
        }
        return URL(string: "\(scheme)://\(path)")!
    }
}

extension WidgetTaskSource {
    /// The list as the widget's setting stores it: "today", "upcoming", "project/<id>", "tag/<id>".
    public var identifier: String { pathParts.joined(separator: "/") }

    public init?(identifier: String) {
        self.init(pathParts: identifier.split(separator: "/").map(String.init))
    }

    init?(pathParts parts: [String]) {
        switch parts.count {
        case 1 where parts[0] == "today": self = .today
        case 1 where parts[0] == "upcoming": self = .upcoming
        case 2 where parts[0] == "project": guard let id = UUID(uuidString: parts[1]) else { return nil }
            self = .project(id)
        case 2 where parts[0] == "tag": guard let id = UUID(uuidString: parts[1]) else { return nil }
            self = .tag(id)
        default: return nil
        }
    }

    var pathParts: [String] {
        switch self {
        case .today: ["today"]
        case .upcoming: ["upcoming"]
        case let .project(id): ["project", id.uuidString]
        case let .tag(id): ["tag", id.uuidString]
        }
    }

    /// The sidebar item that shows this list in the app.
    public var sidebarItem: SidebarItem {
        switch self {
        case .today: .section(.today)
        case .upcoming: .section(.upcoming)
        case let .project(id): .project(id)
        case let .tag(id): .tag(id)
        }
    }
}

extension WidgetNoteSource {
    /// The list as the widget's setting stores it: "all", "project/<id>", "tag/<id>".
    public var identifier: String { pathParts.joined(separator: "/") }

    public init?(identifier: String) {
        self.init(pathParts: identifier.split(separator: "/").map(String.init))
    }

    init?(pathParts parts: [String]) {
        switch parts.count {
        case 1 where parts[0] == "all": self = .all
        case 2 where parts[0] == "project": guard let id = UUID(uuidString: parts[1]) else { return nil }
            self = .project(id)
        case 2 where parts[0] == "tag": guard let id = UUID(uuidString: parts[1]) else { return nil }
            self = .tag(id)
        default: return nil
        }
    }

    var pathParts: [String] {
        switch self {
        case .all: ["all"]
        case let .project(id): ["project", id.uuidString]
        case let .tag(id): ["tag", id.uuidString]
        }
    }

    /// The sidebar item that shows these notes in the app: Notes, or the project's or tag's view.
    public var sidebarItem: SidebarItem {
        switch self {
        case .all: .section(.notes)
        case let .project(id): .project(id)
        case let .tag(id): .tag(id)
        }
    }

    /// The project a new note from this list goes into (N8): only a project's list has one, as
    /// with ⌥⌘N in the app.
    public var newNoteProjectID: UUID? {
        if case let .project(id) = self { id } else { nil }
    }
}
