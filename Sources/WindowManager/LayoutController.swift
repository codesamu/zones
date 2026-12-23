import AppKit
import Combine
import WindowManagerCore

/// What the popover shows for the active display.
struct DisplaySummary: Equatable {
    let name: String
    /// Usable area in points (menu bar and Dock excluded unless full height is on).
    let usableWidth: Int
    let usableHeight: Int
    /// Display resolution in pixels. On the MacBook M5 screen this is 2880 × 1864.
    let pixelWidth: Int
    let pixelHeight: Int
    let hasRemainders: Bool
    let centerX: Int
    let centerY: Int
    let centerWidth: Int
    let centerHeight: Int
}

/// Runs each action: choose target, choose screen, calculate frames, move windows, save undo.
final class LayoutController: ObservableObject {
    enum MessageKind {
        case success
        case info
        case failure
    }

    @Published private(set) var permissionGranted = false
    @Published private(set) var isBusy = false
    @Published private(set) var message: String?
    @Published private(set) var messageKind: MessageKind = .info
    @Published private(set) var undoCount = 0
    @Published private(set) var display: DisplaySummary?
    /// Names of the connected displays, for the per-display zone picker in Settings.
    @Published private(set) var displayNames: [String] = []

    private let ax = AccessibilityService.shared
    private let settings: SettingsStore
    private let queue = DispatchQueue(label: "windowmanager.layout", qos: .userInitiated)

    private enum Target {
        case action(WindowAction)
        case custom(CustomZone)
    }

    private struct UndoItem {
        let element: AXUIElement
        let frame: CGRect
        let pid: pid_t
    }

    private struct Outcome {
        var text: String?
        var kind: MessageKind = .success
    }

    private var undoStack: [[UndoItem]] = []
    private let maxUndoSteps = 10

    init(settings: SettingsStore) {
        self.settings = settings
    }

    // MARK: Public state

    func refreshPermission() {
        let trusted = ax.isTrusted
        if permissionGranted != trusted {
            permissionGranted = trusted
        }
    }

    func clearMessage() {
        message = nil
    }

    func setExternalMessage(_ text: String?, kind: MessageKind) {
        message = text
        messageKind = kind
    }

    /// Reads the display that holds the target window and publishes its usable size.
    func refreshDisplay(for targetApp: NSRunningApplication?) {
        let snapshot = screenSnapshots()
        let fullHeight = settings.useFullHeight
        let pid = targetApp?.processIdentifier ?? 0

        queue.async { [weak self] in
            guard let self else { return }
            var windowFrame: CGRect?
            if pid > 0, let window = self.ax.focusedWindow(pid: pid) {
                windowFrame = self.ax.frame(of: window)
            }
            let screen = windowFrame.flatMap {
                ScreenCoordinates.screenContaining($0, screens: snapshot.screens, primaryHeight: snapshot.primaryHeight)
            } ?? snapshot.screens.first
            guard let screen else { return }
            let usable = ScreenCoordinates.usableAreaAX(
                of: screen,
                primaryHeight: snapshot.primaryHeight,
                fullHeight: fullHeight
            )
            let layout = LayoutCalculator.layout(forUsableArea: usable)
            let center = layout.center169
            let summary = DisplaySummary(
                name: screen.name,
                usableWidth: Int(usable.width.rounded()),
                usableHeight: Int(usable.height.rounded()),
                pixelWidth: screen.pixelWidth,
                pixelHeight: screen.pixelHeight,
                hasRemainders: layout.hasRemainders,
                centerX: Int((center.minX - usable.minX).rounded()),
                centerY: Int((center.minY - usable.minY).rounded()),
                centerWidth: Int(center.width.rounded()),
                centerHeight: Int(center.height.rounded())
            )
            let names = snapshot.screens.map(\.name)
            DispatchQueue.main.async {
                self.display = summary
                self.displayNames = names
            }
        }
    }

    // MARK: Actions

