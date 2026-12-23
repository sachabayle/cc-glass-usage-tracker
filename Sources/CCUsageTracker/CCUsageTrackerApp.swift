import SwiftUI

@main
struct CCUsageTrackerApp: App {
    @NSApplicationDelegateAdaptor private var statusItem: StatusItemController
    @StateObject private var openRouter = OpenRouterService.shared
    @StateObject private var settings = SettingsStore.shared

    init() {
        // Start reading state.json immediately — don't wait for AppDelegate,
        // which may fire late or never for a menu-bar-only app.
        UsageStore.shared.start()
    }

    var body: some Scene {
        Settings {
            SettingsView(settings: settings, openRouter: openRouter)
        }
    }
}
