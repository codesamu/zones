import SwiftUI
import WindowManagerCore

/// Visual editor for custom zones.
///
/// Shows the usable area to scale. Click a zone to select it, drag it to move it, drag a handle
/// to resize it. Drag on empty space to draw a new zone. Edges snap only to the edges of
/// other zones. A blue guide line shows what the edge snapped to.
struct ZoneCanvasView: View {
    @ObservedObject var settings: SettingsStore
    @Binding var selectedID: UUID?
    let usableSize: CGSize
    /// Display profile to edit. Nil edits the default zone set.
    let displayName: String?

    @State private var drag: DragState?
    @State private var snapGuides = SnapGuides()
    /// Live position while moving or resizing. Saved to settings once, when the drag ends.
    @State private var preview: ZonePreview?

    private static let minSize = ZonePresets.minimumZoneSize

    var body: some View {
        GeometryReader { geo in
            let layout = CanvasLayout(container: geo.size, usableSize: usableSize)
            ZStack(alignment: .topLeading) {
                usableArea(layout: layout)
                guides(layout: layout)
                ForEach(orderedZones) { zone in
                    zoneView(zone, layout: layout)
                }
                createPreview(layout: layout)
                snapGuideLines(layout: layout)
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
        }
    }

    /// Zones for the display profile being edited.
    private var zones: [CustomZone] {
        settings.zones(forDisplay: displayName)
    }

    /// The selected zone is drawn last, so its handles stay on top of other zones.
    private var orderedZones: [CustomZone] {
        guard let selectedID else { return zones }
        return zones.filter { $0.id != selectedID }
            + zones.filter { $0.id == selectedID }
    }

    // MARK: Background

    private func usableArea(layout: CanvasLayout) -> some View {
        RoundedRectangle(cornerRadius: 8)
            .fill(Color.secondary.opacity(0.10))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color.secondary.opacity(0.35), lineWidth: 1)
            )
            .frame(width: layout.width, height: layout.height)
            .contentShape(Rectangle())
            .onTapGesture { selectedID = nil }
            .gesture(createGesture(layout: layout))
            .position(x: layout.originX + layout.width / 2, y: layout.originY + layout.height / 2)
    }

    private func guides(layout: CanvasLayout) -> some View {
        let midX = layout.originX + layout.width / 2
        let midY = layout.originY + layout.height / 2
        return ZStack(alignment: .topLeading) {
            Rectangle()
                .fill(Color.secondary.opacity(0.25))
                .frame(width: 1, height: layout.height)
                .position(x: midX, y: layout.originY + layout.height / 2)
            Rectangle()
                .fill(Color.secondary.opacity(0.25))
                .frame(width: layout.width, height: 1)
                .position(x: layout.originX + layout.width / 2, y: midY)
        }
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private func snapGuideLines(layout: CanvasLayout) -> some View {
        if let gx = snapGuides.x {
            Rectangle()
                .fill(Color.accentColor.opacity(0.85))
                .frame(width: 1, height: layout.height)
                .position(
                    x: layout.originX + CGFloat(gx) * layout.width,
                    y: layout.originY + layout.height / 2
                )
                .allowsHitTesting(false)
        }
        if let gy = snapGuides.y {
            Rectangle()
                .fill(Color.accentColor.opacity(0.85))
                .frame(width: layout.width, height: 1)
                .position(
                    x: layout.originX + layout.width / 2,
                    y: layout.originY + CGFloat(gy) * layout.height
                )
                .allowsHitTesting(false)
        }
    }

    // MARK: Zones

    private func zoneView(_ zone: CustomZone, layout: CanvasLayout) -> some View {
        let effective: ZoneRect = preview?.id == zone.id ? preview!.rect : ZoneRect(zone)
        let r = layout.cgRect(x: effective.x, y: effective.y, width: effective.width, height: effective.height)
        let selected = selectedID == zone.id
        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 4)
                .fill(selected ? Color.accentColor.opacity(0.25) : Color.orange.opacity(0.20))
                .overlay(
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(
                            selected ? Color.accentColor : Color.orange.opacity(0.9),
                            lineWidth: selected ? 2 : 1
                        )
                )
                .frame(width: r.width, height: r.height)

            if r.width > 52 && r.height > 24 {
                VStack(alignment: .leading, spacing: 1) {
                    Text(zone.displayName)
                        .font(.caption2.weight(.semibold))
                        .lineLimit(1)
                    Text(zone.shortcut.displayString)
                        .font(.system(size: 9).monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .padding(4)
                .frame(width: max(r.width - 8, 1), alignment: .leading)
                .allowsHitTesting(false)
            }

            if selected {
                ForEach(Handle.allCases, id: \.self) { handle in
                    handleView(handle, zone: zone, layout: layout, rect: r)
                }
            }
        }
        .frame(width: r.width, height: r.height, alignment: .topLeading)
        .contentShape(Rectangle())
        .onTapGesture { selectedID = zone.id }
        .gesture(moveGesture(zone: zone, layout: layout))
        .position(x: r.midX, y: r.midY)
    }

    /// A grab handle on the selected zone. Its gesture is attached before `.position` so only
    /// the small handle area reacts to the drag.
    private func handleView(_ handle: Handle, zone: CustomZone, layout: CanvasLayout, rect: CGRect) -> some View {
        let point = handle.point(in: rect)
        return RoundedRectangle(cornerRadius: 2)
            .fill(Color.white)
            .overlay(RoundedRectangle(cornerRadius: 2).stroke(Color.accentColor, lineWidth: 1.5))
            .frame(width: 9, height: 9)
            .frame(width: 16, height: 16)
            .contentShape(Rectangle())
            .highPriorityGesture(resizeGesture(handle: handle, zone: zone, layout: layout))
            .position(x: point.x, y: point.y)
    }

    @ViewBuilder
    private func createPreview(layout: CanvasLayout) -> some View {
        if let drag, case .create = drag.kind {
            let snapped = snappedCreate(from: drag.startPoint, to: drag.currentPoint, layout: layout)
            let r = layout.cgRect(
                x: snapped.rect.x,
                y: snapped.rect.y,
                width: snapped.rect.width,
                height: snapped.rect.height
            )
            Rectangle()
                .fill(Color.accentColor.opacity(0.15))
                .overlay(
                    Rectangle()
                        .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                )
                .frame(width: max(r.width, 1), height: max(r.height, 1))
                .position(x: r.midX, y: r.midY)
                .allowsHitTesting(false)
        }
    }

    // MARK: Gestures

    private func moveGesture(zone: CustomZone, layout: CanvasLayout) -> some Gesture {
        // Use global coordinates so the moving zone does not feed back into the drag distance.
        DragGesture(minimumDistance: 2, coordinateSpace: .global)
            .onChanged { value in
                if drag == nil {
                    selectedID = zone.id
                    snapGuides = SnapGuides()
                    drag = DragState(
                        kind: .move(zone.id),
                        start: ZoneRect(zone.validated()),
                        startPoint: .zero,
                        currentPoint: .zero
                    )
                }
                guard let state = drag, case .move(let id) = state.kind, id == zone.id else { return }
                let dx = Double(value.translation.width) / Double(max(layout.width, 1))
                let dy = Double(value.translation.height) / Double(max(layout.height, 1))
                let start = state.start
                let threshold = snapThreshold(layout: layout)
                let xSnap = clampedMove(
                    start.x + dx,
                    size: start.width,
                    targets: xTargets(excluding: zone.id),
                    threshold: threshold
                )
                let ySnap = clampedMove(
                    start.y + dy,
                    size: start.height,
                    targets: yTargets(excluding: zone.id),
                    threshold: threshold
                )
                snapGuides = SnapGuides(x: xSnap.guide, y: ySnap.guide)
                preview = ZonePreview(
                    id: zone.id,
                    rect: ZoneRect(
                        x: xSnap.value,
                        y: ySnap.value,
                        width: start.width,
                        height: start.height
                    )
                )
            }
            .onEnded { _ in
                commitPreview()
                drag = nil
                snapGuides = SnapGuides()
            }
    }

    private func resizeGesture(handle: Handle, zone: CustomZone, layout: CanvasLayout) -> some Gesture {
        // Use global coordinates so the moving handle does not feed back into the drag distance.
        DragGesture(minimumDistance: 1, coordinateSpace: .global)
            .onChanged { value in
                if drag == nil {
                    selectedID = zone.id
                    snapGuides = SnapGuides()
                    drag = DragState(
                        kind: .resize(zone.id, handle),
                        start: ZoneRect(zone.validated()),
                        startPoint: .zero,
                        currentPoint: .zero
                    )
                }
                guard let state = drag,
                      case .resize(let id, let activeHandle) = state.kind,
                      id == zone.id else { return }
                let dx = Double(value.translation.width) / Double(max(layout.width, 1))
                let dy = Double(value.translation.height) / Double(max(layout.height, 1))
                let result = resized(
                    start: state.start,
                    handle: activeHandle,
                    dx: dx,
                    dy: dy,
                    xTargets: xTargets(excluding: zone.id),
                    yTargets: yTargets(excluding: zone.id),
                    threshold: snapThreshold(layout: layout)
                )
                snapGuides = SnapGuides(x: result.xGuide, y: result.yGuide)
                preview = ZonePreview(id: zone.id, rect: result.rect)
            }
            .onEnded { _ in
                commitPreview()
                drag = nil
                snapGuides = SnapGuides()
            }
    }

    /// Writes the final result of a move or resize to the settings in one change.
    private func commitPreview() {
        guard let preview else { return }
        let rect = preview.rect
        settings.updateCustomZone(preview.id) { z in
            z.x = rect.x
            z.y = rect.y
            z.width = rect.width
            z.height = rect.height
        }
        self.preview = nil
    }

    private func createGesture(layout: CanvasLayout) -> some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .local)
            .onChanged { value in
                let start = fractionPoint(value.startLocation, layout: layout)
                let current = fractionPoint(value.location, layout: layout)
                if drag == nil {
                    selectedID = nil
                    drag = DragState(
                        kind: .create,
                        start: ZoneRect(x: 0, y: 0, width: 0, height: 0),
                        startPoint: start,
                        currentPoint: current
                    )
                } else if var state = drag, case .create = state.kind {
                    state.currentPoint = current
                    drag = state
                }
                let snapped = snappedCreate(from: start, to: current, layout: layout)
                snapGuides = SnapGuides(x: snapped.xGuide, y: snapped.yGuide)
            }
            .onEnded { value in
                guard let state = drag, case .create = state.kind else {
                    drag = nil
                    snapGuides = SnapGuides()
                    return
                }
                let current = fractionPoint(value.location, layout: layout)
                let snapped = snappedCreate(from: state.startPoint, to: current, layout: layout)
                let rect = snapped.rect
                if rect.width >= Self.minSize && rect.height >= Self.minSize {
                    let id = settings.addCustomZone(
                        x: rect.x,
                        y: rect.y,
                        width: rect.width,
                        height: rect.height,
                        display: displayName
                    )
                    selectedID = id
                }
                drag = nil
                snapGuides = SnapGuides()
            }
    }

    // MARK: Snapping targets

    private func fractionPoint(_ location: CGPoint, layout: CanvasLayout) -> CGPoint {
        CGPoint(
            x: clamp01(Double(location.x) / Double(max(layout.width, 1))),
            y: clamp01(Double(location.y) / Double(max(layout.height, 1)))
        )
    }

    private func clamp01(_ value: Double) -> Double {
        min(max(value, 0), 1)
    }

    /// Snap distance in fractions: about 6 points on screen, within set limits.
    private func snapThreshold(layout: CanvasLayout) -> Double {
        min(max(6 / Double(max(layout.width, 1)), 0.008), 0.02)
    }

    /// Snap targets are only the left/right edges of the other zones.
    private func xTargets(excluding id: UUID?) -> [Double] {
        var targets: [Double] = []
        for other in zones where other.id != id {
            let v = other.validated()
            targets.append(v.x)
            targets.append(v.x + v.width)
        }
        return targets
    }

    /// Snap targets are only the top/bottom edges of the other zones.
    private func yTargets(excluding id: UUID?) -> [Double] {
        var targets: [Double] = []
        for other in zones where other.id != id {
            let v = other.validated()
            targets.append(v.y)
            targets.append(v.y + v.height)
        }
        return targets
    }

    private func nearestSnap(_ value: Double, targets: [Double], threshold: Double) -> Double? {
        var best: Double?
        var bestDistance = threshold
        for target in targets {
            let distance = abs(value - target)
            if distance < bestDistance {
                bestDistance = distance
                best = target
            }
        }
        return best
    }

    /// Snaps a moving zone to targets (edges and center), then keeps it inside the area.
    private func clampedMove(
        _ proposed: Double,
        size: Double,
        targets: [Double],
        threshold: Double
    ) -> AxisSnap {
        let x = proposed
        var bestAdjustment = 0.0
        var bestTarget: Double?
        var bestDistance = threshold
        for target in targets {
            for edge in [x, x + size] {
                let adjustment = target - edge
                let distance = abs(adjustment)
                if distance < bestDistance {
                    bestDistance = distance
                    bestAdjustment = adjustment
                    bestTarget = target
                }
            }
        }
        var value = x + bestAdjustment
        let guide = bestTarget
        if value < 0 {
            value = 0
        } else if value > 1 - size {
            value = 1 - size
        }
        // Do not show a guide if the area edge pulled the zone away from the snap.
        return AxisSnap(
            value: value,
            guide: abs(value - (x + bestAdjustment)) > 0.0001 ? nil : guide
        )
    }

    private func resized(
        start: ZoneRect,
        handle: Handle,
        dx: Double,
        dy: Double,
        xTargets: [Double],
        yTargets: [Double],
        threshold: Double
    ) -> ResizeSnap {
        var left = start.x
        var right = start.x + start.width
        var top = start.y
        var bottom = start.y + start.height
        let minSize = Self.minSize
        var xGuide: Double?
        var yGuide: Double?

        if handle.movesLeft {
            left = min(max(start.x + dx, 0), right - minSize)
            if let snapped = nearestSnap(left, targets: xTargets, threshold: threshold),
               snapped >= 0, snapped <= right - minSize {
                left = snapped
                xGuide = snapped
            }
        }
        if handle.movesRight {
            right = max(min(start.x + start.width + dx, 1), left + minSize)
            if let snapped = nearestSnap(right, targets: xTargets, threshold: threshold),
               snapped <= 1, snapped >= left + minSize {
                right = snapped
                xGuide = snapped
            }
        }
        if handle.movesTop {
            top = min(max(start.y + dy, 0), bottom - minSize)
            if let snapped = nearestSnap(top, targets: yTargets, threshold: threshold),
               snapped >= 0, snapped <= bottom - minSize {
                top = snapped
                yGuide = snapped
            }
        }
        if handle.movesBottom {
            bottom = max(min(start.y + start.height + dy, 1), top + minSize)
            if let snapped = nearestSnap(bottom, targets: yTargets, threshold: threshold),
               snapped <= 1, snapped >= top + minSize {
                bottom = snapped
                yGuide = snapped
            }
        }
        return ResizeSnap(
            rect: ZoneRect(
                x: left,
                y: top,
                width: max(right - left, minSize),
                height: max(bottom - top, minSize)
            ),
            xGuide: xGuide,
            yGuide: yGuide
        )
    }

    /// Snaps the edges of a zone being drawn to nearby targets.
    private func snappedCreate(from a: CGPoint, to b: CGPoint, layout: CanvasLayout) -> ResizeSnap {
        let minSize = Self.minSize
        let threshold = snapThreshold(layout: layout)
        let xT = xTargets(excluding: nil)
        let yT = yTargets(excluding: nil)
        var minX = max(0, min(Double(a.x), Double(b.x)))
        var maxX = min(1, max(Double(a.x), Double(b.x)))
        var minY = max(0, min(Double(a.y), Double(b.y)))
        var maxY = min(1, max(Double(a.y), Double(b.y)))
        var xGuide: Double?
        var yGuide: Double?

        if Double(b.x) >= Double(a.x) {
            if let snapped = nearestSnap(maxX, targets: xT, threshold: threshold),
               snapped >= minX + minSize, snapped <= 1 {
                maxX = snapped
                xGuide = snapped
            }
        } else {
            if let snapped = nearestSnap(minX, targets: xT, threshold: threshold),
               snapped <= maxX - minSize, snapped >= 0 {
                minX = snapped
                xGuide = snapped
            }
        }
        if Double(b.y) >= Double(a.y) {
            if let snapped = nearestSnap(maxY, targets: yT, threshold: threshold),
               snapped >= minY + minSize, snapped <= 1 {
                maxY = snapped
                yGuide = snapped
            }
        } else {
            if let snapped = nearestSnap(minY, targets: yT, threshold: threshold),
               snapped <= maxY - minSize, snapped >= 0 {
                minY = snapped
                yGuide = snapped
            }
        }
        return ResizeSnap(
            rect: ZoneRect(
                x: minX,
                y: minY,
                width: max(0, maxX - minX),
                height: max(0, maxY - minY)
            ),
            xGuide: xGuide,
            yGuide: yGuide
        )
    }
}

