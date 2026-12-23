import SwiftUI
import WindowManagerCore

/// The menu bar popover: header, diagram, actions, custom zones, shortcut hints, message, footer.
struct PopoverView: View {
    @ObservedObject var controller: LayoutController
    @ObservedObject var settings: SettingsStore
    var onAction: (WindowAction) -> Void
    var onCustomZone: (CustomZone) -> Void
    var onPreset: (ZoneSet) -> Void
    var onWindowSetup: (WindowSetup) -> Void
    var openSettings: () -> Void
    var openPermissionSettings: () -> Void
    var quit: () -> Void

    private let columns = [
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            LayoutDiagramView(display: controller.display, customZones: displayZones)
            if !controller.permissionGranted {
                permissionBanner
            }
            if let message = controller.message {
                messageBanner(message)
            }
            if !settings.shownActions.isEmpty {
                actions
            }
            presetsSection
            customZonesSection
            windowSetupsSection
            Toggle("Snap windows to zones", isOn: $settings.snapToEdges)
                .controlSize(.small)
                .help("On: drag a window over one of your zones and let go. It snaps to that zone.")
            footer
        }
        .padding(14)
        .frame(width: 340)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text("Zones")
                    .font(.headline)
                Spacer()
                if controller.isBusy {
                    ProgressView()
                        .controlSize(.small)
                }
            }
            if let display = controller.display {
                Text("\(display.name) — \(display.usableWidth) × \(display.usableHeight) pt usable")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if display.pixelWidth > 0 {
                    Text("Display \(display.pixelWidth) × \(display.pixelHeight) px")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } else {
                Text("Reading display…")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var permissionBanner: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Accessibility permission is needed to move windows.")
                .font(.caption)
                .foregroundStyle(.primary)
            Button("Open System Settings") {
                openPermissionSettings()
            }
            .controlSize(.small)
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 6).fill(Color.orange.opacity(0.15)))
    }

    private func messageBanner(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: iconName(for: controller.messageKind))
                .foregroundStyle(color(for: controller.messageKind))
            Text(text)
                .font(.caption)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 6).fill(color(for: controller.messageKind).opacity(0.12)))
    }

    private var actions: some View {
        LazyVGrid(columns: columns, spacing: 8) {
            ForEach(settings.shownActions, id: \.self) { action in
                ZoneButton(
                    title: action.title,
                    shortcut: settings.shortcut(for: action),
                    enabled: isEnabled(action)
                ) {
                    onAction(action)
                }
            }
        }
    }

    /// Zones that apply to the display holding the target window.
    private var displayZones: [CustomZone] {
        settings.zones(forDisplay: controller.display?.name)
    }

    @ViewBuilder
    private var presetsSection: some View {
        let presets = settings.zoneSets.filter(\.showInMenu)
        if !presets.isEmpty {
            let activeID = settings.activePresetID(forDisplay: controller.display?.name)
            VStack(alignment: .leading, spacing: 6) {
                Text("Presets")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                LazyVGrid(columns: columns, spacing: 8) {
                    ForEach(presets) { preset in
                        ZoneButton(
                            title: preset.displayName,
                            shortcut: preset.shortcut,
                            enabled: !controller.isBusy,
                            active: preset.id == activeID
                        ) {
                            onPreset(preset)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var customZonesSection: some View {
        let zones = displayZones.filter(\.showInMenu)
        if !zones.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text("Custom zones")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                LazyVGrid(columns: columns, spacing: 8) {
                    ForEach(zones) { zone in
                        ZoneButton(
                            title: zone.displayName,
                            shortcut: zone.shortcut,
                            enabled: !controller.isBusy && controller.permissionGranted
                        ) {
                            onCustomZone(zone)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var windowSetupsSection: some View {
        let setups = settings.windowSetups.filter(\.showInMenu)
        if !setups.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text("Window setups")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                LazyVGrid(columns: columns, spacing: 8) {
                    ForEach(setups) { setup in
                        ZoneButton(
                            title: setup.displayName,
                            shortcut: setup.shortcut,
                            enabled: !controller.isBusy && controller.permissionGranted
                        ) {
                            onWindowSetup(setup)
                        }
                    }
                }
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 10) {
            HStack(spacing: 5) {
                Circle()
                    .fill(controller.permissionGranted ? Color.green : Color.red)
                    .frame(width: 8, height: 8)
                Text(controller.permissionGranted ? "Accessibility on" : "Accessibility off")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Settings") {
                openSettings()
            }
            .controlSize(.small)
            Button("Quit") {
                quit()
            }
            .controlSize(.small)
        }
    }

    private func isEnabled(_ action: WindowAction) -> Bool {
        if controller.isBusy || !controller.permissionGranted { return false }
        if action == .undo { return controller.undoCount > 0 }
        switch action {
        case .leftRemainder, .rightRemainder:
            if let display = controller.display, !display.hasRemainders { return false }
            return true
        default:
            return true
        }
    }

    private func color(for kind: LayoutController.MessageKind) -> Color {
        switch kind {
        case .success: return .green
        case .info: return .secondary
        case .failure: return .red
        }
    }

    private func iconName(for kind: LayoutController.MessageKind) -> String {
        switch kind {
        case .success: return "checkmark.circle.fill"
        case .info: return "info.circle.fill"
        case .failure: return "exclamationmark.triangle.fill"
        }
    }
}

private struct ZoneButton: View {
    let title: String
    let shortcut: Shortcut?
    let enabled: Bool
    var active: Bool = false
    let perform: () -> Void

    var body: some View {
        Button(action: perform) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(title)
                        .font(.callout)
                        .lineLimit(1)
                    if active {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(Color.accentColor)
                    }
                }
                if let shortcut {
                    Text(shortcut.displayString)
                        .font(.caption)
                        .monospaced()
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 2)
        }
        .buttonStyle(.bordered)
        .controlSize(.large)
        .disabled(!enabled)
    }
}

/// Shows the usable area with the 16:9 center zone, its halves, and custom zones.
private struct LayoutDiagramView: View {
    let display: DisplaySummary?
    let customZones: [CustomZone]

    var body: some View {
        GeometryReader { geo in
            if let display {
                let scale = min(
                    geo.size.width / CGFloat(max(display.usableWidth, 1)),
                    geo.size.height / CGFloat(max(display.usableHeight, 1))
                )
                let width = CGFloat(display.usableWidth) * scale
                let height = CGFloat(display.usableHeight) * scale
                let originX = (geo.size.width - width) / 2
                let originY = (geo.size.height - height) / 2

                let centerX = originX + CGFloat(display.centerX) * scale
                let centerY = originY + CGFloat(display.centerY) * scale
                let centerWidth = CGFloat(display.centerWidth) * scale
                let centerHeight = CGFloat(display.centerHeight) * scale

                ZStack(alignment: .topLeading) {
                    // Usable area.
                    RoundedRectangle(cornerRadius: 6)
                        .fill(Color.secondary.opacity(0.10))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6)
                                .stroke(Color.secondary.opacity(0.35), lineWidth: 1)
                        )
                        .frame(width: width, height: height)
                        .position(x: originX + width / 2, y: originY + height / 2)

                    // Center 16:9 zone.
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color.accentColor.opacity(0.20))
                        .overlay(
                            RoundedRectangle(cornerRadius: 4)
                                .stroke(Color.accentColor.opacity(0.7), lineWidth: 1)
                        )
                        .frame(width: centerWidth, height: centerHeight)
                        .position(x: centerX + centerWidth / 2, y: centerY + centerHeight / 2)

                    // Middle split of the center zone.
                    Rectangle()
                        .fill(Color.accentColor.opacity(0.55))
                        .frame(width: 1, height: centerHeight)
                        .position(x: centerX + centerWidth / 2, y: centerY + centerHeight / 2)

                    // Custom zones as dashed outlines.
                    ForEach(customZones) { zone in
                        let valid = zone.validated()
                        let fx = CGFloat(valid.x)
                        let fy = CGFloat(valid.y)
                        let fw = CGFloat(valid.width)
                        let fh = CGFloat(valid.height)
                        RoundedRectangle(cornerRadius: 3)
                            .stroke(Color.orange.opacity(0.9), style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
                            .frame(width: max(fw * width, 2), height: max(fh * height, 2))
                            .position(
                                x: originX + (fx + fw / 2) * width,
                                y: originY + (fy + fh / 2) * height
                            )
                    }

                    if display.hasRemainders {
                        diagramLabel("Left", x: originX + CGFloat(display.centerX) * scale / 2, y: originY + height / 2)
                        diagramLabel(
                            "Right",
                            x: originX + width - CGFloat(display.centerX) * scale / 2,
                            y: originY + height / 2
                        )
                        diagramLabel(
                            "Center left",
                            x: centerX + centerWidth * 0.25,
                            y: centerY + centerHeight / 2
                        )
                        diagramLabel(
                            "Center right",
                            x: centerX + centerWidth * 0.75,
                            y: centerY + centerHeight / 2
                        )
                    } else {
                        diagramLabel("Center left", x: centerX + centerWidth * 0.25, y: centerY + centerHeight / 2)
                        diagramLabel("Center right", x: centerX + centerWidth * 0.75, y: centerY + centerHeight / 2)
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            } else {
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color.secondary.opacity(0.10))
                    .frame(width: geo.size.width, height: geo.size.height)
            }
        }
        .frame(height: 64)
    }

    private func diagramLabel(_ text: String, x: CGFloat, y: CGFloat) -> some View {
        Text(text)
            .font(.system(size: 8, weight: .medium))
            .foregroundStyle(.secondary)
            .fixedSize()
            .position(x: x, y: y)
    }
}
