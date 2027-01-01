import Foundation

/// The task views: the four sections (DESIGN.md §3) and one per project and tag (plan 003).
public enum TaskView: Hashable, Sendable {
    case today
    case upcoming
    case all
    case completed
    /// The open tasks of a project.
    case project(UUID)
    /// The open tasks with a tag.
    case tag(UUID)

    /// The project a task created in this view belongs to.
    public var projectID: UUID? {
        if case let .project(id) = self { id } else { nil }
    }

    /// The tags a task created in this view gets.
    public var tagIDs: [UUID] {
        if case let .tag(id) = self { [id] } else { [] }
    }
}

/// How urgent a deadline is right now; decides its color in the list.
public enum DeadlineStatus: Sendable {
    /// The deadline has passed: an earlier day, or today's time is over.
    case overdue
    /// Due later today.
    case today
    /// Due on a later day.
    case later
}

/// A day in the Upcoming view and its tasks.
public struct TaskDayGroup: Hashable, Sendable {
    public let day: LocalDay
    public let tasks: [TaskItem]

    public init(day: LocalDay, tasks: [TaskItem]) {
        self.day = day
        self.tasks = tasks
    }
}

/// Which tasks each view shows and in what order. Pure logic: everything depends
/// on the tasks, `now` and the calendar passed in.
public struct TaskViewRules: Sendable {
    public let calendar: Calendar

    public init(timeZone: TimeZone = .current) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        self.calendar = calendar
    }

    public func today(at now: Date) -> LocalDay {
        LocalDay(now, calendar: calendar)
    }

    /// The tasks of `view`, sorted for display. Tag views need each task's tags.
    public func tasks(
        _ tasks: [TaskItem],
        in view: TaskView,
        now: Date,
        tagIDsByTask: [UUID: Set<UUID>] = [:]
    ) -> [TaskItem] {
        let today = today(at: now)
        switch view {
        case .today:
            return tasks
                .filter { !$0.isCompleted && ($0.deadline.map { $0.day <= today } ?? false) }
                .sorted { lhs, rhs in
                    let left = isOverdue(lhs, now: now), right = isOverdue(rhs, now: now)
                    if left != right { return left }
                    return deadlineOrder(lhs, rhs)
                }
        case .upcoming:
            return tasks
                .filter { !$0.isCompleted && ($0.deadline.map { $0.day > today } ?? false) }
                .sorted(by: deadlineOrder)
        case .all:
            return tasks
                .filter { !$0.isCompleted }
                .sorted(by: deadlineOrder)
        case let .project(id):
            // Like All, within the project (Q6: open tasks only).
            return tasks
                .filter { !$0.isCompleted && $0.projectID == id }
                .sorted(by: deadlineOrder)
        case let .tag(id):
            return tasks
                .filter { !$0.isCompleted && tagIDsByTask[$0.id]?.contains(id) == true }
                .sorted(by: deadlineOrder)
        case .completed:
            return tasks
                .filter(\.isCompleted)
                .sorted { lhs, rhs in
                    if lhs.completedAt != rhs.completedAt { return lhs.completedAt! > rhs.completedAt! }
                    return lhs.id.uuidString < rhs.id.uuidString
                }
        }
    }

    /// The Upcoming view, grouped by day, earliest day first.
    public func upcomingGroups(_ tasks: [TaskItem], now: Date) -> [TaskDayGroup] {
        let upcoming = self.tasks(tasks, in: .upcoming, now: now)
        var groups: [TaskDayGroup] = []
        for task in upcoming {
            let day = task.deadline!.day
            if let last = groups.last, last.day == day {
                groups[groups.count - 1] = TaskDayGroup(day: day, tasks: last.tasks + [task])
            } else {
                groups.append(TaskDayGroup(day: day, tasks: [task]))
            }
        }
        return groups
    }

    /// Number shown next to "Today" in the sidebar: open tasks due today or overdue.
    public func todayCount(_ tasks: [TaskItem], now: Date) -> Int {
        self.tasks(tasks, in: .today, now: now).count
    }

    /// Deadline given to a task created in `view`, so it shows up where it was created.
    public func defaultDeadline(for view: TaskView, now: Date) -> Deadline? {
        switch view {
        case .today: Deadline(day: today(at: now))
        case .upcoming: Deadline(day: today(at: now).adding(days: 1))
        case .all, .completed, .project, .tag: nil
        }
    }

    public func status(of deadline: Deadline, now: Date) -> DeadlineStatus {
        if deadline.isOverdue(at: now, calendar: calendar) { return .overdue }
        return deadline.day == today(at: now) ? .today : .later
    }

    func isOverdue(_ task: TaskItem, now: Date) -> Bool {
        task.deadline?.isOverdue(at: now, calendar: calendar) ?? false
    }

    /// Tasks with a deadline first, by deadline; then the rest. Ties: oldest first.
    private func deadlineOrder(_ lhs: TaskItem, _ rhs: TaskItem) -> Bool {
        switch (lhs.deadline, rhs.deadline) {
        case let (left?, right?) where left != right:
            return left < right
        case (.some, .none):
            return true
        case (.none, .some):
            return false
        default:
            if lhs.createdAt != rhs.createdAt { return lhs.createdAt < rhs.createdAt }
            return lhs.id.uuidString < rhs.id.uuidString
        }
    }
}