    /// Runs one action. `targetApp` is the app whose window is the target.
    /// For `.undo`, `targetApp` is not used.
    func perform(_ action: WindowAction, targetApp: NSRunningApplication?) {
        performTarget(.action(action), targetApp: targetApp)
    }

    /// Moves the focused window into a user-defined zone.
    func performCustomZone(_ zone: CustomZone, targetApp: NSRunningApplication?) {
        performTarget(.custom(zone), targetApp: targetApp)
    }

    /// Runs a named window setup: opens missing apps, finds a window for each item on the
    /// display that holds the focused window, and moves it to the item's zone.
    func performWindowSetup(_ setup: WindowSetup, targetApp: NSRunningApplication?) {
        refreshPermission()
        guard permissionGranted else {
            message = "Accessibility permission is needed. Open System Settings → Privacy & Security → Accessibility."
            messageKind = .failure
            return
        }
        let snapshot = screenSnapshots()
        let fullHeight = settings.useFullHeight
        let profiles = settings.displayProfiles
        let defaultZones = settings.customZones
        let presets = settings.zoneSets
        let choices = settings.activePresets
        let appPid: pid_t = {
            guard let targetApp, !targetApp.isTerminated else { return 0 }
            return targetApp.processIdentifier
        }()

        isBusy = true
        message = nil

        queue.async { [weak self] in
            guard let self else { return }
            let outcome = self.runWindowSetup(
                setup,
                appPid: appPid,
                screens: snapshot.screens,
                primaryHeight: snapshot.primaryHeight,
                fullHeight: fullHeight,
                profiles: profiles,
                defaultZones: defaultZones,
                presets: presets,
                choices: choices
            )
            DispatchQueue.main.async {
                self.isBusy = false
                self.message = outcome.text
                self.messageKind = outcome.kind
                self.undoCount = self.undoStack.count
            }
        }
    }

    /// Switches the display that holds the focused window to preset `id`, or back to the
    /// previous preset when it is already active. This changes only the active zone set,
    /// so it needs no Accessibility permission.
    func togglePreset(_ id: UUID, targetApp: NSRunningApplication?) {
        let snapshot = screenSnapshots()
        let pid = targetApp?.processIdentifier ?? 0
        queue.async { [weak self] in
            guard let self else { return }
            var displayName = snapshot.screens.first?.name
            if pid > 0,
               let window = self.candidateWindow(pid: pid),
               let frame = self.ax.frame(of: window),
               let screen = ScreenCoordinates.screenContaining(
                   frame,
                   screens: snapshot.screens,
                   primaryHeight: snapshot.primaryHeight
               ) {
                displayName = screen.name
            }
            DispatchQueue.main.async {
                self.togglePreset(id, displayName: displayName)
            }
        }
    }

    /// Toggles preset `id` for one display. Call on the main thread.
    func togglePreset(_ id: UUID, displayName: String?) {
        let before = settings.activePreset(forDisplay: displayName)?.id
        settings.togglePreset(id, display: displayName)
        guard let preset = settings.zoneSets.first(where: { $0.id == id }) else { return }
        if let active = settings.activePreset(forDisplay: displayName) {
            message = "Preset: \(active.displayName)."
            messageKind = .success
        } else if before == id {
            message = "Back to custom zones."
            messageKind = .info
        } else {
            message = "Preset: \(preset.displayName)."
            messageKind = .info
        }
    }

