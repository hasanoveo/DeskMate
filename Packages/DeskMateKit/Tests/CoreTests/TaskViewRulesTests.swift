import Foundation
import Testing
@testable import Core

@Suite struct TaskViewRulesTests {
    static let baku = TimeZone(identifier: "Asia/Baku")!
    let rules = TaskViewRules(timeZone: Self.baku)

    /// Thursday, 26 November 2026, 12:00 in Baku.
    var now: Date { at(day: 0, hour: 12) }
    var today: LocalDay { LocalDay(year: 2026, month: 11, day: 26)! }

    func at(day offset: Int, hour: Int, minute: Int = 0) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = Self.baku
        return calendar.date(from: DateComponents(year: 2026, month: 11, day: 26 + offset, hour: hour, minute: minute))!
    }

    var order = 0
    mutating func task(_ title: String, day: Int? = nil, hour: Int? = nil, completedAtHour: Int? = nil) -> TaskItem {
        order += 1
        let deadline = day.map { Deadline(day: today.adding(days: $0), time: hour.flatMap { TimeOfDay(hour: $0) }) }
        return TaskItem(
            title: title,
            deadline: deadline,
            completedAt: completedAtHour.map { at(day: 0, hour: $0) },
            createdAt: at(day: -10, hour: 0).addingTimeInterval(Double(order))
        )
    }

    func titles(_ tasks: [TaskItem]) -> [String] { tasks.map(\.title) }

    @Test mutating func todayShowsOverdueFirstThenTimedThenUntimed() {
        let tasks = [
            task("today untimed", day: 0),
            task("today 15:00", day: 0, hour: 15),
            task("today 9:00 (passed)", day: 0, hour: 9),
            task("yesterday", day: -1),
            task("three days ago", day: -3),
            task("today 13:00", day: 0, hour: 13),
            task("tomorrow", day: 1),
            task("no deadline"),
            task("done today", day: 0, completedAtHour: 10),
        ]
        #expect(titles(rules.tasks(tasks, in: .today, now: now)) == [
            "three days ago", "yesterday", "today 9:00 (passed)",
            "today 13:00", "today 15:00", "today untimed",
        ])
        #expect(rules.todayCount(tasks, now: now) == 6)
    }

    @Test mutating func midnightMovesTasksBetweenViews() {
        let tasks = [task("tomorrow", day: 1), task("today", day: 0)]
        let beforeMidnight = at(day: 0, hour: 23, minute: 59)
        let afterMidnight = at(day: 1, hour: 0, minute: 1)

        #expect(titles(rules.tasks(tasks, in: .today, now: beforeMidnight)) == ["today"])
        #expect(titles(rules.tasks(tasks, in: .upcoming, now: beforeMidnight)) == ["tomorrow"])

        #expect(titles(rules.tasks(tasks, in: .today, now: afterMidnight)) == ["today", "tomorrow"])
        #expect(rules.status(of: tasks[1].deadline!, now: afterMidnight) == .overdue)
        #expect(rules.status(of: tasks[0].deadline!, now: afterMidnight) == .today)
        #expect(rules.tasks(tasks, in: .upcoming, now: afterMidnight).isEmpty)
    }

    @Test mutating func upcomingIsGroupedByDay() {
        let tasks = [
            task("friday untimed", day: 1),
            task("next week", day: 7),
            task("friday 9:00", day: 1, hour: 9),
            task("saturday", day: 2),
            task("today", day: 0),
            task("done friday", day: 1, completedAtHour: 8),
        ]
        let groups = rules.upcomingGroups(tasks, now: now)
        #expect(groups.map(\.day) == [today.adding(days: 1), today.adding(days: 2), today.adding(days: 7)])
        #expect(groups.map { titles($0.tasks) } == [["friday 9:00", "friday untimed"], ["saturday"], ["next week"]])
    }

    @Test mutating func allShowsDeadlinesFirstThenCreationOrder() {
        let tasks = [
            task("no deadline A"),
            task("next week", day: 7),
            task("overdue", day: -2),
            task("no deadline B"),
            task("done", completedAtHour: 9),
        ]
        #expect(titles(rules.tasks(tasks, in: .all, now: now)) == ["overdue", "next week", "no deadline A", "no deadline B"])
    }

    @Test mutating func completedIsNewestFirst() {
        let tasks = [
            task("done at 9", completedAtHour: 9),
            task("open"),
            task("done at 11", day: 3, completedAtHour: 11),
            task("done at 10", completedAtHour: 10),
        ]
        #expect(titles(rules.tasks(tasks, in: .completed, now: now)) == ["done at 11", "done at 10", "done at 9"])
    }

    @Test func defaultDeadlinesKeepNewTasksInTheirView() {
        #expect(rules.defaultDeadline(for: .today, now: now) == Deadline(day: today))
        #expect(rules.defaultDeadline(for: .upcoming, now: now) == Deadline(day: today.adding(days: 1)))
        #expect(rules.defaultDeadline(for: .all, now: now) == nil)
        #expect(rules.defaultDeadline(for: .completed, now: now) == nil)
    }

    @Test func statusFollowsTimeAndDay() {
        #expect(rules.status(of: Deadline(day: today, time: TimeOfDay(hour: 11, minute: 59)), now: now) == .overdue)
        #expect(rules.status(of: Deadline(day: today, time: TimeOfDay(hour: 12, minute: 1)), now: now) == .today)
        #expect(rules.status(of: Deadline(day: today), now: now) == .today)
        #expect(rules.status(of: Deadline(day: today.adding(days: -1)), now: now) == .overdue)
        #expect(rules.status(of: Deadline(day: today.adding(days: 1)), now: now) == .later)
    }
}
