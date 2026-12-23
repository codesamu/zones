import AppKit
import SwiftUI
import WindowManagerCore

private enum ShortcutSlot: Equatable {
    case action(WindowAction)
    case customZone(UUID)
    case zoneSet(UUID)
    case windowSetup(UUID)
}

private struct SetupTargetChoice: Hashable {
    let target: SetupTarget
    let title: String

    static func == (a: SetupTargetChoice, b: SetupTargetChoice) -> Bool { a.target == b.target }
    func hash(into hasher: inout Hasher) { hasher.combine(target) }
}

private struct RunningAppChoice: Hashable {
    let name: String
    let bundleIdentifier: String
}

struct SettingsView: View {
    @ObservedObject var settings: SettingsStore
    @ObservedObject var controller: LayoutController
    @ObservedObject var loginItem: LoginItemManager

    @State private var recordingSlot: ShortcutSlot?
    @State private var recorderMessage: String?
    @State private var selectedZoneID: UUID?
    @State private var showSaveSetAlert = false
    @State private var newSetName = ""
    @State private var previewDisplay: ZonePreviewDisplay = .connected
    /// Empty means the default zone set. Otherwise the name of the display whose set is edited.
    @State private var editingDisplayName = ""

    var body: some View {
        TabView {
            shortcutsTab
                .tabItem { Text("Shortcuts") }
            zonesTab
                .tabItem { Text("Zones") }
            presetsTab
                .tabItem { Text("Presets") }
            setupsTab
                .tabItem { Text("Setups") }
            layoutTab
                .tabItem { Text("Layout") }
            generalTab
                .tabItem { Text("General") }
            aboutTab
                .tabItem { Text("About") }
        }
        .frame(width: 760, height: 560)
        .alert("Save preset", isPresented: $showSaveSetAlert) {
            TextField("Preset name", text: $newSetName)
            Button("Save") {
                settings.saveZoneSet(named: newSetName, display: editDisplay)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Saves the zones shown for this display as a named preset with its own shortcut. A preset with the same name is replaced.")
        }
        .background(
            KeyCaptureView(
                isActive: recordingSlot != nil,
                onKey: { keyCode, modifiers in
                    handleCapture(keyCode: keyCode, modifiers: modifiers)
                },
                onCancel: {
                    recordingSlot = nil
                    recorderMessage = nil
                }
            )
            .frame(width: 0, height: 0)
        )
        .onAppear {
            controller.refreshPermission()
            controller.refreshDisplay(for: nil)
            loginItem.refresh()
        }
        .onChange(of: settings.useFullHeight) { _, _ in
            controller.refreshDisplay(for: nil)
        }
        .onChange(of: settings.customZones) { _, _ in
            pruneSelection()
        }
        .onChange(of: settings.displayProfiles) { _, _ in
            pruneSelection()
        }
        .onChange(of: settings.zoneSets) { _, _ in
            pruneSelection()
        }
        .onChange(of: settings.activePresets) { _, _ in
            pruneSelection()
        }
    }

    // MARK: Shortcuts

    private var shortcutsTab: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Click a shortcut, then press the new keys. Press Esc to cancel.")
                .font(.caption)
                .foregroundStyle(.secondary)

            if let recorderMessage {
                Text(recorderMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            List {
                ForEach(WindowAction.allCases, id: \.self) { action in
                    shortcutRow(action)
                }
            }
            .listStyle(.bordered)

            HStack {
                Spacer()
                Button("Reset to defaults") {
                    recordingSlot = nil
                    recorderMessage = nil
                    settings.resetShortcuts()
                }
            }
        }
        .padding(16)
    }

    private func shortcutRow(_ action: WindowAction) -> some View {
        let shortcut = settings.shortcut(for: action)
        let conflicts = settings.duplicateConflicts[action] ?? []
        let warning = ShortcutChecks.systemWarning(for: shortcut)
        let isRecording = recordingSlot == .action(action)

        return HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(action.title)
                if !conflicts.isEmpty {
                    Text("Also used by " + conflicts.map(\.title).joined(separator: ", "))
                        .font(.caption)
                        .foregroundStyle(.red)
                }
                if let zone = settings.allZones.first(where: { $0.shortcut == shortcut }) {
                    Text("Also used by \(zone.displayName)")
                        .font(.caption)
                        .foregroundStyle(.red)
                }
                if let setup = settings.windowSetups.first(where: { $0.shortcut == shortcut }) {
                    Text("Also used by setup \(setup.displayName)")
                        .font(.caption)
                        .foregroundStyle(.red)
                }
                if let set = settings.zoneSets.first(where: { $0.shortcut == shortcut }) {
                    Text("Also used by preset \(set.displayName)")
                        .font(.caption)
                        .foregroundStyle(.red)
                }
                if let warning {
                    Text(warning)
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
            Spacer()
            Toggle("Show in menu", isOn: Binding(
                get: { !settings.hiddenActions.contains(action) },
                set: { settings.setAction(action, shown: $0) }
            ))
            .toggleStyle(.checkbox)
            .controlSize(.small)
            .help("Show this action in the menu bar panel. Its shortcut still works when hidden.")
            Button {
                if isRecording {
                    recordingSlot = nil
                    recorderMessage = nil
                } else {
                    recordingSlot = .action(action)
                    recorderMessage = nil
                }
            } label: {
                Text(isRecording ? "Press keys…" : shortcut.displayString)
                    .font(.body.monospaced())
                    .frame(minWidth: 110)
            }
            .buttonStyle(.bordered)
            .tint(isRecording ? .accentColor : nil)
        }
        .padding(.vertical, 2)
    }

    // MARK: Custom zones

    /// Usable area in points for the picture and preset math.
    /// Uses the chosen preview display shape, or the connected display for `.connected`.
    private var usableSize: CGSize {
        if let preview = previewDisplay.previewUsableSize {
            return preview
        }
        if let d = controller.display, d.usableWidth > 0, d.usableHeight > 0 {
            return CGSize(width: d.usableWidth, height: d.usableHeight)
        }
        return CGSize(width: 1440, height: 900)
    }

    /// Nil edits the default zone set; a string edits that display's own set.
    private var editDisplay: String? {
        editingDisplayName.isEmpty ? nil : editingDisplayName
    }

    /// Zones currently shown in the editor.
    private var editedZones: [CustomZone] {
        settings.zones(forDisplay: editDisplay)
    }

    private var editedZone: CustomZone? {
        guard let id = selectedZoneID else { return nil }
        return editedZones.first(where: { $0.id == id })
    }

    /// Connected display names plus names of saved display profiles.
    private var displayProfileChoices: [String] {
        var names: [String] = []
        for name in controller.displayNames + settings.displayProfiles.map(\.displayName) {
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty,
                  !names.contains(where: { $0.caseInsensitiveCompare(trimmed) == .orderedSame }) else { continue }
            names.append(trimmed)
        }
        return names
    }

    private func pruneSelection() {
        if let id = selectedZoneID, !editedZones.contains(where: { $0.id == id }) {
            selectedZoneID = nil
        }
    }

    private var zonesTab: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Click a zone to select it. Drag it to move it. Drag an edge or corner to resize it. Drag on empty space to draw a new zone. Edges snap only to the edges of other zones. Use Center H and Center V to center a zone. Type exact percents, fractions or a ratio in the sidebar. Use Preview to see the zones on another display shape.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if let recorderMessage {
                Text(recorderMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 8) {
                    zoneProfileRow
                    previewDisplayRow
                    ZoneCanvasView(
                        settings: settings,
                        selectedID: $selectedZoneID,
                        usableSize: usableSize,
                        displayName: editDisplay
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .frame(minHeight: 240)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color.secondary.opacity(0.06))
                    )
                    presetRow
                    presetPickerRow
                }

                sidebar
                    .frame(width: 230, alignment: .topLeading)
                    .frame(maxHeight: .infinity, alignment: .topLeading)
            }
            .frame(maxHeight: .infinity, alignment: .top)