    /// Snaps a window to one of the user's custom zones after a mouse drag ends.
    /// `window` and `beforeFrame` come from the mouse-down that started the drag.
    /// Does nothing when the window was resized, did not move, or is not over a zone.
    func snapAfterDrag(window: AXUIElement, pid: pid_t, pointer: CGPoint, beforeFrame: CGRect) {
        guard settings.snapToEdges else { return }
        refreshPermission()
        guard permissionGranted else { return }
        let snapshot = screenSnapshots()
        let fullHeight = settings.useFullHeight
        let profiles = settings.displayProfiles
        let defaultZones = settings.customZones
        let presets = settings.zoneSets
        let choices = settings.activePresets

        queue.async { [weak self] in
            guard let self else { return }
            guard self.ax.isWindowAlive(window, pid: pid),
                  self.ax.isStandardWindow(window),
                  !self.ax.isMinimized(window),
                  !self.ax.isFullScreen(window),
                  let after = self.ax.frame(of: window) else { return }
            // A size change means a resize, not a move.
            guard abs(after.width - beforeFrame.width) <= 1,
                  abs(after.height - beforeFrame.height) <= 1 else { return }
            // The window must have moved with the drag.
            guard abs(after.minX - beforeFrame.minX) > 2 || abs(after.minY - beforeFrame.minY) > 2 else { return }
            guard let screen = ScreenCoordinates.screenContaining(
                after,
                screens: snapshot.screens,
                primaryHeight: snapshot.primaryHeight
            ) ?? snapshot.screens.first else { return }
            let zones = PresetZones.zones(
                forDisplayNamed: screen.name,
                presets: presets,
                choices: choices,
                profiles: profiles,
                defaultZones: defaultZones
            )
            guard !zones.isEmpty else { return }
            let usable = ScreenCoordinates.usableAreaAX(
                of: screen,
                primaryHeight: snapshot.primaryHeight,
                fullHeight: fullHeight
            )
            guard let target = WindowSnap.target(
                usableArea: usable,
                zones: zones,
                pointer: pointer,
                windowFrame: after
            ) else { return }
            guard !FrameCheck.framesMatch(after, target.frame) else { return }

            let name = NSRunningApplication(processIdentifier: pid)?.localizedName ?? "the window"
            let outcome = self.move([(window, target.frame)], appName: name)
            let text = outcome.kind == .success
                ? "Snapped \(name) to \(target.zoneName)."
                : outcome.text
            DispatchQueue.main.async {
                self.message = text
                self.messageKind = outcome.kind
                self.undoCount = self.undoStack.count
            }
        }
    }

    private func performTarget(_ target: Target, targetApp: NSRunningApplication?) {
        refreshPermission()
        guard permissionGranted else {
            message = "Accessibility permission is needed. Open System Settings → Privacy & Security → Accessibility."
            messageKind = .failure
            return
        }

        let snapshot = screenSnapshots()
        let fullHeight = settings.useFullHeight
        let profiles = settings.displayProfiles
        let defaultZones = settings.customZones
        let presets = settings.zoneSets
        let choices = settings.activePresets
        let ownPid = ProcessInfo.processInfo.processIdentifier
        let appPid: pid_t = {
            guard let targetApp, !targetApp.isTerminated else { return 0 }
            return targetApp.processIdentifier
        }()

        isBusy = true
        message = nil

        queue.async { [weak self] in
            guard let self else { return }
            let outcome = self.run(
                target: target,
                appPid: appPid,
                screens: snapshot.screens,
                primaryHeight: snapshot.primaryHeight,
                fullHeight: fullHeight,
                profiles: profiles,
                defaultZones: defaultZones,
                presets: presets,
                choices: choices,
                ownPid: ownPid
            )
            DispatchQueue.main.async {
                self.isBusy = false
                self.message = outcome.text
                self.messageKind = outcome.kind
                self.undoCount = self.undoStack.count
            }
        }
    }

    // MARK: Main-thread screen snapshot

    private func screenSnapshots() -> (screens: [ScreenSnapshot], primaryHeight: CGFloat) {
        let screens = NSScreen.screens.map { screen -> ScreenSnapshot in
            let displayID = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
            var pixelWidth = displayID.map { Int(CGDisplayPixelsWide($0)) } ?? 0
            var pixelHeight = displayID.map { Int(CGDisplayPixelsHigh($0)) } ?? 0
            if pixelWidth == 0 || pixelHeight == 0 {
                pixelWidth = Int((screen.frame.width * screen.backingScaleFactor).rounded())
                pixelHeight = Int((screen.frame.height * screen.backingScaleFactor).rounded())
            }
            return ScreenSnapshot(
                name: screen.localizedName,
                cocoaFrame: screen.frame,
                cocoaVisibleFrame: screen.visibleFrame,
                pixelWidth: pixelWidth,
                pixelHeight: pixelHeight
            )
        }
        let primaryHeight = ScreenCoordinates.primaryHeight(fromCocoaFrames: screens.map(\.cocoaFrame))
        return (screens, primaryHeight)
    }

