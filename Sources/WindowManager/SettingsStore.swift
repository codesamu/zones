import Foundation
import Combine
import WindowManagerCore

/// Saves shortcuts, custom zones, and the layout option in UserDefaults.
final class SettingsStore: ObservableObject {
    static let shared = SettingsStore()

    private enum Keys {
        static let shortcuts = "shortcuts.v1"
        static let customZones = "customZones.v1"
        static let zoneSets = "zoneSets.v1"
        static let useFullHeight = "useFullHeight"
        static let snapToEdges = "snapToEdges"
        static let didShowPermissionExplanation = "didShowPermissionExplanation"
    }

    private let defaults: UserDefaults

    @Published var shortcuts: [WindowAction: Shortcut] {
        didSet { saveShortcuts() }
    }

    /// User-defined zones. Each zone is stored as fractions of the usable area.
    @Published var customZones: [CustomZone] {
        didSet { saveCustomZones() }
    }

    /// Named saved sets of custom zones.
    @Published var zoneSets: [ZoneSet] {
        didSet { saveZoneSets() }
    }

    /// false: respect the menu bar and Dock (usable area).
    /// true: use the full display frame.
    @Published var useFullHeight: Bool {
        didSet { defaults.set(useFullHeight, forKey: Keys.useFullHeight) }
    }

    /// true: dragging a window to an edge of the monitor snaps it to a half, a quarter,
    /// or the full usable area. Off by default only when the user turns it off.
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

    /// Adds a zone from a preset spec, with a unique name and the first free shortcut.
    @discardableResult
    func addCustomZone(_ spec: ZoneSpec) -> UUID {
        let zone = CustomZone(
            name: uniqueZoneName(spec.name),
            x: spec.x,
            y: spec.y,
            width: spec.width,
            height: spec.height,
            shortcut: nextFreeShortcut()
        ).validated()
        customZones.append(zone)
        return zone.id
    }

    /// Adds a zone with a generated "Zone N" name, for example from a drag on the canvas.
    @discardableResult
    func addCustomZone(x: Double, y: Double, width: Double, height: Double) -> UUID {
        addCustomZone(
            ZoneSpec(name: "Zone \(customZones.count + 1)", x: x, y: y, width: width, height: height)
        )
    }

    /// Adds every zone of a preset, computed for the given usable size.
    @discardableResult
    func applyPreset(_ preset: ZonePreset, in usableSize: CGSize) -> [UUID] {
        ZonePresets.specs(for: preset, in: usableSize).map { addCustomZone($0) }
    }

    /// Adds zones for the empty space around one zone (left, right, top, bottom).
    @discardableResult
    func fillRemainders(around id: UUID) -> [UUID] {
        guard let zone = customZones.first(where: { $0.id == id }) else { return [] }
        return ZonePresets.fillRemainders(around: zone).map { addCustomZone($0) }
    }

    private func uniqueZoneName(_ base: String) -> String {
        let existing = Set(customZones.map(\.displayName))
        if !existing.contains(base) { return base }
        var number = 2
        while existing.contains("\(base) \(number)") {
            number += 1
        }
        return "\(base) \(number)"
    }

    func updateCustomZone(_ id: UUID, _ change: (inout CustomZone) -> Void) {
        guard let index = customZones.firstIndex(where: { $0.id == id }) else { return }
        var zone = customZones[index]
        change(&zone)
        customZones[index] = zone.validated()
    }

    func setCustomZoneShortcut(_ shortcut: Shortcut, for id: UUID) {
        updateCustomZone(id) { $0.shortcut = shortcut }
    }

    func removeCustomZone(_ id: UUID) {
        customZones.removeAll { $0.id == id }
    }

    func removeAllCustomZones() {
        customZones = []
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
        Set(shortcuts.values).union(customZones.map(\.shortcut))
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
