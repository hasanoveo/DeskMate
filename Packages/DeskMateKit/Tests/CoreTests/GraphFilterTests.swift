import Foundation
import Testing
@testable import Core

/// The graph of links narrowed to projects and tags (plan 028).
@Suite struct GraphFilterTests {
    static let now = Date(timeIntervalSince1970: 1_795_687_200)

    /// A small library with made-up items:
    ///
    ///     Plan (home) ── Budget (home, #money) ── Receipt (#money)
    ///       │                                        │
    ///     Paint walls (task, home)                 Archive (no project, no tag)
    ///
    ///     Trip (travel, #money) ── Book tickets (task, travel)
    ///     Recipes (garden) ── Seeds (no project)
    ///
    /// "Loose" (home) has no links, and the project "empty" and the tag "unused" have no items.
    struct Fixture {
        let home = Project(name: "Home", createdAt: now)
        let travel = Project(name: "Travel", createdAt: now)
        let garden = Project(name: "Garden", createdAt: now)
        let empty = Project(name: "Empty", createdAt: now)
        let money = Tag(name: "money", createdAt: now)
        let unused = Tag(name: "unused", createdAt: now)

        let plan, budget, receipt, archive, trip, recipes, seeds, loose: Note
        let paint, tickets: TaskItem
        let library: TaskLibrary

        init() {
            func note(_ body: String, _ offset: Double, in project: Project? = nil) -> Note {
                Note(body: body, createdAt: now.addingTimeInterval(offset), projectID: project?.id)
            }
            plan = note("Plan", 0, in: home)
            budget = note("Budget", 1, in: home)
            receipt = note("Receipt", 2)
            archive = note("Archive", 3)
            trip = note("Trip", 4, in: travel)
            recipes = note("Recipes", 5, in: garden)
            seeds = note("Seeds", 6)
            loose = note("Loose", 7, in: home)
            paint = TaskItem(title: "Paint walls", projectID: home.id, createdAt: now)
            tickets = TaskItem(title: "Book tickets", projectID: travel.id, createdAt: now.addingTimeInterval(1))
            library = TaskLibrary(
                tasks: [paint, tickets],
                projects: [home, travel, garden, empty],
                tags: [money, unused],
                notes: [plan, budget, receipt, archive, trip, recipes, seeds, loose],
                tagIDsByNote: [budget.id: [money.id], receipt.id: [money.id], trip.id: [money.id]],
                noteIDsByTask: [paint.id: [plan.id], tickets.id: [trip.id]],
                noteIDsByNote: TaskLibrary.noteLinks([
                    (plan.id, budget.id), (budget.id, receipt.id), (receipt.id, archive.id), (recipes.id, seeds.id),
                ])
            )
        }

        func graph(projects: [Project] = [], tags: [Tag] = []) -> LinkGraph {
            LinkGraph(library: library, filter: GraphFilter(projects: Set(projects.map(\.id)), tags: Set(tags.map(\.id))))
        }
    }

    static func titles(_ graph: LinkGraph, outside: Bool) -> [String] {
        graph.nodes.filter { $0.isOutside == outside }.map(\.title)
    }

    static func links(_ graph: LinkGraph) -> Set<Set<String>> {
        Set(graph.edges.map { [graph.nodes[$0.first].title, graph.nodes[$0.second].title] })
    }

    // MARK: - The filtered graph

    @Test func withoutAFilterTheGraphIsTheWholeOne() {
        let fixture = Fixture()
        let graph = fixture.graph()
        #expect(graph == LinkGraph(library: fixture.library))
        #expect(graph.nodes.count == 9)
        #expect(graph.nodes.allSatisfy { !$0.isOutside })
        #expect(graph.edges.count == 6)
    }

