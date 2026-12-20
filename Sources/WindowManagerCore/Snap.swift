import CoreGraphics

/// Where a window snaps when a mouse drag ends near an edge of the monitor.
public enum SnapRegion: String, CaseIterable, Sendable {
    case leftHalf
    case rightHalf
    case topHalf
    case bottomHalf
    case topLeft
    case topRight
    case bottomLeft
    case bottomRight
    case full

    /// Short name for a message, for example "Snapped Safari to the left half."
    public var title: String {
        switch self {
        case .leftHalf: return "left half"
        case .rightHalf: return "right half"
        case .topHalf: return "top half"
        case .bottomHalf: return "bottom half"
        case .topLeft: return "top left quarter"
        case .topRight: return "top right quarter"
        case .bottomLeft: return "bottom left quarter"
        case .bottomRight: return "bottom right quarter"
        case .full: return "full screen"
        }
    }
}

/// A snap target: the region and its frame in Accessibility coordinates (top-left origin).
public struct SnapTarget: Equatable, Sendable {
    public let region: SnapRegion
    public let frame: CGRect

    public init(region: SnapRegion, frame: CGRect) {
        self.region = region
        self.frame = frame
    }
}

/// Pure math for drag-to-edge snapping. No window or screen access.
///
/// The pointer decides the target: near the left or right edge gives that half, near the top
/// edge fills the usable area, near the bottom edge gives the bottom half, and near a corner
/// gives that quarter. A pointer in the middle gives no target.
public enum WindowSnap {
    /// How close the pointer must be to an edge of the usable area, in points.
    public static let edgeThreshold: CGFloat = 12

    public static func target(
        usableArea: CGRect,
        pointer: CGPoint,
        threshold: CGFloat = edgeThreshold
    ) -> SnapTarget? {
        guard usableArea.width > 2, usableArea.height > 2, threshold > 0 else { return nil }

        // A pointer outside the usable area by more than the threshold is not near an edge.
        guard pointer.x >= usableArea.minX - threshold,
              pointer.x <= usableArea.maxX + threshold,
              pointer.y >= usableArea.minY - threshold,
              pointer.y <= usableArea.maxY + threshold else { return nil }

        let left = pointer.x <= usableArea.minX + threshold
        let right = pointer.x >= usableArea.maxX - threshold
        let top = pointer.y <= usableArea.minY + threshold
        let bottom = pointer.y >= usableArea.maxY - threshold
        guard left || right || top || bottom else { return nil }

        let midX = (usableArea.minX + usableArea.width / 2).rounded()
        let midY = (usableArea.minY + usableArea.height / 2).rounded()
        let leftW = midX - usableArea.minX
        let rightW = usableArea.maxX - midX
        let topH = midY - usableArea.minY
        let bottomH = usableArea.maxY - midY

        let leftHalf = CGRect(x: usableArea.minX, y: usableArea.minY, width: leftW, height: usableArea.height)
        let rightHalf = CGRect(x: midX, y: usableArea.minY, width: rightW, height: usableArea.height)
        let bottomHalf = CGRect(x: usableArea.minX, y: midY, width: usableArea.width, height: bottomH)
        let topLeft = CGRect(x: usableArea.minX, y: usableArea.minY, width: leftW, height: topH)
        let topRight = CGRect(x: midX, y: usableArea.minY, width: rightW, height: topH)
        let bottomLeft = CGRect(x: usableArea.minX, y: midY, width: leftW, height: bottomH)
        let bottomRight = CGRect(x: midX, y: midY, width: rightW, height: bottomH)

        if left && top { return SnapTarget(region: .topLeft, frame: topLeft) }
        if right && top { return SnapTarget(region: .topRight, frame: topRight) }
        if left && bottom { return SnapTarget(region: .bottomLeft, frame: bottomLeft) }
        if right && bottom { return SnapTarget(region: .bottomRight, frame: bottomRight) }
        if left { return SnapTarget(region: .leftHalf, frame: leftHalf) }
        if right { return SnapTarget(region: .rightHalf, frame: rightHalf) }
        if top { return SnapTarget(region: .full, frame: usableArea) }
        return SnapTarget(region: .bottomHalf, frame: bottomHalf)
    }
}
