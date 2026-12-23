import Foundation
import Combine
import WindowManagerCore

/// Saves shortcuts, custom zones (default and per display), named zone presets,
/// window setups, and the layout option in UserDefaults.
final class SettingsStore: ObservableObject {
    static let shared = SettingsStore()

    private enum Keys {
        static let shortcuts = "shortcuts.v1"
        static let customZones = "customZones.v1"
        static let zoneSets = "zoneSets.v1"
        static let activePresets = "activePresets.v1"
        static let displayProfiles = "displayProfiles.v1"
        static let windowSetups = "windowSetups.v1"
        static let hiddenActions = "hiddenActions.v1"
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

    /// Named zone presets (zone sets). Each preset can toggle its zones on a display.
    @Published var zoneSets: [ZoneSet] {
        didSet { saveZoneSets() }
    }

    /// Which preset is active on each display. Keys come from `PresetZones.key(forDisplayNamed:)`.
    @Published var activePresets: [String: PresetSelection] {
        didSet { saveActivePresets() }
    }

    /// Zone sets for specific displays, matched by display name.
    @Published var displayProfiles: [DisplayZoneProfile] {
        didSet { saveDisplayProfiles() }
    }

    /// Named window setups. Each setup moves matching app windows into zones.
    @Published var windowSetups: [WindowSetup] {
        didSet { saveWindowSetups() }
    }

