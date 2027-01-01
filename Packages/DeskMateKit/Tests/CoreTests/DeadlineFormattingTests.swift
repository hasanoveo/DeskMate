import Foundation
import Testing
@testable import Core

/// "Now" is Thursday, 26 November 2026, 10:00 UTC (same fixture as `LocalizedFormattingTests`).
@Suite struct DeadlineFormattingTests {
    static let utc = TimeZone(identifier: "UTC")!
    static let now = Date(timeIntervalSince1970: 1_795_687_200)
    static let today = LocalDay(year: 2026, month: 11, day: 26)!

    let en = LocalizedFormatting(locale: Locale(identifier: "en"), timeZone: utc)
    let az = LocalizedFormatting(locale: Locale(identifier: "az"), timeZone: utc)

    func deadline(_ offset: Int, _ hour: Int? = nil, _ minute: Int = 0) -> Deadline {
        Deadline(day: Self.today.adding(days: offset), time: hour.flatMap { TimeOfDay(hour: $0, minute: minute) })
    }

    /// Formatters may use narrow no-break spaces ("3:00 PM"); compare with plain spaces.
    func plain(_ text: String) -> String {
        text.replacingOccurrences(of: "\u{202F}", with: " ").replacingOccurrences(of: "\u{00A0}", with: " ")
    }

    @Test func timesFollowTheLanguage() {
        #expect(plain(en.time(TimeOfDay(hour: 15)!)) == "3:00 PM")
        #expect(az.time(TimeOfDay(hour: 15)!) == "15:00")
        #expect(az.time(TimeOfDay(hour: 9, minute: 5)!) == "09:05")
    }

    @Test(arguments: [
        (0, nil, "today", "bu gün"),
        (0, 15, "today 3:00 PM", "bu gün 15:00"),
        (0, 9, "today 9:00 AM", "bu gün 09:00"), // passed: the color shows it is late
        (1, nil, "tomorrow", "sabah"),
        (1, 9, "tomorrow 9:00 AM", "sabah 09:00"),
        (1, 15, "tomorrow 3:00 PM", "sabah 15:00"),
        (2, 15, "Saturday 3:00 PM", "şənbə 15:00"),
        (9, 14, "Dec 5 2:00 PM", "5 dek 14:00"),
        (-3, 15, "3 days overdue", "3 gün gecikib"),
        (-1, nil, "1 day overdue", "1 gün gecikib"),
    ] as [(Int, Int?, String, String)])
    func listRowDeadlines(offset: Int, hour: Int?, english: String, azerbaijani: String) {
        #expect(plain(en.deadline(deadline(offset, hour), now: Self.now)) == english)
        #expect(az.deadline(deadline(offset, hour), now: Self.now) == azerbaijani)
    }

    @Test func dayHeadingsAreCapitalized() {
        #expect(en.dayHeading(Self.today.adding(days: 1), now: Self.now) == "Tomorrow")
        #expect(az.dayHeading(Self.today.adding(days: 1), now: Self.now) == "Sabah")
        #expect(az.dayHeading(Self.today.adding(days: 6), now: Self.now) == "Çərşənbə")
        #expect(en.dayHeading(Self.today.adding(days: 9), now: Self.now) == "Dec 5")
        #expect(az.dayHeading(Self.today.adding(days: 9), now: Self.now) == "5 dek")
    }

    @Test func azerbaijaniCapitalizesDottedI() {
        #expect("iyun".capitalizedFirstLetter(locale: Locale(identifier: "az")) == "İyun")
        #expect("iyun".capitalizedFirstLetter(locale: Locale(identifier: "en")) == "Iyun")
    }

    @Test func previewSpellsOutTheDay() {
        #expect(plain(en.deadlinePreview(deadline(1, 15), now: Self.now)) == "Friday, Nov 27, 3:00 PM")
        // Azerbaijani puts the weekday last, as the language's date format does.
        #expect(az.deadlinePreview(deadline(1, 15), now: Self.now) == "27 noy, cümə, 15:00")
        #expect(en.deadlinePreview(deadline(1), now: Self.now) == "Friday, Nov 27")
        #expect(az.deadlinePreview(deadline(40), now: Self.now).contains("2027"))
        #expect(!en.deadlinePreview(deadline(1), now: Self.now).contains("2026"))
    }

    @Test func completedDays() {
        let hour: TimeInterval = 3600
        #expect(en.completedDay(Self.now.addingTimeInterval(-hour), now: Self.now) == "today")
        #expect(az.completedDay(Self.now.addingTimeInterval(-24 * hour), now: Self.now) == "dünən")
        #expect(en.completedDay(Self.now.addingTimeInterval(-24 * hour), now: Self.now) == "yesterday")
        #expect(en.completedDay(Self.now.addingTimeInterval(-72 * hour), now: Self.now) == "Nov 23")
        #expect(az.completedDay(Self.now.addingTimeInterval(-72 * hour), now: Self.now) == "23 noy")
    }

    /// Plan 020: a note's row shows the time when it changed today.
    @Test func noteMoments() {
        let hour: TimeInterval = 3600
        #expect(az.noteMoment(Self.now.addingTimeInterval(-hour), now: Self.now) == "09:00")
        #expect(plain(en.noteMoment(Self.now.addingTimeInterval(-hour), now: Self.now)) == "9:00 AM")
        #expect(az.noteMoment(Self.now.addingTimeInterval(-24 * hour), now: Self.now) == "dünən")
        #expect(en.noteMoment(Self.now.addingTimeInterval(-72 * hour), now: Self.now) == "Nov 23")
    }
}
