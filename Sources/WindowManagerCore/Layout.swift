import CoreGraphics

/// The zones the app can place a window in.
public enum Zone: String, CaseIterable, Sendable {
    case center169
    case leftRemainder
    case rightRemainder
    case centerLeft
    case centerRight
    case screenLeftHalf
    case screenRightHalf
}

/// All zone rectangles for one usable area, in Accessibility coordinates (top-left origin).
public struct ZoneLayout: Equatable, Sendable {
    public let usableArea: CGRect
    public let center169: CGRect
    /// nil when the display has no room beside the 16:9 zone.
    public let leftRemainder: CGRect?
    /// nil when the display has no room beside the 16:9 zone.
    public let rightRemainder: CGRect?
    public let centerLeft: CGRect
    public let centerRight: CGRect
    public let screenLeftHalf: CGRect
    public let screenRightHalf: CGRect

    /// True when the display is at least 16:9 wide, so both side remainders exist.
    public var hasRemainders: Bool { leftRemainder != nil && rightRemainder != nil }

    /// The target frame for one zone, or nil when that zone does not exist on this display.
    public func frame(for zone: Zone) -> CGRect? {
        switch zone {
        case .center169: return center169
        case .leftRemainder: return leftRemainder
        case .rightRemainder: return rightRemainder
        case .centerLeft: return centerLeft
        case .centerRight: return centerRight
        case .screenLeftHalf: return screenLeftHalf
        case .screenRightHalf: return screenRightHalf
        }
    }
}

/// Pure math for the layout in plan section 3.3. No window or screen access.
public enum LayoutCalculator {
    /// Computes every zone for a usable area given in Accessibility coordinates.
    public static func layout(forUsableArea area: CGRect) -> ZoneLayout {
        let x0 = area.minX
        let y0 = area.minY
        let width = area.width
        let height = area.height

        func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
            CGRect(x: x0 + x, y: y0 + y, width: w, height: h)
        }

        // Whole-screen split: two equal halves of the usable width.
        let screenMid = (width / 2).rounded()
        let screenLeft = rect(0, 0, screenMid, height)
        let screenRight = rect(screenMid, 0, width - screenMid, height)

        // A full-height 16:9 zone fits when height * 16 / 9 <= width.
        if height * 16 / 9 <= width + 0.0001 {
            let centerW = (height * 16 / 9).rounded()
            let leftEdge = ((width - centerW) / 2).rounded()
            let rightEdge = leftEdge + centerW
            let centerMid = ((leftEdge + rightEdge) / 2).rounded()

            let center = rect(leftEdge, 0, rightEdge - leftEdge, height)
            let left = leftEdge > 0 ? rect(0, 0, leftEdge, height) : nil
            let right = (width - rightEdge) > 0 ? rect(rightEdge, 0, width - rightEdge, height) : nil
            let cLeft = rect(leftEdge, 0, centerMid - leftEdge, height)
            let cRight = rect(centerMid, 0, rightEdge - centerMid, height)

            return ZoneLayout(
                usableArea: area,
                center169: center,
                leftRemainder: left,
                rightRemainder: right,
                centerLeft: cLeft,
                centerRight: cRight,
                screenLeftHalf: screenLeft,
                screenRightHalf: screenRight
            )
        }

        // Narrower than 16:9: the center zone is full width and centered vertically.
        let centerW = width
        let centerH = (width * 9 / 16).rounded()
        let topEdge = ((height - centerH) / 2).rounded()
        let bottomEdge = min(topEdge + centerH, height)
        let centerMid = (width / 2).rounded()

        let center = rect(0, topEdge, centerW, bottomEdge - topEdge)
        let cLeft = rect(0, topEdge, centerMid, bottomEdge - topEdge)
        let cRight = rect(centerMid, topEdge, width - centerMid, bottomEdge - topEdge)

        return ZoneLayout(
            usableArea: area,
            center169: center,
            leftRemainder: nil,
            rightRemainder: nil,
            centerLeft: cLeft,
            centerRight: cRight,
            screenLeftHalf: screenLeft,
            screenRightHalf: screenRight
        )
    }
}
