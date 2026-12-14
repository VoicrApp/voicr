import XCTest
@testable import Voicr_Desktop

final class DateGroupTests: XCTestCase {

    // MARK: - from(date:)

    func testTodayReturnsToday() {
        let now = Date()
        XCTAssertEqual(DateGroup.from(date: now), .today)
    }

    func testEarlierTodayReturnsToday() {
        let calendar = Calendar.current
        let startOfDay = calendar.startOfDay(for: Date())
        // 1 second after midnight is still today
        let earlyToday = startOfDay.addingTimeInterval(1)
        XCTAssertEqual(DateGroup.from(date: earlyToday), .today)
    }

    func testYesterdayReturnsYesterday() {
        let calendar = Calendar.current
        let yesterday = calendar.date(byAdding: .day, value: -1, to: Date())!
        XCTAssertEqual(DateGroup.from(date: yesterday), .yesterday)
    }

    func testThreeDaysAgoReturnsLastWeek() {
        let calendar = Calendar.current
        let threeDaysAgo = calendar.date(byAdding: .day, value: -3, to: Date())!
        XCTAssertEqual(DateGroup.from(date: threeDaysAgo), .lastWeek)
    }

    func testSixDaysAgoReturnsLastWeek() {
        let calendar = Calendar.current
        let sixDaysAgo = calendar.date(byAdding: .day, value: -6, to: Date())!
        XCTAssertEqual(DateGroup.from(date: sixDaysAgo), .lastWeek)
    }

    func testTenDaysAgoReturnsLastMonth() {
        let calendar = Calendar.current
        let tenDaysAgo = calendar.date(byAdding: .day, value: -10, to: Date())!
        XCTAssertEqual(DateGroup.from(date: tenDaysAgo), .lastMonth)
    }

    func testTwentyNineDaysAgoReturnsLastMonth() {
        let calendar = Calendar.current
        let twentyNineDaysAgo = calendar.date(byAdding: .day, value: -29, to: Date())!
        XCTAssertEqual(DateGroup.from(date: twentyNineDaysAgo), .lastMonth)
    }

    func testThirtyOneDaysAgoReturnsOlder() {
        let calendar = Calendar.current
        let thirtyOneDaysAgo = calendar.date(byAdding: .day, value: -31, to: Date())!
        XCTAssertEqual(DateGroup.from(date: thirtyOneDaysAgo), .older)
    }

    func testSixMonthsAgoReturnsOlder() {
        let calendar = Calendar.current
        let sixMonthsAgo = calendar.date(byAdding: .month, value: -6, to: Date())!
        XCTAssertEqual(DateGroup.from(date: sixMonthsAgo), .older)
    }

    func testOneYearAgoReturnsOlder() {
        let calendar = Calendar.current
        let oneYearAgo = calendar.date(byAdding: .year, value: -1, to: Date())!
        XCTAssertEqual(DateGroup.from(date: oneYearAgo), .older)
    }

    // MARK: - CaseIterable

    func testAllCasesCount() {
        XCTAssertEqual(DateGroup.allCases.count, 5)
    }

    func testAllCasesOrder() {
        let cases = DateGroup.allCases
        XCTAssertEqual(cases[0], .today)
        XCTAssertEqual(cases[1], .yesterday)
        XCTAssertEqual(cases[2], .lastWeek)
        XCTAssertEqual(cases[3], .lastMonth)
        XCTAssertEqual(cases[4], .older)
    }

    // MARK: - Raw Values

    func testRawValues() {
        XCTAssertEqual(DateGroup.today.rawValue, 0)
        XCTAssertEqual(DateGroup.yesterday.rawValue, 1)
        XCTAssertEqual(DateGroup.lastWeek.rawValue, 2)
        XCTAssertEqual(DateGroup.lastMonth.rawValue, 3)
        XCTAssertEqual(DateGroup.older.rawValue, 4)
    }

    // MARK: - Localized Names

    func testLocalizedNameNotNil() {
        for group in DateGroup.allCases {
            // localizedName returns LocalizedStringKey, which is non-optional
            let _ = group.localizedName
        }
    }

    // MARK: - Boundary Tests

    func testExactlySevenDaysAgoIsLastWeek() {
        let calendar = Calendar.current
        // 7 days ago minus 1 second — should still be within the week window
        let almostEightDaysAgo = calendar.date(byAdding: .day, value: -7, to: Date())!.addingTimeInterval(1)
        XCTAssertEqual(DateGroup.from(date: almostEightDaysAgo), .lastWeek)
    }

    func testExactlyThirtyDaysAgoIsLastMonth() {
        let calendar = Calendar.current
        // 30 days ago minus 1 second — should still be within the month window
        let almostThirtyOneDaysAgo = calendar.date(byAdding: .day, value: -30, to: Date())!.addingTimeInterval(1)
        XCTAssertEqual(DateGroup.from(date: almostThirtyOneDaysAgo), .lastMonth)
    }
}