// MARK: Supporting types

private struct ZoneRect: Equatable {
    var x: Double
    var y: Double
    var width: Double
    var height: Double

    init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    init(_ zone: CustomZone) {
        self.init(x: zone.x, y: zone.y, width: zone.width, height: zone.height)
    }
}

private struct SnapGuides: Equatable {
    var x: Double?
    var y: Double?
}

private struct ZonePreview: Equatable {
    let id: UUID
    let rect: ZoneRect
}

private struct AxisSnap {
    var value: Double
    var guide: Double?
}

private struct ResizeSnap {
    var rect: ZoneRect
    var xGuide: Double?
    var yGuide: Double?
}

private enum Handle: CaseIterable, Hashable {
    case topLeft, top, topRight, right, bottomRight, bottom, bottomLeft, left

    var movesLeft: Bool { self == .topLeft || self == .left || self == .bottomLeft }
    var movesRight: Bool { self == .topRight || self == .right || self == .bottomRight }
    var movesTop: Bool { self == .topLeft || self == .top || self == .topRight }
    var movesBottom: Bool { self == .bottomLeft || self == .bottom || self == .bottomRight }

    func point(in rect: CGRect) -> CGPoint {
        let x = rect.width
        let y = rect.height
        switch self {
        case .topLeft: return CGPoint(x: 0, y: 0)
        case .top: return CGPoint(x: x / 2, y: 0)
        case .topRight: return CGPoint(x: x, y: 0)
        case .right: return CGPoint(x: x, y: y / 2)
        case .bottomRight: return CGPoint(x: x, y: y)
        case .bottom: return CGPoint(x: x / 2, y: y)
        case .bottomLeft: return CGPoint(x: 0, y: y)
        case .left: return CGPoint(x: 0, y: y / 2)
        }
    }
}

