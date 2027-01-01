import Foundation
import Testing
@testable import Core

@Suite struct DeadlineTests {
    static func calendar(_ identifier: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: identifier)!
        return calendar
    }

    let baku = Self.calendar("Asia/Baku")
    let newYork = Self.calendar("America/New_York")

    @Test func localDayRoundTripsThroughStorage() throws {
        let day = try #require(LocalDay(year: 2026, month: 11, day: 27))
        #expect(day.storageString == "2026-11-27")
        #expect(LocalDay(storageString: "2026-11-27") == day)
    }

    @Test(arguments: ["2026-02-30", "2026-13-01", "26-11-27", "2026-1-27", "", "2026-11-27x", "abcd-ef-gh"])
    func invalidDayStringsAreRejected(_ text: String) {
        #expect(LocalDay(storageString: text) == nil)
    }

    @Test func localDayStorageSortsLikeDays() throws {
        let earlier = try #require(LocalDay(year: 2026, month: 9, day: 30))
        let later = try #require(LocalDay(year: 2026, month: 10, day: 1))
        #expect(earlier < later)
        #expect(earlier.storageString < later.storageString)
    }

    @Test func dayArithmeticCrossesMonthsAndYears() throws {
        let day = try #require(LocalDay(year: 2026, month: 12, day: 30))
        #expect(day.adding(days: 3) == LocalDay(year: 2027, month: 1, day: 2))
        #expect(day.adding(days: -30) == LocalDay(year: 2026, month: 11, day: 30))
        #expect(day.days(to: day.adding(days: 3)) == 3)
        #expect(day.days(to: day.adding(days: -2)) == -2)
    }

    @Test func dayDoesNotShiftWhenTheTimeZoneChanges() throws {
        let day = try #require(LocalDay(year: 2026, month: 11, day: 27))
        // The same stored day starts at local midnight in each time zone.
        #expect(LocalDay(day.startDate(in: baku), calendar: baku) == day)
        #expect(LocalDay(day.startDate(in: newYork), calendar: newYork) == day)
        #expect(LocalDay(storageString: day.storageString) == day)
    }

    @Test func timeOfDayRoundTripsAndValidates() throws {
        let time = try #require(TimeOfDay(hour: 9, minute: 5))
        #expect(time.storageString == "09:05")
        #expect(TimeOfDay(storageString: "09:05") == time)
        #expect(TimeOfDay(hour: 24) == nil)
        #expect(TimeOfDay(hour: 12, minute: 60) == nil)
        #expect(TimeOfDay(storageString: "9:05") == nil)
        #expect(TimeOfDay(storageString: "25:00") == nil)
    }

    @Test func dueDateIsTheTimeOrTheEndOfTheDay() throws {
        let day = try #require(LocalDay(year: 2026, month: 11, day: 27))
        let timed = Deadline(day: day, time: TimeOfDay(hour: 15))
        let untimed = Deadline(day: day)

        let timedParts = baku.dateComponents([.year, .month, .day, .hour, .minute], from: timed.dueDate(in: baku))
        #expect(timedParts == DateComponents(year: 2026, month: 11, day: 27, hour: 15, minute: 0))
        #expect(untimed.dueDate(in: baku) == day.adding(days: 1).startDate(in: baku))
    }

    @Test func overdueRespectsTimeAndWholeDays() throws {
        let day = try #require(LocalDay(year: 2026, month: 11, day: 27))
        let noon = baku.date(from: DateComponents(year: 2026, month: 11, day: 27, hour: 12))!

        #expect(Deadline(day: day, time: TimeOfDay(hour: 10)).isOverdue(at: noon, calendar: baku))
        #expect(!Deadline(day: day, time: TimeOfDay(hour: 15)).isOverdue(at: noon, calendar: baku))
        #expect(!Deadline(day: day).isOverdue(at: noon, calendar: baku))
        #expect(Deadline(day: day.adding(days: -1)).isOverdue(at: noon, calendar: baku))
    }

    @Test func deadlinesSortByDayThenTimedFirst() throws {
        let day = try #require(LocalDay(year: 2026, month: 11, day: 27))
        let sorted = [
            Deadline(day: day.adding(days: 1), time: TimeOfDay(hour: 8)),
            Deadline(day: day),
            Deadline(day: day, time: TimeOfDay(hour: 15)),
            Deadline(day: day, time: TimeOfDay(hour: 9)),
        ].sorted()
        #expect(sorted == [
            Deadline(day: day, time: TimeOfDay(hour: 9)),
            Deadline(day: day, time: TimeOfDay(hour: 15)),
            Deadline(day: day),
            Deadline(day: day.adding(days: 1), time: TimeOfDay(hour: 8)),
        ])
    }
}

@Suite struct TaskItemTests {
    @Test func newTaskIsOpenWithDefaults() {
        let created = Date(timeIntervalSince1970: 1_795_687_200)
        let task = TaskItem(title: "Sample task", createdAt: created)
        #expect(!task.isCompleted)
        #expect(task.notes.isEmpty)
        #expect(task.deadline == nil)
        #expect(task.priority == .normal)
        #expect(task.updatedAt == created)
    }

    @Test func completedTaskReportsCompletion() {
        let created = Date(timeIntervalSince1970: 1_795_687_200)
        let task = TaskItem(title: "Sample task", completedAt: created.addingTimeInterval(60), createdAt: created)
        #expect(task.isCompleted)
    }

    @Test func priorityRawValuesAreStable() {
        #expect(TaskPriority.normal.rawValue == 0)
        #expect(TaskPriority.high.rawValue == 1)
        #expect(TaskPriority.normal < .high)
    }
}

@Suite struct MillisecondTests {
    @Test(arguments: [0.0, 1_795_687_200.123_456, 1_795_687_200.999_9, 1_795_687_200.000_4])
    func roundTripIsExact(_ seconds: TimeInterval) {
        let date = Date(timeIntervalSince1970: seconds).roundedToMilliseconds
        #expect(Date(millisecondsSince1970: date.millisecondsSince1970) == date)
        #expect(date.roundedToMilliseconds == date)
    }
}
