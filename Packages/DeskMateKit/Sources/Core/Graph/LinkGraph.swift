import Foundation

/// The links of a library as a graph (plan 023, B2): the notes that are linked to something and
/// the tasks linked to notes are its nodes, each link is an edge. Items without links are not in
/// it. The order of nodes and edges depends only on the library, so the same data always gives
/// the same graph.
///
/// With a filter (plan 028) the graph is the items that pass it and, so that none of their links
/// is cut off, the items they are linked to directly: those are marked `isOutside`. A link is in
/// the graph when at least one of its ends passes the filter.
///
/// With layers (plan 029, P6–P7) every person, tag or project of a layer that is on is a centre
/// node, tied by a membership edge to its items in the graph. A layer brings in all notes and open
/// tasks of its centres that pass the filter, linked or not; a completed task is tied to a centre
/// only when it is in the graph anyway. Items from outside the filter are not tied to centres, and
/// a centre without members is left out.
public struct LinkGraph: Hashable, Sendable {
    public struct Node: Identifiable, Hashable, Sendable {
        public enum Kind: Hashable, Sendable {
            case note(isLocked: Bool)
            case task(isCompleted: Bool)
            case person
            case tag
            case project
        }

        /// The note, task or centre the node stands for.
        public let id: GraphNodeID
        /// The item's title or the centre's name; empty for a note without text.
        public let title: String
        public let kind: Kind
        /// For an item, how many links it has — all of them, whatever the filter or the layers
        /// show; for a centre, how many members it has in the graph.
        public let degree: Int
        /// Whether the item does not pass the filter itself and is shown only as the neighbour of
        /// one that does.
        public let isOutside: Bool

        /// The note or task the node stands for; `nil` for a centre.
        public var ref: ItemRef? {
            if case let .item(ref) = id { ref } else { nil }
        }

        /// The person, tag or project the node stands for; `nil` for an item.
        public var center: GraphCenter? {
            if case let .center(center) = id { center } else { nil }
        }
    }

    /// An edge between two nodes, by their indices in `nodes`; `first` is the smaller one.
    public struct Edge: Hashable, Sendable {
        public enum Kind: Hashable, Sendable {
            /// A link between two items.
            case link
            /// An item's tie to a centre.
            case membership
        }

        public let first: Int
        public let second: Int
        public let kind: Kind

        public init(first: Int, second: Int, kind: Kind = .link) {
            self.first = first
            self.second = second
            self.kind = kind
        }
    }

    /// Notes first, then tasks, each in the library's own order (oldest first); then the centres:
    /// people, tags, projects, each in the library's order.
    public let nodes: [Node]
    public let edges: [Edge]
    /// The neighbours of each node, by index, in ascending order.
    public let neighbors: [[Int]]

    public static let empty = LinkGraph(library: .empty)

    /// The links of every note and task of a library that has any; links to items that are gone
    /// are left out.
    static func links(in library: TaskLibrary) -> (notes: [UUID: Set<ItemRef>], tasks: [UUID: Set<ItemRef>]) {
        var noteLinks: [UUID: Set<ItemRef>] = [:]
        var taskLinks: [UUID: Set<ItemRef>] = [:]
        let noteIDs = Set(library.notes.map(\.id))
        let taskIDs = Set(library.tasks.map(\.id))
        for (noteID, others) in library.noteIDsByNote where noteIDs.contains(noteID) {
            for other in others where other != noteID && noteIDs.contains(other) {
                noteLinks[noteID, default: []].insert(.note(other))
            }
        }
        for (taskID, notes) in library.noteIDsByTask where taskIDs.contains(taskID) {
            for noteID in notes where noteIDs.contains(noteID) {
                taskLinks[taskID, default: []].insert(.note(noteID))
                noteLinks[noteID, default: []].insert(.task(taskID))
            }
        }
        return (noteLinks, taskLinks)
    }

