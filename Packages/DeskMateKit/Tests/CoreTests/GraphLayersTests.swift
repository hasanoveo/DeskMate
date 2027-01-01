import Foundation
import Testing
@testable import Core

/// The graph's layers of people, tags and projects, and the filter by people (plan 029, B1).
@Suite struct GraphLayersTests {
    static let now = Date(timeIntervalSince1970: 1_795_687_200)

    /// A small library with made-up items:
    ///
    ///     Plan (home, #money, Leyla) ── Budget (home) ── Fix tap (done task, Leyla)
    ///     Shopping (note, Leyla, #money)                — no links
    ///     Call plumber (open task, home, Leyla, Nigar)   — no links
    ///     Old invoice (done task, Leyla, #money)          — no links
    ///     Receipts (note, travel)                         — no links
    ///
    /// "Orxan" and the tag "unused" have no items; "Kamal" has only a completed task without links.
    struct Fixture {
        let home = Project(name: "Home", createdAt: now)
        let travel = Project(name: "Travel", createdAt: now)
        let money = Tag(name: "money", createdAt: now)
        let unused = Tag(name: "unused", createdAt: now)
        let leyla = Person(name: "Leyla", createdAt: now)
        let nigar = Person(name: "Nigar", createdAt: now)
        let orxan = Person(name: "Orxan", createdAt: now)
        let kamal = Person(name: "Kamal", createdAt: now)

        let plan, budget, shopping, receipts: Note
        let fixTap, plumber, invoice, kamalsTask: TaskItem
        let library: TaskLibrary

        init() {
            func note(_ body: String, _ offset: Double, in project: Project? = nil) -> Note {
                Note(body: body, createdAt: now.addingTimeInterval(offset), projectID: project?.id)
            }
            plan = note("Plan", 0, in: home)
            budget = note("Budget", 1, in: home)
            shopping = note("Shopping", 2)
            receipts = note("Receipts", 3, in: travel)
            fixTap = TaskItem(title: "Fix tap", completedAt: now, createdAt: now)
            plumber = TaskItem(title: "Call plumber", projectID: home.id, createdAt: now.addingTimeInterval(1))
            invoice = TaskItem(title: "Old invoice", completedAt: now, createdAt: now.addingTimeInterval(2))
            kamalsTask = TaskItem(title: "Kamal's task", completedAt: now, createdAt: now.addingTimeInterval(3))
            var library = TaskLibrary(
                tasks: [fixTap, plumber, invoice, kamalsTask],
                projects: [home, travel],
                tags: [money, unused],
                tagIDsByTask: [invoice.id: [money.id]],
                notes: [plan, budget, shopping, receipts],
                tagIDsByNote: [plan.id: [money.id], shopping.id: [money.id]],
                noteIDsByTask: [fixTap.id: [budget.id]],
                noteIDsByNote: TaskLibrary.noteLinks([(plan.id, budget.id)])
            )
            library.people = [leyla, nigar, orxan, kamal]
            library.personIDsByNote = [plan.id: [leyla.id], shopping.id: [leyla.id]]
            library.personIDsByTask = [
                fixTap.id: [leyla.id], plumber.id: [leyla.id, nigar.id], invoice.id: [leyla.id], kamalsTask.id: [kamal.id],
            ]
            self.library = library
        }

        func graph(_ layers: GraphLayers, filter: GraphFilter = .all) -> LinkGraph {
            LinkGraph(library: library, filter: filter, layers: layers)
        }
    }

    /// The edges as pairs of titles, the item first.
    static func memberships(_ graph: LinkGraph) -> Set<[String]> {
        Set(graph.edges.filter { $0.kind == .membership }.map { [graph.nodes[$0.first].title, graph.nodes[$0.second].title] })
    }

    // MARK: - Layers

