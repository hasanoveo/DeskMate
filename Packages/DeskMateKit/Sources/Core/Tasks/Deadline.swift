import Foundation

/// A calendar day without a time zone, e.g. 27 November 2026.
///
/// A deadline like "Friday" is a day, not an instant: it must stay on Friday when the
/// Mac's time zone changes (T1). Stored as `"YYYY-MM-DD"`, which also sorts correctly as text.
public struct LocalDay: Hashable, Comparable, Sendable, CustomStringConvertible {
    public let year: Int
    public let month: Int
    public let day: Int

    /// `nil` when the values do not form a real calendar day (e.g. 31 February).
    public init?(year: Int, month: Int, day: Int) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let components = DateComponents(year: year, month: month, day: day)
        guard components.isValidDate(in: calendar) else { return nil }
        self.year = year
        self.month = month
        self.day = day
    }

    /// The day that contains `date` in `calendar`'s time zone.
    public init(_ date: Date, calendar: Calendar) {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        year = parts.year!
        month = parts.month!
        day = parts.day!
    }

    /// Parses `"YYYY-MM-DD"`.
    public init?(storageString: String) {
        let parts = storageString.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2])
        else { return nil }
        self.init(year: year, month: month, day: day)
    }

    /// `"YYYY-MM-DD"`.
    public var storageString: String {
        String(format: "%04d-%02d-%02d", year, month, day)
    }

    public var description: String { storageString }

    /// Start of this day in `calendar`'s time zone.
    public func startDate(in calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }

    /// The day `count` days later (earlier when negative).
    public func adding(days count: Int) -> LocalDay {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let moved = calendar.date(byAdding: .day, value: count, to: startDate(in: calendar))!
        return LocalDay(moved, calendar: calendar)
    }

    /// Whole days from `self` to `other`; negative when `other` is earlier.
    public func days(to other: LocalDay) -> Int {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar.dateComponents([.day], from: startDate(in: calendar), to: other.startDate(in: calendar)).day!
    }

    public static func < (lhs: LocalDay, rhs: LocalDay) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }
}

/// A wall-clock time of day, e.g. 15:00. Stored as `"HH:mm"`.
public struct TimeOfDay: Hashable, Comparable, Sendable, CustomStringConvertible {
    public let hour: Int
    public let minute: Int

    /// `nil` outside 00:00…23:59.
    public init?(hour: Int, minute: Int = 0) {
        guard (0...23).contains(hour), (0...59).contains(minute) else { return nil }
        self.hour = hour
        self.minute = minute
    }

    /// Parses `"HH:mm"`.
    public init?(storageString: String) {
        let parts = storageString.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2, parts[0].count == 2, parts[1].count == 2,
              let hour = Int(parts[0]), let minute = Int(parts[1])
        else { return nil }
        self.init(hour: hour, minute: minute)
    }

    /// `"HH:mm"`.
    public var storageString: String {
        String(format: "%02d:%02d", hour, minute)
    }

    public var description: String { storageString }

    public static func < (lhs: TimeOfDay, rhs: TimeOfDay) -> Bool {
        (lhs.hour, lhs.minute) < (rhs.hour, rhs.minute)
    }
}

/// When a task is due: a day and, optionally, a time on that day.
public struct Deadline: Hashable, Comparable, Sendable {
    public var day: LocalDay
    public var time: TimeOfDay?

    public init(day: LocalDay, time: TimeOfDay? = nil) {
        self.day = day
        self.time = time
    }

    /// The moment the deadline passes in `calendar`'s time zone: the given time,
    /// or the end of the day when there is no time.
    public func dueDate(in calendar: Calendar) -> Date {
        let start = day.startDate(in: calendar)
        guard let time else {
            return calendar.date(byAdding: .day, value: 1, to: start)!
        }
        return calendar.date(bySettingHour: time.hour, minute: time.minute, second: 0, of: start)!
    }

    /// Whether the deadline has passed at `now`. A day without a time passes at midnight.
    public func isOverdue(at now: Date, calendar: Calendar) -> Bool {
        now >= dueDate(in: calendar)
    }

    /// Earlier day first; on the same day, timed deadlines come before untimed ones.
    public static func < (lhs: Deadline, rhs: Deadline) -> Bool {
        if lhs.day != rhs.day { return lhs.day < rhs.day }
        switch (lhs.time, rhs.time) {
        case let (left?, right?): return left < right
        case (.some, .none): return true
        default: return false
        }
    }
}
