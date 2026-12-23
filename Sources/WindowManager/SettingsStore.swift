import Foundation
import Combine
import WindowManagerCore

/// Saves shortcuts, custom zones (default and per display), window setups, and the layout
/// option in UserDefaults.
final class SettingsStore: ObservableObject {
    static let shared = SettingsStore()

    private enum Keys {
        static let shortcuts = "shortcuts.v1"
        static let customZones = "customZones.v1"
        static let zoneSets = "zoneSets.v1"
        static let displayProfiles = "displayProfiles.v1"
        static let windowSetups = "windowSetups.v1"
        static let useFullHeight = "useFullHeight"
        static let snapToEdges = "snapToEdges"
        static let didShowPermissionExplanation = "didShowPermissionExplanation"
    }

    private let defaults: UserDefaults

    @Published var shortcuts: [WindowAction: Shortcut] {
        didSet { saveShortcuts() }
    }

    /// The default custom zones. Each zone is stored as fractions of the usable area.
    /// Displays with their own profile use that profile's zones instead.
    @Published var customZones: [CustomZone] {
        didSet { saveCustomZones() }
    }

    /// Named saved sets of custom zones.
    @Published var zoneSets: [ZoneSet] {
        didSet { saveZoneSets() }
    }

    /// Zone sets for specific displays, matched by display name.
    @Published var displayProfiles: [DisplayZoneProfile] {
        didSet { saveDisplayProfiles() }
    }

    /// Named window setups. Each setup moves matching app windows into zones.
    @Published var windowSetups: [WindowSetup] {
        didSet { saveWindowSetups() }
    }

    /// false: respect the menu bar and Dock (usable area).
    /// true: use the full display frame.
    @Published var useFullHeight: Bool {
        didSet { defaults.set(useFullHeight, forKey: Keys.useFullHeight) }
    }

