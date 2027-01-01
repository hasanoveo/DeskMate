import Core
import Foundation

/// How a sidebar item is shown in the window: title and empty-state line.
extension SidebarItem {
    /// Window title: the section's title, or the project's or tag's name.
    func title(in locale: Locale, library: TaskLibrary) -> String {
        switch self {
        case let .section(section): section.title(in: locale)
        case let .project(id): library.project(id: id)?.name ?? ""
        case let .tag(id): library.tag(id: id)?.name ?? ""
        }
    }

    /// The line shown when the item's list is empty.
    func emptyMessage(in locale: Locale) -> String {
        var resource: LocalizedStringResource = switch self {
        case let .section(section): section.emptyMessage
        case .project: "No open tasks in this project"
        case .tag: "No open tasks with this tag"
        }
        resource.locale = locale
        return String(localized: resource)
    }
}
