import XCTest
@testable import CCUsageCore

final class LiveUsageTests: XCTestCase {
    private func parse(_ s: String) -> UsageSnapshot? {
        LiveUsage.parse(Data(s.utf8), now: Date(timeIntervalSince1970: 1))
    }

    func testReadsBothWindowsAndIgnoresOtherLines() {
        let snap = parse("""
        {"type":"system","subtype":"init"}
        {"type":"control_response","response":{"subtype":"success","request_id":"usage","response":{"rate_limits":{"five_hour":{"utilization":37,"resets_at":"2026-12-23T05:10:00+00:00"},"seven_day":{"utilization":4,"resets_at":"2026-12-30T01:00:00.123456+00:00"}}}}}
        """)
        XCTAssertEqual(snap?.fiveHour.usedPercentage, 37)
        XCTAssertEqual(snap?.fiveHour.resetsAt, Date(timeIntervalSince1970: 1_798_002_600))
        XCTAssertEqual(snap?.sevenDay.usedPercentage, 4)
        XCTAssertNotNil(snap?.sevenDay.resetsAt)
        XCTAssertEqual(snap?.updatedAt, Date(timeIntervalSince1970: 1))
    }

    func testWindowWithoutResetIsStillAvailable() {
        let snap = parse(#"{"type":"control_response","response":{"response":{"rate_limits":{"five_hour":{"utilization":0,"resets_at":null},"seven_day":null}}}}"#)
        XCTAssertEqual(snap?.fiveHour.usedPercentage, 0)
        XCTAssertNil(snap?.fiveHour.resetsAt)
        XCTAssertNil(snap?.sevenDay.usedPercentage)
    }

    func testTellsAnIncompatibleClaudeCodeFromOtherFailures() {
        func incompatible(_ s: String) -> Bool { LiveUsage.isIncompatible(Data(s.utf8)) }
        // Command changed or removed, reply renamed, no reply at all.
        XCTAssertEqual(incompatible(#"{"type":"control_response","response":{"subtype":"error","error":"Unsupported control request subtype: get_usage","error_code":"unsupported_request"}}"#), true)
        XCTAssertEqual(incompatible(#"{"type":"control_response","response":{"subtype":"success","response":{"limits":{}}}}"#), true)
        XCTAssertEqual(incompatible(#"{"type":"control_response","response":{"subtype":"success","response":{"rate_limits":{"five_hour":{"used":37}}}}}"#), true)
        XCTAssertEqual(incompatible(""), true)
        // Signed out, another error, an unused window, normal.
        XCTAssertEqual(incompatible(#"{"type":"control_response","response":{"subtype":"success","response":{"rate_limits_available":false,"rate_limits":null}}}"#), false)
        XCTAssertEqual(incompatible(#"{"type":"control_response","response":{"subtype":"error","error":"network"}}"#), false)
        XCTAssertEqual(incompatible(#"{"type":"control_response","response":{"response":{"rate_limits":{"five_hour":null,"seven_day":null}}}}"#), false)
        XCTAssertEqual(incompatible(#"{"type":"control_response","response":{"response":{"rate_limits":{"five_hour":{"utilization":37}}}}}"#), false)
    }

    func testNoRateLimitsReturnsNil() {
        XCTAssertNil(parse(""))
        XCTAssertNil(parse("not json"))
        XCTAssertNil(parse(#"{"type":"control_response","response":{"subtype":"error","error":"x"}}"#))
        XCTAssertNil(parse(#"{"type":"control_response","response":{"response":{"rate_limits":null}}}"#))
    }
}
