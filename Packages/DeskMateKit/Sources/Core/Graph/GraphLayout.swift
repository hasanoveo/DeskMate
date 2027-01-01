import Foundation

/// A point of the graph's plane, in points; the centre of the graph is the origin.
public struct GraphPoint: Hashable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    public static let zero = GraphPoint(x: 0, y: 0)

    public func distance(to other: GraphPoint) -> Double {
        ((x - other.x) * (x - other.x) + (y - other.y) * (y - other.y)).squareRoot()
    }
}

/// Places the nodes of a graph by a small physical simulation (plan 023, B3): nodes push each
/// other apart, links pull their ends together like springs, and everything is drawn gently
/// towards the centre. The simulation cools down as it runs — its `energy` only falls — so it
/// always comes to rest, and then nothing moves until it is warmed up again.
///
/// Nothing in it is random: the same nodes and links always give the same picture.
public struct GraphLayout: Sendable {
    public struct Settings: Hashable, Sendable {
        /// The length a link's spring rests at.
        public var linkLength = 90.0
        /// How hard a link pulls its ends towards that length.
        public var linkStrength = 0.08
        /// How hard two nodes push each other apart.
        public var repulsion = 5000.0
        /// How hard every node is pulled to the centre; keeps separate groups in view.
        public var gravity = 0.004
        /// How much of its speed a node keeps from one step to the next.
        public var friction = 0.82
        /// How fast the simulation cools: the part of its energy lost at each step.
        public var cooling = 0.045
        /// Below this energy the simulation is at rest.
        public var restEnergy = 0.004
        /// The most a node moves in one step.
        public var maxStep = 28.0

        public init() {}
    }

    public let nodeCount: Int
    public let edges: [LinkGraph.Edge]
    public var settings: Settings
    public private(set) var positions: [GraphPoint]
    private var velocities: [GraphPoint]
    /// Nodes held where they are (the one being dragged), by index.
    private var pinned: [Int: GraphPoint] = [:]
    /// 1 when just started, falling towards 0; the forces are scaled by it.
    public private(set) var energy: Double

    /// A layout for `nodeCount` nodes and their links. Nodes start spread out as trees around
    /// their most linked node (`startingPositions`); `known` gives the nodes that already have a
    /// place (after the data changed) and `near` those that should appear next to another node;
    /// `energy` is how lively it starts (1 for a new graph, less when most nodes keep their place).
    public init(
        nodeCount: Int,
        edges: [LinkGraph.Edge],
        known: [Int: GraphPoint] = [:],
        near: [Int: Int] = [:],
        energy: Double = 1,
        settings: Settings = Settings()
    ) {
        self.nodeCount = nodeCount
        self.edges = edges.filter { $0.first != $0.second && $0.first >= 0 && $0.second < nodeCount }
        self.settings = settings
        var positions = Self.startingPositions(nodeCount: nodeCount, edges: self.edges, linkLength: settings.linkLength)
        for (index, point) in known where positions.indices.contains(index) { positions[index] = point }
        for (index, other) in near where positions.indices.contains(index) && known[index] == nil {
            guard let anchor = known[other] else { continue }
            // A small step away from the neighbour, in a direction of the node's own.
            let angle = Double(index) * 2.399_963
            positions[index] = GraphPoint(x: anchor.x + cos(angle) * 24, y: anchor.y + sin(angle) * 24)
        }
        self.positions = positions
        velocities = [GraphPoint](repeating: .zero, count: nodeCount)
        self.energy = nodeCount > 1 ? min(max(energy, 0), 1) : 0
    }

    public init(graph: LinkGraph, settings: Settings = Settings()) {
        self.init(nodeCount: graph.nodes.count, edges: graph.edges, settings: settings)
    }

    /// Where the nodes start. Each group of linked nodes is laid out as a tree around its most
    /// linked node — children on a ring around their parent, each with a share of the circle as
    /// large as its own branch — so links do not start crossed: the simulation cannot always
    /// untangle a crossing. The groups themselves start on a spiral around the centre.
    static func startingPositions(nodeCount: Int, edges: [LinkGraph.Edge], linkLength: Double) -> [GraphPoint] {
        var adjacency = [[Int]](repeating: [], count: nodeCount)
        for edge in edges {
            adjacency[edge.first].append(edge.second)
            adjacency[edge.second].append(edge.first)
        }
        var positions = [GraphPoint](repeating: .zero, count: nodeCount)
        var visited = [Bool](repeating: false, count: nodeCount)
        // The most linked nodes become roots first; the order is the same every time.
        let roots = (0..<nodeCount).sorted { (adjacency[$1].count, $0) < (adjacency[$0].count, $1) }
        var groups: [(nodes: [Int], radius: Double)] = []

        for root in roots where !visited[root] {
            var order = [root]
            var children: [Int: [Int]] = [:]
            var depth = [root: 0]
            visited[root] = true
            var next = 0
            while next < order.count {
                let node = order[next]
                next += 1
                for other in adjacency[node].sorted() where !visited[other] {
                    visited[other] = true
                    children[node, default: []].append(other)
                    depth[other] = depth[node]! + 1
                    order.append(other)
                }
            }
            // A branch weighs as much as its leaves.
            var weight: [Int: Double] = [:]
            for node in order.reversed() {
                weight[node] = max(1, (children[node] ?? []).reduce(0) { $0 + weight[$1]! })
            }
            var sector: [Int: (from: Double, to: Double)] = [root: (0, 2 * .pi)]
            for node in order {
                let (from, to) = sector[node]!
                let radius = Double(depth[node]!) * linkLength
                let angle = (from + to) / 2
                positions[node] = GraphPoint(x: radius * cos(angle), y: radius * sin(angle))
                var start = from
                for child in children[node] ?? [] {
                    let span = (to - from) * weight[child]! / weight[node]!
                    sector[child] = (start, start + span)
                    start += span
                }
            }
            groups.append((order, Double(depth.values.max() ?? 0) * linkLength))
        }

        // The first group stays at the centre; the others start around it.
        let reach = (groups.map(\.radius).max() ?? 0) + linkLength
        for (index, group) in groups.enumerated() where index > 0 {
            let centre = spiral(index, spacing: reach * 1.1)
            for node in group.nodes {
                positions[node].x += centre.x
                positions[node].y += centre.y
            }
        }
        return positions
    }

