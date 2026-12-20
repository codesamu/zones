import AppKit
import ApplicationServices
import WindowManagerCore

/// Finds the next eligible window behind the focused one, for the two-window splits.
enum WindowOrder {
    private struct ListedWindow {
        let pid: pid_t
        let frame: CGRect
    }

    /// Normal-layer, on-screen windows, front to back, in Accessibility coordinates.
    private static func onScreenWindows(excludingPid: pid_t) -> [ListedWindow] {
        guard let list = CGWindowListCopyWindowInfo(
            [.optionOnScreenOnly, .excludeDesktopElements],
            kCGNullWindowID
        ) as? [[String: Any]] else {
            return []
        }

        var result: [ListedWindow] = []
        for entry in list {
            guard let pid = (entry[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value else { continue }
            if pid == excludingPid { continue }
            let layer = (entry[kCGWindowLayer as String] as? NSNumber)?.intValue ?? -1
            if layer != 0 { continue }
            let alpha = (entry[kCGWindowAlpha as String] as? NSNumber)?.doubleValue ?? 1
            if alpha < 0.01 { continue }
            guard let boundsDict = entry[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: boundsDict as CFDictionary) else { continue }
            if frame.width < 80 || frame.height < 60 { continue }
            result.append(ListedWindow(pid: pid, frame: frame))
        }
        return result
    }

    /// Returns the next eligible window behind the focused window on the same display.
    ///
    /// Eligibility (plan section 6.3): another app (or another window of the same app), on the same
    /// display, not minimized, not full screen, not a system window, not a window of this app.
    static func secondWindow(
        afterPid focusedPid: pid_t,
        focusedFrame: CGRect,
        displayFrameAX: CGRect,
        excludingPid ownPid: pid_t
    ) -> AXUIElement? {
        let ordered = onScreenWindows(excludingPid: ownPid)
        guard !ordered.isEmpty else { return nil }

        var startIndex = 0
        if let index = ordered.firstIndex(where: {
            $0.pid == focusedPid && FrameCheck.framesMatch($0.frame, focusedFrame, tolerance: 3)
        }) {
            startIndex = index + 1
        }
        guard startIndex < ordered.count else { return nil }

        let ax = AccessibilityService.shared
        var cache: [pid_t: [AXUIElement]] = [:]

        for entry in ordered[startIndex...] {
            // Skip the focused window itself.
            if entry.pid == focusedPid, FrameCheck.framesMatch(entry.frame, focusedFrame, tolerance: 3) {
                continue
            }
            // Must be on the same display.
            let center = CGPoint(x: entry.frame.midX, y: entry.frame.midY)
            if !displayFrameAX.contains(center) { continue }
            // The window must be mostly on that display.
            let overlap = entry.frame.intersection(displayFrameAX)
            let overlapArea = overlap.isNull ? 0 : overlap.width * overlap.height
            let area = entry.frame.width * entry.frame.height
            if area > 0, overlapArea / area < 0.5 { continue }

            let axWindows: [AXUIElement]
            if let cached = cache[entry.pid] {
                axWindows = cached
            } else {
                let fetched = ax.windows(pid: entry.pid)
                cache[entry.pid] = fetched
                axWindows = fetched
            }

            for window in axWindows {
                guard ax.isStandardWindow(window),
                      !ax.isMinimized(window),
                      !ax.isFullScreen(window),
                      let frame = ax.frame(of: window) else { continue }
                if frame.width < 80 || frame.height < 60 { continue }
                if FrameCheck.framesMatch(frame, entry.frame, tolerance: 4) {
                    return window
                }
            }
        }
        return nil
    }
}
