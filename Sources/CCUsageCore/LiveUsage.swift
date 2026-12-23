import Foundation

/// Decodes the Claude Code CLI's reply to a `get_usage` control request: one
/// JSON object per line, of which the `control_response` carries the account's
/// rate limits.
public enum LiveUsage {
    private struct Line: Decodable {
        let type: String
        let response: Envelope?
    }
    private struct Envelope: Decodable { let response: Payload? }
    private struct Payload: Decodable { let rate_limits: Limits? }
    private struct Limits: Decodable {
        let five_hour: Window?
        let seven_day: Window?
    }
    private struct Window: Decodable {
        let utilization: Double?
        let resets_at: String?
    }

    /// Returns nil when the output carries no rate limits (signed out, offline,
    /// API plan).
    public static func parse(_ output: Data, now: Date = Date()) -> UsageSnapshot? {
        let limits = output.split(separator: UInt8(ascii: "\n")).lazy
            .compactMap { try? JSONDecoder().decode(Line.self, from: Data($0)) }
            .first { $0.type == "control_response" }?
            .response?.response?.rate_limits
        guard let limits, limits.five_hour != nil || limits.seven_day != nil else { return nil }
        return UsageSnapshot(
            fiveHour: rateLimit(limits.five_hour),
            sevenDay: rateLimit(limits.seven_day),
            updatedAt: now,
            model: nil,
            sessionId: nil
        )
    }

    /// Whether the CLI answered in a way this app can't read, because its version
    /// changed or lacks `get_usage`. Being signed out or offline doesn't count.
    public static func isIncompatible(_ output: Data) -> Bool {
        let reply = output.split(separator: UInt8(ascii: "\n")).lazy
            .compactMap { try? JSONSerialization.jsonObject(with: Data($0)) as? [String: Any] }
            .first { $0["type"] as? String == "control_response" }?["response"] as? [String: Any]
        guard let reply else { return true }
        if reply["subtype"] as? String == "error" {
            return reply["error_code"] as? String == "unsupported_request"
        }
        guard let limits = (reply["response"] as? [String: Any])?["rate_limits"] else { return true }
        if limits is NSNull { return false }
        return !["five_hour", "seven_day"].contains { name in
            let window = (limits as? [String: Any])?[name]
            return window is NSNull || (window as? [String: Any])?["utilization"] != nil
        }
    }

    private static func rateLimit(_ window: Window?) -> RateLimit {
        RateLimit(usedPercentage: window?.utilization,
                  resetsAt: window?.resets_at.flatMap(date))
    }

    private static func date(_ string: String) -> Date? {
        let f = ISO8601DateFormatter()
        if let d = f.date(from: string) { return d }
        f.formatOptions.insert(.withFractionalSeconds)
        return f.date(from: string)
    }
}