    /// The place of item `index` on a sunflower spiral: even, and the same every time.
    private static func spiral(_ index: Int, spacing: Double) -> GraphPoint {
        let radius = spacing * (Double(index) + 0.5).squareRoot()
        let angle = Double(index) * 2.399_963 // the golden angle
        return GraphPoint(x: radius * cos(angle), y: radius * sin(angle))
    }

    /// Whether the simulation has come to rest: nothing moves until `warm` is called.
    public var isSettled: Bool { energy < settings.restEnergy }

    /// Gives the simulation energy again (a node was moved, the data changed): at least `energy`.
    public mutating func warm(to energy: Double = 0.35) {
        guard nodeCount > 1 else { return }
        self.energy = max(self.energy, min(max(energy, 0), 1))
    }

    /// Holds a node at a point (it is being dragged), or lets it go with `nil`.
    public mutating func pin(_ index: Int, at point: GraphPoint?) {
        guard positions.indices.contains(index) else { return }
        pinned[index] = point
        if let point {
            positions[index] = point
            velocities[index] = .zero
        }
    }

    /// One step of the simulation. Does nothing once it is at rest.
    public mutating func step() {
        guard !isSettled, nodeCount > 1 else { return }
        var forces = [GraphPoint](repeating: .zero, count: nodeCount)

        // Every pair pushes apart; the push falls off with the distance.
        for first in 0..<nodeCount {
            for second in (first + 1)..<nodeCount {
                var dx = positions[first].x - positions[second].x
                var dy = positions[first].y - positions[second].y
                var squared = dx * dx + dy * dy
                if squared < 0.01 {
                    // On the same spot: push apart in a direction of the pair's own.
                    let angle = Double(first * 31 + second) * 2.399_963
                    dx = cos(angle) * 0.1
                    dy = sin(angle) * 0.1
                    squared = 0.01
                }
                let distance = squared.squareRoot()
                let push = settings.repulsion / max(squared, 36)
                let fx = dx / distance * push, fy = dy / distance * push
                forces[first].x += fx
                forces[first].y += fy
                forces[second].x -= fx
                forces[second].y -= fy
            }
        }
        // A link pulls its ends towards its length.
        for edge in edges {
            let dx = positions[edge.second].x - positions[edge.first].x
            let dy = positions[edge.second].y - positions[edge.first].y
            let distance = max((dx * dx + dy * dy).squareRoot(), 0.01)
            let pull = (distance - settings.linkLength) * settings.linkStrength
            let fx = dx / distance * pull, fy = dy / distance * pull
            forces[edge.first].x += fx
            forces[edge.first].y += fy
            forces[edge.second].x -= fx
            forces[edge.second].y -= fy
        }
        for index in 0..<nodeCount {
            if let point = pinned[index] {
                positions[index] = point
                velocities[index] = .zero
                continue
            }
            forces[index].x -= positions[index].x * settings.gravity
            forces[index].y -= positions[index].y * settings.gravity
            var vx = (velocities[index].x + forces[index].x * energy) * settings.friction
            var vy = (velocities[index].y + forces[index].y * energy) * settings.friction
            let speed = (vx * vx + vy * vy).squareRoot()
            if speed > settings.maxStep {
                vx *= settings.maxStep / speed
                vy *= settings.maxStep / speed
            }
            velocities[index] = GraphPoint(x: vx, y: vy)
            positions[index].x += vx
            positions[index].y += vy
        }
        energy *= 1 - settings.cooling
        if isSettled { velocities = [GraphPoint](repeating: .zero, count: nodeCount) }
    }

    /// Runs the simulation without showing it: `steps` steps at full energy, so the nodes find
    /// their places, then leaves `energy` for a short visible settling (0 — at rest at once, for
    /// Reduce Motion).
    public mutating func prepare(steps: Int = 240, leaving energy: Double = 0.3) {
        guard nodeCount > 1 else { return }
        let cooling = settings.cooling
        // Cool slowly while nobody watches: from 1 down to a little energy over the given steps.
        settings.cooling = 1 - pow(0.05, 1 / Double(max(steps, 1)))
        self.energy = 1
        for _ in 0..<steps { step() }
        settings.cooling = cooling
        velocities = [GraphPoint](repeating: .zero, count: nodeCount)
        self.energy = min(max(energy, 0), 1)
    }

    /// The smallest rectangle around all nodes: its two corners. `nil` without nodes.
    public var bounds: (min: GraphPoint, max: GraphPoint)? {
        guard let first = positions.first else { return nil }
        var low = first, high = first
        for point in positions.dropFirst() {
            low.x = min(low.x, point.x)
            low.y = min(low.y, point.y)
            high.x = max(high.x, point.x)
            high.y = max(high.y, point.y)
        }
        return (low, high)
    }
}
