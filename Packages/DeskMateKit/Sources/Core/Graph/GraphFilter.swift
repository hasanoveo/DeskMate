import Foundation

/// What the graph of links is narrowed to (plan 028): some projects, some tags, some people
/// (plan 029), or nothing — then all of the graph is shown.
///
/// An item passes when it is in any of the projects, has any of the tags and any of the people;
/// a side that names nothing lets everything through.
public struct GraphFilter: Hashable, Sendable {
    public var projects: Set<UUID>
    public var tags: Set<UUID>
    public var people: Set<UUID>

    public init(projects: Set<UUID> = [], tags: Set<UUID> = [], people: Set<UUID> = []) {
        self.projects = projects
        self.tags = tags
        self.people = people
    }

    /// No filter: every link is shown.
    public static let all = GraphFilter()

    /// Whether nothing is chosen.
    public var isEmpty: Bool { projects.isEmpty && tags.isEmpty && people.isEmpty }

    /// Whether an item in `projectID` with the tags `tagIDs` and the people `personIDs` passes.
    public func matches(projectID: UUID?, tagIDs: Set<UUID>, personIDs: Set<UUID> = []) -> Bool {
        if !projects.isEmpty {
            guard let projectID, projects.contains(projectID) else { return false }
        }
        if !people.isEmpty, people.isDisjoint(with: personIDs) { return false }
        return tags.isEmpty || !tags.isDisjoint(with: tagIDs)
    }

    /// Chooses the project, tag or person with this id, or lets go of it when it is chosen. Ids
    /// that are none of those in `library` change nothing.
    public mutating func toggle(_ id: UUID, in library: TaskLibrary) {
        if library.project(id: id) != nil {
            projects.formSymmetricDifference([id])
        } else if library.tag(id: id) != nil {
            tags.formSymmetricDifference([id])
        } else if library.person(id: id) != nil {
            people.formSymmetricDifference([id])
        }
    }

    /// The filter without the projects, tags and people that `library` no longer has.
    public func pruned(for library: TaskLibrary) -> GraphFilter {
        GraphFilter(
            projects: projects.intersection(library.projects.map(\.id)),
            tags: tags.intersection(library.tags.map(\.id)),
            people: people.intersection(library.people.map(\.id))
        )
    }

    /// The projects, tags and people worth offering: those with at least one item in the graph of
    /// `library` with `layers` on. Choosing any other would only give an empty graph.
    public static func choices(in library: TaskLibrary, layers: GraphLayers = []) -> GraphFilter {
        let shown = Set(LinkGraph(library: library, layers: layers).nodes.compactMap(\.ref))
        var choices = GraphFilter()
        for note in library.notes where shown.contains(.note(note.id)) {
            if let projectID = note.projectID { choices.projects.insert(projectID) }
            choices.tags.formUnion(library.tagIDsByNote[note.id] ?? [])
            choices.people.formUnion(library.personIDsByNote[note.id] ?? [])
        }
        for task in library.tasks where shown.contains(.task(task.id)) {
            if let projectID = task.projectID { choices.projects.insert(projectID) }
            choices.tags.formUnion(library.tagIDsByTask[task.id] ?? [])
            choices.people.formUnion(library.personIDsByTask[task.id] ?? [])
        }
        return choices.pruned(for: library)
    }
}
