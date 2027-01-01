import Foundation

/// What the sidebar has selected: a section, a project or a tag (T6).
public enum SidebarItem: Hashable, Sendable {
    case section(AppSection)
    case project(UUID)
    case tag(UUID)

    /// The task view shown for this item; `nil` for Notes.
    public var taskView: TaskView? {
        switch self {
        case let .section(section): section.taskView
        case let .project(id): .project(id)
        case let .tag(id): .tag(id)
        }
    }

    /// How the selection is stored between launches: a section's raw value
    /// (as before plan 003), `"project:<uuid>"` or `"tag:<uuid>"`.
    public var storageString: String {
        switch self {
        case let .section(section): section.rawValue
        case let .project(id): "project:" + id.uuidString
        case let .tag(id): "tag:" + id.uuidString
        }
    }

    /// Reads a stored selection; `nil` when it is not readable.
    public init?(storageString: String) {
        if let section = AppSection(rawValue: storageString) {
            self = .section(section)
            return
        }
        let parts = storageString.split(separator: ":", maxSplits: 1).map(String.init)
        guard parts.count == 2, let id = UUID(uuidString: parts[1]) else { return nil }
        switch parts[0] {
        case "project": self = .project(id)
        case "tag": self = .tag(id)
        default: return nil
        }
    }

    /// This item if it still exists in `library`; a deleted project or tag falls back
    /// to All (T6).
    public func resolved(in library: TaskLibrary) -> SidebarItem {
        switch self {
        case .section: self
        case let .project(id): library.projects.contains { $0.id == id } ? self : .section(.all)
        case let .tag(id): library.tags.contains { $0.id == id } ? self : .section(.all)
        }
    }
}
