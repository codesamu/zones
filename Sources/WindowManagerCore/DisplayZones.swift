import Foundation

/// A set of custom zones that applies to one display, matched by its name.
public struct DisplayZoneProfile: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var displayName: String
    public var zones: [CustomZone]

    public init(id: UUID = UUID(), displayName: String, zones: [CustomZone]) {
        self.id = id
        self.displayName = displayName
        self.zones = zones
    }

    /// Name for menus and lists. Falls back when the name is empty.
    public var displayNameText: String {
        let trimmed = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Display" : trimmed
    }
}

/// Chooses the custom zones for a display. No window or screen access.
public enum DisplayZones {
    /// Finds the profile for a display name, ignoring case and surrounding spaces.
    public static func matchingProfile(
        forDisplayNamed name: String?,
        profiles: [DisplayZoneProfile]
    ) -> DisplayZoneProfile? {
        guard let name = name?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else { return nil }
        return profiles.first { $0.displayName.caseInsensitiveCompare(name) == .orderedSame }
    }

    /// Zones for a display: its own set when one exists, otherwise the default zones.
    public static func zones(
        forDisplayNamed name: String?,
        profiles: [DisplayZoneProfile],
        defaultZones: [CustomZone]
    ) -> [CustomZone] {
        matchingProfile(forDisplayNamed: name, profiles: profiles)?.zones ?? defaultZones
    }

    /// Finds a zone by id for a display. Looks in the display's set first, then the default
    /// set, then every other display set, so a shortcut always finds its zone.
    public static func zone(
        withID id: UUID,
        forDisplayNamed name: String?,
        profiles: [DisplayZoneProfile],
        defaultZones: [CustomZone]
    ) -> CustomZone? {
        let screenZones = zones(forDisplayNamed: name, profiles: profiles, defaultZones: defaultZones)
        if let zone = screenZones.first(where: { $0.id == id }) { return zone }
        if let zone = defaultZones.first(where: { $0.id == id }) { return zone }
        for profile in profiles {
            if let zone = profile.zones.first(where: { $0.id == id }) { return zone }
        }
        return nil
    }
}
