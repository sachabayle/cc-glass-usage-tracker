import Foundation
import CCUsageCore
import SwiftUI
import UserNotifications
import WidgetKit

/// Observable bridge between ClaudeUsageService and SwiftUI views.
///
/// Watches `state.json` via DispatchSource (FSEvents) for instant updates when
/// Claude Code writes a new statusline payload, with a 10s mtime-poll fallback.
/// Exposes `isStale` (≥5 min since `updated_at`) so views can dim.
@MainActor
final class UsageStore: ObservableObject {
    static let shared = UsageStore()

    @Published private(set) var snapshot: UsageSnapshot?
    @Published private(set) var history = TrackerFile.history.load(UsageHistory.self) ?? UsageHistory()
    /// The installed Claude Code doesn't answer in a way this app can read.
    @Published private(set) var isIncompatible = false
    @Published private(set) var bridgeInstalled: Bool = false
    @Published private(set) var bridgeActivated: Bool = false

    private let service: ClaudeUsageService
    private let settings: SettingsStore
    private var fileSource: DispatchSourceFileSystemObject?
    private var pollTimer: Timer?
    private var liveTimer: Timer?
    /// Last usage fetched from the CLI; competes with the bridge's session
    /// files, the most recent one wins.
    private var liveSnapshot: UsageSnapshot?
    private var isFetchingLive = false

    /// A snapshot is stale if no Claude Code session has written state.json in
    /// the last 5 minutes.
    var isStale: Bool {
        guard let updated = snapshot?.updatedAt else { return true }
        return Date().timeIntervalSince(updated) > 300
    }

    init(service: ClaudeUsageService = ClaudeUsageService(),
         settings: SettingsStore? = nil) {
        self.service = service
        self.settings = settings ?? .shared
    }

    func start() {
        // Recover a valid previous statusline command before the bridge runs
        // again — earlier builds / the test self-check could leave it as a
        // no-op (`true`) that blanks CC's status line.
        BridgeInstaller.shared.recoverPrevCommandIfNeeded()
        requestNotificationPermission()
        refresh()
        beginWatching()
        refreshLive()
        liveTimer = Timer.scheduledTimer(withTimeInterval: 120, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refreshLive() }
        }
    }

    func stop() {
        fileSource?.cancel()
        fileSource = nil
        pollTimer?.invalidate()
        pollTimer = nil
        liveTimer?.invalidate()
        liveTimer = nil
    }

    /// Fetch usage from the CLI. Skipped if one is running or under 10s old, so
    /// reopening the popover can't hammer the usage endpoint.
    func refreshLive() {
        if let last = liveSnapshot?.updatedAt, Date().timeIntervalSince(last) < 10 { return }
        guard !isFetchingLive else { return }
        isFetchingLive = true
        Task {
            let live = await LiveUsageService.fetch()
            if let fresh = live.snapshot { liveSnapshot = fresh }
            isIncompatible = live.isIncompatible
            isFetchingLive = false
            refresh()
        }
    }

    /// Re-read state.json and update the bridge-installed flag.
    func refresh() {
        let sessions = service.readSessions(), previous = snapshot
        snapshot = [liveSnapshot, ClaudeUsageCore.aggregate(snapshots: sessions)]
            .compactMap { $0 }
            .max { $0.updatedAt < $1.updatedAt }
        bridgeInstalled = BridgeInstaller.shared.isInstalled
        bridgeActivated = BridgeInstaller.shared.isActivated
        recordHistory(sessions)
        updateWidgets(previous: previous)
        notifyIfNeeded()
    }

    private func recordHistory(_ sessions: [SessionSnapshot]) {
        var updated = history
        for session in sessions {
            updated.record(fiveHour: session.five_hour?.used_percentage,
                           resetsAt: session.five_hour?.resets_at.map(Date.init(timeIntervalSince1970:)),
                           sevenDay: session.seven_day?.used_percentage)
        }
        updated.record(fiveHour: liveSnapshot?.fiveHour.usedPercentage,
                       resetsAt: liveSnapshot?.fiveHour.resetsAt,
                       sevenDay: liveSnapshot?.sevenDay.usedPercentage)
        guard updated != history else { return }
        history = updated
        TrackerFile.history.save(updated)
    }

    private func updateWidgets(previous: UsageSnapshot?) {
        guard let snapshot, snapshot != previous else { return }
        TrackerFile.latest.save(snapshot)
        // macOS limits reloads, so only when a figure on them changed.
        func shown(_ limit: RateLimit?) -> RateLimit {
            RateLimit(usedPercentage: limit?.usedPercentage?.rounded(), resetsAt: limit?.resetsAt?.roundedToMinute)
        }
        if shown(snapshot.fiveHour) != shown(previous?.fiveHour) || shown(snapshot.sevenDay) != shown(previous?.sevenDay) {
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    // MARK: - File watching

    private func beginWatching() {
        try? FileManager.default.createDirectory(
            at: service.sessionsDirURL, withIntermediateDirectories: true)
        startFileWatch()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    private func startFileWatch() {
        fileSource?.cancel()
        let dir = service.sessionsDirURL
        let fd = open(dir.path, O_EVTONLY)
        guard fd >= 0 else { return }
        let src = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .delete, .rename],
            queue: .main
        )
        src.setEventHandler { [weak self] in self?.refresh() }
        src.setCancelHandler { close(fd) }
        src.resume()
        fileSource = src
    }

    // MARK: - Notifications

    private var alerts = UsageAlerts()

    private func notifyIfNeeded() {
        guard let snapshot else { return }
        for alert in alerts.check(snapshot) where settings.notificationsEnabled {
            send(title: alert.title, body: alert.body)
        }
    }

    /// macOS asks the user once, then remembers the answer.
    private func requestNotificationPermission() {
        // Outside an .app bundle (`swift run`), the notification center crashes.
        guard settings.notificationsEnabled, Bundle.main.bundleIdentifier != nil else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    private func send(title: String, body: String) {
        guard Bundle.main.bundleIdentifier != nil else { return }
        let center = UNUserNotificationCenter.current()
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let req = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        center.add(req)
    }
}
