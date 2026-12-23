import Foundation

/// One 5-hour window and the highest usage seen in it.
public struct UsageWindow: Codable, Equatable {
    public let resetsAt: Date
    public internal(set) var fiveHour: Double   // 0–100
    public internal(set) var sevenDay: Double?  // weekly usage reached by then

    public var start: Date { resetsAt.addingTimeInterval(-5 * 3600) }
}

/// A 5-hour slot of a day. `used` is nil for the ones still to come.
public struct DaySlot: Equatable {
    public let start: Date
    public let end: Date
    public let used: Double?
}

/// Every 5-hour window seen so far, oldest first. The usage endpoint only knows
/// the current window, so the app has to keep past ones itself.
public struct UsageHistory: Codable, Equatable {
    public private(set) var windows: [UsageWindow] = []

    public init() {}

    /// Usage only grows within a window, so the highest value is the latest one.
    /// The weekly figure follows it, since that one can reset mid-window.
    public mutating func record(fiveHour: Double?, resetsAt: Date?, sevenDay: Double?) {
        guard let fiveHour, fiveHour > 0, let resetsAt else { return }
        let reset = resetsAt.roundedToMinute
        if let i = windows.firstIndex(where: { $0.resetsAt == reset }) {
            guard fiveHour >= windows[i].fiveHour else { return }
            windows[i].fiveHour = fiveHour
            windows[i].sevenDay = sevenDay ?? windows[i].sevenDay
        } else {
            windows.append(UsageWindow(resetsAt: reset, fiveHour: fiveHour, sevenDay: sevenDay))
            windows.sort { $0.resetsAt < $1.resetsAt }
        }
    }

    /// A manual reset ends a window early: the next one starts before this one's
    /// reset time.
    func end(of window: UsageWindow) -> Date {
        let next = windows.first { $0.resetsAt > window.resetsAt }
        return min(window.resetsAt, next?.start ?? window.resetsAt)
    }

    /// Windows grouped by the day they started.
    public func byDay(_ calendar: Calendar) -> [Date: [UsageWindow]] {
        Dictionary(grouping: windows) { calendar.startOfDay(for: $0.start) }
    }

    public func slot(for window: UsageWindow) -> DaySlot {
        DaySlot(start: window.start, end: end(of: window), used: window.fiveHour)
    }

    /// All the slots of a day: the windows that touch it, then the ones that
    /// would follow the running window, which ends at `activeUntil`.
    public func slots(on date: Date, activeUntil: Date?, _ calendar: Calendar) -> [DaySlot] {
        let day = calendar.dateInterval(of: .day, for: date)!
        var slots = windows.map(slot)
            .filter { $0.end > day.start && $0.start < day.end }
        var next = activeUntil?.roundedToMinute ?? day.end
        while next < day.end {
            slots.append(DaySlot(start: next, end: next.addingTimeInterval(5 * 3600), used: nil))
            next = slots.last!.end
        }
        return slots
    }

    /// Days in a row with usage, up to `date`. A day without any yet doesn't
    /// break the streak until it is over.
    public func streak(on date: Date, _ calendar: Calendar) -> Int {
        let used = byDay(calendar)
        func before(_ day: Date) -> Date { calendar.date(byAdding: .day, value: -1, to: day)! }
        var day = calendar.startOfDay(for: date)
        if used[day] == nil { day = before(day) }
        var count = 0
        while used[day] != nil {
            count += 1
            day = before(day)
        }
        return count
    }
}

extension Date {
    /// The reported reset time can move by a second or so between readings.
    public var roundedToMinute: Date {
        Date(timeIntervalSince1970: (timeIntervalSince1970 / 60).rounded() * 60)
    }
}
