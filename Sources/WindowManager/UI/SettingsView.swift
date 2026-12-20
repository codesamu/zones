import SwiftUI
import WindowManagerCore

private enum ShortcutSlot: Equatable {
    case action(WindowAction)
    case customZone(UUID)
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

    var body: some View {
        TabView {
            shortcutsTab
                .tabItem { Text("Shortcuts") }
            zonesTab
                .tabItem { Text("Zones") }
            layoutTab
                .tabItem { Text("Layout") }
            generalTab
                .tabItem { Text("General") }
            aboutTab
                .tabItem { Text("About") }
        }
        .frame(width: 760, height: 560)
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
        .onChange(of: settings.customZones) { _, zones in
            if let id = selectedZoneID, !zones.contains(where: { $0.id == id }) {
                selectedZoneID = nil
            }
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
                if let zone = settings.customZones.first(where: { $0.shortcut == shortcut }) {
                    Text("Also used by \(zone.displayName)")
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

    private var selectedZone: CustomZone? {
        guard let id = selectedZoneID else { return nil }
        return settings.customZones.first(where: { $0.id == id })
    }

    private var zonesTab: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Click a zone to select it. Drag it to move it. Drag an edge or corner to resize it. Drag on empty space to draw a new zone. Edges snap only to the edges of other zones. Use Center H and Center V to center a zone. Use Preview to see the zones on another display shape.")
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
                    previewDisplayRow
                    ZoneCanvasView(
                        settings: settings,
                        selectedID: $selectedZoneID,
                        usableSize: usableSize
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .frame(minHeight: 240)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color.secondary.opacity(0.06))
                    )
                    presetRow
                    zoneSetsRow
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
                    settings.removeAllCustomZones()
                }
                .disabled(settings.customZones.isEmpty)
            }
        }
        .padding(16)
        .alert("Save zone set", isPresented: $showSaveSetAlert) {
            TextField("Set name", text: $newSetName)
            Button("Save") {
                settings.saveZoneSet(named: newSetName)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Saves the current zones and their shortcuts with this name.")
        }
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

    private var zoneSetsRow: some View {
        HStack(spacing: 8) {
            Text("Zone sets:")
                .font(.caption)
                .foregroundStyle(.secondary)
            Menu {
                if settings.zoneSets.isEmpty {
                    Text("No saved sets")
                } else {
                    Section("Load") {
                        ForEach(settings.zoneSets) { set in
                            Button("\(set.displayName) (\(set.zones.count) zones)") {
                                recordingSlot = nil
                                recorderMessage = nil
                                if settings.loadZoneSet(set.id) {
                                    selectedZoneID = settings.customZones.first?.id
                                }
                            }
                        }
                    }
                    Section("Delete") {
                        ForEach(settings.zoneSets) { set in
                            Button("Delete \(set.displayName)", role: .destructive) {
                                settings.deleteZoneSet(set.id)
                            }
                        }
                    }
                }
            } label: {
                Text("Load set")
            }
            .controlSize(.small)
            .disabled(settings.zoneSets.isEmpty)
            .help("Replace the current zones with a saved set.")

            Button("Save current…") {
                recordingSlot = nil
                recorderMessage = nil
                newSetName = "Zone set \(settings.zoneSets.count + 1)"
                showSaveSetAlert = true
            }
            .controlSize(.small)
            .disabled(settings.customZones.isEmpty)
            .help("Save the current zones and their shortcuts as a named set. A saved set with the same name is replaced.")
            Spacer()
        }
    }

    private var presetRow: some View {
        HStack(spacing: 8) {
            Text("Presets:")
                .font(.caption)
                .foregroundStyle(.secondary)
            ForEach(ZonePreset.allCases, id: \.self) { preset in
                Button(preset.title) {
                    recordingSlot = nil
                    recorderMessage = nil
                    let ids = settings.applyPreset(preset, in: usableSize)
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
                let id = settings.addCustomZone(x: 0.25, y: 0.25, width: 0.5, height: 0.5)
                selectedZoneID = id
            }
            .controlSize(.small)
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Zones")
                .font(.headline)
            if settings.customZones.isEmpty {
                Text("No zones yet. Press a preset or drag on the picture to draw a zone.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
            } else {
                List(selection: $selectedZoneID) {
                    ForEach(settings.customZones) { zone in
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

                if let zone = selectedZone {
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
                settings.fillRemainders(around: zone.id)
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
        if let other = settings.customZones.first(where: { $0.id != zone.id && $0.shortcut == zone.shortcut }) {
            return "Also used by \(other.displayName)"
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
        }
        recorderMessage = nil
        recordingSlot = nil
    }

    private func clashName(for shortcut: Shortcut, slot: ShortcutSlot) -> String? {
        switch slot {
        case .action(let action):
            for other in WindowAction.allCases where other != action {
                if settings.shortcut(for: other) == shortcut {
                    return other.title
                }
            }
            if let zone = settings.customZones.first(where: { $0.shortcut == shortcut }) {
                return zone.displayName
            }
        case .customZone(let id):
            for action in WindowAction.allCases {
                if settings.shortcut(for: action) == shortcut {
                    return action.title
                }
            }
            if let zone = settings.customZones.first(where: { $0.id != id && $0.shortcut == shortcut }) {
                return zone.displayName
            }
        }
        return nil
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
                Toggle("Snap windows to screen edges", isOn: $settings.snapToEdges)
                    .font(.headline)
                Text("On (default): drag a window with the mouse and let go near an edge of the monitor. Left or right edge snaps to that half. Top edge fills the usable area. Bottom edge snaps to the bottom half. A corner snaps to that quarter. The same switch is in the menu bar panel.")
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
            Text("Window Manager")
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
            Text("Use the menu bar icon or the shortcuts to place the focused window. Split center and Split screen move the focused window left and the next window behind it right. Custom zones appear in the menu with their own shortcuts. Undo restores the last layout. With snapping on, drag a window to an edge of the monitor to snap it. Only window position and size are read and changed. No network access, no telemetry.")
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
