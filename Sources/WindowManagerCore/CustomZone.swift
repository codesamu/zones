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
    /// True when the zone's button is shown in the menu bar panel. The shortcut still works when hidden.
    public var showInMenu: Bool

    public init(
        id: UUID = UUID(),
        name: String,
        x: Double,
        y: Double,
        width: Double,
        height: Double,
        shortcut: Shortcut,
        showInMenu: Bool = true
    ) {
        self.id = id
        self.name = name
        self.x = x
        self.y = y
        self.width = width
        self.height = height
        self.shortcut = shortcut
        self.showInMenu = showInMenu
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, x, y, width, height, shortcut, showInMenu
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(UUID.self, forKey: .id)
        self.name = try container.decode(String.self, forKey: .name)
        self.x = try container.decode(Double.self, forKey: .x)
        self.y = try container.decode(Double.self, forKey: .y)
        self.width = try container.decode(Double.self, forKey: .width)
        self.height = try container.decode(Double.self, forKey: .height)
        self.shortcut = try container.decode(Shortcut.self, forKey: .shortcut)
        self.showInMenu = try container.decodeIfPresent(Bool.self, forKey: .showInMenu) ?? true
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(x, forKey: .x)
        try container.encode(y, forKey: .y)
        try container.encode(width, forKey: .width)
        try container.encode(height, forKey: .height)
        try container.encode(shortcut, forKey: .shortcut)
        try container.encode(showInMenu, forKey: .showInMenu)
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
