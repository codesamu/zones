import AppKit
import Combine
import SwiftUI
import WindowManagerCore

final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private let settings = SettingsStore.shared
    private let focusTracker = FocusTracker()
    private let loginItem = LoginItemManager()
    private let controller = LayoutController(settings: .shared)
    private let hotkeys = HotkeyManager()
    private var snapMonitor: WindowSnapMonitor?
    private let popover = NSPopover()
    private var statusItem: NSStatusItem?
    private var settingsWindow: NSWindow?
    private var cancellables = Set<AnyCancellable>()
    private var lastHotkeyMap: [HotkeyTarget: Shortcut] = [:]

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        controller.refreshPermission()
        setupStatusItem()
        setupPopover()
        setupHotkeys()
        let monitor = WindowSnapMonitor(settings: settings, controller: controller)
        monitor.start()
        snapMonitor = monitor
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(appDidBecomeActive),
            name: NSApplication.didBecomeActiveNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screenParametersChanged),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
        checkPermissionAtLaunch()
    }

    // MARK: Status item and popover

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            let image = NSImage(systemSymbolName: "rectangle.split.3x1", accessibilityDescription: "Window Manager")
            image?.isTemplate = true
            button.image = image
            button.toolTip = "Window Manager"
            button.target = self
            button.action = #selector(togglePopover(_:))
        }
        statusItem = item
    }

    private func setupPopover() {
        let view = PopoverView(
            controller: controller,
            settings: settings,
            onAction: { [weak self] action in
                self?.performFromMenu(action)
            },
            onCustomZone: { [weak self] zone in
                guard let self else { return }
                self.controller.performCustomZone(zone, targetApp: self.focusTracker.lastOtherApp)
            },
            openSettings: { [weak self] in
                self?.showSettings()
            },
            openPermissionSettings: { [weak self] in
                self?.openPermissionSettings()
            },
            quit: {
                NSApp.terminate(nil)
            }
        )
        let hosting = NSHostingController(rootView: view)
        hosting.sizingOptions = [.preferredContentSize]
        popover.contentViewController = hosting
        popover.contentSize = NSSize(width: 340, height: 380)
        popover.behavior = .transient
        popover.delegate = self
    }

    @objc private func togglePopover(_ sender: Any?) {
        if popover.isShown {
            popover.performClose(sender)
        } else {
            showPopover()
        }
    }

    private func showPopover() {
        guard let button = statusItem?.button else { return }
        controller.refreshPermission()
        controller.clearMessage()
        controller.refreshDisplay(for: focusTracker.lastOtherApp)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        NSApp.activate(ignoringOtherApps: true)
        popover.contentViewController?.view.window?.makeKey()
    }

    func popoverDidShow(_ notification: Notification) {
        controller.refreshDisplay(for: focusTracker.lastOtherApp)
    }

    func popoverDidClose(_ notification: Notification) {
        controller.refreshPermission()
    }

    /// A click in the popover acts on the last front app that is not this app.
    private func performFromMenu(_ action: WindowAction) {
        controller.perform(action, targetApp: focusTracker.lastOtherApp)
    }

    // MARK: Shortcuts

    private func setupHotkeys() {
        hotkeys.onTarget = { [weak self] target in
            guard let self else { return }
            let ownPid = ProcessInfo.processInfo.processIdentifier
            let front = NSWorkspace.shared.frontmostApplication
            let targetApp: NSRunningApplication?
            if let front, front.processIdentifier != ownPid {
                targetApp = front
            } else {
                targetApp = self.focusTracker.lastOtherApp
            }
            switch target {
            case .action(let action):
                self.controller.perform(action, targetApp: targetApp)
            case .customZone(let id):
                guard let zone = self.settings.customZones.first(where: { $0.id == id }) else { return }
                self.controller.performCustomZone(zone, targetApp: targetApp)
            }
        }
        registerHotkeys(shortcuts: settings.shortcuts, customZones: settings.customZones)
        settings.$shortcuts
            .dropFirst()
            .sink { [weak self] newShortcuts in
                guard let self else { return }
                self.registerHotkeys(shortcuts: newShortcuts, customZones: self.settings.customZones)
            }
            .store(in: &cancellables)
        settings.$customZones
            .dropFirst()
            .sink { [weak self] newZones in
                guard let self else { return }
                self.registerHotkeys(shortcuts: self.settings.shortcuts, customZones: newZones)
            }
            .store(in: &cancellables)
    }

    private func registerHotkeys(shortcuts: [WindowAction: Shortcut], customZones: [CustomZone]) {
        var map: [HotkeyTarget: Shortcut] = [:]
        for action in WindowAction.allCases {
            if let shortcut = shortcuts[action] {
                map[.action(action)] = shortcut
            }
        }
        for zone in customZones {
            map[.customZone(zone.id)] = zone.shortcut
        }
        // Zone position changes do not change the shortcut map. Do not re-register for them.
        guard map != lastHotkeyMap else { return }
        lastHotkeyMap = map
        let failures = hotkeys.register(shortcuts: map)
        if let (target, text) = failures.first {
            let name: String
            switch target {
            case .action(let action):
                name = action.title
            case .customZone(let id):
                name = customZones.first(where: { $0.id == id })?.displayName ?? "Custom zone"
            }
            controller.setExternalMessage("\(name): \(text)", kind: .failure)
        }
    }

    // MARK: Permission

    private func openPermissionSettings() {
        AccessibilityService.shared.requestPrompt()
        AccessibilityService.shared.openSettings()
    }

    private func checkPermissionAtLaunch() {
        controller.refreshPermission()
        guard !controller.permissionGranted, !settings.didShowPermissionExplanation else { return }
        settings.didShowPermissionExplanation = true

        DispatchQueue.main.async { [weak self] in
            let alert = NSAlert()
            alert.messageText = "Window Manager needs Accessibility permission"
            alert.informativeText = """
            macOS only lets an app move other apps' windows with Accessibility permission.

            Open System Settings → Privacy & Security → Accessibility, then turn on Window Manager. Shortcuts still work now, but windows will not move until the permission is on.
            """
            alert.addButton(withTitle: "Open System Settings")
            alert.addButton(withTitle: "Later")
            NSApp.activate(ignoringOtherApps: true)
            if alert.runModal() == .alertFirstButtonReturn {
                self?.openPermissionSettings()
            }
        }
    }

    @objc private func appDidBecomeActive() {
        controller.refreshPermission()
    }

    @objc private func screenParametersChanged() {
        controller.refreshDisplay(for: focusTracker.lastOtherApp)
    }

    // MARK: Settings window

    private func showSettings() {
        if settingsWindow == nil {
            let view = SettingsView(settings: settings, controller: controller, loginItem: loginItem)
            let hosting = NSHostingController(rootView: view)
            let window = NSWindow(contentViewController: hosting)
            window.title = "Window Manager Settings"
            window.styleMask = [.titled, .closable, .miniaturizable]
            window.isReleasedWhenClosed = false
            window.setContentSize(NSSize(width: 760, height: 560))
            window.center()
            settingsWindow = window
        }
        popover.performClose(nil)
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
}
