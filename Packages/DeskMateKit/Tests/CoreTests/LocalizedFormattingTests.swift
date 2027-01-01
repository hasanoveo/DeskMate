import Foundation
import Testing
@testable import Core

@Suite struct LocalizedFormattingTests {
    static let utc = TimeZone(identifier: "UTC")!
    // Thursday, 26 November 2026, 10:00 UTC.
    static let now = Date(timeIntervalSince1970: 1_795_687_200)

    let en = LocalizedFormatting(locale: Locale(identifier: "en"), timeZone: utc)
    let az = LocalizedFormatting(locale: Locale(identifier: "az"), timeZone: utc)

    func day(_ offset: Int, hour: Int = 0) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = Self.utc
        let start = calendar.startOfDay(for: Self.now)
        return calendar.date(byAdding: DateComponents(day: offset, hour: hour), to: start)!
    }

    @Test func fixtureIsThursday() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = Self.utc
        #expect(calendar.component(.weekday, from: Self.now) == 5)
    }

    @Test(arguments: [
        (0, "today", "bu gün"),
        (1, "tomorrow", "sabah"),
        (2, "Saturday", "şənbə"),
        (6, "Wednesday", "çərşənbə"),
        (-1, "1 day overdue", "1 gün gecikib"),
        (-3, "3 days overdue", "3 gün gecikib"),
    ])
    func relativeDay(offset: Int, english: String, azerbaijani: String) {
        #expect(en.relativeDay(for: day(offset, hour: 15), now: Self.now) == english)
        #expect(az.relativeDay(for: day(offset, hour: 15), now: Self.now) == azerbaijani)
    }

    @Test func todayIgnoresTimeOfDay() {
        #expect(en.relativeDay(for: day(0, hour: 0), now: Self.now) == "today")
        #expect(en.relativeDay(for: day(0, hour: 23), now: Self.now) == "today")
    }

    @Test func laterThanAWeekIsAShortDate() {
        #expect(en.relativeDay(for: day(7), now: Self.now) == "Dec 3")
        #expect(az.relativeDay(for: day(7), now: Self.now) == "3 dek")
    }

    @Test func otherYearShowsTheYear() {
        #expect(en.shortDate(day(40), now: Self.now) == "Jan 5, 2027")
        #expect(az.shortDate(day(40), now: Self.now) == "5 yan 2027")
    }

    @Test func numbersUseLanguageGrouping() {
        #expect(en.number(1234567) == "1,234,567")
        #expect(az.number(1234567) == "1.234.567")
    }
}