    // MARK: Background work

    private func run(
        target: Target,
        appPid: pid_t,
        screens: [ScreenSnapshot],
        primaryHeight: CGFloat,
        fullHeight: Bool,
        profiles: [DisplayZoneProfile],
        defaultZones: [CustomZone],
        presets: [ZoneSet],
        choices: [String: PresetSelection],
        ownPid: pid_t
    ) -> Outcome {
        if case .action(.undo) = target {
            return undo()
        }

        guard appPid > 0 else {
            return Outcome(text: "No focused window found.", kind: .failure)
        }
        guard let window = candidateWindow(pid: appPid) else {
            return Outcome(text: "No focused window found.", kind: .failure)
        }
        if ax.isFullScreen(window) {
            return Outcome(text: "Exit full screen first.", kind: .failure)
        }
        if ax.isMinimized(window) {
            return Outcome(text: "The window is minimized. Restore it and try again.", kind: .failure)
        }
        guard ax.isStandardWindow(window) else {
            return Outcome(text: "No focused window found.", kind: .failure)
        }
        guard let oldFrame = ax.frame(of: window) else {
            return Outcome(text: "Could not read the window position.", kind: .failure)
        }
        guard let screen = ScreenCoordinates.screenContaining(
            oldFrame,
            screens: screens,
            primaryHeight: primaryHeight
        ) ?? screens.first else {
            return Outcome(text: "No display found.", kind: .failure)
        }

        let usable = ScreenCoordinates.usableAreaAX(of: screen, primaryHeight: primaryHeight, fullHeight: fullHeight)
        let layout = LayoutCalculator.layout(forUsableArea: usable)
        let appName = NSRunningApplication(processIdentifier: appPid)?.localizedName ?? "the window"

        switch target {
        case .custom(let zone):
            // Use the target display's active zones: its preset, its own set, or the default set.
            let resolved = PresetZones.zone(
                withID: zone.id,
                forDisplayNamed: screen.name,
                presets: presets,
                choices: choices,
                profiles: profiles,
                defaultZones: defaultZones
            ) ?? zone
            return move([(window, resolved.frame(in: usable))], appName: appName)

        case .action(let action):
            switch action {
            case .center169:
                return move([(window, layout.center169)], appName: appName)
            case .leftRemainder, .rightRemainder:
                let zone: Zone = action == .leftRemainder ? .leftRemainder : .rightRemainder
                guard let target = layout.frame(for: zone) else {
                    return Outcome(
                        text: "This display is narrower than 16:9. There is no room beside the center zone.",
                        kind: .info
                    )
                }
                return move([(window, target)], appName: appName)
            case .centerLeft:
                return move([(window, layout.centerLeft)], appName: appName)
            case .centerRight:
                return move([(window, layout.centerRight)], appName: appName)
            case .fullScreen:
                // The whole display frame, including the area under the menu bar and Dock.
                let displayFrame = ScreenCoordinates.screenAXFrame(screen, primaryHeight: primaryHeight)
                return move([(window, displayFrame)], appName: appName)
            case .splitCenter, .splitScreen:
                let leftTarget = action == .splitCenter ? layout.centerLeft : layout.screenLeftHalf
                let rightTarget = action == .splitCenter ? layout.centerRight : layout.screenRightHalf
                let displayFrame = ScreenCoordinates.screenAXFrame(screen, primaryHeight: primaryHeight)

                if let second = WindowOrder.secondWindow(
                    afterPid: appPid,
                    focusedFrame: oldFrame,
                    displayFrameAX: displayFrame,
                    excludingPid: ownPid
                ) {
                    return move([(window, leftTarget), (second, rightTarget)], appName: appName)
                }

                // No second window: place only the focused window in the left target zone.
                let fallback = move([(window, leftTarget)], appName: appName)
                guard fallback.kind != .failure else { return fallback }
                let hint = shortcutsCenterRightHint()
                return Outcome(
                    text: "No second window found. Focus another window and use Center right (\(hint)).",
                    kind: .info
                )
            case .undo:
                return undo()
            }
        }
    }

