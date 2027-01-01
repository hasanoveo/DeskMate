import AppIntents
import Core

/// A list the Tasks widget can show (V2): Today, Upcoming, a project or a tag. Offered in the
/// system's "Edit Widget" window, whose words are in the Mac's language (V9).
struct TaskListEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "List"
    static let defaultQuery = TaskListQuery()

    /// `WidgetTaskSource.identifier`: "today", "upcoming", "project/<id>", "tag/<id>".
    let id: String
    let name: String

    var source: WidgetTaskSource { WidgetTaskSource(identifier: id) ?? .today }

    var displayRepresentation: DisplayRepresentation {
        switch source {
        case .today: DisplayRepresentation(title: "Today", image: .init(systemName: "star"))
        case .upcoming: DisplayRepresentation(title: "Upcoming", image: .init(systemName: "calendar"))
        case .project: DisplayRepresentation(title: "\(name)", image: .init(systemName: "folder"))
        case .tag: DisplayRepresentation(title: "\(name)", image: .init(systemName: "tag"))
        }
    }

    static let today = TaskListEntity(id: WidgetTaskSource.today.identifier, name: "")
    static let upcoming = TaskListEntity(id: WidgetTaskSource.upcoming.identifier, name: "")

    /// Every list the snapshot knows, in the order the picker shows them.
    static func all(in snapshot: WidgetSnapshot?) -> (sections: [TaskListEntity], projects: [TaskListEntity], tags: [TaskListEntity]) {
        let projects = snapshot?.projects.map { TaskListEntity(id: WidgetTaskSource.project($0.id).identifier, name: $0.name) } ?? []
        let tags = snapshot?.tags.map { TaskListEntity(id: WidgetTaskSource.tag($0.id).identifier, name: $0.name) } ?? []
        return ([today, upcoming], projects, tags)
    }
}

struct TaskListQuery: EntityQuery {
    /// The chosen lists that still exist; a deleted project or tag is left out, and the widget
    /// then shows Today (V17).
    func entities(for identifiers: [TaskListEntity.ID]) async throws -> [TaskListEntity] {
        let lists = TaskListEntity.all(in: WidgetEnvironment.snapshot())
        let known = lists.sections + lists.projects + lists.tags
        return identifiers.compactMap { id in known.first { $0.id == id } }
    }

    /// Today and Upcoming, then the projects and the tags, each under its heading.
    func suggestedEntities() async throws -> IntentItemCollection<TaskListEntity> {
        let lists = TaskListEntity.all(in: WidgetEnvironment.snapshot())
        var sections = [IntentItemSection(items: lists.sections.map { IntentItem($0) })]
        if !lists.projects.isEmpty {
            sections.append(IntentItemSection("Projects", items: lists.projects.map { IntentItem($0) }))
        }
        if !lists.tags.isEmpty {
            sections.append(IntentItemSection("Tags", items: lists.tags.map { IntentItem($0) }))
        }
        return IntentItemCollection(sections: sections)
    }

    func defaultResult() async -> TaskListEntity? { .today }
}
