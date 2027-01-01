import Foundation
import Testing
@testable import Core

/// Project and tag views, sidebar selection, alphabetical order, checklist progress (plan 003, step 4).
@Suite struct OrganizationRulesTests {
    typealias Tag = Core.Tag

    static let baku = TimeZone(identifier: "Asia/Baku")!
    let rules = TaskViewRules(timeZone: Self.baku)
    /// Thursday, 26 November 2026, 12:00 in Baku.
    let now = Date(timeIntervalSince1970: 1_795_680_000)
    let created = Date(timeIntervalSince1970: 1_795_000_000)

    func day(_ offset: Int) -> Deadline {
        Deadline(day: rules.today(at: now).adding(days: offset))
    }

    func task(_ title: String, _ offset: Int, deadline: Deadline? = nil, project: Project? = nil, done: Bool = false) -> TaskItem {
        TaskItem(
            title: title,
            deadline: deadline,
            projectID: project?.id,
            completedAt: done ? now : nil,
            createdAt: created.addingTimeInterval(Double(offset))
        )
    }

    @Test func projectViewShowsItsOpenTasksLikeAll() {
        let home = Project(name: "Home", createdAt: created)
        let work = Project(name: "Work", createdAt: created)
        let tasks = [
            task("home later", 1, project: home),
            task("home due tomorrow", 2, deadline: day(1), project: home),
            task("home overdue", 3, deadline: day(-2), project: home),
            task("home done", 4, project: home, done: true),
            task("work", 5, project: work),
            task("no project", 6),
        ]
        let shown = rules.tasks(tasks, in: .project(home.id), now: now).map(\.title)
        #expect(shown == ["home overdue", "home due tomorrow", "home later"])
        // All still shows every open task.
        #expect(rules.tasks(tasks, in: .all, now: now).count == 5)
    }

    @Test func tagViewShowsOpenTasksWithTheTag() {
        let call = Tag(name: "call", createdAt: created)
        let other = Tag(name: "other", createdAt: created)
        let first = task("first", 1)
        let dueToday = task("due today", 2, deadline: day(0))
        let done = task("done", 3, done: true)
        let untagged = task("untagged", 4)
        let otherTagged = task("other", 5)
        let tagIDs: [UUID: Set<UUID>] = [
            first.id: [call.id], dueToday.id: [call.id, other.id], done.id: [call.id], otherTagged.id: [other.id],
        ]
        let shown = rules.tasks([first, dueToday, done, untagged, otherTagged], in: .tag(call.id), now: now, tagIDsByTask: tagIDs)
        #expect(shown.map(\.title) == ["due today", "first"])
    }

    @Test func newTasksInAProjectOrTagViewBelongThere() {
        let id = UUID()
        #expect(TaskView.project(id).projectID == id)
        #expect(TaskView.project(id).tagIDs.isEmpty)
        #expect(TaskView.tag(id).tagIDs == [id])
        #expect(TaskView.tag(id).projectID == nil)
        #expect(TaskView.all.projectID == nil)
        #expect(rules.defaultDeadline(for: .project(id), now: now) == nil)
        #expect(rules.defaultDeadline(for: .tag(id), now: now) == nil)
    }

    @Test func sidebarItemsRoundTripThroughStorage() {
        let id = UUID()
        for item in [SidebarItem.section(.today), .section(.notes), .project(id), .tag(id)] {
            #expect(SidebarItem(storageString: item.storageString) == item)
        }
        #expect(SidebarItem.project(id).storageString == "project:\(id.uuidString)")
    }

    @Test func storedSectionsFromBeforePlan003StillRead() {
        // Plan 001/002 stored the section's raw value; those keys must keep working.
        for section in AppSection.allCases {
            #expect(SidebarItem(storageString: section.rawValue) == .section(section))
        }
    }

    @Test(arguments: ["", "project:", "project:not-a-uuid", "folder:\(UUID().uuidString)", "Today"])
    func unreadableStoredSelectionsAreRejected(_ text: String) {
        #expect(SidebarItem(storageString: text) == nil)
    }

    @Test func deletedProjectOrTagFallsBackToAll() {
        let project = Project(name: "Home", createdAt: created)
        let tag = Tag(name: "call", createdAt: created)
        let library = TaskLibrary(projects: [project], tags: [tag])
        #expect(SidebarItem.project(project.id).resolved(in: library) == .project(project.id))
        #expect(SidebarItem.tag(tag.id).resolved(in: library) == .tag(tag.id))
        #expect(SidebarItem.project(UUID()).resolved(in: library) == .section(.all))
        #expect(SidebarItem.tag(UUID()).resolved(in: library) == .section(.all))
        #expect(SidebarItem.section(.today).resolved(in: .empty) == .section(.today))
    }

    @Test func taskViewsOfSidebarItems() {
        let id = UUID()
        #expect(SidebarItem.section(.upcoming).taskView == .upcoming)
        #expect(SidebarItem.section(.notes).taskView == nil)
        #expect(SidebarItem.project(id).taskView == .project(id))
        #expect(SidebarItem.tag(id).taskView == .tag(id))
    }

    @Test func projectsAndTagsAreAlphabetical() {
        let names = ["Zəng", "ev", "Çay", "Cəmi", "Ölçü", "Ofis", "İş", "Ilıq"]
        let library = TaskLibrary(
            projects: names.map { Project(name: $0, createdAt: created) },
            tags: names.map { Tag(name: $0, createdAt: created) }
        )
        let azerbaijani = Locale(identifier: "az")
        let expected = ["Cəmi", "Çay", "ev", "Ilıq", "İş", "Ofis", "Ölçü", "Zəng"]
        #expect(library.sortedProjects(locale: azerbaijani).map(\.name) == expected)
        #expect(library.sortedTags(locale: azerbaijani).map(\.name) == expected)

        let english = TaskLibrary(projects: ["work", "Home", "admin"].map { Project(name: $0, createdAt: created) })
        #expect(english.sortedProjects(locale: Locale(identifier: "en")).map(\.name) == ["admin", "Home", "work"])
    }

    @Test func tagsOfATaskAreAlphabetical() {
        let b = Tag(name: "beta", createdAt: created)
        let a = Tag(name: "Alpha", createdAt: created)
        let unused = Tag(name: "gamma", createdAt: created)
        let task = task("t", 1)
        let library = TaskLibrary(tasks: [task], tags: [b, unused, a], tagIDsByTask: [task.id: [a.id, b.id]])
        #expect(library.tags(ofTask: task.id, locale: Locale(identifier: "en")).map(\.name) == ["Alpha", "beta"])
        #expect(library.tags(ofTask: UUID(), locale: Locale(identifier: "en")).isEmpty)
    }

    @Test func subtaskProgressCountsDoneSteps() {
        let task = task("t", 1)
        let steps = (0..<5).map { index in
            Subtask(taskID: task.id, title: "step \(index)", completedAt: index < 2 ? now : nil, position: index, createdAt: created)
        }
        let library = TaskLibrary(tasks: [task], subtasksByTask: [task.id: steps])
        #expect(library.subtaskProgress(ofTask: task.id) == SubtaskProgress(done: 2, total: 5))
        #expect(library.subtaskProgress(ofTask: UUID()) == nil)
        #expect(library.subtasks(ofTask: task.id) == steps)
    }
}