private struct DragState {
    enum Kind {
        case move(UUID)
        case resize(UUID, Handle)
        case create
    }

    let kind: Kind
    let start: ZoneRect
    let startPoint: CGPoint
    var currentPoint: CGPoint
}

private struct CanvasLayout {
    let originX: CGFloat
    let originY: CGFloat
    let width: CGFloat
    let height: CGFloat

    init(container: CGSize, usableSize: CGSize) {
        let padding: CGFloat = 10
        let availableW = max(container.width - padding * 2, 1)
        let availableH = max(container.height - padding * 2, 1)
        let usableW = max(usableSize.width, 1)
        let usableH = max(usableSize.height, 1)
        let scale = min(availableW / usableW, availableH / usableH)
        let w = usableW * scale
        let h = usableH * scale
        width = w
        height = h
        originX = (container.width - w) / 2
        originY = (container.height - h) / 2
    }

    func rect(for zone: CustomZone) -> CGRect {
        let v = zone.validated()
        return cgRect(x: v.x, y: v.y, width: v.width, height: v.height)
    }

    func cgRect(x: Double, y: Double, width w: Double, height h: Double) -> CGRect {
        CGRect(
            x: originX + CGFloat(x) * width,
            y: originY + CGFloat(y) * height,
            width: max(CGFloat(w) * width, 1),
            height: max(CGFloat(h) * height, 1)
        )
    }
}