    public init(library: TaskLibrary, filter: GraphFilter = .all, layers: GraphLayers = []) {
        let (noteLinks, taskLinks) = Self.links(in: library)
        func links(of ref: ItemRef) -> Set<ItemRef> {
            switch ref {
            case let .note(id): noteLinks[id] ?? []
            case let .task(id): taskLinks[id] ?? []
            }
        }
        func centers(projectID: UUID?, tagIDs: Set<UUID>, personIDs: Set<UUID>) -> [GraphCenter] {
            var centers: [GraphCenter] = []
            if layers.contains(.people) { centers += personIDs.map(GraphCenter.person) }
            if layers.contains(.tags) { centers += tagIDs.map(GraphCenter.tag) }
            if layers.contains(.projects), let projectID { centers.append(.project(projectID)) }
            return centers
        }

        // The items that pass the filter — linked ones, and with layers the notes and open tasks
        // of a centre — and with a filter the direct neighbours of the linked ones.
        var passing: Set<ItemRef> = []
        var centersOf: [ItemRef: [GraphCenter]] = [:]
        for note in library.notes {
            let ref = ItemRef.note(note.id)
            let tagIDs = library.tagIDsByNote[note.id] ?? [], personIDs = library.personIDsByNote[note.id] ?? []
            guard filter.matches(projectID: note.projectID, tagIDs: tagIDs, personIDs: personIDs) else { continue }
            let own = centers(projectID: note.projectID, tagIDs: tagIDs, personIDs: personIDs)
            guard noteLinks[note.id]?.isEmpty == false || !own.isEmpty else { continue }
            passing.insert(ref)
            if !own.isEmpty { centersOf[ref] = own }
        }
        for task in library.tasks {
            let ref = ItemRef.task(task.id)
            let tagIDs = library.tagIDsByTask[task.id] ?? [], personIDs = library.personIDsByTask[task.id] ?? []
            guard filter.matches(projectID: task.projectID, tagIDs: tagIDs, personIDs: personIDs) else { continue }
            let isLinked = taskLinks[task.id]?.isEmpty == false
            // A completed task joins a centre only when it is in the graph anyway (P7).
            let own = task.isCompleted && !isLinked
                ? [] : centers(projectID: task.projectID, tagIDs: tagIDs, personIDs: personIDs)
            guard isLinked || !own.isEmpty else { continue }
            passing.insert(ref)
            if !own.isEmpty { centersOf[ref] = own }
        }
        var shown = passing
        if !filter.isEmpty {
            for ref in passing { shown.formUnion(links(of: ref)) }
        }

        var nodes: [Node] = []
        for note in library.notes where shown.contains(.note(note.id)) {
            let ref = ItemRef.note(note.id)
            nodes.append(Node(
                id: .item(ref), title: note.title, kind: .note(isLocked: note.isLocked),
                degree: links(of: ref).count, isOutside: !passing.contains(ref)
            ))
        }
        for task in library.tasks where shown.contains(.task(task.id)) {
            let ref = ItemRef.task(task.id)
            nodes.append(Node(
                id: .item(ref), title: task.title, kind: .task(isCompleted: task.isCompleted),
                degree: links(of: ref).count, isOutside: !passing.contains(ref)
            ))
        }
        let itemCount = nodes.count

        // The centres with members, in a fixed order.
        var members: [GraphCenter: Int] = [:]
        for own in centersOf.values {
            for center in own { members[center, default: 0] += 1 }
        }
        if !members.isEmpty {
            for person in library.people {
                if let count = members[.person(person.id)] {
                    nodes.append(Node(id: .center(.person(person.id)), title: person.name, kind: .person, degree: count, isOutside: false))
                }
            }
            for tag in library.tags {
                if let count = members[.tag(tag.id)] {
                    nodes.append(Node(id: .center(.tag(tag.id)), title: tag.name, kind: .tag, degree: count, isOutside: false))
                }
            }
            for project in library.projects {
                if let count = members[.project(project.id)] {
                    nodes.append(Node(id: .center(.project(project.id)), title: project.name, kind: .project, degree: count, isOutside: false))
                }
            }
        }
        let indices = Dictionary(uniqueKeysWithValues: nodes.enumerated().map { ($1.id, $0) })

        var edges: Set<Edge> = []
        var neighbors = [[Int]](repeating: [], count: nodes.count)
        for index in 0..<itemCount {
            let node = nodes[index]
            guard let ref = node.ref else { continue }
            for other in links(of: ref).compactMap({ indices[.item($0)] }) where other != index {
                // Two neighbours from outside the filter are not linked here: neither passes.
                guard !node.isOutside || !nodes[other].isOutside else { continue }
                neighbors[index].append(other)
                edges.insert(Edge(first: min(index, other), second: max(index, other)))
            }
            for center in centersOf[ref] ?? [] {
                guard let other = indices[.center(center)] else { continue }
                neighbors[index].append(other)
                neighbors[other].append(index)
                edges.insert(Edge(first: index, second: other, kind: .membership))
            }
        }
        for index in neighbors.indices { neighbors[index].sort() }
        self.nodes = nodes
        self.edges = edges.sorted { ($0.first, $0.second) < ($1.first, $1.second) }
        self.neighbors = neighbors
    }

    public var isEmpty: Bool { nodes.isEmpty }

    /// The index of the node of a note or task; `nil` when it is not in the graph.
    public func index(of ref: ItemRef) -> Int? {
        index(of: .item(ref))
    }

    /// The index of a node; `nil` when it is not in the graph.
    public func index(of id: GraphNodeID) -> Int? {
        nodes.firstIndex { $0.id == id }
    }
}