    private func shortcutsCenterRightHint() -> String {
        DispatchQueue.main.sync {
            settings.shortcut(for: .centerRight).displayString
        }
    }

    // MARK: Window setups

    private func runWindowSetup(
        _ setup: WindowSetup,
        appPid: pid_t,
        screens: [ScreenSnapshot],
        primaryHeight: CGFloat,
        fullHeight: Bool,
        profiles: [DisplayZoneProfile],
        defaultZones: [CustomZone],
        presets: [ZoneSet],
        choices: [String: PresetSelection]
    ) -> Outcome {
        guard !setup.items.isEmpty else {
            return Outcome(text: "Setup \(setup.displayName) has no windows yet.", kind: .info)
        }
        let focusedScreen: ScreenSnapshot? = {
            guard appPid > 0, let window = candidateWindow(pid: appPid), let frame = ax.frame(of: window) else { return nil }
            return ScreenCoordinates.screenContaining(frame, screens: screens, primaryHeight: primaryHeight)
        }()
        guard let screen = focusedScreen ?? screens.first else {
            return Outcome(text: "No display found.", kind: .failure)
        }
        let usable = ScreenCoordinates.usableAreaAX(of: screen, primaryHeight: primaryHeight, fullHeight: fullHeight)
        let layout = LayoutCalculator.layout(forUsableArea: usable)
        let displayFrame = ScreenCoordinates.screenAXFrame(screen, primaryHeight: primaryHeight)
        let zones = PresetZones.zones(
            forDisplayNamed: screen.name,
            presets: presets,
            choices: choices,
            profiles: profiles,
            defaultZones: defaultZones
        )

        var pairs: [(AXUIElement, CGRect)] = []
        var missingApps: [String] = []
        var missingZones: [String] = []

        for item in setup.items {
            guard let frame = SetupFrames.frame(
                for: item.target,
                layout: layout,
                displayFrame: displayFrame,
                zones: zones
            ) else {
                missingZones.append(item.displayAppName)
                continue
            }
            let bundleID = item.bundleIdentifier.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !bundleID.isEmpty,
                  let app = Self.ensureRunning(bundleIdentifier: bundleID),
                  let window = waitForWindow(pid: app.processIdentifier) else {
                missingApps.append(item.displayAppName)
                continue
            }
            pairs.append((window, frame))
        }

        guard !pairs.isEmpty else {
            let names = (missingApps + missingZones).joined(separator: ", ")
            return Outcome(
                text: "Could not find a window or zone for: \(names).",
                kind: .failure
            )
        }

        let outcome = move(pairs, appName: setup.displayName)
        guard outcome.kind != .failure else { return outcome }
        var text = outcome.kind == .success
            ? "Moved \(pairs.count == 1 ? "1 window" : "\(pairs.count) windows") for \(setup.displayName)."
            : (outcome.text ?? "Moved \(pairs.count) windows for \(setup.displayName).")
        if !missingApps.isEmpty {
            text += " Skipped: \(missingApps.joined(separator: ", "))."
        }
        if !missingZones.isEmpty {
            text += " Missing zone for: \(missingZones.joined(separator: ", "))."
        }
        let kind: MessageKind = (missingApps.isEmpty && missingZones.isEmpty) ? outcome.kind : .info
        return Outcome(text: text, kind: kind)
    }

