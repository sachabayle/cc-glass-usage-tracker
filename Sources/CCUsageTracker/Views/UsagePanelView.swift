import SwiftUI
import CCUsageCore

/// The expanded popover shown when the menu bar item is clicked.
struct UsagePanelView: View {
    @ObservedObject var store: UsageStore
    @ObservedObject var openRouter: OpenRouterService
    @ObservedObject var settings: SettingsStore

    @Environment(\.colorScheme) private var colorScheme

    @State private var installError: String?
    @State private var installing = false

    var body: some View {
        VStack(spacing: 18) {
            header

            if let snapshot = store.snapshot {
                HStack(spacing: 0) {
                    LimitRingView(
                        title: "5 hours",
                        limit: snapshot.fiveHour,
                        health: UsageHealth(percentage: snapshot.fiveHour.usedPercentage.map { $0/100 },
                                            warnAt: settings.warnThreshold, dangerAt: settings.dangerThreshold),
                        dimmed: store.isStale,
                        shortFormat: true
                    )
                    LimitRingView(
                        title: "Week",
                        limit: snapshot.sevenDay,
                        health: UsageHealth(percentage: snapshot.sevenDay.usedPercentage.map { $0/100 },
                                            warnAt: settings.warnThreshold, dangerAt: settings.dangerThreshold),
                        dimmed: store.isStale,
                        shortFormat: false
                    )
                }

                if store.isStale, store.isIncompatible {
                    incompatible
                } else if store.isStale {
                    staleBanner
                }

                HistoryView(history: store.history,
                            activeUntil: store.snapshot?.fiveHour.resetsAt.flatMap { $0 > Date() ? $0 : nil },
                            settings: settings)
            } else if store.isIncompatible {
                incompatible
            } else if store.bridgeInstalled, !store.bridgeActivated {
                bridgeBypassed
            } else if store.bridgeInstalled {
                waitingForSession
            } else {
                installPrompt
            }

            if openRouter.hasApiKey {
                openRouterCard
            }
        }
        .padding(16)
        .frame(width: 280)
        // A plain color: glass recolors `.primary` text, halo included.
        .foregroundStyle(colorScheme == .dark ? Color.white : .black)
        .panelBackground()
        .task {
            store.refresh()
            store.refreshLive()
            if openRouter.hasApiKey { await openRouter.refresh() }
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack {
            HStack(spacing: 8) {
                icon
                VStack(alignment: .leading, spacing: 1) {
                    Text("Claude Code")
                        .font(.system(size: 13, weight: .semibold))
                    Text(updatedText)
                        .font(.system(size: 10))
                        .foregroundStyle(.primary.opacity(0.8))
                }
            }
            Spacer()
            Button {
                store.refresh()
                store.refreshLive()
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 11, weight: .medium))
            }
            .glassButton()
            .buttonBorderShape(.circle)
        }
    }

    /// The Claude mark, taken from the installed Claude app.
    @ViewBuilder
    private var icon: some View {
        if let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.anthropic.claudefordesktop") {
            if let mark = NSImage(contentsOf: app.appendingPathComponent("Contents/Resources/TrayIconTemplate@3x.png")) {
                Image(nsImage: mark)
                    .resizable()
                    .renderingMode(.template)
                    .foregroundStyle(Color(hex: "d97757"))
                    .frame(width: 34, height: 34)
            } else {
                Image(nsImage: NSWorkspace.shared.icon(forFile: app.path))
                    .resizable()
                    .frame(width: 26, height: 26)
            }
        }
    }

    private var updatedText: String {
        guard let scanned = store.snapshot?.updatedAt else { return "no data yet" }
        let ago = Int(-scanned.timeIntervalSinceNow.rounded())
        if ago < 60 { return "updated \(ago)s ago" }
        if ago < 3600 { return "updated \(ago / 60)m ago" }
        return "updated \(ago / 3600)h ago"
    }

    // MARK: - States

    private var staleBanner: some View {
        HStack(spacing: 6) {
            Image(systemName: "clock.badge.exclamationmark")
                .font(.system(size: 10))
            Text("Last updated \(staleText) ago · couldn't reach Claude")
                .font(.system(size: 10))
        }
        .foregroundStyle(.primary.opacity(0.8))
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 8))
    }

    private var incompatible: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.yellow)
                Text("Can't read your usage")
                    .font(.system(size: 12, weight: .semibold))
            }
            Text("Your version of Claude Code doesn't work with this app. An update probably changed it. Get the latest version of both.")
                .font(.system(size: 11))
                .fixedSize(horizontal: false, vertical: true)
            Link("Check for a new version of this app ↗",
                 destination: URL(string: "https://github.com/sachabayle/cc-glass-usage-tracker")!)
                .font(.system(size: 11, weight: .semibold))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var staleText: String {
        guard let updated = store.snapshot?.updatedAt else { return "—" }
        let ago = Int(-updated.timeIntervalSinceNow.rounded())
        if ago < 3600 { return "\(ago / 60)m" }
        return "\(ago / 3600)h"
    }

    private var bridgeBypassed: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.yellow)
                Text("Bridge bypassed")
                    .font(.system(size: 12, weight: .semibold))
            }
            Text("Status line isn't routing through the collector. Check Settings.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 8)
    }

    private var waitingForSession: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text("Bridge installed · waiting for a Claude Code session…")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            Text("The menu bar will populate on your next Claude Code message.")
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 16)
    }

    private var installPrompt: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.yellow)
                Text("Statusline bridge not installed")
                    .font(.system(size: 12, weight: .semibold))
            }
            Text("Install the bridge to receive live usage data from Claude Code. It chains to your existing statusline, so nothing else changes.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)

            if let err = installError {
                Text(err)
                    .font(.system(size: 10))
                    .foregroundStyle(Color(hex: "ff453a"))
            }

            Button {
                installBridge()
            } label: {
                HStack {
                    if installing { ProgressView().controlSize(.small) }
                    Text(installing ? "Installing…" : "Install bridge")
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(installing)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 8)
    }

    private func installBridge() {
        installing = true
        installError = nil
        Task {
            do {
                try BridgeInstaller.shared.install()
                store.refresh()
            } catch {
                installError = error.localizedDescription
            }
            installing = false
        }
    }

    // MARK: - OpenRouter

    private var openRouterCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label("OpenRouter balance", systemImage: "creditcard.fill")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer()
                if openRouter.error != nil {
                    Text("unavailable")
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)
                } else if !openRouter.hasApiKey {
                    Text("no key")
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)
                }
            }

            if let credits = openRouter.credits {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(credits.remaining, format: .currency(code: "USD"))
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .monospacedDigit()
                    Text("/ \(credits.totalCredits, format: .currency(code: "USD"))")
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                        .monospacedDigit()
                }
                let pct = credits.totalCredits > 0
                    ? credits.remaining / credits.totalCredits
                    : 0
                ProgressView(value: pct)
                    .tint(.indigo)
                    .scaleEffect(y: 1.2)
            } else {
                Text(openRouter.hasApiKey ? "Fetching…" : "Add your key in Settings")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(12)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
    }
}

// MARK: - Liquid Glass

private extension View {
    /// `.clear` is the most transparent glass, but it doesn't adapt to what is
    /// behind it: a tint and a soft halo keep the text readable over a white page.
    @ViewBuilder
    func panelBackground() -> some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        let base = Color(nsColor: .windowBackgroundColor)
        if #available(macOS 26, *) {
            shadow(color: base.opacity(0.8), radius: 4)
                .glassEffect(.clear.tint(base.opacity(0.4)), in: shape)
        } else {
            background(.regularMaterial, in: shape)
        }
    }

    @ViewBuilder
    func glassButton() -> some View {
        if #available(macOS 26, *) { buttonStyle(.glass) } else { buttonStyle(.bordered) }
    }
}
