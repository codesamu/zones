import AppKit
import ApplicationServices
import WindowManagerCore

/// Watches mouse drags on the monitor and snaps the dragged window when the drag ends near
/// a screen edge. Only active while the "Snap windows to screen edges" setting is on and
/// Accessibility permission is granted.
final class WindowSnapMonitor {
    private let settings: SettingsStore
    private let controller: LayoutController
    private let ax = AccessibilityService.shared
    private let queue = DispatchQueue(label: "windowmanager.snap", qos: .userInitiated)
    private var monitors: [Any] = []

    private struct Press {
        let pid: pid_t
        let window: AXUIElement
        let beforeFrame: CGRect
        let cocoaPoint: CGPoint
    }

    private var press: Press?
    private var dragged = false
    private var loading = false

    init(settings: SettingsStore, controller: LayoutController) {
        self.settings = settings
        self.controller = controller
    }

    func start() {
        guard monitors.isEmpty else { return }
        let mask: NSEvent.EventTypeMask = [.leftMouseDown, .leftMouseDragged, .leftMouseUp]
        if let global = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] event in
            self?.handle(event)
        }) {
            monitors.append(global)
        }
    }

    deinit {
        for monitor in monitors {
            NSEvent.removeMonitor(monitor)
        }
    }

    private func handle(_ event: NSEvent) {
        guard settings.snapToEdges else { return }
        let location = NSEvent.mouseLocation
        switch event.type {
        case .leftMouseDown:
            beginPress(at: location)
        case .leftMouseDragged:
            guard let press else { return }
            let dx = location.x - press.cocoaPoint.x
            let dy = location.y - press.cocoaPoint.y
            if hypot(dx, dy) > 3 {
                dragged = true
            }
        case .leftMouseUp:
            finishPress(at: location)
        default:
            break
        }
    }

    private func beginPress(at cocoaPoint: CGPoint) {
        press = nil
        dragged = false
        loading = false
        controller.refreshPermission()
        guard controller.permissionGranted,
              let front = NSWorkspace.shared.frontmostApplication,
              front.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return }

        let pid = front.processIdentifier
        let primaryHeight = ScreenCoordinates.primaryHeight(
            fromCocoaFrames: NSScreen.screens.map(\.frame)
        )
        let axPoint = CGPoint(x: cocoaPoint.x, y: primaryHeight - cocoaPoint.y)
        let ax = self.ax
        loading = true
        queue.async { [weak self] in
            let found = Self.windowFrame(ax: ax, pid: pid, containing: axPoint)
            DispatchQueue.main.async {
                guard let self, self.loading else { return }
                self.loading = false
                guard let found else { return }
                self.press = Press(
                    pid: pid,
                    window: found.element,
                    beforeFrame: found.frame,
                    cocoaPoint: cocoaPoint
                )
            }
        }
    }

    private func finishPress(at cocoaPoint: CGPoint) {
        defer {
            press = nil
            dragged = false
            loading = false
        }
        guard let press, dragged else { return }
        let primaryHeight = ScreenCoordinates.primaryHeight(
            fromCocoaFrames: NSScreen.screens.map(\.frame)
        )
        let axPoint = CGPoint(x: cocoaPoint.x, y: primaryHeight - cocoaPoint.y)
        controller.snapAfterDrag(
            window: press.window,
            pid: press.pid,
            pointer: axPoint,
            beforeFrame: press.beforeFrame
        )
    }

    /// The on-screen standard window of `pid` that holds the point, or the focused window.
    private static func windowFrame(
        ax: AccessibilityService,
        pid: pid_t,
        containing point: CGPoint
    ) -> (element: AXUIElement, frame: CGRect)? {
        var fallback: (element: AXUIElement, frame: CGRect)?
        for window in ax.windows(pid: pid) {
            guard ax.isStandardWindow(window),
                  !ax.isMinimized(window),
                  !ax.isFullScreen(window),
                  let frame = ax.frame(of: window) else { continue }
            if frame.contains(point) {
                return (window, frame)
            }
            if fallback == nil {
                fallback = (window, frame)
            }
        }
        if let window = ax.focusedWindow(pid: pid),
           ax.isStandardWindow(window),
           !ax.isMinimized(window),
           let frame = ax.frame(of: window) {
            return (window, frame)
        }
        return fallback
    }
}