    /// Built-in actions hidden from the menu bar panel. Their shortcuts still work.
    @Published var hiddenActions: Set<WindowAction> {
        didSet { saveHiddenActions() }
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
        if let data = defaults.data(forKey: Keys.activePresets),
           let decoded = try? JSONDecoder().decode([String: PresetSelection].self, from: data) {
            self.activePresets = decoded
        } else {
            self.activePresets = [:]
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
        let savedHidden = defaults.stringArray(forKey: Keys.hiddenActions) ?? []
        self.hiddenActions = Set(savedHidden.compactMap(WindowAction.init(rawValue:)))
        self.useFullHeight = defaults.bool(forKey: Keys.useFullHeight)
        if defaults.object(forKey: Keys.snapToEdges) == nil {
            self.snapToEdges = true
        } else {
            self.snapToEdges = defaults.bool(forKey: Keys.snapToEdges)
        }
    }

    // MARK: Shortcuts and menu visibility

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

    /// Built-in actions shown in the menu bar panel, in their usual order.
    var shownActions: [WindowAction] {
        WindowAction.allCases.filter { !hiddenActions.contains($0) }
    }

    /// Shows or hides a built-in action in the menu bar panel. Its shortcut still works.
    func setAction(_ action: WindowAction, shown: Bool) {
        if shown {
            hiddenActions.remove(action)
        } else {
            hiddenActions.insert(action)
        }
    }

    // MARK: Custom zones

    /// Base zones for a display: its own set when one exists, otherwise the default zones.
    /// This ignores any active preset.
    func baseZones(forDisplay name: String?) -> [CustomZone] {
        DisplayZones.zones(forDisplayNamed: name, profiles: displayProfiles, defaultZones: customZones)
    }

    /// Zones in use on a display: the active preset's zones when one is active,
    /// otherwise the display's base zones.
    func zones(forDisplay name: String?) -> [CustomZone] {
        PresetZones.zones(
            forDisplayNamed: name,
            presets: zoneSets,
            choices: activePresets,
            profiles: displayProfiles,
            defaultZones: customZones
        )
    }

    /// The preset that is active on a display, if any.
    func activePreset(forDisplay name: String?) -> ZoneSet? {
        PresetZones.activePreset(forDisplayNamed: name, presets: zoneSets, choices: activePresets)
    }

    func activePresetID(forDisplay name: String?) -> UUID? {
        activePreset(forDisplay: name)?.id
    }

    /// All custom zones: the default set, every display profile, and every preset, once each.
    var allZones: [CustomZone] {
        var seen = Set<UUID>()
        var result: [CustomZone] = []
        let lists = [customZones, displayProfiles.flatMap(\.zones), zoneSets.flatMap(\.zones)]
        for zone in lists.flatMap({ $0 }) where seen.insert(zone.id).inserted {
            result.append(zone)
        }
        return result
    }

    /// Zones that are in use now on at least one display, once each. These get global shortcuts.
    var registeredZones: [CustomZone] {
        var seen = Set<UUID>()
        var result: [CustomZone] = []
        for key in PresetZones.displayKeys(profiles: displayProfiles, choices: activePresets) {
            let name = key.isEmpty ? nil : key
            for zone in zones(forDisplay: name) where seen.insert(zone.id).inserted {
                result.append(zone)
            }
        }
        return result
    }

    /// A zone by id from any set.
    func zone(withID id: UUID) -> CustomZone? {
        allZones.first { $0.id == id }
    }

    private func normalizedDisplayName(_ name: String?) -> String? {
        guard let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
        return trimmed
    }

    /// Edits the zones shown for a display: the active preset's zones when one is active,
    /// otherwise the display's own set, otherwise the default set.
    private func mutateZones(display: String?, _ body: (inout [CustomZone]) -> Void) {
        let trimmed = normalizedDisplayName(display)
        if let preset = activePreset(forDisplay: trimmed),
           let index = zoneSets.firstIndex(where: { $0.id == preset.id }) {
            var zones = zoneSets[index].zones
            body(&zones)
            zoneSets[index].zones = zones
            return
        }
        guard let name = trimmed else {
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
        let existing = zones(forDisplay: display)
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
        let existing = Set(zones(forDisplay: display).map(\.displayName))
        if !existing.contains(base) { return base }
        var number = 2
        while existing.contains("\(base) \(number)") {
            number += 1
        }
        return "\(base) \(number)"
    }

    /// Changes one zone by id, in the default set, in every display profile, and in every preset.
    func updateCustomZone(_ id: UUID, _ change: (inout CustomZone) -> Void) {
        func updated(_ list: inout [CustomZone]) -> Bool {
            guard let index = list.firstIndex(where: { $0.id == id }) else { return false }
            var zone = list[index]
            change(&zone)
            list[index] = zone.validated()
            return true
        }
        var zones = customZones
        if updated(&zones) { customZones = zones }
        for profileIndex in displayProfiles.indices where displayProfiles[profileIndex].zones.contains(where: { $0.id == id }) {
            var list = displayProfiles[profileIndex].zones
            _ = updated(&list)
            displayProfiles[profileIndex].zones = list
        }
        for setIndex in zoneSets.indices where zoneSets[setIndex].zones.contains(where: { $0.id == id }) {
            var list = zoneSets[setIndex].zones
            _ = updated(&list)
            zoneSets[setIndex].zones = list
        }
    }

    func setCustomZoneShortcut(_ shortcut: Shortcut, for id: UUID) {
        updateCustomZone(id) { $0.shortcut = shortcut }
    }

    func setCustomZoneShowInMenu(_ show: Bool, for id: UUID) {
        updateCustomZone(id) { $0.showInMenu = show }
    }

    /// Removes a zone by id from the default set, every display profile, and every preset.
    func removeCustomZone(_ id: UUID) {
        customZones.removeAll { $0.id == id }
        for index in displayProfiles.indices {
            displayProfiles[index].zones.removeAll { $0.id == id }
        }
        for index in zoneSets.indices {
            zoneSets[index].zones.removeAll { $0.id == id }
        }
    }

    /// Removes every zone shown for a display: the active preset's zones when one is active,
    /// otherwise the display's own set, otherwise the default set.
    func removeAllCustomZones(display: String? = nil) {
        let trimmed = normalizedDisplayName(display)
        if activePreset(forDisplay: trimmed) != nil {
            mutateZones(display: display) { $0.removeAll() }
            return
        }
        if let name = trimmed {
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

    func setWindowSetupShowInMenu(_ show: Bool, for id: UUID) {
        updateWindowSetup(id) { $0.showInMenu = show }
    }

    func removeWindowSetup(_ id: UUID) {
        windowSetups.removeAll { $0.id == id }
    }

    // MARK: Presets (zone sets)

    /// Toggles a preset on a display: switches to it, or back to the previous preset when it
    /// is already active. Does nothing when there is no such preset.
    func togglePreset(_ id: UUID, display: String?) {
        let key = PresetZones.key(forDisplayNamed: display)
        let current = activePresets[key] ?? PresetSelection()
        let next = PresetZones.toggled(preset: id, current: current, available: zoneSets)
        guard next != current else { return }
        var map = activePresets
        map[key] = next
        activePresets = PresetZones.pruned(map, available: zoneSets)
    }

    /// Sets the active preset for a display. Nil switches back to the display's base zones.
    func setActivePreset(_ id: UUID?, display: String?) {
        let key = PresetZones.key(forDisplayNamed: display)
        var map = activePresets
        let current = map[key] ?? PresetSelection()
        if let id {
            guard zoneSets.contains(where: { $0.id == id }) else { return }
            guard current.active != id else { return }
            map[key] = PresetSelection(active: id, previous: current.active)
        } else {
            guard current.active != nil else { return }
            map[key] = PresetSelection(active: nil, previous: current.active)
        }
        activePresets = PresetZones.pruned(map, available: zoneSets)
    }

    /// Saves the zones shown for a display (or the default zones) as a named preset.
    /// Replaces the zones of a preset with the same name. A new preset gets the first free shortcut.
    @discardableResult
    func saveZoneSet(named rawName: String, display: String? = nil) -> UUID? {
        let source = zones(forDisplay: display)
        guard !source.isEmpty else { return nil }
        let trimmed = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        // Fresh zone ids keep the saved preset independent from the zones it was copied from.
        let zones = source.map { zone -> CustomZone in
            var copy = zone.validated()
            copy.id = UUID()
            return copy
        }
        if !trimmed.isEmpty,
           let index = zoneSets.firstIndex(where: {
               $0.displayName.caseInsensitiveCompare(trimmed) == .orderedSame
           }) {
            zoneSets[index].zones = zones
            return zoneSets[index].id
        }
        let name = trimmed.isEmpty ? uniqueZoneSetName() : trimmed
        let set = ZoneSet(name: name, zones: zones, shortcut: nextFreeShortcut())
        zoneSets.append(set)
        return set.id
    }

    func renameZoneSet(_ id: UUID, _ name: String) {
        guard let index = zoneSets.firstIndex(where: { $0.id == id }) else { return }
        zoneSets[index].name = name
    }

    func setZoneSetShortcut(_ shortcut: Shortcut?, for id: UUID) {
        guard let index = zoneSets.firstIndex(where: { $0.id == id }) else { return }
        zoneSets[index].shortcut = shortcut
    }

    func setZoneSetShowInMenu(_ show: Bool, for id: UUID) {
        guard let index = zoneSets.firstIndex(where: { $0.id == id }) else { return }
        zoneSets[index].showInMenu = show
    }

    func deleteZoneSet(_ id: UUID) {
        zoneSets.removeAll { $0.id == id }
        activePresets = PresetZones.pruned(activePresets, available: zoneSets)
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

    private func saveActivePresets() {
        if let data = try? JSONEncoder().encode(activePresets) {
            defaults.set(data, forKey: Keys.activePresets)
        }
    }

    private func saveHiddenActions() {
        defaults.set(hiddenActions.map(\.rawValue), forKey: Keys.hiddenActions)
    }

    private var usedShortcuts: Set<Shortcut> {
        Set(shortcuts.values)
            .union(registeredZones.map(\.shortcut))
            .union(windowSetups.map(\.shortcut))
            .union(zoneSets.compactMap(\.shortcut))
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
