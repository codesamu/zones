import CoreGraphics
import Foundation

/// A user-defined zone, stored as fractions (0...1) of the usable area.
///
/// Because it is stored as fractions, the same zone works on any display size.
public struct CustomZone: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double
    public var shortcut: Shortcut

    public init(
        id: UUID = UUID(),
        name: String,
        x: Double,
        y: Double,
        width: Double,
        height: Double,
        shortcut: Shortcut
    ) {
        self.id = id
        self.name = name
        self.x = x
        self.y = y
        self.width = width
        self.height = height
        self.shortcut = shortcut
    }

    /// Name for menus and lists. Falls back when the name is empty.
    public var displayName: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Custom zone" : trimmed
    }

    /// The rectangle in the given usable area, rounded to whole points and kept inside it.
    public func frame(in usableArea: CGRect) -> CGRect {
        let valid = validated()
        let x1 = (usableArea.minX + CGFloat(valid.x) * usableArea.width).rounded()
        let y1 = (usableArea.minY + CGFloat(valid.y) * usableArea.height).rounded()
        let x2 = (usableArea.minX + CGFloat(valid.x + valid.width) * usableArea.width).rounded()
        let y2 = (usableArea.minY + CGFloat(valid.y + valid.height) * usableArea.height).rounded()
        return CGRect(x: x1, y: y1, width: max(1, x2 - x1), height: max(1, y2 - y1))
    }

    /// Moves the zone to the horizontal middle of the usable area, keeping its size.
    public func centeredHorizontally() -> CustomZone {
        var copy = validated()
        copy.x = (1 - copy.width) / 2
        return copy
    }

    /// Moves the zone to the vertical middle of the usable area, keeping its size.
    public func centeredVertically() -> CustomZone {
        var copy = validated()
        copy.y = (1 - copy.height) / 2
        return copy
    }

    /// Keeps the zone inside the usable area: minimum 5% size, position clamped.
    public func validated() -> CustomZone {
        var copy = self
        copy.width = min(max(copy.width, 0.05), 1)
        copy.height = min(max(copy.height, 0.05), 1)
        copy.x = min(max(copy.x, 0), 1 - copy.width)
        copy.y = min(max(copy.y, 0), 1 - copy.height)
        return copy
    }
}
