import AppKit
import ApplicationServices
import WindowManagerCore

/// All calls that touch the Accessibility API. Call these off the main thread.
final class AccessibilityService {
    static let shared = AccessibilityService()
    private init() {}

    // MARK: Permission

    var isTrusted: Bool {
        AXIsProcessTrusted()
    }

    func requestPrompt() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    func openSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: Raw attributes

    private func copyAttribute(_ element: AXUIElement, _ name: CFString) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name, &value) == .success else { return nil }
        return value
    }

    func axElement(_ element: AXUIElement, _ name: CFString) -> AXUIElement? {
        guard let value = copyAttribute(element, name) else { return nil }
        guard CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    func axElements(_ element: AXUIElement, _ name: CFString) -> [AXUIElement]? {
        guard let value = copyAttribute(element, name) else { return nil }
        return value as? [AXUIElement]
    }

    func string(_ element: AXUIElement, _ name: CFString) -> String? {
        copyAttribute(element, name) as? String
    }

    func bool(_ element: AXUIElement, _ name: CFString) -> Bool {
        guard let value = copyAttribute(element, name) else { return false }
        if let b = value as? Bool { return b }
        if let n = value as? NSNumber { return n.boolValue }
        return false
    }

    private func axValue(_ element: AXUIElement, _ name: CFString) -> AXValue? {
        guard let value = copyAttribute(element, name) else { return nil }
        guard CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        return (value as! AXValue)
    }

    // MARK: Window reads

    func frame(of element: AXUIElement) -> CGRect? {
        guard let positionValue = axValue(element, kAXPositionAttribute as CFString),
              let sizeValue = axValue(element, kAXSizeAttribute as CFString) else { return nil }
        var point = CGPoint.zero
        var size = CGSize.zero
        guard AXValueGetValue(positionValue, .cgPoint, &point),
              AXValueGetValue(sizeValue, .cgSize, &size) else { return nil }
        return CGRect(origin: point, size: size)
    }

    func pid(of element: AXUIElement) -> pid_t? {
        var value: pid_t = 0
        guard AXUIElementGetPid(element, &value) == .success else { return nil }
        return value
    }

    func isMinimized(_ element: AXUIElement) -> Bool {
        bool(element, kAXMinimizedAttribute as CFString)
    }

    func isFullScreen(_ element: AXUIElement) -> Bool {
        bool(element, "AXFullScreen" as CFString)
    }

    func isWindow(_ element: AXUIElement) -> Bool {
        guard let role = string(element, kAXRoleAttribute as CFString) else { return false }
        return role == (kAXWindowRole as String)
    }

    /// A normal, on-screen app window (not a dialog, panel, or system window).
    func isStandardWindow(_ element: AXUIElement) -> Bool {
        guard isWindow(element) else { return false }
        if let subrole = string(element, kAXSubroleAttribute as CFString) {
            return subrole == (kAXStandardWindowSubrole as String)
        }
        // Some apps do not report a subrole. A plain AXWindow is accepted.
        return true
    }

    /// True when the window element still belongs to a running app window.
    func isWindowAlive(_ element: AXUIElement, pid expectedPid: pid_t) -> Bool {
        guard let current = pid(of: element), current == expectedPid else { return false }
        return isWindow(element)
    }

    func focusedWindow(pid: pid_t) -> AXUIElement? {
        let app = AXUIElementCreateApplication(pid)
        if let window = axElement(app, kAXFocusedWindowAttribute as CFString) {
            return window
        }
        if let window = axElement(app, kAXMainWindowAttribute as CFString) {
            return window
        }
        return nil
    }

    func mainWindow(pid: pid_t) -> AXUIElement? {
        let app = AXUIElementCreateApplication(pid)
        return axElement(app, kAXMainWindowAttribute as CFString)
    }

    func windows(pid: pid_t) -> [AXUIElement] {
        let app = AXUIElementCreateApplication(pid)
        return axElements(app, kAXWindowsAttribute as CFString) ?? []
    }

    // MARK: Window writes

    private func setPosition(_ element: AXUIElement, _ point: CGPoint) -> Bool {
        var value = point
        guard let ax = AXValueCreate(.cgPoint, &value) else { return false }
        return AXUIElementSetAttributeValue(element, kAXPositionAttribute as CFString, ax) == .success
    }

    private func setSize(_ element: AXUIElement, _ size: CGSize) -> Bool {
        var value = size
        guard let ax = AXValueCreate(.cgSize, &value) else { return false }
        return AXUIElementSetAttributeValue(element, kAXSizeAttribute as CFString, ax) == .success
    }

    /// Applies a frame with the order from plan section 7.2.
    ///
    /// First: size, then position. If the app clamped it, retry once with position first,
    /// then size. Returns the frame the window has afterwards.
    func applyFrame(_ target: CGRect, to element: AXUIElement) -> CGRect? {
        _ = setSize(element, target.size)
        _ = setPosition(element, target.origin)
        if let current = frame(of: element), FrameCheck.framesMatch(current, target) {
            return current
        }
        _ = setPosition(element, target.origin)
        _ = setSize(element, target.size)
        return frame(of: element)
    }
}
