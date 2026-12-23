import SwiftUI
import CCUsageCore

/// What the menu bar item shows, chosen by right-clicking it.
enum MenuBarStyle: String, CaseIterable {
    case ring = "Ring"
    case ringAndPercentage = "Ring and percentage"
    case percentage = "Percentage"

    var imagePosition: NSControl.ImagePosition {
        switch self {
        case .ring: .imageOnly
        case .ringAndPercentage: .imageLeading
        case .percentage: .noImage
        }
    }
}

/// The compact item shown in the macOS menu bar:
/// 5-hour progress ring · 5-hour percentage.
struct MenuBarLabel {
    let snapshot: UsageSnapshot?
    let isStale: Bool
    let health: UsageHealth

    var text: String {
        guard let pct = snapshot?.fiveHour.usedPercentage else { return "–" }
        return "\(Int(pct.rounded()))%"
    }

    /// Gray when the data is stale.
    var ringImage: NSImage {
        let progress = min(max((snapshot?.fiveHour.usedPercentage ?? 0) / 100, 0), 1)
        let color = NSColor(Color(hex: (isStale ? .unavailable : health).colorHex))
        return NSImage(size: NSSize(width: 16, height: 16), flipped: false) { rect in
            let center = NSPoint(x: rect.midX, y: rect.midY)
            func stroke(_ fraction: Double, _ color: NSColor) {
                let path = NSBezierPath()
                path.appendArc(withCenter: center, radius: 6, startAngle: 90,
                               endAngle: 90 - 360 * fraction, clockwise: true)
                path.lineWidth = 3
                color.setStroke()
                path.stroke()
            }
            stroke(1, .labelColor.withAlphaComponent(0.25))
            if progress > 0 { stroke(progress, color) }
            return true
        }
    }

    var accessibilityLabel: String {
        guard let snapshot, let f = snapshot.fiveHour.usedPercentage else {
            return "Claude usage unavailable"
        }
        let w = snapshot.sevenDay.usedPercentage ?? -1
        return "Claude 5-hour \(Int(f)) percent, weekly \(w >= 0 ? "\(Int(w)) percent" : "unavailable")\(isStale ? ", stale" : "")"
    }
}

// MARK: - Hex color helper

extension Color {
    init(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("#") { s.removeFirst() }
        var v: UInt64 = 0
        Scanner(string: s).scanHexInt64(&v)
        let r = Double((v >> 16) & 0xFF) / 255
        let g = Double((v >> 8) & 0xFF) / 255
        let b = Double(v & 0xFF) / 255
        self.init(red: r, green: g, blue: b)
    }
}
