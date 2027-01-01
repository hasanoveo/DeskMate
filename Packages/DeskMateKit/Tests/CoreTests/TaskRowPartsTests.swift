import Foundation
import Testing
@testable import Core

/// What a task's row shows in each view (plan 012, step 8, T12).
@Suite struct TaskRowPartsTests {
    static let created = Date(timeIntervalSince1970: 1_795_687_200)
    let day = LocalDay(year: 2026, month: 12, day: 1)!

    @Test func partsPerView() {
        let project = UUID()
        #expect(TaskRowParts.for(.today) == TaskRowParts(date: .deadline, showsProject: true))
        #expect(TaskRowParts.for(.all) == TaskRowParts(date: .deadline, showsProject: true))
        #expect(TaskRowParts.for(.tag(UUID())) == TaskRowParts(date: .deadline, showsProject: true))
        #expect(TaskRowParts.for(.upcoming) == TaskRowParts(date: .timeOnly, showsProject: true))
        #expect(TaskRowParts.for(.completed) == TaskRowParts(date: .completedDay, showsProject: true))
        #expect(TaskRowParts.for(.project(project)) == TaskRowParts(date: .deadline, showsProject: false))
    }

    @Test func aTaskWithoutValuesHasOneLine() {
        let task = TaskItem(title: "Sample task", createdAt: Self.created)
        for view in [TaskView.today, .upcoming, .all, .completed, .project(UUID()), .tag(UUID())] {
            #expect(!TaskRowParts.for(view).hasSecondLine(task, hasSubtasks: false, hasNotes: false))
        }
    }

    @Test func eachValueMakesASecondLine() {
        let plain = TaskItem(title: "Sample task", createdAt: Self.created)
        let parts = TaskRowParts.for(.all)
        #expect(parts.hasSecondLine(plain, hasSubtasks: true, hasNotes: false))
        #expect(parts.hasSecondLine(plain, hasSubtasks: false, hasNotes: true))
        var inProject = plain
        inProject.projectID = UUID()
        #expect(parts.hasSecondLine(inProject, hasSubtasks: false, hasNotes: false))
        var withDeadline = plain
        withDeadline.deadline = Deadline(day: day)
        #expect(parts.hasSecondLine(withDeadline, hasSubtasks: false, hasNotes: false))
    }

    @Test func theProjectsOwnViewHidesTheProject() {
        var task = TaskItem(title: "Sample task", createdAt: Self.created)
        task.projectID = UUID()
        #expect(!TaskRowParts.for(.project(task.projectID!)).hasSecondLine(task, hasSubtasks: false, hasNotes: false))
    }

    @Test func upcomingShowsOnlyATime() {
        var task = TaskItem(title: "Sample task", createdAt: Self.created)
        task.deadline = Deadline(day: day)
        let upcoming = TaskRowParts.for(.upcoming)
        #expect(!upcoming.hasDate(task))
        task.deadline = Deadline(day: day, time: TimeOfDay(hour: 15))
        #expect(upcoming.hasDate(task))
    }

    @Test func completedShowsTheCompletionDay() {
        var task = TaskItem(title: "Sample task", deadline: Deadline(day: day), createdAt: Self.created)
        let completed = TaskRowParts.for(.completed)
        #expect(!completed.hasDate(task))
        task.completedAt = Self.created
        #expect(completed.hasDate(task))
    }
}
