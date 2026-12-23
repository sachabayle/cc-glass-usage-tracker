import XCTest
@testable import CCUsageCore

final class UsageAlertsTests: XCTestCase {
    private let reset = Date(timeIntervalSince1970: 1_798_002_600)

    private func titles(_ alerts: inout UsageAlerts, _ fiveHour: Double?, _ resetsAt: Date?, week: Double? = 10) -> [String] {
        alerts.check(UsageSnapshot(fiveHour: RateLimit(usedPercentage: fiveHour, resetsAt: resetsAt),
                                   sevenDay: RateLimit(usedPercentage: week, resetsAt: reset),
                                   updatedAt: Date(), model: nil, sessionId: nil)).map(\.title)
    }

    func testAlertsOnceAtEachThreshold() {
        var a = UsageAlerts()
        XCTAssertEqual(titles(&a, 70, reset), [])
        XCTAssertEqual(titles(&a, 79, reset), [])
        XCTAssertEqual(titles(&a, 81, reset), ["Claude 5-hour limit at 81%"])
        XCTAssertEqual(titles(&a, 85, reset), [])
        XCTAssertEqual(titles(&a, 78, reset), [])  // older reading
        XCTAssertEqual(titles(&a, 85, reset), [])
        XCTAssertEqual(titles(&a, 90, reset.addingTimeInterval(0.6)), ["Claude 5-hour limit at 90%"])
        XCTAssertEqual(titles(&a, 100, reset), [])
    }

    func testFirstReadingNeverAlerts() {
        var a = UsageAlerts()
        XCTAssertEqual(titles(&a, 95, reset), [])
        XCTAssertEqual(titles(&a, 96, reset), [])
    }

    func testJumpPastBothThresholdsAlertsOnce() {
        var a = UsageAlerts()
        _ = titles(&a, 50, reset)
        XCTAssertEqual(titles(&a, 93, reset), ["Claude 5-hour limit at 93%"])
    }

    func testResetAlertsOnlyAfterHeavyUse() {
        var a = UsageAlerts()
        _ = titles(&a, 100, reset)
        XCTAssertEqual(titles(&a, 0, nil), ["Your Claude 5-hour limit has reset"])  // not used again yet
        XCTAssertEqual(titles(&a, 3, reset.addingTimeInterval(12000)), [])
        XCTAssertEqual(titles(&a, 0, nil), [])  // was only at 3%
        XCTAssertEqual(titles(&a, nil, nil), [])
    }

    func testWeeklyLimitAlertsToo() {
        var a = UsageAlerts()
        _ = titles(&a, 10, reset, week: 79)
        XCTAssertEqual(titles(&a, 10, reset, week: 80), ["Claude weekly limit at 80%"])
    }
}
