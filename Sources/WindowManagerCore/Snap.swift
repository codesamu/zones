import CoreGraphics
/// A snap target: the custom zone's name and its frame in Accessibility coordinates.
public struct SnapTarget: Equatable, Sendable {
    public let zoneName: String
    public let frame: CGRect

    public init(zoneName: String, frame: CGRect) {
        self.zoneName = zoneName
        self.frame = frame
    }
}

/// Pure math for drag-to-zone snapping. No window or screen access.
///
/// The user's custom zones are the only snap targets. A window snaps to a zone when the
/// pointer is inside that zone, or else when the middle of the dropped window is inside it.
/// If no zone holds the pointer or the window middle, there is no snap.
public enum WindowSnap {
    public static func target(
        usableArea: CGRect,
        zones: [CustomZone],
        pointer: CGPoint,
        windowFrame: CGRect
    ) -> SnapTarget? {
        guard usableArea.width > 1, usableArea.height > 1, !zones.isEmpty else { return nil }
        let targets = zones.map { zone in
            (name: zone.displayName, frame: zone.frame(in: usableArea))
        }

        if let hit = targets.first(where: { $0.frame.contains(pointer) }) {
            return SnapTarget(zoneName: hit.name, frame: hit.frame)
        }

        let middle = CGPoint(x: windowFrame.midX, y: windowFrame.midY)
        if let hit = targets.first(where: { $0.frame.contains(middle) }) {
            return SnapTarget(zoneName: hit.name, frame: hit.frame)
        }
        return nil
    }
}
