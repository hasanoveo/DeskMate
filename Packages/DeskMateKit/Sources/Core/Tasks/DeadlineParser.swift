import Foundation

/// Reads a deadline written in everyday words: "sabah 15:00", "cümə", "5 dek",
/// "in 3 days", "tomorrow 3pm" (Plan 002).
///
/// Azerbaijani and English are both understood whatever the interface language (T6).
/// Letters are compared without diacritics, so "cume" works like "cümə", and the
/// common dative endings ("sabaha", "cüməyə", "5 dekabra") are accepted.
/// Numeric dates are always day first: "5.12" is 5 December.
/// The whole text must be understood; any unknown word gives `nil`.
public struct DeadlineParser: Sendable {
    public let calendar: Calendar

    public init(timeZone: TimeZone = .current) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        self.calendar = calendar
    }

    public func parse(_ text: String, now: Date) -> Deadline? {
        let tokens = Self.tokens(of: text)
        guard !tokens.isEmpty else { return nil }
        let today = LocalDay(now, calendar: calendar)

        var day: LocalDay?
        var time: TimeOfDay?
        var index = 0
        while index < tokens.count {
            if day == nil, let (found, used) = parseDay(tokens, at: index, today: today) {
                day = found
                index += used
            } else if time == nil, let (found, used) = Self.parseTime(tokens, at: index) {
                time = found
                index += used
            } else if Self.fillers.contains(tokens[index]) {
                index += 1
            } else {
                return nil
            }
        }

        switch (day, time) {
        case let (day?, time):
            return Deadline(day: day, time: time)
        case let (nil, time?):
            // A time alone means today, or tomorrow when that time has already passed.
            let candidate = Deadline(day: today, time: time)
            return candidate.isOverdue(at: now, calendar: calendar)
                ? Deadline(day: today.adding(days: 1), time: time)
                : candidate
        case (nil, nil):
            return nil
        }
    }

    // MARK: - Words

    /// Words that carry no meaning of their own: "saat 15", "at 3pm", "on friday".
    static let fillers: Set<String> = ["saat", "at", "on", "by"]

    /// Prefixes that do not change the result: "gələn cümə" and "next friday" are the next Friday anyway.
    static let nextWords: Set<String> = ["gelen", "next"]

    /// Dative and ablative endings accepted after a word: "sabaha", "cüməyə", "dekabra", "gündən".
    static let endings = ["", "a", "e", "ya", "ye", "na", "ne", "dan", "den", "ndan", "nden"]

    /// Fixed day phrases, folded, with their distance from today.
    static let relativeDays: [([String], Int)] = [
        (["bu", "gun"], 0), (["bugun"], 0), (["today"], 0),
        (["sabah"], 1), (["tomorrow"], 1),
        (["o", "biri", "gun"], 2), (["birigun"], 2), (["day", "after", "tomorrow"], 2),
    ]

    /// Weekday phrases, folded, with `Calendar` weekday numbers (1 = Sunday).
    /// Longer phrases come first so "cümə axşamı" wins over "cümə".
    static let weekdays: [([String], Int)] = [
        (["bazar", "ertesi"], 2), (["cersenbe", "axsami"], 3), (["cume", "axsami"], 5),
        (["cersenbe"], 4), (["cume"], 6), (["senbe"], 7), (["bazar"], 1),
        (["monday"], 2), (["mon"], 2),
        (["tuesday"], 3), (["tues"], 3), (["tue"], 3),
        (["wednesday"], 4), (["wed"], 4),
        (["thursday"], 5), (["thurs"], 5), (["thur"], 5), (["thu"], 5),
        (["friday"], 6), (["fri"], 6),
        (["saturday"], 7), (["sat"], 7),
        (["sunday"], 1), (["sun"], 1),
    ]

    /// Month names, folded, AZ and EN. Any unambiguous prefix of three or more letters works.
    static let months: [(String, Int)] = [
        ("yanvar", 1), ("fevral", 2), ("mart", 3), ("aprel", 4), ("may", 5), ("iyun", 6),
        ("iyul", 7), ("avqust", 8), ("sentyabr", 9), ("oktyabr", 10), ("noyabr", 11), ("dekabr", 12),
        ("january", 1), ("february", 2), ("march", 3), ("april", 4), ("june", 6),
        ("july", 7), ("august", 8), ("september", 9), ("october", 10), ("november", 11), ("december", 12),
    ]

    enum Unit { case day, week, month }

    static let units: [(String, Unit)] = [
        ("gun", .day), ("day", .day), ("days", .day),
        ("hefte", .week), ("week", .week), ("weeks", .week),
        ("ay", .month), ("month", .month), ("months", .month),
    ]

    static let wordNumbers: [String: Int] = ["bir": 1, "a": 1, "an": 1, "one": 1]

    // MARK: - Days

    private func parseDay(_ tokens: [String], at start: Int, today: LocalDay) -> (LocalDay, Int)? {
        // "gələn həftə" / "next week": next Monday.
        if Self.nextWords.contains(tokens[start]), start + 1 < tokens.count,
           Self.matches(tokens[start + 1], word: "hefte") || tokens[start + 1] == "week" {
            return (nextWeekday(2, after: today), 2)
        }
        // "gələn cümə" / "next friday".
        if Self.nextWords.contains(tokens[start]), start + 1 < tokens.count,
           let (weekday, used) = Self.match(Self.weekdays, in: tokens, at: start + 1) {
            return (nextWeekday(weekday, after: today), used + 1)
        }
        if let (offset, used) = Self.match(Self.relativeDays, in: tokens, at: start) {
            return (today.adding(days: offset), used)
        }
        if let (weekday, used) = Self.match(Self.weekdays, in: tokens, at: start) {
            return (nextWeekday(weekday, after: today), used)
        }
        if let found = parseRelative(tokens, at: start, today: today) {
            return found
        }
        if let found = parseNumericDate(tokens[start], today: today) {
            return (found, 1)
        }
        return parseNamedDate(tokens, at: start, today: today)
    }

    /// The next given weekday after `today`; today itself never counts ("bu gün" exists for that).
    private func nextWeekday(_ weekday: Int, after today: LocalDay) -> LocalDay {
        let current = calendar.component(.weekday, from: today.startDate(in: calendar))
        let ahead = (weekday - current + 7) % 7
        return today.adding(days: ahead == 0 ? 7 : ahead)
    }

    /// "3 gün sonra", "bir həftə sonra", "in 3 days", "in a week".
    private func parseRelative(_ tokens: [String], at start: Int, today: LocalDay) -> (LocalDay, Int)? {
        func amount(_ token: String) -> Int? { Int(token) ?? Self.wordNumbers[token] }
        func unit(_ token: String) -> Unit? {
            Self.units.first { Self.matches(token, word: $0.0) }?.1
        }

        if tokens[start] == "in", start + 2 < tokens.count,
           let count = amount(tokens[start + 1]), let unit = unit(tokens[start + 2]) {
            return add(count, unit, to: today).map { ($0, 3) }
        }
        if start + 2 < tokens.count, tokens[start + 2] == "sonra",
           let count = amount(tokens[start]), let unit = unit(tokens[start + 1]) {
            return add(count, unit, to: today).map { ($0, 3) }
        }
        return nil
    }

    private func add(_ count: Int, _ unit: Unit, to day: LocalDay) -> LocalDay? {
        guard (1...999).contains(count) else { return nil }
        let start = day.startDate(in: calendar)
        let component: Calendar.Component = switch unit {
        case .day: .day
        case .week: .weekOfYear
        case .month: .month
        }
        return calendar.date(byAdding: component, value: count, to: start).map { LocalDay($0, calendar: calendar) }
    }

    /// "5.12", "05.12.2027", "5/12", "2027-01-15".
    private func parseNumericDate(_ token: String, today: LocalDay) -> LocalDay? {
        let iso = token.split(separator: "-", omittingEmptySubsequences: false)
        if iso.count == 3, iso[0].count == 4 {
            return LocalDay(storageString: token)
        }
        let parts = token.split(whereSeparator: { $0 == "." || $0 == "/" }).map(String.init)
        guard (2...3).contains(parts.count),
              parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.isASCII) }),
              let day = Int(parts[0]), let month = Int(parts[1]),
              parts[0].count <= 2, parts[1].count <= 2
        else { return nil }
        if parts.count == 3 {
            guard let year = Self.year(parts[2]) else { return nil }
            return LocalDay(year: year, month: month, day: day)
        }
        return upcoming(day: day, month: month, today: today)
    }

    /// "5 dekabr", "5 dek 2027", "dec 5", "December 5th".
    private func parseNamedDate(_ tokens: [String], at start: Int, today: LocalDay) -> (LocalDay, Int)? {
        guard start + 1 < tokens.count else { return nil }
        let day: Int
        let month: Int
        if let number = Self.dayNumber(tokens[start]), let named = Self.month(tokens[start + 1]) {
            (day, month) = (number, named)
        } else if let named = Self.month(tokens[start]), let number = Self.dayNumber(tokens[start + 1]) {
            (day, month) = (number, named)
        } else {
            return nil
        }
        if start + 2 < tokens.count, let year = Self.year(tokens[start + 2]), tokens[start + 2].count == 4 {
            return LocalDay(year: year, month: month, day: day).map { ($0, 3) }
        }
        return upcoming(day: day, month: month, today: today).map { ($0, 2) }
    }

    /// The day this year, or next year when it has already passed this year.
    private func upcoming(day: Int, month: Int, today: LocalDay) -> LocalDay? {
        guard let thisYear = LocalDay(year: today.year, month: month, day: day) else {
            // 29 February in a non-leap year: try next year only.
            return LocalDay(year: today.year + 1, month: month, day: day)
        }
        return thisYear >= today ? thisYear : LocalDay(year: today.year + 1, month: month, day: day)
    }

    static func dayNumber(_ token: String) -> Int? {
        var digits = token
        for suffix in ["st", "nd", "rd", "th"] where digits.hasSuffix(suffix) {
            digits.removeLast(suffix.count)
        }
        guard (1...2).contains(digits.count), let value = Int(digits), (1...31).contains(value) else { return nil }
        return value
    }

    static func year(_ token: String) -> Int? {
        guard token.allSatisfy(\.isASCII), let value = Int(token) else { return nil }
        switch token.count {
        case 2: return 2000 + value
        case 4: return value
        default: return nil
        }
    }

    /// A month from a full name, a name with an ending ("dekabra"), or an unambiguous prefix ("dek", "sept").
    static func month(_ token: String) -> Int? {
        let exact = months.filter { matches(token, word: $0.0) }.map(\.1)
        if let month = exact.first, Set(exact).count == 1 { return month }
        guard token.count >= 3 else { return nil }
        let prefixed = Set(months.filter { $0.0.hasPrefix(token) }.map(\.1))
        return prefixed.count == 1 ? prefixed.first : nil
    }

    // MARK: - Time

    /// "15:00", "9:30", "15", "3pm", "3 pm", "9:30am".
    static func parseTime(_ tokens: [String], at start: Int) -> (TimeOfDay, Int)? {
        var token = tokens[start]
        var used = 1
        var meridiem: String?
        for suffix in ["am", "pm"] where token.hasSuffix(suffix) {
            meridiem = suffix
            token.removeLast(2)
        }
        if meridiem == nil, start + 1 < tokens.count, ["am", "pm"].contains(tokens[start + 1]) {
            meridiem = tokens[start + 1]
            used = 2
        }

        let parts = token.split(separator: ":", omittingEmptySubsequences: false)
        guard (1...2).contains(parts.count),
              parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.isASCII) }),
              parts[0].count <= 2,
              var hour = Int(parts[0])
        else { return nil }
        var minute = 0
        if parts.count == 2 {
            guard parts[1].count == 2, let value = Int(parts[1]) else { return nil }
            minute = value
        }

        if let meridiem {
            guard (1...12).contains(hour) else { return nil }
            hour = hour % 12 + (meridiem == "pm" ? 12 : 0)
        }
        return TimeOfDay(hour: hour, minute: minute).map { ($0, used) }
    }

    // MARK: - Text

    /// Folded words: lowercased, without diacritics ("Cümə" → "cume"), split on spaces
    /// and commas, with AZ endings after a hyphen dropped ("15:00-da" → "15:00").
    static func tokens(of text: String) -> [String] {
        TextFolding.fold(text)
            .split(whereSeparator: { $0.isWhitespace || $0 == "," })
            .map { word in
                let parts = word.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
                if parts.count == 2, !parts[1].isEmpty, parts[1].allSatisfy(\.isLetter) {
                    return String(parts[0])
                }
                return String(word)
            }
            .filter { !$0.isEmpty }
    }

    /// Whether `token` is `word`, possibly with one of the accepted endings.
    static func matches(_ token: String, word: String) -> Bool {
        guard token.hasPrefix(word) else { return false }
        return endings.contains(String(token.dropFirst(word.count)))
    }

    /// Matches a multi-word phrase at `start`; only its last word may carry an ending.
    static func match(_ phrases: [([String], Int)], in tokens: [String], at start: Int) -> (Int, Int)? {
        for (words, value) in phrases where start + words.count <= tokens.count {
            let candidate = tokens[start..<(start + words.count)]
            let leading = zip(candidate.dropLast(), words.dropLast()).allSatisfy { $0 == $1 }
            if leading, matches(candidate.last!, word: words.last!) {
                return (value, words.count)
            }
        }
        return nil
    }
}
