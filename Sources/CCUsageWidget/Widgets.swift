import CCUsageCore
import SwiftUI
import WidgetKit

@main
struct CCUsageWidgets: WidgetBundle {
    var body: some Widget {
        UsageWidget()
        StreakWidget()
    }
}

struct UsageWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "usage", provider: Provider()) { UsageWidgetView(entry: $0) }
            .configurationDisplayName("Claude usage")
            .description("How much of your 5-hour and weekly limits you have used.")
            .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct StreakWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "streak", provider: Provider()) { StreakWidgetView(entry: $0) }
            .configurationDisplayName("Claude streak")
            .description("How many days in a row you have used Claude.")
            .supportedFamilies([.systemSmall])
    }
}

/// Reads what the app last saved. The app asks for a reload when a figure
/// changes; the 15 minutes are for when macOS skips one.
struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry {
        Entry(date: Date(), latest: nil, history: UsageHistory())
    }

    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        completion(entry(at: Date()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        let now = Date(), current = entry(at: now)
        let today = Calendar.current.startOfDay(for: now)
        // What is shown also changes when a limit resets and when the day does.
        let changes = [current.latest?.fiveHour.resetsAt, current.latest?.sevenDay.resetsAt,
                       Calendar.current.date(byAdding: .day, value: 1, to: today),
                       Calendar.current.date(byAdding: .day, value: 2, to: today)]
            .compactMap { $0 }.filter { $0 > now }.sorted()
        let later = changes.map { Entry(date: $0, latest: current.latest, history: current.history) }
        completion(Timeline(entries: [current] + later, policy: .after(now.addingTimeInterval(15 * 60))))
    }

    private func entry(at date: Date) -> Entry {
        // In the sandbox, the usual home directory is the widget's own container.
        let home = URL(fileURLWithPath: String(cString: getpwuid(getuid()).pointee.pw_dir))
        return Entry(date: date,
                     latest: TrackerFile.latest.load(UsageSnapshot.self, home: home),
                     history: TrackerFile.history.load(UsageHistory.self, home: home) ?? UsageHistory())
    }
}
