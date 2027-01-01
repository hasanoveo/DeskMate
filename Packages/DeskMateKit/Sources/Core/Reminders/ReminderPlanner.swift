import Foundation

/// A moment on the wall clock: a day and a time, without a time zone. Reminders fire at
/// wall-clock times, so they stay put when the Mac's time zone changes (D-018, T8).
public struct WallClockTime: Hashable, Comparable, Sendable {
    public let day: LocalDay
    public let time: TimeOfDay

    public init(day: LocalDay, time: TimeOfDay) {
        self.day = day
        self.time = time
    }

    /// This moment in `calendar`'s time zone.
    public func date(in calendar: Calendar) -> Date {
        Deadline(day: day, time: time).dueDate(in: calendar)
    }

    /// The wall-clock time `minutes` earlier; the day changes across midnight.
    public func subtracting(minutes: Int) -> WallClockTime {
        var gmt = Calendar(identifier: .gregorian)
        gmt.timeZone = .gmt
        let moved = date(in: gmt).addingTimeInterval(TimeInterval(-minutes * 60))
        let parts = gmt.dateComponents([.hour, .minute], from: moved)
        return WallClockTime(day: LocalDay(moved, calendar: gmt), time: TimeOfDay(hour: parts.hour!, minute: parts.minute!)!)
    }

    /// `"yyyyMMddHHmm"`, for identifiers.
    var stamp: String {
        String(format: "%04d%02d%02d%02d%02d", day.year, day.month, day.day, time.hour, time.minute)
    }

    public static func < (lhs: WallClockTime, rhs: WallClockTime) -> Bool {
        (lhs.day, lhs.time) < (rhs.day, rhs.time)
    }
}

/// One notification to have scheduled (T7).
public struct PlannedReminder: Hashable, Sendable {
    public enum Content: Hashable, Sendable {
        /// One task: a timed deadline, or the only untimed deadline of its day.
        case task(id: UUID, title: String, deadline: Deadline)
        /// Several untimed deadlines on one day: one notification for all of them (Q7).
        case day(LocalDay, taskIDs: [UUID], titles: [String])
    }

    /// Stable while nothing about the reminder changes; different when its time or
    /// content does, so a changed reminder replaces the old one.
    public let identifier: String
    public let fire: WallClockTime
    public let content: Content
}

/// Which reminders should be scheduled (T7). Pure logic: everything depends on the
/// tasks, the settings, `now` and the calendar passed in.
public struct ReminderPlanner: Sendable {
    /// The system keeps up to 64 pending notifications per app; a few stay free.
    public static let limit = 60
    /// Prefix of every identifier, so the app only touches its own reminders.
    public static let identifierPrefix = "deskmate.reminder."

    public let calendar: Calendar

    public init(calendar: Calendar) {
        self.calendar = calendar
    }

    /// The nearest `limit` reminders after `now`, earliest first.
    public func reminders(
        for tasks: [TaskItem],
        settings: ReminderSettings,
        now: Date,
        limit: Int = Self.limit
    ) -> [PlannedReminder] {
        guard settings.isEnabled else { return [] }
        var planned: [PlannedReminder] = []
        var untimedByDay: [LocalDay: [TaskItem]] = [:]

        for task in tasks where !task.isCompleted {
            guard let deadline = task.deadline else { continue }
            guard let time = deadline.time else {
                untimedByDay[deadline.day, default: []].append(task)
                continue
            }
            let due = WallClockTime(day: deadline.day, time: time)
            var fire = due.subtracting(minutes: settings.lead.minutes)
            let leadDate = fire.date(in: calendar)
            if leadDate <= now {
                // The lead time is over. If it was already over when the task was last changed
                // (the deadline was set late), remind at the deadline itself; otherwise the early
                // reminder has gone out, and one is enough.
                guard leadDate < task.updatedAt else { continue }
                fire = due
            }
            guard fire.date(in: calendar) > now else { continue }
            planned.append(reminder(fire: fire, content: .task(id: task.id, title: task.title, deadline: deadline)))
        }

        for (day, tasks) in untimedByDay {
            let fire = WallClockTime(day: day, time: settings.untimedTime)
            guard fire.date(in: calendar) > now else { continue }
            let content: PlannedReminder.Content = if tasks.count == 1, let task = tasks.first {
                .task(id: task.id, title: task.title, deadline: Deadline(day: day))
            } else {
                .day(day, taskIDs: tasks.map(\.id), titles: tasks.map(\.title))
            }
            planned.append(reminder(fire: fire, content: content))
        }

        return Array(planned.sorted { ($0.fire, $0.identifier) < ($1.fire, $1.identifier) }.prefix(limit))
    }

    private func reminder(fire: WallClockTime, content: PlannedReminder.Content) -> PlannedReminder {
        let (kind, digestSource): (String, String) = switch content {
        case let .task(id, title, deadline):
            ("task.\(id.uuidString)", [title, deadline.day.storageString, deadline.time?.storageString ?? ""].joined(separator: "\u{1F}"))
        case let .day(day, ids, titles):
            ("day.\(day.storageString)", (ids.map(\.uuidString) + titles).joined(separator: "\u{1F}"))
        }
        let identifier = Self.identifierPrefix + kind + "." + fire.stamp + "." + StableDigest.hex(digestSource)
        return PlannedReminder(identifier: identifier, fire: fire, content: content)
    }
}

/// A short digest that is the same in every run (Swift's `Hasher` is seeded per process):
/// 64-bit FNV-1a over UTF-8, as hex.
public enum StableDigest {
    public static func hex(_ text: String) -> String {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01b3
        }
        return String(hash, radix: 16)
    }
}
