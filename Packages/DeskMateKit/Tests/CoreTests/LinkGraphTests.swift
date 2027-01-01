import Foundation
import Testing
@testable import Core

/// The graph of links and its layout (plan 023, B2–B3).
@Suite struct LinkGraphTests {
    static let now = Date(timeIntervalSince1970: 1_795_687_200)

    static func note(_ body: String, _ offset: Double, locked: Bool = false) -> Note {
        Note(body: body, createdAt: now.addingTimeInterval(offset), isLocked: locked)
    }

    // MARK: - The graph

    @Test func linkedNotesAndTasksAreNodesAndTheRestIsLeftOut() {
        let hub = Self.note("Hub", 0), leaf = Self.note("Leaf\nmore text", 1), alone = Self.note("Alone", 2)
        let secret = Self.note("Secret", 3, locked: true)
        let open = TaskItem(title: "Open task", createdAt: Self.now)
        let done = TaskItem(title: "Done task", completedAt: Self.now, createdAt: Self.now.addingTimeInterval(1))
        let loose = TaskItem(title: "Loose task", createdAt: Self.now.addingTimeInterval(2))
        let library = TaskLibrary(
            tasks: [open, done, loose],
            notes: [hub, leaf, alone, secret],
            noteIDsByTask: [open.id: [hub.id], done.id: [hub.id, secret.id]],
            noteIDsByNote: TaskLibrary.noteLinks([(hub.id, leaf.id)])
        )
        let graph = LinkGraph(library: library)

        #expect(graph.nodes.map(\.title) == ["Hub", "Leaf", "Secret", "Open task", "Done task"])
        #expect(graph.nodes.map(\.degree) == [3, 1, 1, 1, 2])
        #expect(graph.nodes.map(\.kind) == [
            .note(isLocked: false), .note(isLocked: false), .note(isLocked: true),
            .task(isCompleted: false), .task(isCompleted: true),
        ])
        #expect(graph.edges.map { [$0.first, $0.second] } == [[0, 1], [0, 3], [0, 4], [2, 4]])
        #expect(graph.neighbors == [[1, 3, 4], [0], [4], [0], [0, 2]])
        #expect(graph.index(of: .note(alone.id)) == nil)
        #expect(graph.index(of: .task(loose.id)) == nil)
        #expect(graph.index(of: .task(done.id)) == 4)
    }

    @Test func aLibraryWithoutLinksGivesAnEmptyGraph() {
        let library = TaskLibrary(tasks: [TaskItem(title: "Task", createdAt: Self.now)], notes: [Self.note("Note", 0)])
        #expect(LinkGraph(library: library).isEmpty)
        #expect(LinkGraph.empty.edges.isEmpty)
    }

    @Test func linksToItemsThatAreGoneAreLeftOut() {
        let kept = Self.note("Kept", 0), other = Self.note("Other", 1)
        let library = TaskLibrary(
            notes: [kept, other],
            noteIDsByTask: [UUID(): [kept.id]],
            noteIDsByNote: TaskLibrary.noteLinks([(kept.id, UUID()), (kept.id, other.id)])
        )
        let graph = LinkGraph(library: library)
        #expect(graph.nodes.map(\.title) == ["Kept", "Other"])
        #expect(graph.nodes.map(\.degree) == [1, 1])
        #expect(graph.edges.count == 1)
    }

    @Test func theSameLibraryGivesTheSameGraph() {
        let notes = (0..<12).map { Self.note("Note \($0)", Double($0)) }
        let pairs = (1..<12).map { (notes[0].id, notes[$0].id) } + [(notes[3].id, notes[7].id)]
        let library = TaskLibrary(notes: notes, noteIDsByNote: TaskLibrary.noteLinks(pairs))
        #expect(LinkGraph(library: library) == LinkGraph(library: library))
        #expect(LinkGraph(library: library).edges.count == 12)
    }

    // MARK: - The layout

    /// A chain 0–1–2–3 and two nodes linked only to each other.
    static let chain = [(0, 1), (1, 2), (2, 3), (4, 5)].map { LinkGraph.Edge(first: $0.0, second: $0.1) }

    static func settled(_ layout: GraphLayout, limit: Int = 2_000) -> GraphLayout {
        var layout = layout
        var steps = 0
        while !layout.isSettled, steps < limit {
            layout.step()
            steps += 1
        }
        return layout
    }

    @Test func theSimulationComesToRestAndThenStandsStill() {
        var layout = GraphLayout(nodeCount: 6, edges: Self.chain)
        var steps = 0
        while !layout.isSettled {
            layout.step()
            steps += 1
            #expect(steps < 400, "still moving after \(steps) steps")
            if steps >= 400 { break }
        }
        let rest = layout.positions
        layout.step()
        layout.step()
        #expect(layout.positions == rest)
        #expect(layout.positions.allSatisfy { $0.x.isFinite && $0.y.isFinite })
    }

    @Test func theSameGraphAlwaysGetsTheSamePicture() {
        var first = GraphLayout(nodeCount: 6, edges: Self.chain)
        var second = GraphLayout(nodeCount: 6, edges: Self.chain)
        first.prepare()
        second.prepare()
        #expect(first.positions == second.positions)
        #expect(Self.settled(first).positions == Self.settled(second).positions)
    }

    @Test func linkedNodesEndUpCloserThanUnlinkedOnes() {
        var layout = GraphLayout(nodeCount: 6, edges: Self.chain)
        layout.prepare(leaving: 0)
        let points = layout.positions
        let linked = [points[0].distance(to: points[1]), points[1].distance(to: points[2]), points[4].distance(to: points[5])]
        let unlinked = [points[0].distance(to: points[4]), points[3].distance(to: points[5]), points[0].distance(to: points[3])]
        #expect(linked.max()! < unlinked.min()!, "linked \(linked.map { Int($0) }), unlinked \(unlinked.map { Int($0) })")
        // Nobody sits on top of anybody.
        for first in 0..<6 {
            for second in (first + 1)..<6 {
                #expect(points[first].distance(to: points[second]) > 20)
            }
        }
    }

    @Test func preparingWithoutEnergyLeavesItAtRest() {
        var still = GraphLayout(nodeCount: 6, edges: Self.chain)
        still.prepare(leaving: 0)
        #expect(still.isSettled)
        var moving = GraphLayout(nodeCount: 6, edges: Self.chain)
        moving.prepare()
        #expect(!moving.isSettled)
        // What is left to see is short: about a second and a half at 60 frames a second.
        var steps = 0
        while !moving.isSettled {
            moving.step()
            steps += 1
        }
        #expect(steps < 110)
    }

    @Test func noneOneAndUnlinkedNodesAreFine() {
        var empty = GraphLayout(nodeCount: 0, edges: [])
        empty.prepare()
        empty.step()
        #expect(empty.positions.isEmpty && empty.isSettled && empty.bounds == nil)

        var one = GraphLayout(nodeCount: 1, edges: [])
        one.prepare()
        #expect(one.isSettled)
        #expect(one.positions.allSatisfy { $0.x.isFinite && $0.y.isFinite })

        // Two nodes on the same spot are pushed apart, not divided by zero.
        var same = GraphLayout(nodeCount: 2, edges: [], known: [0: .zero, 1: .zero])
        same = Self.settled(same)
        #expect(same.positions[0] != same.positions[1])
        #expect(same.positions.allSatisfy { $0.x.isFinite && $0.y.isFinite })
        // An edge that points outside the nodes is left out.
        #expect(GraphLayout(nodeCount: 2, edges: [.init(first: 0, second: 5)]).edges.isEmpty)
    }

    @Test func aPinnedNodeStaysWhereItIsHeldAndTheRestFollows() {
        var layout = GraphLayout(nodeCount: 6, edges: Self.chain)
        layout.prepare(leaving: 0)
        let before = layout.positions
        let held = GraphPoint(x: before[0].x + 300, y: before[0].y)
        layout.pin(0, at: held)
        layout.warm()
        #expect(!layout.isSettled)
        layout = Self.settled(layout)
        #expect(layout.positions[0] == held)
        // Its neighbour came after it; the pair that is not linked to it hardly moved.
        #expect(layout.positions[1].x > before[1].x + 50)
        #expect(layout.positions[4].distance(to: before[4]) < 60)
        // Let go: it is free again.
        layout.pin(0, at: nil)
        layout.warm()
        layout = Self.settled(layout)
        #expect(layout.positions[0] != held)
    }

    @Test func aNewNodeAppearsNextToItsNeighbourAndTheOthersKeepTheirPlaces() {
        var old = GraphLayout(nodeCount: 6, edges: Self.chain)
        old.prepare(leaving: 0)
        let known = Dictionary(uniqueKeysWithValues: old.positions.enumerated().map { ($0, $1) })
        let grown = GraphLayout(
            nodeCount: 7,
            edges: Self.chain + [.init(first: 3, second: 6)],
            known: known,
            near: [6: 3]
        )
        #expect(Array(grown.positions.prefix(6)) == old.positions)
        #expect(grown.positions[6].distance(to: old.positions[3]) < 30)
    }

    @Test func fiveHundredNodesCostWhatTheirNumberSays() {
        // The cost of a step grows with the square of the nodes; a step that grew faster than
        // that would not stay smooth. Compared with a smaller graph on the same machine, so the
        // machine's own speed does not matter.
        func stepTime(nodes: Int) -> Double {
            let edges = (1..<nodes).map { LinkGraph.Edge(first: ($0 - 1) / 2, second: $0) }
            var layout = GraphLayout(nodeCount: nodes, edges: edges)
            layout.step()
            let clock = ContinuousClock()
            let rounds = 12
            var best = Double.infinity
            for _ in 0..<3 {
                let elapsed = clock.measure { for _ in 0..<rounds { layout.warm(to: 1); layout.step() } }
                best = min(best, Double(elapsed.components.attoseconds) / 1e18 + Double(elapsed.components.seconds))
            }
            return best / Double(rounds)
        }
        let small = stepTime(nodes: 125)
        let large = stepTime(nodes: 500)
        #expect(large < small * 16 * 3, "500 nodes: \(large * 1000) ms a step; 125 nodes: \(small * 1000) ms")
    }
}
