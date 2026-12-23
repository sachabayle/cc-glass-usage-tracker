import SwiftUI
import CCUsageCore

/// Progress ring with the percentage in its center; title and reset time below.
struct LimitRingView: View {
    let title: String
    let limit: RateLimit
    let health: UsageHealth
    let dimmed: Bool
    /// `true` for the 5-hour window (HH:mm format), `false` for weekly (day HH:mm).
    let shortFormat: Bool

    var body: some View {
        VStack(spacing: 2) {
            ZStack {
                Circle()
                    .stroke(Color.primary.opacity(0.2), lineWidth: 8)
                Circle()
                    .trim(from: 0, to: progressValue)
                    .stroke(Color(hex: health.colorHex), style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.easeOut(duration: 0.4), value: progressValue)
                Text(percentText)
                    .font(.system(size: 19, weight: .semibold, design: .rounded))
                    .monospacedDigit()
            }
            .frame(width: 84, height: 84)
            .padding(.bottom, 10)

            Text(title)
                .font(.system(size: 12, weight: .medium))
            Text(resetsText)
                .font(.system(size: 11))
                .foregroundStyle(.primary.opacity(0.8))
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity)
        .opacity(dimmed ? 0.55 : 1.0)
        .accessibilityElement(children: .combine)
    }

    private var percentText: String {
        guard let pct = limit.usedPercentage else { return "n/a" }
        return "\(Int(pct.rounded()))%"
    }

    private var progressValue: Double {
        guard let pct = limit.usedPercentage else { return 0 }
        return min(max(pct / 100.0, 0), 1)
    }

    private var resetsText: String {
        guard let resets = limit.resetsAt else {
            return limit.isAvailable ? "resets —" : "not available"
        }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = shortFormat ? "HH:mm" : "EEE HH:mm"
        return "resets \(f.string(from: resets))"
    }
}