    /// true: dragging a window over a custom zone snaps it to that zone.
    @Published var snapToEdges: Bool {
        didSet { defaults.set(snapToEdges, forKey: Keys.snapToEdges) }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Keys.shortcuts),
           let decoded = try? JSONDecoder().decode([String: Shortcut].self, from: data) {
            var map: [WindowAction: Shortcut] = [:]
            for action in WindowAction.allCases {
                if let saved = decoded[action.rawValue], saved.isValid {
                    map[action] = saved
                } else {
                    map[action] = action.defaultShortcut
                }
            }
            self.shortcuts = map
        } else {
            var map: [WindowAction: Shortcut] = [:]
            for action in WindowAction.allCases {
                map[action] = action.defaultShortcut
            }
            self.shortcuts = map
        }
        if let data = defaults.data(forKey: Keys.customZones),
           let decoded = try? JSONDecoder().decode([CustomZone].self, from: data) {
            self.customZones = decoded
        } else {
            self.customZones = []
        }
        if let data = defaults.data(forKey: Keys.zoneSets),
           let decoded = try? JSONDecoder().decode([ZoneSet].self, from: data) {
            self.zoneSets = decoded
        } else {
            self.zoneSets = []
        }
        if let data = defaults.data(forKey: Keys.displayProfiles),
           let decoded = try? JSONDecoder().decode([DisplayZoneProfile].self, from: data) {
            self.displayProfiles = decoded
        } else {
            self.displayProfiles = []
        }
        if let data = defaults.data(forKey: Keys.windowSetups),
           let decoded = try? JSONDecoder().decode([WindowSetup].self, from: data) {
            self.windowSetups = decoded
        } else {
            self.windowSetups = []
        }
        self.useFullHeight = defaults.bool(forKey: Keys.useFullHeight)
        if defaults.object(forKey: Keys.snapToEdges) == nil {
            self.snapToEdges = true
        } else {
            self.snapToEdges = defaults.bool(forKey: Keys.snapToEdges)
        }
    }

    // MARK: Shortcuts

    func shortcut(for action: WindowAction) -> Shortcut {
        shortcuts[action] ?? action.defaultShortcut
    }

    func setShortcut(_ shortcut: Shortcut, for action: WindowAction) {
        var map = shortcuts
        map[action] = shortcut
        shortcuts = map
    }

    func resetShortcuts() {
        var map: [WindowAction: Shortcut] = [:]
        for action in WindowAction.allCases {
            map[action] = action.defaultShortcut
        }
        shortcuts = map
    }

    var duplicateConflicts: [WindowAction: [WindowAction]] {
        ShortcutChecks.duplicateConflicts(in: shortcuts)
    }

    // MARK: Custom zones

    /// Zones for a display: its own set when one exists, otherwise the default zones.
    func zones(forDisplay name: String?) -> [CustomZone] {
        DisplayZones.zones(forDisplayNamed: name, profiles: displayProfiles, defaultZones: customZones)
    }

    /// All custom zones: the default set plus every display profile.
    var allZones: [CustomZone] {
        customZones + displayProfiles.flatMap(\.zones)
    }

    /// A zone by id from the default set or any display profile.
    func zone(withID id: UUID) -> CustomZone? {
        allZones.first { $0.id == id }
    }

    private func normalizedDisplayName(_ name: String?) -> String? {
        guard let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
        return trimmed
    }

    /// Edits the default zone list (display == nil) or the profile for a display.
    private func mutateZones(display: String?, _ body: (inout [CustomZone]) -> Void) {
        guard let name = normalizedDisplayName(display) else {
            var zones = customZones
            body(&zones)
            customZones = zones
            return
        }
        if let index = displayProfiles.firstIndex(where: {
            $0.displayName.caseInsensitiveCompare(name) == .orderedSame
        }) {
            var profile = displayProfiles[index]
            body(&profile.zones)
            displayProfiles[index] = profile
        } else {
            var profile = DisplayZoneProfile(displayName: name, zones: [])
            body(&profile.zones)
            displayProfiles.append(profile)
        }
    }

    /// Adds a zone from a preset spec, with a unique name and the first free shortcut.
    @discardableResult
    func addCustomZone(_ spec: ZoneSpec, display: String? = nil) -> UUID {
        let zone = CustomZone(
            name: uniqueZoneName(spec.name, display: display),
            x: spec.x,
            y: spec.y,
            width: spec.width,
            height: spec.height,
            shortcut: nextFreeShortcut()
        ).validated()
        mutateZones(display: display) { $0.append(zone) }
        return zone.id
    }

    /// Adds a zone with a generated "Zone N" name, for example from a drag on the canvas.
    @discardableResult
    func addCustomZone(x: Double, y: Double, width: Double, height: Double, display: String? = nil) -> UUID {
        let existing = normalizedDisplayName(display).flatMap { name in
            displayProfiles.first(where: { $0.displayName.caseInsensitiveCompare(name) == .orderedSame })?.zones
        } ?? (normalizedDisplayName(display) == nil ? customZones : [])
        return addCustomZone(
            ZoneSpec(name: "Zone \(existing.count + 1)", x: x, y: y, width: width, height: height),
            display: display
        )
    }

    /// Adds every zone of a preset, computed for the given usable size.
    @discardableResult
    func applyPreset(_ preset: ZonePreset, in usableSize: CGSize, display: String? = nil) -> [UUID] {
        ZonePresets.specs(for: preset, in: usableSize).map { addCustomZone($0, display: display) }
    }

    /// Adds zones for the empty space around one zone (left, right, top, bottom).
    @discardableResult
    func fillRemainders(around id: UUID, display: String? = nil) -> [UUID] {
        guard let zone = zone(withID: id) else { return [] }
        return ZonePresets.fillRemainders(around: zone).map { addCustomZone($0, display: display) }
    }

    private func uniqueZoneName(_ base: String, display: String?) -> String {
        let zones = normalizedDisplayName(display).flatMap { name in
            displayProfiles.first(where: { $0.displayName.caseInsensitiveCompare(name) == .orderedSame })?.zones
        } ?? (normalizedDisplayName(display) == nil ? customZones : [])
        let existing = Set(zones.map(\.displayName))
        if !existing.contains(base) { return base }
        var number = 2
        while existing.contains("\(base) \(number)") {
            number += 1
        }
        return "\(base) \(number)"
    }

    /// Changes one zone by id, in the default set or in any display profile.
    func updateCustomZone(_ id: UUID, _ change: (inout CustomZone) -> Void) {
        if let index = customZones.firstIndex(where: { $0.id == id }) {
            var zone = customZones[index]
            change(&zone)
            customZones[index] = zone.validated()
            return
        }
        for profileIndex in displayProfiles.indices {
            if let zoneIndex = displayProfiles[profileIndex].zones.firstIndex(where: { $0.id == id }) {
                var zone = displayProfiles[profileIndex].zones[zoneIndex]
                change(&zone)
                displayProfiles[profileIndex].zones[zoneIndex] = zone.validated()
                return
            }
        }
    }

    func setCustomZoneShortcut(_ shortcut: Shortcut, for id: UUID) {
        updateCustomZone(id) { $0.shortcut = shortcut }
    }

    /// Removes a zone by id from the default set and from every display profile.
    func removeCustomZone(_ id: UUID) {
        customZones.removeAll { $0.id == id }
        for index in displayProfiles.indices {
            displayProfiles[index].zones.removeAll { $0.id == id }
        }
    }

    /// Removes every zone from the default set, or from one display profile.
    func removeAllCustomZones(display: String? = nil) {
        if let name = normalizedDisplayName(display) {
            displayProfiles.removeAll { $0.displayName.caseInsensitiveCompare(name) == .orderedSame }
        } else {
            customZones = []
        }
    }

    /// Removes the profile for a display, so it uses the default zones again.
    func removeDisplayProfile(named name: String) {
        displayProfiles.removeAll { $0.displayName.caseInsensitiveCompare(name) == .orderedSame }
    }

    // MARK: Window setups

    /// Adds an empty window setup with the first free shortcut.
    @discardableResult
    func addWindowSetup() -> UUID {
        let existing = Set(windowSetups.map(\.displayName))
        var name = "Setup"
        var number = 1
        while existing.contains(name) {
            number += 1
            name = "Setup \(number)"
        }
        let setup = WindowSetup(name: name, shortcut: nextFreeShortcut(), items: [])
        windowSetups.append(setup)
        return setup.id
    }

    func updateWindowSetup(_ id: UUID, _ change: (inout WindowSetup) -> Void) {
        guard let index = windowSetups.firstIndex(where: { $0.id == id }) else { return }
        change(&windowSetups[index])
    }

    func setWindowSetupShortcut(_ shortcut: Shortcut, for id: UUID) {
        updateWindowSetup(id) { $0.shortcut = shortcut }
    }

    func removeWindowSetup(_ id: UUID) {
        windowSetups.removeAll { $0.id == id }
    }

    // MARK: Zone sets

    /// Saves the current zones as a named set. Replaces the zones of a set with the same name.
    @discardableResult
    func saveZoneSet(named rawName: String) -> UUID? {
        guard !customZones.isEmpty else { return nil }
        let trimmed = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        let zones = customZones.map { $0.validated() }
        if !trimmed.isEmpty,
           let index = zoneSets.firstIndex(where: {
               $0.displayName.caseInsensitiveCompare(trimmed) == .orderedSame
           }) {
            zoneSets[index].zones = zones
            return zoneSets[index].id
        }
        let name = trimmed.isEmpty ? uniqueZoneSetName() : trimmed
        let set = ZoneSet(name: name, zones: zones)
        zoneSets.append(set)
        return set.id
    }

    /// Replaces the current zones with a saved set.
    @discardableResult
    func loadZoneSet(_ id: UUID) -> Bool {
        guard let set = zoneSets.first(where: { $0.id == id }) else { return false }
        customZones = set.zones.map { $0.validated() }
        return true
    }

    func deleteZoneSet(_ id: UUID) {
        zoneSets.removeAll { $0.id == id }
    }

    private func uniqueZoneSetName() -> String {
        let existing = Set(zoneSets.map(\.displayName))
        var number = 1
        while existing.contains("Zone set \(number)") {
            number += 1
        }
        return "Zone set \(number)"
    }

    private func saveZoneSets() {
        if let data = try? JSONEncoder().encode(zoneSets) {
            defaults.set(data, forKey: Keys.zoneSets)
        }
    }

    private var usedShortcuts: Set<Shortcut> {
        Set(shortcuts.values)
            .union(allZones.map(\.shortcut))
            .union(windowSetups.map(\.shortcut))
    }

    private func nextFreeShortcut() -> Shortcut {
        // Control + Option + digit, then Control + Option + function key.
        let keys: [UInt32] = [
            18, 19, 20, 21, 23, 22, 26, 28, 25, 29,
            122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111, 105, 107, 113,
        ]
        for key in keys {
            let candidate = Shortcut(keyCode: key, modifiers: [.control, .option])
            if !usedShortcuts.contains(candidate) {
                return candidate
            }
        }
        return Shortcut(keyCode: 29, modifiers: [.control, .option, .command, .shift])
    }

    private func saveCustomZones() {
        if let data = try? JSONEncoder().encode(customZones) {
            defaults.set(data, forKey: Keys.customZones)
        }
    }

    private func saveDisplayProfiles() {
        if let data = try? JSONEncoder().encode(displayProfiles) {
            defaults.set(data, forKey: Keys.displayProfiles)
        }
    }

    private func saveWindowSetups() {
        if let data = try? JSONEncoder().encode(windowSetups) {
            defaults.set(data, forKey: Keys.windowSetups)
        }
    }

    // MARK: Permission note

    var didShowPermissionExplanation: Bool {
        get { defaults.bool(forKey: Keys.didShowPermissionExplanation) }
        set { defaults.set(newValue, forKey: Keys.didShowPermissionExplanation) }
    }

    private func saveShortcuts() {
        var encoded: [String: Shortcut] = [:]
        for (action, shortcut) in shortcuts {
            encoded[action.rawValue] = shortcut
        }
        if let data = try? JSONEncoder().encode(encoded) {
            defaults.set(data, forKey: Keys.shortcuts)
        }
    }
}
