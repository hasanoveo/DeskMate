import Foundation
import Testing
@testable import Core

@Suite struct ReminderPlannerTests {
    static let baku = TimeZone(identifier: "Asia/Baku")!

    static func calendar(_ timeZone: TimeZone = baku) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }

    /// 26 November 2026, 12:00 in Baku.
    static let now = calendar().date(from: DateComponents(year: 2026, month: 11, day: 26, hour: 12))!
    static let created = Date(timeIntervalSince1970: 1_795_687_200)

    let planner = ReminderPlanner(calendar: calendar())

    static func day(_ day: Int, month: Int = 11) -> LocalDay {
        LocalDay(year: 2026, month: month, day: day)!
    }

    static func task(_ title: String, day: LocalDay?, time: TimeOfDay? = nil, completed: Bool = false) -> TaskItem {
        TaskItem(
            title: title,
            deadline: day.map { Deadline(day: $0, time: time) },
            completedAt: completed ? created : nil,
            createdAt: created
        )
    }

    func plan(_ tasks: [TaskItem], _ settings: ReminderSettings = ReminderSettings(), now: Date = now, limit: Int = ReminderPlanner.limit) -> [PlannedReminder] {
        planner.reminders(for: tasks, settings: settings, now: now, limit: limit)
    }

    // MARK: - Timed deadlines

    @Test func aTimedDeadlineIsRemindedAtItsTime() throws {
        let task = Self.task("Hesabat", day: Self.day(27), time: TimeOfDay(hour: 15))
        let reminder = try #require(plan([task]).first)
        #expect(reminder.fire == WallClockTime(day: Self.day(27), time: TimeOfDay(hour: 15)!))
        #expect(reminder.content == .task(id: task.id, title: "Hesabat", deadline: task.deadline!))
        #expect(reminder.identifier.hasPrefix(ReminderPlanner.identifierPrefix))
    }

    @Test(arguments: [
        (ReminderLead.atTime, 15, 0),
        (.minutes5, 14, 55),
        (.minutes15, 14, 45),
        (.minutes30, 14, 30),
        (.hour1, 14, 0),
    ])
    func theLeadMovesTheReminderEarlier(_ lead: ReminderLead, _ hour: Int, _ minute: Int) throws {
        let task = Self.task("Hesabat", day: Self.day(27), time: TimeOfDay(hour: 15))
        let reminder = try #require(plan([task], ReminderSettings(lead: lead)).first)
        #expect(reminder.fire == WallClockTime(day: Self.day(27), time: TimeOfDay(hour: hour, minute: minute)!))
    }

    @Test func aDeadlineSetAfterItsLeadTimeIsRemindedAtItsTime() throws {
        // A 12:20 deadline set at 11:55: one hour ahead (11:20) was already over.
        var task = Self.task("Zəng", day: Self.day(26), time: TimeOfDay(hour: 12, minute: 20))
        task.updatedAt = Self.now.addingTimeInterval(-5 * 60)
        let reminder = try #require(plan([task], ReminderSettings(lead: .hour1)).first)
        #expect(reminder.fire == WallClockTime(day: Self.day(26), time: TimeOfDay(hour: 12, minute: 20)!))
    }

    @Test func anEarlyReminderThatWentOutIsNotRepeatedAtTheDeadline() {
        // Set at 11:20 for 12:30, one hour ahead: the 11:30 reminder went out before 12:00.
        var task = Self.task("Zəng", day: Self.day(26), time: TimeOfDay(hour: 12, minute: 30))
        task.updatedAt = Self.now.addingTimeInterval(-40 * 60)
        #expect(plan([task], ReminderSettings(lead: .hour1)).isEmpty)
    }

    @Test func aLeadCrossesMidnight() throws {
        let task = Self.task("Erkən", day: Self.day(28), time: TimeOfDay(hour: 0, minute: 15))
        let reminder = try #require(plan([task], ReminderSettings(lead: .hour1)).first)
        #expect(reminder.fire == WallClockTime(day: Self.day(27), time: TimeOfDay(hour: 23, minute: 15)!))
    }

    @Test func pastDeadlinesCompletedTasksAndDisabledRemindersGiveNothing() {
        let past = Self.task("Keçib", day: Self.day(26), time: TimeOfDay(hour: 11))
        let completed = Self.task("Bitib", day: Self.day(27), time: TimeOfDay(hour: 15), completed: true)
        let noDeadline = Self.task("Deadline-sız", day: nil)
        #expect(plan([past, completed, noDeadline]).isEmpty)

        let open = Self.task("Açıq", day: Self.day(27), time: TimeOfDay(hour: 15))
        #expect(plan([open], ReminderSettings(isEnabled: false)).isEmpty)
    }

    // MARK: - Untimed deadlines

    @Test func aSingleUntimedDeadlineIsRemindedByName() throws {
        let task = Self.task("Çay al", day: Self.day(27))
        let reminder = try #require(plan([task]).first)
        #expect(reminder.fire == WallClockTime(day: Self.day(27), time: TimeOfDay(hour: 9)!))
        #expect(reminder.content == .task(id: task.id, title: "Çay al", deadline: Deadline(day: Self.day(27))))
    }

    @Test func severalUntimedDeadlinesOnADayShareOneReminder() throws {
        let first = Self.task("Bir", day: Self.day(27))
        let second = Self.task("İki", day: Self.day(27))
        let timed = Self.task("Saatlı", day: Self.day(27), time: TimeOfDay(hour: 15))
        let reminders = plan([first, second, timed], ReminderSettings(untimedTime: TimeOfDay(hour: 8, minute: 30)!))
        #expect(reminders.count == 2)
        #expect(reminders[0].fire == WallClockTime(day: Self.day(27), time: TimeOfDay(hour: 8, minute: 30)!))
        #expect(reminders[0].content == .day(Self.day(27), taskIDs: [first.id, second.id], titles: ["Bir", "İki"]))
        #expect(reminders[1].content == .task(id: timed.id, title: "Saatlı", deadline: timed.deadline!))
    }

    @Test func todaysUntimedDeadlinesAfterTheirTimeAreNotReminded() {
        // 09:00 has passed at 12:00.
        #expect(plan([Self.task("Bu gün", day: Self.day(26))]).isEmpty)
    }

    // MARK: - Order, limit, identity

    @Test func onlyTheNearestRemindersAreKept() {
        let tasks = (1...80).map { index in
            Self.task("Task \(index)", day: Self.day(27).adding(days: index / 4), time: TimeOfDay(hour: 10 + index % 4))
        }
        let reminders = plan(tasks.shuffled())
        #expect(reminders.count == ReminderPlanner.limit)
        #expect(reminders.map(\.fire) == reminders.map(\.fire).sorted())
        let latestKept = reminders.last!.fire
        let dropped = Set(tasks.map(\.id)).subtracting(reminders.compactMap {
            if case let .task(id, _, _) = $0.content { id } else { nil }
        })
        #expect(dropped.count == 20)
        for task in tasks where dropped.contains(task.id) {
            #expect(WallClockTime(day: task.deadline!.day, time: task.deadline!.time!) >= latestKept)
        }
    }

    @Test func identifiersAreStableAndFollowTheContent() throws {
        let task = Self.task("Hesabat", day: Self.day(27), time: TimeOfDay(hour: 15))
        let first = try #require(plan([task]).first).identifier
        #expect(try #require(plan([task]).first).identifier == first)

        var renamed = task
        renamed.title = "Yekun hesabat"
        #expect(try #require(plan([renamed]).first).identifier != first)

        var moved = task
        moved.deadline = Deadline(day: Self.day(27), time: TimeOfDay(hour: 16))
        #expect(try #require(plan([moved]).first).identifier != first)

        #expect(try #require(plan([task], ReminderSettings(lead: .minutes5)).first).identifier != first)
    }

    @Test func theDigestIsTheSameInEveryRun() {
        // FNV-1a of "a": a fixed value, unlike Swift's seeded Hasher.
        #expect(StableDigest.hex("a") == "af63dc4c8601ec8c")
    }

    @Test func theWallClockTimeStaysWhenTheTimeZoneChanges() {
        let task = Self.task("Hesabat", day: Self.day(27), time: TimeOfDay(hour: 15))
        let inBaku = ReminderPlanner(calendar: Self.calendar()).reminders(for: [task], settings: ReminderSettings(), now: Self.now)
        let inLondon = ReminderPlanner(calendar: Self.calendar(TimeZone(identifier: "Europe/London")!))
            .reminders(for: [task], settings: ReminderSettings(), now: Self.now)
        #expect(inBaku.map(\.fire) == inLondon.map(\.fire))
        #expect(inBaku.map(\.identifier) == inLondon.map(\.identifier))
    }
}

