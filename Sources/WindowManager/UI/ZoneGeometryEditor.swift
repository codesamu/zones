import SwiftUI
import WindowManagerCore

/// Typed fields for the selected zone: exact X, Y, width and height as percentages or
/// fractions (for example "25%", "1/3", "0.5"), and an exact aspect ratio ("16:9", "21:9").
struct ZoneGeometryEditor: View {
    let zone: CustomZone
    let usableSize: CGSize
    let onChange: (CustomZone) -> Void

    @State private var xText: String
    @State private var yText: String
    @State private var widthText: String
    @State private var heightText: String
    @State private var shapeText: String
    @State private var errorText: String?

    init(zone: CustomZone, usableSize: CGSize, onChange: @escaping (CustomZone) -> Void) {
        self.zone = zone
        self.usableSize = usableSize
        self.onChange = onChange
        _xText = State(initialValue: Self.percentText(zone.x))
        _yText = State(initialValue: Self.percentText(zone.y))
        _widthText = State(initialValue: Self.percentText(zone.width))
        _heightText = State(initialValue: Self.percentText(zone.height))
        _shapeText = State(initialValue: "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("Exact size")
                .font(.caption2)
                .foregroundStyle(.secondary)

            HStack(spacing: 4) {
                field("X", text: $xText)
                field("Y", text: $yText)
            }
            HStack(spacing: 4) {
                field("W", text: $widthText)
                field("H", text: $heightText)
            }
            Button("Apply size") {
                applySize()
            }
            .controlSize(.small)

            HStack(spacing: 4) {
                TextField("16:9", text: $shapeText)
                    .textFieldStyle(.roundedBorder)
                    .font(.caption)
                    .frame(width: 62)
                    .onSubmit { applyShape() }
                Button("Apply ratio") {
                    applyShape()
                }
                .controlSize(.small)
            }
            .help("Type an exact width:height ratio, for example 16:9, 21:9, 4:3, or 1/3. The zone keeps its top-left corner and fits inside the display.")

            Text("Percent (25%) or fraction (1/3, 0.5). Ratio sets the zone shape on the current preview display.")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if let errorText {
                Text(errorText)
                    .font(.caption2)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .onChange(of: zone) { _, newZone in
            xText = Self.percentText(newZone.x)
            yText = Self.percentText(newZone.y)
            widthText = Self.percentText(newZone.width)
            heightText = Self.percentText(newZone.height)
        }
    }

    private func field(_ label: String, text: Binding<String>) -> some View {
        HStack(spacing: 3) {
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
            TextField(label, text: text)
                .textFieldStyle(.roundedBorder)
                .font(.caption)
                .onSubmit { applySize() }
        }
    }

    /// Shows whole percents when exact, otherwise one decimal place.
    private static func percentText(_ value: Double) -> String {
        let percent = value * 100
        if abs(percent.rounded() - percent) < 0.05 {
            return "\(Int(percent.rounded()))%"
        }
        return String(format: "%.1f%%", percent)
    }

    private func applySize() {
        guard let x = ZoneValueParser.parseFraction(xText),
              let y = ZoneValueParser.parseFraction(yText),
              let width = ZoneValueParser.parseFraction(widthText),
              let height = ZoneValueParser.parseFraction(heightText) else {
            errorText = "Use a percent (25%) or a fraction (1/3, 0.5)."
            return
        }
        guard (0...1).contains(x), (0...1).contains(y), width > 0, height > 0 else {
            errorText = "Position must be 0–100% and size must be above 0%."
            return
        }
        var updated = zone
        updated.x = x
        updated.y = y
        updated.width = width
        updated.height = height
        errorText = nil
        onChange(updated)
    }

    private func applyShape() {
        guard let ratio = ZoneValueParser.parseAspectRatio(shapeText) else {
            errorText = "Type a ratio like 16:9, 21:9 or 1/3."
            return
        }
        guard let updated = ZoneShape.applying(aspectRatio: ratio, to: zone, in: usableSize) else {
            errorText = "Could not apply that ratio."
            return
        }
        errorText = nil
        onChange(updated)
    }
}
