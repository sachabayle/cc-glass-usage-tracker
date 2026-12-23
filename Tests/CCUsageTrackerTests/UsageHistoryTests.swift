import XCTest
@testable import CCUsageCore

final class UsageHistoryTests: XCTestCase {
    private let reset = Date(timeIntervalSince1970: 1_798_002_600)

    func testKeepsHighestValueOfAWindow() {
        var h = UsageHistory()
        h.record(fiveHour: 40, resetsAt: reset, sevenDay: 3)
        h.record(fiveHour: 61, resetsAt: reset.addingTimeInterval(-0.6), sevenDay: 5)
        h.record(fiveHour: 26, resetsAt: reset, sevenDay: nil)
        XCTAssertEqual(h.windows.count, 1)
        XCTAssertEqual(h.windows.first?.fiveHour, 61)
        XCTAssertEqual(h.windows.first?.sevenDay, 5)
        XCTAssertEqual(h.windows.first?.resetsAt, reset)
    }

    func testWeeklyFigureFollowsTheLatestValue() {
        var h = UsageHistory()
        h.record(fiveHour: 26, resetsAt: reset, sevenDay: 18)
        h.record(fiveHour: 61, resetsAt: reset, sevenDay: 1)   // the week reset in between
        h.record(fiveHour: 26, resetsAt: reset, sevenDay: 18)  // older reading seen again
        XCTAssertEqual(h.windows.first?.sevenDay, 1)
    }

    func testManualResetEndsTheWindowEarly() {
        var h = UsageHistory()
        h.record(fiveHour: 100, resetsAt: reset, sevenDay: 8)
        h.record(fiveHour: 3, resetsAt: reset.addingTimeInterval(200 * 60), sevenDay: 0)  // reset 100 min early
        h.record(fiveHour: 5, resetsAt: reset.addingTimeInterval(900 * 60), sevenDay: 1)  // next day, no overlap
        XCTAssertEqual(h.windows.map(h.end), [reset.addingTimeInterval(-100 * 60),
                                              reset.addingTimeInterval(200 * 60),
                                              reset.addingTimeInterval(900 * 60)])
    }

    func testIgnoresUnusedOrUnknownWindows() {
        var h = UsageHistory()
        h.record(fiveHour: 0, resetsAt: reset, sevenDay: 3)
        h.record(fiveHour: 12, resetsAt: nil, sevenDay: 3)
        h.record(fiveHour: nil, resetsAt: reset, sevenDay: 3)
        XCTAssertEqual(h.windows.count, 0)
    }

    func testGroupsByStartDayInOrder() {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        let midnight = utc.startOfDay(for: reset)
        var h = UsageHistory()
        h.record(fiveHour: 20, resetsAt: midnight.addingTimeInterval(12 * 3600), sevenDay: nil)
        h.record(fiveHour: 10, resetsAt: midnight.addingTimeInterval(6 * 3600), sevenDay: nil)
        h.record(fiveHour: 30, resetsAt: midnight.addingTimeInterval(2 * 3600), sevenDay: nil)  // started the day before
        let days = h.byDay(utc)
        XCTAssertEqual(days[midnight]?.map(\.fiveHour), [10, 20])
        XCTAssertEqual(days[midnight.addingTimeInterval(-86400)]?.map(\.fiveHour), [30])
    }

    func testStreakCountsDaysInARow() {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        let noon = utc.startOfDay(for: reset).addingTimeInterval(12 * 3600)
        func day(_ n: Double) -> Date { noon.addingTimeInterval(n * 86400) }
        var h = UsageHistory()
        XCTAssertEqual(h.streak(on: noon, utc), 0)
        for n in [-4.0, -2, -1] { h.record(fiveHour: 10, resetsAt: day(n), sevenDay: nil) }
        XCTAssertEqual(h.streak(on: noon, utc), 2)      // nothing yet today: still alive
        XCTAssertEqual(h.streak(on: day(1), utc), 0)    // today ended without usage
        h.record(fiveHour: 5, resetsAt: day(0), sevenDay: nil)
        XCTAssertEqual(h.streak(on: noon, utc), 3)
    }

    func testSlotsOfADay() {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        let midnight = utc.startOfDay(for: reset)
        func hour(_ h: Double) -> Date { midnight.addingTimeInterval(h * 3600) }
        var h = UsageHistory()
        h.record(fiveHour: 9, resetsAt: hour(-3), sevenDay: nil)   // over before today
        h.record(fiveHour: 20, resetsAt: hour(2), sevenDay: nil)   // started yesterday evening
        h.record(fiveHour: 100, resetsAt: hour(9), sevenDay: nil)  // cut short at 7:00 by a manual reset
        h.record(fiveHour: 3, resetsAt: hour(12), sevenDay: nil)   // running
        let slots = h.slots(on: hour(8), activeUntil: hour(12), utc)
        XCTAssertEqual(slots.map(\.start), [hour(-3), hour(4), hour(7), hour(12), hour(17), hour(22)])
        XCTAssertEqual(slots.map(\.end), [hour(2), hour(7), hour(12), hour(17), hour(22), hour(27)])
        XCTAssertEqual(slots.map(\.used), [20, 100, 3, nil, nil, nil])
        XCTAssertEqual(h.slots(on: hour(8), activeUntil: nil, utc).count, 3)
    }
}