@MainActor
@Suite struct ReminderSettingsStoreTests {
    final class TemporaryDefaults {
        let name = "deskmate.tests.\(UUID().uuidString)"
        let defaults: UserDefaults

        init() { defaults = UserDefaults(suiteName: name)! }
        deinit { defaults.removePersistentDomain(forName: name) }
    }

    @Test func defaults() {
        let temp = TemporaryDefaults()
        let store = SettingsStore(defaults: temp.defaults)
        #expect(store.reminderSettings == ReminderSettings(isEnabled: true, lead: .atTime, untimedTime: TimeOfDay(hour: 9)!))
    }

    @Test func valuesAreStoredAndReadBack() {
        let temp = TemporaryDefaults()
        let store = SettingsStore(defaults: temp.defaults)
        store.remindersEnabled = false
        store.reminderLead = .minutes15
        store.untimedReminderTime = TimeOfDay(hour: 8, minute: 30)!
        #expect(temp.defaults.object(forKey: "settings.reminders.enabled") as? Bool == false)
        #expect(temp.defaults.string(forKey: "settings.reminders.lead") == "minutes15")
        #expect(temp.defaults.string(forKey: "settings.reminders.untimedTime") == "08:30")

        let reopened = SettingsStore(defaults: temp.defaults)
        #expect(reopened.reminderSettings == ReminderSettings(isEnabled: false, lead: .minutes15, untimedTime: TimeOfDay(hour: 8, minute: 30)!))
    }

    @Test func unknownValuesFallBackToDefaults() {
        let temp = TemporaryDefaults()
        temp.defaults.set("sometimes", forKey: "settings.reminders.enabled")
        temp.defaults.set("minutes7", forKey: "settings.reminders.lead")
        temp.defaults.set("25:00", forKey: "settings.reminders.untimedTime")
        let store = SettingsStore(defaults: temp.defaults)
        #expect(store.reminderSettings == ReminderSettings())
    }
}
