import Foundation

/// A named saved set of custom zones.
///
/// Zones are stored as fractions of the usable area, so a saved set works on any display.
public struct ZoneSet: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var zones: [CustomZone]

    public init(id: UUID = UUID(), name: String, zones: [CustomZone]) {
        self.id = id
        self.name = name
        self.zones = zones
    }

    /// Name for menus and lists. Falls back when the name is empty.
    public var displayName: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Zone set" : trimmed
    }
}
