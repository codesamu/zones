import Foundation

/// A named preset: a saved set of custom zones.
///
/// Zones are stored as fractions of the usable area, so a saved set works on any display.
/// A preset can have its own shortcut. Pressing it switches a display to this preset, and
/// pressing it again switches back to the preset that was active before.
public struct ZoneSet: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var zones: [CustomZone]
    /// Shortcut that toggles this preset on the display. Nil means no shortcut (menu only).
    public var shortcut: Shortcut?
    /// True when the preset's button is shown in the menu bar panel. The shortcut still works when hidden.
    public var showInMenu: Bool

    public init(
        id: UUID = UUID(),
        name: String,
        zones: [CustomZone],
        shortcut: Shortcut? = nil,
        showInMenu: Bool = true
    ) {
        self.id = id
        self.name = name
        self.zones = zones
        self.shortcut = shortcut
        self.showInMenu = showInMenu
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, zones, shortcut, showInMenu
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(UUID.self, forKey: .id)
        self.name = try container.decode(String.self, forKey: .name)
        self.zones = try container.decode([CustomZone].self, forKey: .zones)
        self.shortcut = try container.decodeIfPresent(Shortcut.self, forKey: .shortcut)
        self.showInMenu = try container.decodeIfPresent(Bool.self, forKey: .showInMenu) ?? true
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(zones, forKey: .zones)
        try container.encodeIfPresent(shortcut, forKey: .shortcut)
        try container.encode(showInMenu, forKey: .showInMenu)
    }

    /// Name for menus and lists. Falls back when the name is empty.
    public var displayName: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Zone set" : trimmed
    }
}

/// Which preset is active on one display, and the preset to go back to when toggled off.
public struct PresetSelection: Codable, Equatable, Sendable {
    public var active: UUID?
    public var previous: UUID?

    public init(active: UUID? = nil, previous: UUID? = nil) {
        self.active = active
        self.previous = previous
    }
}

/// Chooses the zones a display uses from named presets and display sets.
/// Pure lookup. No window or screen access.
public enum PresetZones {
    /// Key for a display in the preset selection table. "" means no display.
    public static func key(forDisplayNamed name: String?) -> String {
        name?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
    }

    /// The saved selection for a display, if any.
    public static func selection(
        forDisplayNamed name: String?,
        choices: [String: PresetSelection]
    ) -> PresetSelection? {
        choices[key(forDisplayNamed: name)]
    }

    /// The preset that is active on a display, if any.
    public static func activePreset(
        forDisplayNamed name: String?,
        presets: [ZoneSet],
        choices: [String: PresetSelection]
    ) -> ZoneSet? {
        guard let id = selection(forDisplayNamed: name, choices: choices)?.active else { return nil }
        return presets.first { $0.id == id }
    }

    /// Zones for a display: the active preset's zones when one is active,
    /// otherwise the display's own set, otherwise the default zones.
    public static func zones(
        forDisplayNamed name: String?,
        presets: [ZoneSet],
        choices: [String: PresetSelection],
        profiles: [DisplayZoneProfile],
        defaultZones: [CustomZone]
    ) -> [CustomZone] {
        if let preset = activePreset(forDisplayNamed: name, presets: presets, choices: choices) {
            return preset.zones
        }
        return DisplayZones.zones(forDisplayNamed: name, profiles: profiles, defaultZones: defaultZones)
    }

    /// Every display key that has its own zones: the default key, every display profile,
    /// and every display with a saved preset selection.
    public static func displayKeys(
        profiles: [DisplayZoneProfile],
        choices: [String: PresetSelection]
    ) -> [String] {
        var keys: [String] = [""]
        for profile in profiles {
            let key = self.key(forDisplayNamed: profile.displayName)
            if !keys.contains(key) { keys.append(key) }
        }
        for key in choices.keys.sorted() where !keys.contains(key) {
            keys.append(key)
        }
        return keys
    }

    /// Finds a zone by id for a display. Looks in the display's zones first, then the
    /// default set, every display set, and every preset, so a shortcut always finds its zone.
    public static func zone(
        withID id: UUID,
        forDisplayNamed name: String?,
        presets: [ZoneSet],
        choices: [String: PresetSelection],
        profiles: [DisplayZoneProfile],
        defaultZones: [CustomZone]
    ) -> CustomZone? {
        let screenZones = zones(
            forDisplayNamed: name,
            presets: presets,
            choices: choices,
            profiles: profiles,
            defaultZones: defaultZones
        )
        if let zone = screenZones.first(where: { $0.id == id }) { return zone }
        if let zone = defaultZones.first(where: { $0.id == id }) { return zone }
        for profile in profiles {
            if let zone = profile.zones.first(where: { $0.id == id }) { return zone }
        }
        for preset in presets {
            if let zone = preset.zones.first(where: { $0.id == id }) { return zone }
        }
        return nil
    }

    /// The next selection when a preset's shortcut is pressed.
    ///
    /// When the preset is not active, it becomes active and the old active preset is remembered.
    /// When it is already active, the previous preset is restored. With two presets A and B,
    /// pressing A's shortcut once shows A and pressing it again shows B, so one key toggles them.
    public static func toggled(
        preset id: UUID,
        current: PresetSelection,
        available: [ZoneSet]
    ) -> PresetSelection {
        let exists = available.contains { $0.id == id }
        guard exists else { return current }
        if current.active == id {
            let back = current.previous.flatMap { previous in
                available.contains { $0.id == previous } ? previous : nil
            }
            return PresetSelection(active: back, previous: id)
        }
        return PresetSelection(active: id, previous: current.active)
    }

    /// Drops references to presets that no longer exist and empty entries.
    public static func pruned(
        _ choices: [String: PresetSelection],
        available: [ZoneSet]
    ) -> [String: PresetSelection] {
        let ids = Set(available.map(\.id))
        var result: [String: PresetSelection] = [:]
        for (key, choice) in choices {
            let active = choice.active.flatMap { ids.contains($0) ? $0 : nil }
            let previous = choice.previous.flatMap { ids.contains($0) ? $0 : nil }
            if active == nil && previous == nil { continue }
            result[key] = PresetSelection(active: active, previous: previous)
        }
        return result
    }
}
