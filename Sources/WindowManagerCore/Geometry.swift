import CoreGraphics

/// A snapshot of one display, taken on the main thread.
///
/// The frames are in Cocoa coordinates (origin bottom-left, y up).
public struct ScreenSnapshot: Equatable, Sendable {
    public let name: String
    /// The display frame in points (Cocoa coordinates).
    public let cocoaFrame: CGRect
    /// The visible frame in points (Cocoa coordinates): excludes the menu bar and Dock.
    public let cocoaVisibleFrame: CGRect
    /// The display resolution in pixels. This is not the same as points on a Retina screen.
    public let pixelWidth: Int
    public let pixelHeight: Int

    public init(
        name: String,
        cocoaFrame: CGRect,
        cocoaVisibleFrame: CGRect,
        pixelWidth: Int = 0,
        pixelHeight: Int = 0
    ) {
        self.name = name
        self.cocoaFrame = cocoaFrame
        self.cocoaVisibleFrame = cocoaVisibleFrame
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
    }
}

/// Converts between Cocoa screen coordinates and Accessibility (top-left origin) coordinates.
///
/// Accessibility coordinates have their origin at the top-left corner of the primary display,
/// with y increasing downward. Displays left of or above the primary display have negative x or y.
public enum ScreenCoordinates {
    /// Height of the primary display in points.
    ///
    /// The primary display is the one whose Cocoa frame has origin (0, 0).
    public static func primaryHeight(fromCocoaFrames frames: [CGRect]) -> CGFloat {
        if let primary = frames.first(where: { $0.origin == .zero }) {
            return primary.maxY
        }
        return frames.first?.maxY ?? 0
    }

    /// Converts a Cocoa rect to Accessibility coordinates.
    public static func axRect(fromCocoa rect: CGRect, primaryHeight: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: primaryHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    /// Converts an Accessibility rect to Cocoa coordinates.
    public static func cocoaRect(fromAX rect: CGRect, primaryHeight: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: primaryHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    /// The full frame of a display in Accessibility coordinates.
    public static func screenAXFrame(_ screen: ScreenSnapshot, primaryHeight: CGFloat) -> CGRect {
        axRect(fromCocoa: screen.cocoaFrame, primaryHeight: primaryHeight)
    }

    /// The usable area of a display in Accessibility coordinates.
    ///
    /// With `fullHeight == false` this excludes the menu bar and the Dock (the visible frame).
    /// With `fullHeight == true` this is the full display frame.
    public static func usableAreaAX(
        of screen: ScreenSnapshot,
        primaryHeight: CGFloat,
        fullHeight: Bool
    ) -> CGRect {
        let cocoa = fullHeight ? screen.cocoaFrame : screen.cocoaVisibleFrame
        return axRect(fromCocoa: cocoa, primaryHeight: primaryHeight)
    }

    /// Picks the display that holds a window frame.
    ///
    /// Uses the largest intersection area. If the window touches no display, uses the display
    /// that holds the window's center. Returns nil when no display is given.
    public static func screenContaining(
        _ windowFrame: CGRect,
        screens: [ScreenSnapshot],
        primaryHeight: CGFloat
    ) -> ScreenSnapshot? {
        guard !screens.isEmpty else { return nil }

        var best: ScreenSnapshot?
        var bestArea: CGFloat = 0
        for screen in screens {
            let frame = screenAXFrame(screen, primaryHeight: primaryHeight)
            let overlap = frame.intersection(windowFrame)
            let area = overlap.isNull ? 0 : overlap.width * overlap.height
            if area > bestArea {
                bestArea = area
                best = screen
            }
        }
        if let best, bestArea > 0 {
            return best
        }

        let center = CGPoint(x: windowFrame.midX, y: windowFrame.midY)
        for screen in screens {
            let frame = screenAXFrame(screen, primaryHeight: primaryHeight)
            if frame.contains(center) {
                return screen
            }
        }
        return screens.first
    }
}
