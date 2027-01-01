import Foundation

/// The layers the graph can show on top of its links (plan 029, P6): people, tags and projects,
/// each turned on by itself. Every person, tag or project of a layer that is on is a centre node,
/// tied to its notes and open tasks. None is on at first: the graph is the links alone.
public struct GraphLayers: OptionSet, Hashable, Sendable {
    public let rawValue: Int

    public init(rawValue: Int) {
        self.rawValue = rawValue
    }

    public static let people = GraphLayers(rawValue: 1 << 0)
    public static let tags = GraphLayers(rawValue: 1 << 1)
    public static let projects = GraphLayers(rawValue: 1 << 2)
    /// Every layer.
    public static let all: GraphLayers = [.people, .tags, .projects]
}

/// A person, tag or project drawn as a node of the graph when its layer is on.
public enum GraphCenter: Hashable, Sendable {
    case person(UUID)
    case tag(UUID)
    case project(UUID)
}

/// What a node of the graph stands for: a note or task, or a centre.
public enum GraphNodeID: Hashable, Sendable {
    case item(ItemRef)
    case center(GraphCenter)
}
