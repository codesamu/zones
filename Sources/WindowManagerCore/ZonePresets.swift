import CoreGraphics
import Foundation

/// Ready-made zone sets. Each zone is stored as fractions of the usable area.
public enum ZonePreset: String, CaseIterable, Sendable {
    /// One centered 16:9 zone.
    case center169
    /// One centered 16:9 zone plus zones for the empty space around it
    /// (left/right on wide screens, top/bottom on tall screens).
    case center169WithFill
    /// Four equal full-height columns.
    case fourColumns

    public var title: String {
        switch self {
        case .center169: return "Center 16:9"
        case .center169WithFill: return "Center 16:9 + fill rest"
        case .fourColumns: return "4 columns"
        }
    }
}

/// A zone rectangle as fractions (0...1) of the usable area, before it gets a name.
public struct ZoneSpec: Equatable, Sendable {
    public var name: String
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(name: String, x: Double, y: Double, width: Double, height: Double) {
        self.name = name
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }
}

/// Pure math for presets and "fill rest". No screen access.
public enum ZonePresets {
    /// The smallest zone, as a fraction of the usable area. Matches `CustomZone.validated()`.
    public static let minimumZoneSize = 0.05

    /// The centered 16:9 zone as fractions of the usable size.
    ///
    /// Same rule as `LayoutCalculator`: full height when the display is at least 16:9 wide,
    /// otherwise full width and centered vertically.
    public static func center169Spec(in usableSize: CGSize) -> ZoneSpec {
        let w = Double(usableSize.width)
        let h = Double(usableSize.height)
        guard w > 0, h > 0 else {
            return ZoneSpec(name: "Center 16:9", x: 0, y: 0, width: 1, height: 1)
        }
        if h * 16 / 9 <= w + 0.0001 {
            let centerW = min(1, h * 16 / 9 / w)
            return ZoneSpec(name: "Center 16:9", x: (1 - centerW) / 2, y: 0, width: centerW, height: 1)
        }
        let centerH = min(1, w * 9 / 16 / h)
        return ZoneSpec(name: "Center 16:9", x: 0, y: (1 - centerH) / 2, width: 1, height: centerH)
    }

    /// Zones for the empty space around one zone.
    ///
    /// Adds left and right strips beside the zone (same row), then top and bottom strips
    /// over the full width. Strips smaller than the minimum zone size are left out.
    public static func fillRemainders(around zone: CustomZone) -> [ZoneSpec] {
        let r = zone.validated()
        let minSize = minimumZoneSize
        var specs: [ZoneSpec] = []

        if r.x >= minSize - 0.0001 {
            specs.append(ZoneSpec(name: "Left", x: 0, y: r.y, width: r.x, height: r.height))
        }
        let rightX = r.x + r.width
        let rightW = 1 - rightX
        if rightW >= minSize - 0.0001 {
            specs.append(ZoneSpec(name: "Right", x: rightX, y: r.y, width: rightW, height: r.height))
        }
        if r.y >= minSize - 0.0001 {
            specs.append(ZoneSpec(name: "Top", x: 0, y: 0, width: 1, height: r.y))
        }
        let bottomY = r.y + r.height
        let bottomH = 1 - bottomY
        if bottomH >= minSize - 0.0001 {
            specs.append(ZoneSpec(name: "Bottom", x: 0, y: bottomY, width: 1, height: bottomH))
        }
        return specs
    }

    /// All zones for a preset, in drawing order.
    public static func specs(for preset: ZonePreset, in usableSize: CGSize) -> [ZoneSpec] {
        let center = center169Spec(in: usableSize)
        switch preset {
        case .center169:
            return [center]
        case .center169WithFill:
            let zone = CustomZone(
                name: center.name,
                x: center.x,
                y: center.y,
                width: center.width,
                height: center.height,
                shortcut: Shortcut(keyCode: 0, modifiers: [])
            )
            return [center] + fillRemainders(around: zone)
        case .fourColumns:
            return (0..<4).map { index in
                ZoneSpec(
                    name: "Column \(index + 1)",
                    x: Double(index) / 4,
                    y: 0,
                    width: 0.25,
                    height: 1
                )
            }
        }
    }
}
