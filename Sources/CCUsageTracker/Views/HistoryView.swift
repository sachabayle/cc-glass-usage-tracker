import SwiftUI
import CCUsageCore

/// Usage calendar: the more usage, the brighter the day. Clicking a day lists
/// its 5-hour windows. The Day view lists today's, with the ones to come.
struct HistoryView: View {
    enum Zoom: String, CaseIterable {
        case day = "Day", week = "Week", month = "Month", fourMonths = "4 months"
    }

    let history: UsageHistory
    /// When the running 5-hour window ends, nil if there is none.
    let activeUntil: Date?
    @ObservedObject var settings: SettingsStore

    @AppStorage("historyZoom") private var chosenZoom: Zoom?
    @AppStorage("historyOpen") private var isOpen = true
    @State private var selectedDay: Date?

    private let calendar = Calendar.current

    /// Until one is picked, the widest zoom the history can fill, so a new user
    /// doesn't open an empty calendar.
    private var zoom: Zoom {
        if let chosenZoom { return chosenZoom }
        let age = Date().timeIntervalSince(history.windows.first?.start ?? Date()) / 86400
        return age < 7 ? .week : age < 35 ? .month : .fourMonths
    }

    var body: some View {
        let days = history.byDay(calendar)
        VStack(alignment: .leading, spacing: 10) {
            zoomPicker
            if isOpen {
                switch zoom {
                case .day: daySlots
                case .week: dayGrid(from: day(-6, from: today), rows: 1, days)
                case .month: dayGrid(from: day(-28, from: startOfWeek), rows: 5, days)
                case .fourMonths: heatmap(days)
                }
                if zoom != .day, let selectedDay {
                    detail(selectedDay, days[selectedDay] ?? [])
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .gesture(MagnifyGesture().onEnded { pinch in
            guard isOpen else { return }
            let all = Zoom.allCases, i = all.firstIndex(of: zoom)!
            if pinch.magnification > 1.1, i > 0 { chosenZoom = all[i - 1] }
            if pinch.magnification < 0.9, i < all.count - 1 { chosenZoom = all[i + 1] }
        })
    }

    private var zoomPicker: some View {
        HStack(spacing: 2) {
            ForEach(Zoom.allCases, id: \.self) { level in
                let isShown = isOpen && level == zoom
                // Clicking the open one again closes the calendar.
                Button {
                    isOpen = !isShown
                    if isOpen { chosenZoom = level } else { selectedDay = nil }
                } label: {
                    Text(level.rawValue)
                        .font(.system(size: 10, weight: isShown ? .semibold : .regular))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(.primary.opacity(isShown ? 0.18 : 0), in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isShown ? .isSelected : [])
            }
        }
    }

    // MARK: - Calendar

    private var today: Date { calendar.startOfDay(for: Date()) }
    private var startOfWeek: Date { calendar.dateInterval(of: .weekOfYear, for: today)!.start }

    private func day(_ offset: Int, from date: Date) -> Date {
        calendar.date(byAdding: .day, value: offset, to: date)!
    }

    /// Seven numbered days per row, weekdays on top.
    private func dayGrid(from first: Date, rows: Int, _ days: [Date: [UsageWindow]]) -> some View {
        VStack(spacing: 4) {
            HStack(spacing: 4) {
                ForEach(0..<7, id: \.self) { column in
                    Text(format(day(column, from: first), "EEE")).font(.system(size: 9)).frame(width: 32)
                }
            }
            ForEach(0..<rows, id: \.self) { row in
                HStack(spacing: 4) {
                    ForEach(0..<7, id: \.self) { column in
                        let date = day(row * 7 + column, from: first)
                        cell(date, days, width: 32, height: 24, radius: 6) {
                            Text(format(date, "d")).font(.system(size: 11, weight: date == today ? .bold : .regular))
                        }
                    }
                }
            }
        }
    }

    /// GitHub-style: one column per week. 18 columns fill the panel's 248 points.
    private func heatmap(_ days: [Date: [UsageWindow]]) -> some View {
        let gap: CGFloat = 2.9
        return HStack(alignment: .top, spacing: gap) {
            ForEach(0..<18, id: \.self) { column in
                let week = day((column - 17) * 7, from: startOfWeek)
                VStack(spacing: gap) {
                    Color.clear.frame(width: 11, height: 11)
                        .overlay(alignment: .leading) {
                            // Above the first week that starts in the month; the
                            // last column has no room for it.
                            if column < 17, !calendar.isDate(week, equalTo: day(-7, from: week), toGranularity: .month) {
                                Text(format(week, "MMM")).font(.system(size: 9)).fixedSize()
                            }
                        }
                    ForEach(0..<7, id: \.self) { row in
                        cell(day(row, from: week), days, width: 11, height: 11, radius: 2.5) { EmptyView() }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func cell(_ date: Date, _ days: [Date: [UsageWindow]], width: CGFloat, height: CGFloat,
                      radius: CGFloat, @ViewBuilder label: () -> some View) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        if date > today {
            Color.clear.frame(width: width, height: height)
        } else {
            Button {
                selectedDay = selectedDay == date ? nil : date
            } label: {
                shape.fill(color(days[date] ?? []))
                    .overlay { label() }
                    .overlay { if date == selectedDay { shape.strokeBorder(.primary, lineWidth: 1.5) } }
                    .frame(width: width, height: height)
            }
            .buttonStyle(.plain)
            .help(format(date, "EEE d MMM"))
            .accessibilityLabel(format(date, "EEEE d MMMM"))
        }
    }

    /// Four levels, from the day's windows added up: 100 is one full window.
    private func color(_ windows: [UsageWindow]) -> Color {
        let total = windows.map(\.fiveHour).reduce(0, +)
        let green = Color(hex: UsageHealth.ok.colorHex)
        switch total {
        case 0: return .primary.opacity(0.15)
        case ..<50: return green.opacity(0.35)
        case ..<100: return green.opacity(0.55)
        case ..<200: return green.opacity(0.78)
        default: return green
        }
    }

    // MARK: - Slots

    private var daySlots: some View {
        // With none running, the next one could start now. Claude's own start
        // times fall on tens of minutes.
        let now = Date(timeIntervalSince1970: (Date().timeIntervalSince1970 / 600).rounded(.down) * 600)
        let slots = history.slots(on: today, activeUntil: activeUntil ?? now, calendar)
        return VStack(alignment: .leading, spacing: 7) {
            ForEach(slots, id: \.start) { slot in
                slotRow(slot)
                    .fontWeight(slot.end == activeUntil?.roundedToMinute ? .semibold : .regular)
                    .opacity(slot.used == nil ? 0.7 : 1)
            }
        }
        .font(.system(size: 11))
        .monospacedDigit()
    }

    private func slotRow(_ slot: DaySlot) -> some View {
        HStack(spacing: 8) {
            Text("\(format(slot.start, "HH:mm")) – \(format(slot.end, "HH:mm"))")
                .frame(width: 80, alignment: .leading)
            bar(slot.used.map { $0 / 100 })
            Text(slot.used.map { "\(Int($0.rounded()))%" } ?? "–")
                .fontWeight(.semibold)
                .frame(width: 34, alignment: .trailing)
        }
    }


    private func detail(_ day: Date, _ windows: [UsageWindow]) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text(format(day, "EEE d MMM")).fontWeight(.semibold)
                Spacer()
                if let week = windows.last?.sevenDay {
                    Text("week \(Int(week.rounded()))%").foregroundStyle(.primary.opacity(0.8))
                }
            }
            if windows.isEmpty {
                Text("No usage recorded").foregroundStyle(.primary.opacity(0.8))
            }
            ForEach(windows, id: \.resetsAt) { window in
                slotRow(history.slot(for: window))
            }
        }
        .font(.system(size: 11))
        .monospacedDigit()
    }

    private func bar(_ fraction: Double?) -> some View {
        let health = UsageHealth(percentage: fraction, warnAt: settings.warnThreshold, dangerAt: settings.dangerThreshold)
        return GeometryReader { geo in
            Capsule().fill(.primary.opacity(0.2))
            if let fraction {
                Capsule().fill(Color(hex: health.colorHex)).frame(width: max(5, geo.size.width * min(fraction, 1)))
            }
        }
        .frame(height: 5)
    }

    private func format(_ date: Date, _ pattern: String) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = pattern
        return f.string(from: date)
    }
}
