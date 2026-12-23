import Foundation

public struct UsageAlert: Equatable {
    public let title: String
    public let body: String
}

/// Decides when to notify: when a limit passes 80% or 90%, and when one that
/// had passed 80% starts over. The first reading only sets the starting point,
/// so relaunching the app never repeats an alert.
public struct UsageAlerts {
    private static let thresholds: [Double] = [80, 90]
    private var last: [String: RateLimit] = [:]

    public init() {}

    public mutating func check(_ snapshot: UsageSnapshot) -> [UsageAlert] {
        [check("5-hour", snapshot.fiveHour, resetFormat: "HH:mm"),
         check("weekly", snapshot.sevenDay, resetFormat: "EEE HH:mm")].compactMap { $0 }
    }

    private mutating func check(_ name: String, _ limit: RateLimit, resetFormat: String) -> UsageAlert? {
        guard let used = limit.usedPercentage else { return nil }
        guard let before = last[name], let usedBefore = before.usedPercentage else {
            last[name] = limit
            return nil
        }
        let sameWindow = before.resetsAt?.roundedToMinute == limit.resetsAt?.roundedToMinute
        // Usage only grows within a window: a lower value is an older reading.
        if sameWindow && used <= usedBefore { return nil }
        last[name] = limit

        let percent = "\(Int(used.rounded()))%"
        if !sameWindow, usedBefore >= Self.thresholds[0], used < Self.thresholds[0] {
            return UsageAlert(title: "Your Claude \(name) limit has reset", body: "You're now at \(percent).")
        }
        let start = sameWindow ? usedBefore : 0
        guard Self.thresholds.contains(where: { start < $0 && used >= $0 }) else { return nil }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = resetFormat
        return UsageAlert(title: "Claude \(name) limit at \(percent)",
                          body: limit.resetsAt.map { "Resets \(f.string(from: $0))." } ?? "")
    }
}
