import Foundation

/// Dates and numbers in the user's chosen language (DESIGN.md §3, §10).
///
/// The language is passed in explicitly instead of read from the system, because the
/// app language is a setting and can differ from the macOS language.
public struct LocalizedFormatting: Sendable {
    public let locale: Locale
    public let calendar: Calendar

    /// Last day ahead that is shown as a weekday name ("Friday"); later dates show a short date.
    static let weekdayHorizon = 6

    public init(locale: Locale, timeZone: TimeZone = .current) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        calendar.timeZone = timeZone
        self.locale = locale
        self.calendar = calendar
    }

    /// A due date in human words relative to `now`:
    /// "today", "tomorrow", a weekday within the next week, otherwise a short date;
    /// past dates as "3 days overdue".
    public func relativeDay(for date: Date, now: Date = .now) -> String {
        let days = dayDistance(from: now, to: date)
        switch days {
        case ..<0:
            return localized("\(-days) days overdue")
        case 0:
            return localized("today")
        case 1:
            return localized("tomorrow")
        case 2...Self.weekdayHorizon:
            return date.formatted(Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone).weekday(.wide))
        default:
            return shortDate(date, now: now)
        }
    }

    /// Day and month, plus the year when it differs from the current one.
    public func shortDate(_ date: Date, now: Date = .now) -> String {
        var style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
            .day()
            .month(.abbreviated)
        if calendar.component(.year, from: date) != calendar.component(.year, from: now) {
            style = style.year()
        }
        return date.formatted(style)
    }

    // MARK: - Deadlines

    /// A deadline for a list row: "today 15:00", "tomorrow", "Friday 9:30", "Dec 5",
    /// "3 days overdue". An overdue day hides the time; an overdue time today keeps it
    /// (the color tells it is late).
    public func deadline(_ deadline: Deadline, now: Date = .now) -> String {
        let date = deadline.day.startDate(in: calendar)
        let day = relativeDay(for: date, now: now)
        guard let time = deadline.time, dayDistance(from: now, to: date) >= 0 else { return day }
        return dayAndTime(day, self.time(time))
    }

    /// A time of day in the language's format, e.g. "15:00" or "3:00 PM".
    public func time(_ time: TimeOfDay) -> String {
        let date = calendar.date(bySettingHour: time.hour, minute: time.minute, second: 0, of: calendar.startOfDay(for: .now))!
        return date.formatted(Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone).hour().minute())
    }

    /// Heading of a day group in the Upcoming view: "Tomorrow", "Friday", "Dec 5".
    public func dayHeading(_ day: LocalDay, now: Date = .now) -> String {
        relativeDay(for: day.startDate(in: calendar), now: now).capitalizedFirstLetter(locale: locale)
    }

    /// The full reading of a parsed deadline, so the user can check it before applying:
    /// "Friday, Nov 27, 3:00 PM" / "27 noy, cümə, 15:00" (each language's own order).
    public func deadlinePreview(_ deadline: Deadline, now: Date = .now) -> String {
        let date = deadline.day.startDate(in: calendar)
        var style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
            .weekday(.wide)
            .day()
            .month(.abbreviated)
        if deadline.day.year != calendar.component(.year, from: now) {
            style = style.year()
        }
        let day = date.formatted(style).capitalizedFirstLetter(locale: locale)
        guard let time = deadline.time else { return day }
        return "\(day), \(self.time(time))"
    }

    /// When a task was completed: "today", "yesterday", otherwise a short date.
    public func completedDay(_ date: Date, now: Date = .now) -> String {
        switch dayDistance(from: now, to: date) {
        case 0: localized("today")
        case -1: localized("yesterday")
        default: shortDate(date, now: now)
        }
    }

    /// When a note last changed, for its list row (plan 020): the time today, "yesterday",
    /// otherwise a short date.
    public func noteMoment(_ date: Date, now: Date = .now) -> String {
        switch dayDistance(from: now, to: date) {
        case 0: date.formatted(Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone).hour().minute())
        case -1: localized("yesterday")
        default: shortDate(date, now: now)
        }
    }

    // MARK: - Documents

    /// A date written out for a document, which is read later and elsewhere:
    /// "5 December 2026" / "5 dekabr 2026" — never "tomorrow" (plan 006, Q10).
    public func fullDate(_ date: Date) -> String {
        date.formatted(
            Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone).day().month(.wide).year()
        )
    }

    /// A deadline written out for a document: the full date and, when it has one, the time.
    public func fullDeadline(_ deadline: Deadline) -> String {
        let day = fullDate(deadline.day.startDate(in: calendar))
        guard let time = deadline.time else { return day }
        return "\(day), \(self.time(time))"
    }

    /// A moment not long ago, for a line like "Last backup: today 14:02": the day as in
    /// `completedDay`, then the time.
    public func recentMoment(_ date: Date, now: Date = .now) -> String {
        let time = date.formatted(Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone).hour().minute())
        return dayAndTime(completedDay(date, now: now), time)
    }

    private func dayAndTime(_ day: String, _ time: String) -> String {
        var resource = LocalizedStringResource(
            "deadline.dayAndTime",
            defaultValue: "\(day) \(time)",
            bundle: .atURL(Bundle.module.bundleURL)
        )
        resource.locale = locale
        return String(localized: resource)
    }

    // MARK: - Numbers

    /// A whole number with the language's grouping, e.g. "1,234" or "1.234".
    public func number(_ value: Int) -> String {
        value.formatted(.number.locale(locale))
    }

    /// Whole calendar days from `start` to `end`; negative when `end` is earlier.
    func dayDistance(from start: Date, to end: Date) -> Int {
        let from = calendar.startOfDay(for: start)
        let to = calendar.startOfDay(for: end)
        return calendar.dateComponents([.day], from: from, to: to).day ?? 0
    }

    private func localized(_ key: String.LocalizationValue) -> String {
        var resource = LocalizedStringResource(key, bundle: .atURL(Bundle.module.bundleURL))
        resource.locale = locale
        return String(localized: resource)
    }
}

extension String {
    /// The string with only its first letter uppercased, in the given language
    /// ("cümə" → "Cümə"; in Azerbaijani "iyun" → "İyun").
    func capitalizedFirstLetter(locale: Locale) -> String {
        guard let first else { return self }
        return String(first).uppercased(with: locale) + dropFirst()
    }
}