    @Test func aProjectShowsItsItemsAndTheirDirectNeighboursFromOutside() {
        let fixture = Fixture()
        let home = fixture.graph(projects: [fixture.home])
        #expect(Self.titles(home, outside: false) == ["Plan", "Budget", "Paint walls"])
        // Receipt is linked to Budget; Archive is two links away and stays out.
        #expect(Self.titles(home, outside: true) == ["Receipt"])
        #expect(Self.links(home) == [["Plan", "Budget"], ["Budget", "Receipt"], ["Plan", "Paint walls"]])
        #expect(home.index(of: .note(fixture.loose.id)) == nil)
    }

    @Test func severalProjectsShowTheItemsOfAnyOfThem() {
        let fixture = Fixture()
        let graph = fixture.graph(projects: [fixture.home, fixture.travel])
        #expect(Self.titles(graph, outside: false) == ["Plan", "Budget", "Trip", "Paint walls", "Book tickets"])
        #expect(Self.titles(graph, outside: true) == ["Receipt"])
    }

    @Test func aTagShowsItsItemsAndALinkBetweenTwoOutsidersIsNotDrawn() {
        let fixture = Fixture()
        let graph = fixture.graph(tags: [fixture.money])
        #expect(Self.titles(graph, outside: false) == ["Budget", "Receipt", "Trip"])
        #expect(Self.titles(graph, outside: true) == ["Plan", "Archive", "Book tickets"])
        // Plan and Paint walls are linked, but Paint walls is not a neighbour of a tagged item.
        #expect(Self.links(graph) == [
            ["Plan", "Budget"], ["Budget", "Receipt"], ["Receipt", "Archive"], ["Trip", "Book tickets"],
        ])
        let plan = graph.index(of: .note(fixture.plan.id))!
        #expect(graph.neighbors[plan] == [graph.index(of: .note(fixture.budget.id))!])
    }

    @Test func twoOutsidersLinkedToEachOtherGetNoLine() {
        // Hub passes; Left and Right are its neighbours and are linked to each other as well.
        let project = Project(name: "Project", createdAt: Self.now)
        let hub = Note(body: "Hub", createdAt: Self.now, projectID: project.id)
        let left = Note(body: "Left", createdAt: Self.now.addingTimeInterval(1))
        let right = Note(body: "Right", createdAt: Self.now.addingTimeInterval(2))
        let library = TaskLibrary(
            projects: [project],
            notes: [hub, left, right],
            noteIDsByNote: TaskLibrary.noteLinks([(hub.id, left.id), (hub.id, right.id), (left.id, right.id)])
        )
        let graph = LinkGraph(library: library, filter: GraphFilter(projects: [project.id]))
        #expect(graph.nodes.map(\.isOutside) == [false, true, true])
        #expect(graph.edges.map { [$0.first, $0.second] } == [[0, 1], [0, 2]])
        #expect(graph.neighbors == [[1, 2], [0], [0]])
        // The size of a node follows all of its links, not only the ones shown.
        #expect(graph.nodes.map(\.degree) == [2, 2, 2])
    }

    @Test func aProjectAndATagTogetherNeedBoth() {
        let fixture = Fixture()
        let graph = fixture.graph(projects: [fixture.home], tags: [fixture.money])
        #expect(Self.titles(graph, outside: false) == ["Budget"])
        #expect(Self.titles(graph, outside: true) == ["Plan", "Receipt"])
        #expect(Self.links(graph) == [["Plan", "Budget"], ["Budget", "Receipt"]])
    }

    @Test func anItemWhoseOnlyLinkLeavesTheFilterStays() {
        let fixture = Fixture()
        let graph = fixture.graph(projects: [fixture.garden])
        #expect(Self.titles(graph, outside: false) == ["Recipes"])
        #expect(Self.titles(graph, outside: true) == ["Seeds"])
        #expect(graph.edges.count == 1)
    }

    @Test func aFilterNothingPassesGivesAnEmptyGraph() {
        let fixture = Fixture()
        #expect(fixture.graph(projects: [fixture.garden], tags: [fixture.money]).isEmpty)
        #expect(fixture.graph(projects: [fixture.empty]).isEmpty)
        #expect(fixture.graph(tags: [fixture.unused]).isEmpty)
    }

    @Test func theSameLibraryAndFilterGiveTheSameGraph() {
        let fixture = Fixture()
        #expect(fixture.graph(projects: [fixture.home]) == fixture.graph(projects: [fixture.home]))
        #expect(fixture.graph(projects: [fixture.home]) != fixture.graph(projects: [fixture.travel]))
    }

    // MARK: - The filter

    @Test func aSideThatNamesNothingLetsEverythingThrough() {
        let project = UUID(), other = UUID(), tag = UUID()
        #expect(GraphFilter.all.isEmpty)
        #expect(GraphFilter.all.matches(projectID: nil, tagIDs: []))
        #expect(GraphFilter(projects: [project]).matches(projectID: project, tagIDs: []))
        #expect(!GraphFilter(projects: [project]).matches(projectID: other, tagIDs: [tag]))
        #expect(!GraphFilter(projects: [project]).matches(projectID: nil, tagIDs: []))
        #expect(GraphFilter(tags: [tag]).matches(projectID: nil, tagIDs: [tag, UUID()]))
        #expect(!GraphFilter(tags: [tag]).matches(projectID: project, tagIDs: []))
        #expect(!GraphFilter(projects: [project], tags: [tag]).matches(projectID: project, tagIDs: []))
        #expect(GraphFilter(projects: [project, other], tags: [tag]).matches(projectID: other, tagIDs: [tag]))
    }

    @Test func togglingChoosesAndLetsGo() {
        let fixture = Fixture()
        var filter = GraphFilter.all
        filter.toggle(fixture.home.id, in: fixture.library)
        filter.toggle(fixture.money.id, in: fixture.library)
        filter.toggle(UUID(), in: fixture.library)
        #expect(filter == GraphFilter(projects: [fixture.home.id], tags: [fixture.money.id]))
        filter.toggle(fixture.home.id, in: fixture.library)
        #expect(filter == GraphFilter(tags: [fixture.money.id]))
        filter.toggle(fixture.money.id, in: fixture.library)
        #expect(filter.isEmpty)
    }

    @Test func projectsAndTagsThatAreGoneAreDropped() {
        let fixture = Fixture()
        let filter = GraphFilter(projects: [fixture.home.id, UUID()], tags: [UUID()])
        #expect(filter.pruned(for: fixture.library) == GraphFilter(projects: [fixture.home.id]))
        #expect(GraphFilter(projects: [UUID()], tags: [UUID()]).pruned(for: fixture.library).isEmpty)
    }

    @Test func onlyProjectsAndTagsWithLinkedItemsAreOffered() {
        let fixture = Fixture()
        let choices = GraphFilter.choices(in: fixture.library)
        #expect(choices.projects == [fixture.home.id, fixture.travel.id, fixture.garden.id])
        #expect(choices.tags == [fixture.money.id])
        #expect(GraphFilter.choices(in: .empty).isEmpty)
    }

    /// The filter's list does not follow the layers on screen (plan 031, B3): with every layer
    /// on, an item without links is in the graph, so its project and tag are offered.
    @Test func withEveryLayerItemsWithoutLinksAreOffered() {
        let solo = Project(name: "Solo", createdAt: Self.now)
        let later = Tag(name: "later", createdAt: Self.now)
        let task = TaskItem(title: "Water plants", projectID: solo.id, createdAt: Self.now)
        let library = TaskLibrary(tasks: [task], projects: [solo], tags: [later], tagIDsByTask: [task.id: [later.id]])
        #expect(GraphFilter.choices(in: library).isEmpty)
        let choices = GraphFilter.choices(in: library, layers: .all)
        #expect(choices.projects == [solo.id])
        #expect(choices.tags == [later.id])
    }
}