    /// Returns the running app, or opens it by bundle ID and waits for it to start.
    private static func ensureRunning(bundleIdentifier: String) -> NSRunningApplication? {
        if let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier)
            .first(where: { !$0.isTerminated }) {
            return running
        }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) else {
            return nil
        }
        let semaphore = DispatchSemaphore(value: 0)
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        NSWorkspace.shared.openApplication(at: url, configuration: configuration) { _, _ in
            semaphore.signal()
        }
        _ = semaphore.wait(timeout: .now() + 5)
        for _ in 0..<30 {
            if let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier)
                .first(where: { !$0.isTerminated }) {
                return running
            }
            Thread.sleep(forTimeInterval: 0.1)
        }
        return nil
    }

    /// Waits for an app to show a normal window that can be moved.
    private func waitForWindow(pid: pid_t, timeout: TimeInterval = 5) -> AXUIElement? {
        let deadline = Date().addingTimeInterval(timeout)
        repeat {
            if let focused = ax.focusedWindow(pid: pid), isEligible(focused) {
                return focused
            }
            for window in ax.windows(pid: pid) where isEligible(window) {
                return window
            }
            Thread.sleep(forTimeInterval: 0.15)
        } while Date() < deadline
        return nil
    }

    private func isEligible(_ window: AXUIElement) -> Bool {
        ax.isStandardWindow(window)
            && !ax.isMinimized(window)
            && !ax.isFullScreen(window)
            && ax.frame(of: window) != nil
    }

    private func candidateWindow(pid: pid_t) -> AXUIElement? {
        let app = AXUIElementCreateApplication(pid)
        if let window = ax.axElement(app, kAXFocusedWindowAttribute as CFString) {
            return window
        }
        if let window = ax.axElement(app, kAXMainWindowAttribute as CFString) {
            return window
        }
        return ax.windows(pid: pid).first
    }

    private func move(_ pairs: [(AXUIElement, CGRect)], appName: String) -> Outcome {
        var undoItems: [UndoItem] = []
        var warning: String?
        var movedCount = 0
        var failure: String?

        for (window, target) in pairs {
            guard let pid = ax.pid(of: window), let before = ax.frame(of: window) else {
                failure = "Could not read the window position."
                break
            }
            undoItems.append(UndoItem(element: window, frame: before, pid: pid))
            guard let accepted = ax.applyFrame(target, to: window) else {
                failure = "Could not move the window."
                break
            }
            movedCount += 1
            if warning == nil {
                warning = FrameCheck.mismatchMessage(target: target, accepted: accepted)
            }
        }

        if movedCount > 0 {
            pushUndo(undoItems)
        }
        if let failure {
            if movedCount == 0 {
                return Outcome(text: failure, kind: .failure)
            }
            return Outcome(text: "Moved \(movedCount) window, but could not move the rest. \(failure)", kind: .info)
        }
        guard movedCount > 0 else {
            return Outcome(text: "No window was moved.", kind: .failure)
        }
        if let warning {
            return Outcome(text: warning, kind: .info)
        }
        return Outcome(text: movedCount == 1 ? "Moved \(appName)." : "Moved two windows.", kind: .success)
    }

    // MARK: Undo

    private func pushUndo(_ items: [UndoItem]) {
        guard !items.isEmpty else { return }
        undoStack.append(items)
        if undoStack.count > maxUndoSteps {
            undoStack.removeFirst(undoStack.count - maxUndoSteps)
        }
    }

    private func undo() -> Outcome {
        guard let step = undoStack.popLast() else {
            return Outcome(text: "Nothing to undo.", kind: .info)
        }
        var restored = 0
        var skipped = 0
        for item in step.reversed() {
            guard ax.isWindowAlive(item.element, pid: item.pid) else {
                skipped += 1
                continue
            }
            if ax.applyFrame(item.frame, to: item.element) != nil {
                restored += 1
            } else {
                skipped += 1
            }
        }
        if restored == 0 {
            return Outcome(text: "Could not restore the last window.", kind: .failure)
        }
        if skipped > 0 {
            return Outcome(
                text: "Restored \(restored) window. \(skipped) window was closed or could not be restored.",
                kind: .info
            )
        }
        return Outcome(text: "Restored the last layout.", kind: .success)
    }
}
