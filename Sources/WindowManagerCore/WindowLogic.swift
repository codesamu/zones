import CoreGraphics
import Foundation

/// Checks how close an accepted window frame is to the target zone.
public enum FrameCheck {
    /// Returns a short warning when the accepted frame is far from the target.
    ///
    /// `tolerance` is the largest accepted difference on any edge, in points.
    public static func mismatchMessage(
        target: CGRect,
        accepted: CGRect,
        tolerance: CGFloat = 24
    ) -> String? {
        let dw = abs(accepted.width - target.width)
        let dh = abs(accepted.height - target.height)
        let dx = abs(accepted.minX - target.minX)
        let dy = abs(accepted.minY - target.minY)
        if dw <= tolerance, dh <= tolerance, dx <= tolerance, dy <= tolerance {
            return nil
        }
        let w = Int(accepted.width.rounded())
        let h = Int(accepted.height.rounded())
        let tw = Int(target.width.rounded())
        let th = Int(target.height.rounded())
        return "The window did not fit the zone exactly. It accepted \(w)×\(h) instead of \(tw)×\(th)."
    }

    /// True when two frames match on every edge within `tolerance`.
    public static func framesMatch(_ a: CGRect, _ b: CGRect, tolerance: CGFloat = 2) -> Bool {
        abs(a.minX - b.minX) <= tolerance
            && abs(a.minY - b.minY) <= tolerance
            && abs(a.width - b.width) <= tolerance
            && abs(a.height - b.height) <= tolerance
    }
}