    @Test func withoutLayersTheGraphIsTheLinksAlone() {
        let fixture = Fixture()
        let graph = fixture.graph([])
        #expect(graph == LinkGraph(library: fixture.library))
        #expect(graph.nodes.map(\.title) == ["Plan", "Budget", "Fix tap"])
        #expect(graph.edges.allSatisfy { $0.kind == .link })
        #expect(graph.nodes.allSatisfy { $0.center == nil })
    }

    @Test func thePeopleLayerBringsInNotesAndOpenTasksOfEachPerson() {
        let fixture = Fixture()
        let graph = fixture.graph(.people)

        // The completed "Old invoice" has no links: it stays out. "Fix tap" is linked, so it is
        // tied to Leyla. Orxan has nothing and Kamal only a completed task without links: no centres.
        #expect(graph.nodes.map(\.title) == ["Plan", "Budget", "Shopping", "Fix tap", "Call plumber", "Leyla", "Nigar"])
        #expect(graph.nodes.map(\.kind).suffix(2) == [.person, .person])
        #expect(graph.nodes[5].id == .center(.person(fixture.leyla.id)))
        #expect(graph.nodes[5].ref == nil)
        #expect(graph.nodes[5].center == .person(fixture.leyla.id))
        #expect(graph.nodes.map(\.degree) == [1, 2, 0, 1, 0, 4, 1])
        #expect(Self.memberships(graph) == [
            ["Plan", "Leyla"], ["Shopping", "Leyla"], ["Fix tap", "Leyla"], ["Call plumber", "Leyla"],
            ["Call plumber", "Nigar"],
        ])
        #expect(graph.edges.filter { $0.kind == .link }.count == 2)
        #expect(graph.neighbors[5] == [0, 2, 3, 4])
        #expect(graph.neighbors[4] == [5, 6])
        #expect(graph.index(of: .center(.person(fixture.orxan.id))) == nil)
        #expect(graph.index(of: .task(fixture.invoice.id)) == nil)
    }

    @Test func theTagAndProjectLayersEachBringTheirOwn() {
        let fixture = Fixture()

        let tags = fixture.graph(.tags)
        #expect(tags.nodes.map(\.title) == ["Plan", "Budget", "Shopping", "Fix tap", "money"])
        #expect(tags.nodes.last?.kind == .tag)
        #expect(Self.memberships(tags) == [["Plan", "money"], ["Shopping", "money"]])

        let projects = fixture.graph(.projects)
        #expect(projects.nodes.map(\.title) == ["Plan", "Budget", "Receipts", "Fix tap", "Call plumber", "Home", "Travel"])
        #expect(projects.nodes.suffix(2).map(\.kind) == [.project, .project])
        #expect(Self.memberships(projects) == [
            ["Plan", "Home"], ["Budget", "Home"], ["Call plumber", "Home"], ["Receipts", "Travel"],
        ])
    }

    @Test func allLayersTogetherKeepEachCentreOnce() {
        let fixture = Fixture()
        let graph = fixture.graph([.people, .tags, .projects])
        #expect(graph.nodes.map(\.title) == [
            "Plan", "Budget", "Shopping", "Receipts", "Fix tap", "Call plumber", "Leyla", "Nigar", "money", "Home", "Travel",
        ])
        #expect(graph.nodes.filter { $0.title == "Plan" }.count == 1)
        #expect(Self.memberships(graph).count == 5 + 2 + 4)
        #expect(Set(graph.neighbors[0]) == [1, 6, 8, 9])
    }

    @Test func theSameLibraryGivesTheSameGraphWithLayers() {
        let fixture = Fixture()
        #expect(fixture.graph([.people, .tags, .projects]) == fixture.graph([.people, .tags, .projects]))
        #expect(fixture.graph(.people) != fixture.graph(.tags))
    }

    // MARK: - Layers under a filter

    @Test func underAFilterOnlyPassingItemsAreTiedToCentres() {
        let fixture = Fixture()
        // Only Home passes: Plan, Budget and Call plumber. "Fix tap" is Budget's neighbour from
        // outside: shown, but not tied to Leyla, and it brings nothing more in.
        let graph = fixture.graph(.people, filter: GraphFilter(projects: [fixture.home.id]))
        #expect(graph.nodes.map(\.title) == ["Plan", "Budget", "Fix tap", "Call plumber", "Leyla", "Nigar"])
        #expect(graph.nodes.map(\.isOutside) == [false, false, true, false, false, false])
        #expect(Self.memberships(graph) == [["Plan", "Leyla"], ["Call plumber", "Leyla"], ["Call plumber", "Nigar"]])
        #expect(graph.nodes[4].degree == 2)
    }

    @Test func aFilterThatLeavesACentreWithoutMembersDropsIt() {
        let fixture = Fixture()
        let graph = fixture.graph(.people, filter: GraphFilter(tags: [fixture.money.id]))
        // Plan and Shopping pass; Budget is Plan's neighbour from outside.
        #expect(graph.nodes.map(\.title) == ["Plan", "Budget", "Shopping", "Leyla"])
        #expect(graph.index(of: .center(.person(fixture.nigar.id))) == nil)
    }

    // MARK: - The filter by people

    @Test func aPersonFilterKeepsTheirItemsAndTheirNeighbours() {
        let fixture = Fixture()
        let graph = fixture.graph([], filter: GraphFilter(people: [fixture.leyla.id]))
        // Plan and Fix tap pass; Budget is their neighbour from outside. Items without links stay
        // out while no layer is on.
        #expect(graph.nodes.map(\.title) == ["Plan", "Budget", "Fix tap"])
        #expect(graph.nodes.map(\.isOutside) == [false, true, false])
    }

    @Test func peopleAreAnyOfAndOtherKindsMustAlsoMatch() {
        let leyla = UUID(), nigar = UUID(), home = UUID(), money = UUID()
        let people = GraphFilter(people: [leyla, nigar])
        #expect(people.matches(projectID: nil, tagIDs: [], personIDs: [nigar]))
        #expect(!people.matches(projectID: nil, tagIDs: [], personIDs: []))
        #expect(!people.matches(projectID: nil, tagIDs: [], personIDs: [UUID()]))

        let both = GraphFilter(projects: [home], tags: [money], people: [leyla])
        #expect(both.matches(projectID: home, tagIDs: [money], personIDs: [leyla]))
        #expect(!both.matches(projectID: home, tagIDs: [money], personIDs: []))
        #expect(!both.matches(projectID: nil, tagIDs: [money], personIDs: [leyla]))
        #expect(!GraphFilter(people: [leyla]).isEmpty)
    }

    @Test func togglePrunedAndChoicesKnowPeople() {
        let fixture = Fixture()
        var filter = GraphFilter.all
        filter.toggle(fixture.leyla.id, in: fixture.library)
        #expect(filter.people == [fixture.leyla.id])
        filter.toggle(fixture.leyla.id, in: fixture.library)
        #expect(filter.isEmpty)

        var gone = fixture.library
        gone.people.removeAll { $0.id == fixture.nigar.id }
        #expect(GraphFilter(people: [fixture.leyla.id, fixture.nigar.id]).pruned(for: gone).people == [fixture.leyla.id])

        // Without layers only the linked items count: Leyla is on Plan and Fix tap.
        let linked = GraphFilter.choices(in: fixture.library)
        #expect(linked.people == [fixture.leyla.id])
        #expect(linked.projects == [fixture.home.id])
        #expect(linked.tags == [fixture.money.id])
        // With the people layer Call plumber comes in, and with it Nigar.
        let layered = GraphFilter.choices(in: fixture.library, layers: .people)
        #expect(layered.people == [fixture.leyla.id, fixture.nigar.id])
        #expect(GraphFilter.choices(in: fixture.library, layers: .projects).projects == [fixture.home.id, fixture.travel.id])
    }
}
