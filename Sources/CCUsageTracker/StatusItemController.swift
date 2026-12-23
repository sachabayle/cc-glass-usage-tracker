import AppKit
import Combine
import CCUsageCore
import ServiceManagement
import SwiftUI

/// Owns the menu bar item and the panel it opens. Used instead of SwiftUI's
/// `MenuBarExtra`, whose window always draws macOS's own, more opaque glass
/// with no way to turn it off.
@MainActor
final class StatusItemController: NSObject, NSApplicationDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let panel = GlassPanel()
    private var snapshotObserver: AnyCancellable?
    private var outsideClickMonitor: Any?

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem.button?.target = self
        statusItem.button?.action = #selector(itemClicked)
        // Right clicks act on release: a menu opened on press takes the release
        // event, and the button then ignores the next click.
        statusItem.button?.sendAction(on: [.leftMouseDown, .rightMouseUp])
        panel.onCancel = { [weak self] in self?.closePanel() }

        // @Published fires before the value is set, hence the hop.
        snapshotObserver = UsageStore.shared.$snapshot
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.updateButton() }

        offerLaunchAtLogin()
    }

    private func updateButton() {
        let store = UsageStore.shared, settings = SettingsStore.shared
        let label = MenuBarLabel(
            snapshot: store.snapshot,
            isStale: store.isStale,
            health: UsageHealth(percentage: store.snapshot?.fiveHour.usedPercentage.map { $0/100 },
                                warnAt: settings.warnThreshold,
                                dangerAt: settings.dangerThreshold)
        )
        statusItem.button?.image = label.ringImage
        statusItem.button?.title = label.text
        statusItem.button?.imagePosition = style.imagePosition
        // Without the ring, nothing else shows that the figure is old.
        statusItem.button?.appearsDisabled = style == .percentage && store.isStale
        statusItem.button?.setAccessibilityLabel(label.accessibilityLabel)
    }

    @objc private func itemClicked() {
        if NSApp.currentEvent?.type == .rightMouseUp {
            closePanel()
            showMenu()
        } else {
            togglePanel()
        }
    }

    // MARK: - Right-click menu

    private var style: MenuBarStyle {
        UserDefaults.standard.string(forKey: "menuBarStyle").flatMap(MenuBarStyle.init) ?? .ringAndPercentage
    }

    private func showMenu() {
        let menu = NSMenu()
        menu.addItem(.sectionHeader(title: "Show in menu bar"))
        for option in MenuBarStyle.allCases {
            let item = menu.addItem(withTitle: option.rawValue, action: #selector(chooseStyle), keyEquivalent: "")
            item.target = self
            item.state = option == style ? .on : .off
        }
        menu.addItem(.separator())
        let login = menu.addItem(withTitle: "Launch at login", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        login.target = self
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        // Set only while it is open, or a left click would open it too.
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func chooseStyle(_ item: NSMenuItem) {
        UserDefaults.standard.set(item.title, forKey: "menuBarStyle")
        updateButton()
    }

    /// Asked once, on the first launch.
    private func offerLaunchAtLogin() {
        let asked = "askedLaunchAtLogin"
        // Only an .app bundle can be a login item, not `swift run`.
        guard Bundle.main.bundleIdentifier != nil, !UserDefaults.standard.bool(forKey: asked) else { return }
        defer { UserDefaults.standard.set(true, forKey: asked) }
        guard SMAppService.mainApp.status != .enabled else { return }
        let alert = NSAlert()
        alert.messageText = "Open CC Glass Usage Tracker when your Mac starts?"
        alert.informativeText = "It has to be running to fill your calendar and send notifications. You can change this any time by right-clicking its menu bar icon."
        alert.addButton(withTitle: "Open at Startup")
        alert.addButton(withTitle: "Not Now")
        alert.window.level = .floating
        NSApp.activate()
        if alert.runModal() == .alertFirstButtonReturn { toggleLaunchAtLogin() }
    }

    @objc private func toggleLaunchAtLogin() {
        let app = SMAppService.mainApp
        do {
            if app.status == .enabled { try app.unregister() } else { try app.register() }
        } catch {
            // Turned off in System Settings: only the user can allow it again.
            if app.status == .requiresApproval {
                SMAppService.openSystemSettingsLoginItems()
            } else {
                NSAlert(error: error).runModal()
            }
        }
    }

    // MARK: - Panel

    private func togglePanel() {
        if panel.isVisible { closePanel() } else { openPanel() }
    }

    private func openPanel() {
        guard let anchor = statusItem.button?.window, let screen = anchor.screen else { return }
        // Rebuilt on each opening so the view's `.task` refreshes the data.
        let view = UsagePanelView(store: .shared, openRouter: .shared, settings: .shared).fixedSize()
        let host = NSHostingView(rootView: view
            .onGeometryChange(for: CGSize.self, of: \.size) { [weak self] in self?.resizePanel(to: $0) }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading))
        // The panel is sized by resizePanel. SwiftUI's own window sizing loops
        // forever when the content's height isn't a whole number.
        host.sizingOptions = []
        panel.contentView = host

        let size = NSHostingController(rootView: view).sizeThatFits(in: NSSize(width: 1000, height: 2000))
        let maxX = screen.visibleFrame.maxX - size.width - 8
        panel.setFrameTopLeftPoint(NSPoint(x: min(anchor.frame.minX, maxX), y: anchor.frame.minY - 4))
        resizePanel(to: size)
        panel.makeKeyAndOrderFront(nil)

        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            // A click on our own item is handled by itemClicked.
            guard !anchor.frame.contains(NSEvent.mouseLocation) else { return }
            self?.closePanel()
        }
    }

    /// Keeps the top edge in place, so the panel grows downwards.
    private func resizePanel(to size: CGSize) {
        var frame = panel.frame
        frame.origin.y = frame.maxY - size.height.rounded(.up)
        frame.size = CGSize(width: size.width.rounded(.up), height: size.height.rounded(.up))
        panel.setFrame(frame, display: true)
    }

    private func closePanel() {
        panel.orderOut(nil)
        panel.contentView = nil
        if let outsideClickMonitor { NSEvent.removeMonitor(outsideClickMonitor) }
        outsideClickMonitor = nil
    }
}

/// Transparent, borderless panel: the SwiftUI content brings its own glass.
private final class GlassPanel: NSPanel {
    var onCancel: (() -> Void)?

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: true)
        isOpaque = false
        backgroundColor = .clear
        level = .popUpMenu
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
    }

    // Borderless windows refuse key status by default, which would disable Esc.
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { onCancel?() }
}
