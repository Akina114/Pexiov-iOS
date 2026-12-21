import Foundation
import Testing
@testable import PexiovCore

@Suite struct SearchPeriodTests {

    private let calendar: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        return cal
    }()

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    @Test func allReturnsNil() {
        let today = date(2026, 3, 10)
        #expect(SearchPeriod.range(SearchPeriod.all, today: today, calendar: calendar) == nil)
        #expect(SearchPeriod.range(99, today: today, calendar: calendar) == nil)
    }

    @Test func weekMonthYearCoverExpectedRanges() {
        let today = date(2026, 3, 10)
        #expect(SearchPeriod.range(SearchPeriod.week, today: today, calendar: calendar) == SearchPeriod.Range(start: "2026-03-03", end: "2026-03-10"))
        #expect(SearchPeriod.range(SearchPeriod.month, today: today, calendar: calendar) == SearchPeriod.Range(start: "2026-02-10", end: "2026-03-10"))
        #expect(SearchPeriod.range(SearchPeriod.year, today: today, calendar: calendar) == SearchPeriod.Range(start: "2025-03-10", end: "2026-03-10"))
    }
}