            HStack {
                Text("Each zone appears in the menu with its own shortcut. Click a shortcut, then press the new keys. Press Esc to cancel.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button("Remove all") {
                    recordingSlot = nil
                    recorderMessage = nil
                    settings.removeAllCustomZones(display: editDisplay)
                }
                .disabled(editedZones.isEmpty)
            }
        }
        .padding(16)
    }

    private var zoneProfileRow: some View {
        HStack(spacing: 8) {
            Text("Zones for:")
                .font(.caption)
                .foregroundStyle(.secondary)
            Picker("Display", selection: $editingDisplayName) {
                Text("Default (all displays)").tag("")
                ForEach(displayProfileChoices, id: \.self) { name in
                    Text(name).tag(name)
                }
            }
            .labelsHidden()
            .frame(maxWidth: 260)
            .onChange(of: editingDisplayName) { _, _ in
                selectedZoneID = nil
                recordingSlot = nil
                recorderMessage = nil
            }
            if !editingDisplayName.isEmpty {
                Button("Remove display zones", role: .destructive) {
                    settings.removeDisplayProfile(named: editingDisplayName)
                    editingDisplayName = ""
                    selectedZoneID = nil
                }
                .controlSize(.small)
                .disabled(settings.displayProfiles.first(where: {
                    $0.displayName.caseInsensitiveCompare(editingDisplayName) == .orderedSame
                }) == nil)
                .help("Delete this display's own zones. The display then uses the default zones again.")
            }
            Spacer()
        }
        .help("Zones for a display apply only on that display. Default applies on every display that has no set of its own.")
    }

    private var previewDisplayRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text("Preview:")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Picker("Preview display", selection: $previewDisplay) {
                    ForEach(ZonePreviewDisplay.allCases, id: \.self) { display in
                        Text(display.title).tag(display)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .help("Change the shape of the zone picture to see how the zones look on another display.")
            }
            if previewDisplay != .connected,
               let usable = previewDisplay.previewUsableSize,
               let pixels = previewDisplay.previewPixelSize {
                Text("Preview of \(previewDisplay.detail): \(Int(usable.width)) × \(Int(usable.height)) pt usable, \(Int(pixels.width)) × \(Int(pixels.height)) px. Zones keep their percentages. Presets use this size.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var presetPickerRow: some View {
        let activeID = settings.activePresetID(forDisplay: editDisplay)
        return HStack(spacing: 8) {
            Text("Preset:")
                .font(.caption)
                .foregroundStyle(.secondary)
            Picker("Preset", selection: Binding(
                get: { activeID },
                set: { newValue in
                    recordingSlot = nil
                    recorderMessage = nil
                    settings.setActivePreset(newValue, display: editDisplay)
                    selectedZoneID = settings.zones(forDisplay: editDisplay).first?.id
                }
            )) {
                Text("None (custom zones)").tag(UUID?.none)
                ForEach(settings.zoneSets) { set in
                    Text("\(set.displayName) (\(set.zones.count) zones)").tag(Optional(set.id))
                }
            }
            .labelsHidden()
            .frame(maxWidth: 240)
            .help("Switch this display to a saved preset. Each preset can also have its own shortcut in the Presets tab. The active preset replaces this display's zones for snapping and the menu.")

            Button("Save as preset…") {
                recordingSlot = nil
                recorderMessage = nil
                newSetName = "Preset \(settings.zoneSets.count + 1)"
                showSaveSetAlert = true
            }
            .controlSize(.small)
            .disabled(editedZones.isEmpty)
            .help("Save the zones shown for this display as a named preset. A preset with the same name is replaced.")

            if activeID != nil {
                Text("Preset active")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
    }

    private var presetRow: some View {
        HStack(spacing: 8) {
            Text("Add zones:")
                .font(.caption)
                .foregroundStyle(.secondary)
            ForEach(ZonePreset.allCases, id: \.self) { preset in
                Button(preset.title) {
                    recordingSlot = nil
                    recorderMessage = nil
                    let ids = settings.applyPreset(preset, in: usableSize, display: editDisplay)
                    if let first = ids.first {
                        selectedZoneID = first
                    }
                }
                .controlSize(.small)
            }
            Spacer()
            Button("Add zone") {
                recordingSlot = nil
                recorderMessage = nil
                let id = settings.addCustomZone(x: 0.25, y: 0.25, width: 0.5, height: 0.5, display: editDisplay)
                selectedZoneID = id
            }
            .controlSize(.small)
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Zones")
                .font(.headline)
            if editedZones.isEmpty {
                Text("No zones yet. Press a preset or drag on the picture to draw a zone.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
            } else {
                List(selection: $selectedZoneID) {
                    ForEach(editedZones) { zone in
                        VStack(alignment: .leading, spacing: 1) {
                            Text(zone.displayName)
                                .lineLimit(1)
                            Text(zone.shortcut.displayString)
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                        }
                        .tag(Optional(zone.id))
                    }
                }
                .listStyle(.bordered)
                .frame(minHeight: 110, maxHeight: .infinity)

                if let zone = editedZone {
                    Divider()
                    zoneEditor(zone)
                }
            }
        }
    }

    private func zoneEditor(_ zone: CustomZone) -> some View {
        let isRecording = recordingSlot == .customZone(zone.id)
        let warning = customZoneWarning(zone)
        let canFill = !ZonePresets.fillRemainders(around: zone).isEmpty
        return VStack(alignment: .leading, spacing: 6) {
            TextField("Name", text: Binding(
                get: { zone.name },
                set: { newValue in
                    settings.updateCustomZone(zone.id) { $0.name = newValue }
                }
            ))
            .textFieldStyle(.roundedBorder)

            HStack(spacing: 6) {
                Button {
                    if isRecording {
                        recordingSlot = nil
                        recorderMessage = nil
                    } else {
                        recordingSlot = .customZone(zone.id)
                        recorderMessage = nil
                    }
                } label: {
                    Text(isRecording ? "Press keys…" : zone.shortcut.displayString)
                        .font(.body.monospaced())
                        .frame(minWidth: 90)
                }
                .buttonStyle(.bordered)
                .tint(isRecording ? .accentColor : nil)

                Button {
                    if recordingSlot == .customZone(zone.id) {
                        recordingSlot = nil
                    }
                    recorderMessage = nil
                    settings.removeCustomZone(zone.id)
                } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(.borderless)
                .help("Remove this zone")
            }

            Button("Fill rest of screen") {
                settings.fillRemainders(around: zone.id, display: editDisplay)
            }
            .controlSize(.small)
            .disabled(!canFill)
            .help("Add zones for the empty space next to this zone: left and right, then top and bottom.")

            HStack(spacing: 6) {
                Button("Center H") {
                    settings.updateCustomZone(zone.id) { $0 = $0.centeredHorizontally() }
                }
                .controlSize(.small)
                .help("Center this zone left to right.")
                Button("Center V") {
                    settings.updateCustomZone(zone.id) { $0 = $0.centeredVertically() }
                }
                .controlSize(.small)
                .help("Center this zone top to bottom.")
            }

            Text("X \(percent(zone.x))% · Y \(percent(zone.y))% · W \(percent(zone.width))% · H \(percent(zone.height))%")
                .font(.caption2)
                .foregroundStyle(.secondary)

            ZoneGeometryEditor(zone: zone, usableSize: usableSize) { updated in
                settings.updateCustomZone(zone.id) { $0 = updated }
            }
            .id(zone.id)

            Toggle("Show in menu", isOn: Binding(
                get: { zone.showInMenu },
                set: { settings.setCustomZoneShowInMenu($0, for: zone.id) }
            ))
            .toggleStyle(.checkbox)
            .controlSize(.small)
            .help("Show this zone's button in the menu bar panel. Its shortcut still works when hidden.")

            if let warning {
                Text(warning)
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func percent(_ value: Double) -> Int {
        Int((value * 100).rounded())
    }

    private func customZoneWarning(_ zone: CustomZone) -> String? {
        if let action = WindowAction.allCases.first(where: { settings.shortcut(for: $0) == zone.shortcut }) {
            return "Also used by \(action.title)"
        }
        if let other = (settings.registeredZones + editedZones).first(where: { $0.id != zone.id && $0.shortcut == zone.shortcut }) {
            return "Also used by \(other.displayName)"
        }
        if let setup = settings.windowSetups.first(where: { $0.shortcut == zone.shortcut }) {
            return "Also used by setup \(setup.displayName)"
        }
        if let set = settings.zoneSets.first(where: { $0.shortcut == zone.shortcut }) {
            return "Also used by preset \(set.displayName)"
        }
        return ShortcutChecks.systemWarning(for: zone.shortcut)
    }

    private func handleCapture(keyCode: UInt32, modifiers: Modifiers) {
        guard let slot = recordingSlot else { return }
        let newShortcut = Shortcut(keyCode: keyCode, modifiers: modifiers)
        guard newShortcut.isValid else {
            recorderMessage = "Add at least Control, Option, or Command."
            return
        }
        if let clashName = clashName(for: newShortcut, slot: slot) {
            recorderMessage = "\(newShortcut.displayString) is already used by \(clashName)."
            return
        }
        switch slot {
        case .action(let action):
            settings.setShortcut(newShortcut, for: action)
        case .customZone(let id):
            settings.setCustomZoneShortcut(newShortcut, for: id)
        case .zoneSet(let id):
            settings.setZoneSetShortcut(newShortcut, for: id)
        case .windowSetup(let id):
            settings.setWindowSetupShortcut(newShortcut, for: id)
        }
        recorderMessage = nil
        recordingSlot = nil
    }

    private func clashName(for shortcut: Shortcut, slot: ShortcutSlot) -> String? {
        func actionClash(excluding excluded: WindowAction? = nil) -> String? {
            WindowAction.allCases.first { $0 != excluded && settings.shortcut(for: $0) == shortcut }?.title
        }
        switch slot {
        case .action(let action):
            if let name = actionClash(excluding: action) { return name }
            if let zone = settings.registeredZones.first(where: { $0.shortcut == shortcut }) {
                return zone.displayName
            }
            if let setup = settings.windowSetups.first(where: { $0.shortcut == shortcut }) {
                return "setup \(setup.displayName)"
            }
            if let set = settings.zoneSets.first(where: { $0.shortcut == shortcut }) {
                return "preset \(set.displayName)"
            }
        case .customZone(let id):
            if let name = actionClash() { return name }
            if let zone = (settings.registeredZones + editedZones).first(where: { $0.id != id && $0.shortcut == shortcut }) {
                return zone.displayName
            }
            if let setup = settings.windowSetups.first(where: { $0.shortcut == shortcut }) {
                return "setup \(setup.displayName)"
            }
            if let set = settings.zoneSets.first(where: { $0.shortcut == shortcut }) {
                return "preset \(set.displayName)"
            }
        case .zoneSet(let id):
            if let name = actionClash() { return name }
            if let zone = settings.registeredZones.first(where: { $0.shortcut == shortcut }) {
                return zone.displayName
            }
            if let setup = settings.windowSetups.first(where: { $0.shortcut == shortcut }) {
                return "setup \(setup.displayName)"
            }
            if let other = settings.zoneSets.first(where: { $0.id != id && $0.shortcut == shortcut }) {
                return "preset \(other.displayName)"
            }
        case .windowSetup(let id):
            if let name = actionClash() { return name }
            if let zone = settings.registeredZones.first(where: { $0.shortcut == shortcut }) {
                return zone.displayName
            }
            if let set = settings.zoneSets.first(where: { $0.shortcut == shortcut }) {
                return "preset \(set.displayName)"
            }
            if let other = settings.windowSetups.first(where: { $0.id != id && $0.shortcut == shortcut }) {
                return "setup \(other.displayName)"
            }
        }
        return nil
    }

    // MARK: Window setups

    private var setupsTab: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("A window setup moves the open windows of the chosen apps into zones with one shortcut, for example a browser on the left and notes on the right. If an app in a setup is not open, Zones opens it first. Give each setup its own shortcut.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if let recorderMessage {
                Text(recorderMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if settings.windowSetups.isEmpty {
                        Text("No setups yet. Press Add setup to make one.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    ForEach(settings.windowSetups) { setup in
                        setupEditor(setup)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack {
                Spacer()
                Button("Add setup") {
                    recordingSlot = nil
                    recorderMessage = nil
                    settings.addWindowSetup()
                }
            }
        }
        .padding(16)
    }

    private func setupEditor(_ setup: WindowSetup) -> some View {
        let isRecording = recordingSlot == .windowSetup(setup.id)
        let warning = setupWarning(setup)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                TextField("Setup name", text: Binding(
                    get: { setup.name },
                    set: { newValue in
                        settings.updateWindowSetup(setup.id) { $0.name = newValue }
                    }
                ))
                .textFieldStyle(.roundedBorder)

                Button {
                    if isRecording {
                        recordingSlot = nil
                        recorderMessage = nil
                    } else {
                        recordingSlot = .windowSetup(setup.id)
                        recorderMessage = nil
                    }
                } label: {
                    Text(isRecording ? "Press keys…" : setup.shortcut.displayString)
                        .font(.body.monospaced())
                        .frame(minWidth: 90)
                }
                .buttonStyle(.bordered)
                .tint(isRecording ? .accentColor : nil)

                Button {
                    if recordingSlot == .windowSetup(setup.id) {
                        recordingSlot = nil
                    }
                    recorderMessage = nil
                    settings.removeWindowSetup(setup.id)
                                } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(.borderless)
                .help("Remove this setup")

                Toggle("Show in menu", isOn: Binding(
                    get: { setup.showInMenu },
                    set: { settings.setWindowSetupShowInMenu($0, for: setup.id) }
                ))
                .toggleStyle(.checkbox)
                .controlSize(.small)
                .help("Show this setup's button in the menu bar panel. Its shortcut still works when hidden.")
            }

            if let warning {
                Text(warning)
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }

            ForEach(setup.items.indices, id: \.self) { index in
                setupItemRow(setup, index)
            }

            HStack(spacing: 8) {
                Button("Add window") {
                    settings.updateWindowSetup(setup.id) {
                        $0.items.append(
                            WindowSetupItem(appName: "App", bundleIdentifier: "", target: .action(.centerLeft))
                        )
                    }
                }
                .controlSize(.small)

                Menu {
                    if runningAppsForPicker.isEmpty {
                        Text("No running apps")
                    } else {
                        ForEach(runningAppsForPicker, id: \.self) { app in
                            Button("\(app.name) (\(app.bundleIdentifier))") {
                                settings.updateWindowSetup(setup.id) {
                                    $0.items.append(
                                        WindowSetupItem(
                                            appName: app.name,
                                            bundleIdentifier: app.bundleIdentifier,
                                            target: .action(.centerRight)
                                        )
                                    )
                                }
                            }
                        }
                    }
                } label: {
                    Text("Add running app")
                }
                .controlSize(.small)
                Spacer()
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.secondary.opacity(0.06)))
    }

    private func setupItemRow(_ setup: WindowSetup, _ index: Int) -> some View {
        let item = setup.items[index]
        return HStack(spacing: 6) {
            TextField("App name", text: Binding(
                get: { item.appName },
                set: { value in updateSetupItem(setup, index) { $0.appName = value } }
            ))
            .textFieldStyle(.roundedBorder)
            .frame(width: 120)

            TextField("Bundle ID", text: Binding(
                get: { item.bundleIdentifier },
                set: { value in updateSetupItem(setup, index) { $0.bundleIdentifier = value } }
            ))
            .textFieldStyle(.roundedBorder)

            Picker("Zone", selection: Binding(
                get: { SetupTargetChoice(target: item.target, title: setupTargetTitle(item.target)) },
                set: { choice in updateSetupItem(setup, index) { $0.target = choice.target } }
            )) {
                ForEach(setupChoices(for: item.target), id: \.self) { choice in
                    Text(choice.title).tag(choice)
                }
            }
            .labelsHidden()
            .frame(width: 170)

            Button {
                settings.updateWindowSetup(setup.id) { $0.items.remove(at: index) }
            } label: {
                Image(systemName: "minus.circle")
            }
            .buttonStyle(.borderless)
            .help("Remove this window")
        }
    }

    private func updateSetupItem(_ setup: WindowSetup, _ index: Int, _ change: (inout WindowSetupItem) -> Void) {
        settings.updateWindowSetup(setup.id) { value in
            guard value.items.indices.contains(index) else { return }
            change(&value.items[index])
        }
    }

    private func setupTargetTitle(_ target: SetupTarget) -> String {
        switch target {
        case .action(let action):
            return "Built-in: \(action.title)"
        case .customZone(let id):
            if let zone = settings.zone(withID: id) {
                return "Zone: \(zone.displayName)"
            }
            return "Zone: (removed)"
        }
    }

    private func setupChoices(for current: SetupTarget) -> [SetupTargetChoice] {
        var choices: [SetupTargetChoice] = []
        for action in WindowAction.allCases where action.zone != nil || action == .fullScreen {
            choices.append(SetupTargetChoice(target: .action(action), title: "Built-in: \(action.title)"))
        }
        for zone in settings.allZones {
            choices.append(SetupTargetChoice(target: .customZone(zone.id), title: "Zone: \(zone.displayName)"))
        }
        let currentChoice = SetupTargetChoice(target: current, title: setupTargetTitle(current))
        if !choices.contains(where: { $0.target == current }) {
            choices.append(currentChoice)
        }
        return choices
    }

    private var runningAppsForPicker: [RunningAppChoice] {
        let own = Bundle.main.bundleIdentifier
        var seen = Set<String>()
        var choices: [RunningAppChoice] = []
        for app in NSWorkspace.shared.runningApplications {
            guard app.activationPolicy == .regular,
                  let bundleID = app.bundleIdentifier,
                  bundleID != own,
                  !seen.contains(bundleID) else { continue }
            seen.insert(bundleID)
            choices.append(RunningAppChoice(name: app.localizedName ?? bundleID, bundleIdentifier: bundleID))
        }
        return choices.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private func setupWarning(_ setup: WindowSetup) -> String? {
        if let action = WindowAction.allCases.first(where: { settings.shortcut(for: $0) == setup.shortcut }) {
            return "Also used by \(action.title)"
        }
        if let zone = settings.registeredZones.first(where: { $0.shortcut == setup.shortcut }) {
            return "Also used by \(zone.displayName)"
        }
        if let other = settings.windowSetups.first(where: { $0.id != setup.id && $0.shortcut == setup.shortcut }) {
            return "Also used by \(other.displayName)"
        }
        if let set = settings.zoneSets.first(where: { $0.shortcut == setup.shortcut }) {
            return "Also used by preset \(set.displayName)"
        }
        return ShortcutChecks.systemWarning(for: setup.shortcut)
    }

    // MARK: Presets

    private var presetsTab: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("A preset is a named set of zones, for example \"Center 16:9 + fill rest\" or \"4 columns\". Give it a shortcut, then press the shortcut to switch the display that holds the focused window to the preset. Press the same shortcut again to switch back to the previous preset, so one key toggles between two layouts. Snapping and the menu use the display's active preset. Click a preset in the Zones tab to pick it from a list instead.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if let recorderMessage {
                Text(recorderMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            HStack(spacing: 8) {
                Text("Zones from:")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Picker("Zones from", selection: $editingDisplayName) {
                    Text("Default (all displays)").tag("")
                    ForEach(displayProfileChoices, id: \.self) { name in
                        Text(name).tag(name)
                    }
                }
                .labelsHidden()
                .frame(maxWidth: 220)
                .onChange(of: editingDisplayName) { _, _ in
                    recordingSlot = nil
                    recorderMessage = nil
                }
                Button("Save current zones as preset…") {
                    recordingSlot = nil
                    recorderMessage = nil
                    newSetName = "Preset \(settings.zoneSets.count + 1)"
                    showSaveSetAlert = true
                }
                .controlSize(.small)
                .disabled(editedZones.isEmpty)
                Spacer()
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if settings.zoneSets.isEmpty {
                        Text("No presets yet. Build zones in the Zones tab, then press Save current zones as preset.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    ForEach(settings.zoneSets) { set in
                        presetEditor(set)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(16)
    }

    private func presetEditor(_ set: ZoneSet) -> some View {
        let isRecording = recordingSlot == .zoneSet(set.id)
        let warning = presetWarning(set)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                TextField("Preset name", text: Binding(
                    get: { set.name },
                    set: { newValue in settings.renameZoneSet(set.id, newValue) }
                ))
                .textFieldStyle(.roundedBorder)

                Button {
                    if isRecording {
                        recordingSlot = nil
                        recorderMessage = nil
                    } else {
                        recordingSlot = .zoneSet(set.id)
                        recorderMessage = nil
                    }
                } label: {
                    Text(isRecording ? "Press keys…" : (set.shortcut?.displayString ?? "No shortcut"))
                        .font(.body.monospaced())
                        .frame(minWidth: 110)
                }
                .buttonStyle(.bordered)
                .tint(isRecording ? .accentColor : nil)

                if set.shortcut != nil {
                    Button {
                        if isRecording {
                            recordingSlot = nil
                            recorderMessage = nil
                        }
                        settings.setZoneSetShortcut(nil, for: set.id)
                    } label: {
                        Image(systemName: "xmark.circle")
                    }
                    .buttonStyle(.borderless)
                    .help("Remove the shortcut. The preset stays in the menu and the Zones tab.")
                }

                Toggle("Show in menu", isOn: Binding(
                    get: { set.showInMenu },
                    set: { settings.setZoneSetShowInMenu($0, for: set.id) }
                ))
                .toggleStyle(.checkbox)
                .controlSize(.small)
                .help("Show this preset's button in the menu bar panel. Its shortcut still works when hidden.")

                Button {
                    if isRecording {
                        recordingSlot = nil
                    }
                    recorderMessage = nil
                    settings.deleteZoneSet(set.id)
                } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(.borderless)
                .help("Delete this preset")
            }

            if let warning {
                Text(warning)
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Text("\(set.zones.count) zones: " + set.zones.map(\.displayName).joined(separator: ", "))
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.secondary.opacity(0.06)))
    }

    private func presetWarning(_ set: ZoneSet) -> String? {
        guard let shortcut = set.shortcut else { return nil }
        if let action = WindowAction.allCases.first(where: { settings.shortcut(for: $0) == shortcut }) {
            return "Also used by \(action.title)"
        }
        if let zone = settings.registeredZones.first(where: { $0.shortcut == shortcut }) {
            return "Also used by \(zone.displayName)"
        }
        if let setup = settings.windowSetups.first(where: { $0.shortcut == shortcut }) {
            return "Also used by setup \(setup.displayName)"
        }
        if let other = settings.zoneSets.first(where: { $0.id != set.id && $0.shortcut == shortcut }) {
            return "Also used by preset \(other.displayName)"
        }
        return ShortcutChecks.systemWarning(for: shortcut)
    }

    // MARK: Layout

    private var layoutTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                displayInfo
                Divider()
                Toggle("Use full display height", isOn: $settings.useFullHeight)
                    .font(.headline)
                Text("Off (recommended): windows stay clear of the menu bar and Dock. The usable area excludes both.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Text("On: windows can use the whole display, including the area under the menu bar and behind the Dock. On the G9 at 5120 × 1440 this gives exactly 1280 / 2560 / 1280.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Text("Every built-in zone is computed from the usable area of the screen that holds the target window. No screen size is hard-coded. On a display narrower than 16:9, the center zone is full width and centered vertically, and the Left and Right actions are disabled.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Text("For exact values with this option off, turn on auto-hide for the menu bar and the Dock.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Divider()
                Toggle("Snap windows to zones", isOn: $settings.snapToEdges)
                    .font(.headline)
                Text("On (default): drag a window with the mouse and let go over one of your custom zones. Its pointer, or the middle of the window, must be inside the zone. The window then fills that zone. The same switch is in the menu bar panel.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Text("Off: windows stay where you drop them. Snapping does nothing, and the shortcuts and custom zones still work.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var displayInfo: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Display")
                .font(.headline)
            if let display = controller.display {
                Text(display.name)
                    .font(.callout)
                Text("Usable area: \(display.usableWidth) × \(display.usableHeight) points")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                if display.pixelWidth > 0 {
                    Text("Resolution: \(display.pixelWidth) × \(display.pixelHeight) pixels")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            } else {
                Text("Reading display…")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Text("Window positions use points, not pixels. On a MacBook M5 display (2880 × 1864 pixels) at 2×, the screen is 1440 × 932 points. The usable area is smaller by the menu bar and Dock. The app reads these values from macOS; it does not hard-code a screen size. If you change the resolution in System Settings → Displays, the point size follows it.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: General

    private var generalTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle("Launch at login", isOn: Binding(
                get: { loginItem.isEnabled },
                set: { loginItem.setEnabled($0) }
            ))
            if let error = loginItem.errorMessage {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
            Text("Off by default. The login item works when the app is in the Applications folder.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(16)
    }

    // MARK: About

    private var aboutTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Zones")
                .font(.title2)
            Text("Version \(appVersion)")
                .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                Circle()
                    .fill(controller.permissionGranted ? Color.green : Color.red)
                    .frame(width: 9, height: 9)
                Text(controller.permissionGranted ? "Accessibility permission: On" : "Accessibility permission: Off")
                Button("Open System Settings") {
                    controller.refreshPermission()
                    AccessibilityService.shared.requestPrompt()
                    AccessibilityService.shared.openSettings()
                }
                .controlSize(.small)
            }
            .onAppear { controller.refreshPermission() }

            Divider()

            Text("How to use")
                .font(.headline)
            Text("Use the menu bar icon or the shortcuts to place the focused window. Split center and Split screen move the focused window left and the next window behind it right. Custom zones appear in the menu with their own shortcuts. Undo restores the last layout. With snapping on, drag a window over one of your zones to snap it to that zone. Only window position and size are read and changed. No network access, no telemetry.")
                .font(.callout)
                .foregroundStyle(.secondary)
            Text("A shortcut must include Control, Option, or Command. Common macOS shortcuts show a warning.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var appVersion: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.1.0"
        return version
    }
}
