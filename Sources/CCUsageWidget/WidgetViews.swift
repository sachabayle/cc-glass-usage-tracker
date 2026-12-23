import CCUsageCore
import SwiftUI
import WidgetKit

struct Entry: TimelineEntry {
    let date: Date
    let latest: UsageSnapshot?
    let history: UsageHistory

    /// Nil once the limit has reset and the app hasn't reported since.
    func used(_ limit: RateLimit?) -> Double? {
        if let resetsAt = limit?.resetsAt, resetsAt <= date { return nil }
        return limit?.usedPercentage
    }
}

struct UsageWidgetView: View {
    let entry: Entry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            if family == .systemMedium {
                HStack {
                    ring(entry.latest?.fiveHour, "5 hours", resetText(entry.latest?.fiveHour, "HH:mm"))
                    ring(entry.latest?.sevenDay, "Week", resetText(entry.latest?.sevenDay, "EEE HH:mm"))
                }
            } else {
                ring(entry.latest?.fiveHour, resetText(entry.latest?.fiveHour, "HH:mm"),
                     "Week \(percent(entry.used(entry.latest?.sevenDay)))")
            }
        }
        .containerBackground(.background, for: .widget)
    }

    private func ring(_ limit: RateLimit?, _ title: String, _ subtitle: String) -> some View {
        let used = entry.used(limit)
        return VStack(spacing: 2) {
            ZStack {
                Circle().stroke(.primary.opacity(0.15), lineWidth: 8)
                Circle().trim(from: 0, to: min((used ?? 0) / 100, 1))
                    .stroke(Color(hex: UsageHealth(percentage: used.map { $0 / 100 }).colorHex),
                            style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .widgetAccentable()
                Text(percent(used))
                    .font(.system(size: 20, weight: .semibold, design: .rounded))
                    .monospacedDigit()
            }
            .frame(width: 80, height: 80)
            .padding(.bottom, 8)
            Text(title).font(.system(size: 12, weight: .medium))
            Text(subtitle)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        }
        .monospacedDigit()
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func resetText(_ limit: RateLimit?, _ pattern: String) -> String {
        if entry.used(limit) == nil { return "waiting for data" }
        return limit?.resetsAt.map { "resets \(format($0, pattern))" } ?? "not started"
    }

    private func percent(_ used: Double?) -> String {
        used.map { "\(Int($0.rounded()))%" } ?? "–"
    }
}

struct StreakWidgetView: View {
    let entry: Entry

    var body: some View {
        let calendar = Calendar.current
        let used = entry.history.byDay(calendar)
        let streak = entry.history.streak(on: entry.date, calendar)
        let today = calendar.startOfDay(for: entry.date)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: "flame.fill")
                    .font(.system(size: 28))
                    .foregroundStyle(streak > 0 ? AnyShapeStyle(.orange) : AnyShapeStyle(.tertiary))
                    .widgetAccentable()
                Text("\(streak)").font(.system(size: 42, weight: .bold, design: .rounded))
            }
            Text(streak == 1 ? "day in a row" : "days in a row")
                .font(.system(size: 13, weight: .medium))
            Spacer(minLength: 8)
            HStack(spacing: 0) {
                ForEach(-6..<1, id: \.self) { offset in
                    let day = calendar.date(byAdding: .day, value: offset, to: today)!
                    VStack(spacing: 4) {
                        Circle()
                            .fill(used[day] == nil ? AnyShapeStyle(.primary.opacity(0.15))
                                                   : AnyShapeStyle(Color(hex: UsageHealth.ok.colorHex)))
                            .frame(width: 11, height: 11)
                            .widgetAccentable()
                        Text(format(day, "EEEEE")).font(.system(size: 9)).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .containerBackground(.background, for: .widget)
    }
}

private func format(_ date: Date, _ pattern: String) -> String {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.dateFormat = pattern
    return f.string(from: date)
}

private extension Color {
    init(hex: String) {
        let v = Int(hex, radix: 16) ?? 0
        self.init(red: Double(v >> 16 & 0xFF) / 255, green: Double(v >> 8 & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}
