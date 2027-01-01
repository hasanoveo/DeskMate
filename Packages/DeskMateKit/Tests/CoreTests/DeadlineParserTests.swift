import Foundation
import Testing
@testable import Core

/// "Now" is Thursday, 26 November 2026, 12:00 in Baku.
@Suite struct DeadlineParserTests {
    static let baku = TimeZone(identifier: "Asia/Baku")!
    static let parser = DeadlineParser(timeZone: baku)
    static let now: Date = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = baku
        return calendar.date(from: DateComponents(year: 2026, month: 11, day: 26, hour: 12))!
    }()

    /// The parsed deadline as `"YYYY-MM-DD"` or `"YYYY-MM-DD HH:mm"`, or `nil`.
    static func parsed(_ text: String) -> String? {
        guard let deadline = parser.parse(text, now: now) else { return nil }
        return [deadline.day.storageString, deadline.time?.storageString].compactMap { $0 }.joined(separator: " ")
    }

    @Test(arguments: [
        ("bu gün", "2026-11-26"), ("Bu Gün", "2026-11-26"), ("bugün", "2026-11-26"), ("today", "2026-11-26"),
        ("sabah", "2026-11-27"), ("sabaha", "2026-11-27"), ("Tomorrow", "2026-11-27"),
        ("birigün", "2026-11-28"), ("o biri gün", "2026-11-28"), ("day after tomorrow", "2026-11-28"),
    ])
    func namedDays(_ text: String, _ expected: String) {
        #expect(Self.parsed(text) == expected)
    }

    @Test(arguments: [
        ("cümə", "2026-11-27"), ("cüməyə", "2026-11-27"), ("gələn cümə", "2026-11-27"), ("cume", "2026-11-27"),
        ("şənbə", "2026-11-28"), ("bazar", "2026-11-29"),
        ("bazar ertəsi", "2026-11-30"), ("bazar ertəsinə", "2026-11-30"),
        ("çərşənbə axşamı", "2026-12-01"), ("çərşənbə", "2026-12-02"), ("cersenbe", "2026-12-02"),
        // Today is Thursday: its own name means next week.
        ("cümə axşamı", "2026-12-03"), ("thursday", "2026-12-03"),
        ("friday", "2026-11-27"), ("Fri", "2026-11-27"), ("next friday", "2026-11-27"), ("on friday", "2026-11-27"),
        ("sat", "2026-11-28"), ("sunday", "2026-11-29"), ("mon", "2026-11-30"),
        ("tuesday", "2026-12-01"), ("wed", "2026-12-02"),
    ])
    func weekdays(_ text: String, _ expected: String) {
        #expect(Self.parsed(text) == expected)
    }

    @Test(arguments: [
        ("gələn həftə", "2026-11-30"), ("gələn həftəyə", "2026-11-30"), ("next week", "2026-11-30"),
        ("3 gün sonra", "2026-11-29"), ("3 gündən sonra", "2026-11-29"), ("in 3 days", "2026-11-29"),
        ("bir həftə sonra", "2026-12-03"), ("in a week", "2026-12-03"),
        ("2 həftə sonra", "2026-12-10"), ("in 2 weeks", "2026-12-10"),
        ("1 ay sonra", "2026-12-26"), ("in 1 month", "2026-12-26"),
        ("in 40 days", "2027-01-05"),
    ])
    func relativeDays(_ text: String, _ expected: String) {
        #expect(Self.parsed(text) == expected)
    }

    @Test(arguments: [
        ("5 dekabr", "2026-12-05"), ("5 dek", "2026-12-05"), ("5 dekabra", "2026-12-05"),
        ("dec 5", "2026-12-05"), ("December 5th", "2026-12-05"), ("5 Dec", "2026-12-05"),
        ("5 dek 2027", "2027-12-05"), ("1 mart", "2027-03-01"), ("march 1st", "2027-03-01"),
        ("sept 3", "2027-09-03"), ("26 noyabr", "2026-11-26"), ("1 yanvar", "2027-01-01"),
        ("5.12", "2026-12-05"), ("05.12.2027", "2027-12-05"), ("5/12", "2026-12-05"), ("5.12.27", "2027-12-05"),
        ("25.11", "2027-11-25"), ("2027-01-15", "2027-01-15"),
    ])
    func dates(_ text: String, _ expected: String) {
        #expect(Self.parsed(text) == expected)
    }

    @Test(arguments: [
        // Now is 12:00: later times are today, earlier ones tomorrow.
        ("15:00", "2026-11-26 15:00"), ("15", "2026-11-26 15:00"), ("saat 15", "2026-11-26 15:00"),
        ("3pm", "2026-11-26 15:00"), ("3 pm", "2026-11-26 15:00"), ("at 3pm", "2026-11-26 15:00"),
        ("9:30", "2026-11-27 09:30"), ("9:30am", "2026-11-27 09:30"), ("11am", "2026-11-27 11:00"),
        ("12am", "2026-11-27 00:00"), ("23:59", "2026-11-26 23:59"),
    ])
    func timesAlone(_ text: String, _ expected: String) {
        #expect(Self.parsed(text) == expected)
    }

    @Test(arguments: [
        ("sabah 15:00", "2026-11-27 15:00"), ("sabah saat 15", "2026-11-27 15:00"),
        ("sabah saat 15:00-da", "2026-11-27 15:00"), ("15:00 sabah", "2026-11-27 15:00"),
        ("cümə 9:30", "2026-11-27 09:30"), ("5 dek 14:00", "2026-12-05 14:00"), ("5 dek 15", "2026-12-05 15:00"),
        ("bu gün 9:00", "2026-11-26 09:00"),
        ("tomorrow 3pm", "2026-11-27 15:00"), ("tomorrow at 3 pm", "2026-11-27 15:00"),
        ("friday 9:30am", "2026-11-27 09:30"), ("dec 5, 2pm", "2026-12-05 14:00"),
        ("  sabah   15:00  ", "2026-11-27 15:00"),
    ])
    func dayAndTime(_ text: String, _ expected: String) {
        #expect(Self.parsed(text) == expected)
    }

    @Test(arguments: [
        "", "   ", "hesabat", "sabah hesabat", "sabah cümə", "15:00 16:00",
        "32.12", "31.02", "25:00", "13pm", "0am", "12:5", "iyu 5", "in days", "0 gün sonra",
        "gələn", "15.30",
    ])
    func notUnderstood(_ text: String) {
        #expect(Self.parsed(text) == nil)
    }
}
