import Foundation
import CoreGraphics
import WindowManagerCore

// Pure layout and shortcut checks (plan section 11).
// Run with: swift run LayoutTests

var checkCount = 0
var failureCount = 0

func check(_ condition: Bool, _ message: String, line: Int = #line) {
    checkCount += 1
    if !condition {
        failureCount += 1
        print("FAIL line \(line): \(message)")
    }
}

func checkEqual<T: Equatable>(_ a: T, _ b: T, _ message: String = "", line: Int = #line) {
    checkCount += 1
    if a != b {
        failureCount += 1
        print("FAIL line \(line): \(a) != \(b) \(message)")
    }
}

func section(_ name: String) {
    print("— \(name)")
}

// MARK: G9 at 5120 × 1440 usable area (plan section 3.2)

section("G9 exact table")
do {
    let area = CGRect(x: 0, y: 0, width: 5120, height: 1440)
    let layout = LayoutCalculator.layout(forUsableArea: area)
    checkEqual(layout.center169, CGRect(x: 1280, y: 0, width: 2560, height: 1440))
    checkEqual(layout.leftRemainder, CGRect(x: 0, y: 0, width: 1280, height: 1440))
    checkEqual(layout.rightRemainder, CGRect(x: 3840, y: 0, width: 1280, height: 1440))
    checkEqual(layout.centerLeft, CGRect(x: 1280, y: 0, width: 1280, height: 1440))
    checkEqual(layout.centerRight, CGRect(x: 2560, y: 0, width: 1280, height: 1440))
    checkEqual(layout.screenLeftHalf, CGRect(x: 0, y: 0, width: 2560, height: 1440))
    checkEqual(layout.screenRightHalf, CGRect(x: 2560, y: 0, width: 2560, height: 1440))
    check(layout.hasRemainders, "G9 has remainders")
}

// MARK: G9 with a 40-point menu bar (usable 5120 × 1400)

section("G9 with menu bar")
do {
    let area = CGRect(x: 0, y: 40, width: 5120, height: 1400)
    let layout = LayoutCalculator.layout(forUsableArea: area)
    let center = layout.center169

    checkEqual(center.minY, 40)
    checkEqual(center.height, 1400)
    check(abs(center.height * 16 / 9 - center.width) <= 1, "16:9 within 1 point")
    let leftGap = center.minX - area.minX
    let rightGap = area.maxX - center.maxX
    check(abs(leftGap - rightGap) <= 1, "center is centered")
    if let left = layout.leftRemainder, let right = layout.rightRemainder {
        check(abs(left.width - right.width) <= 1, "remainders about equal")
        checkEqual(left.minX, 0)
        checkEqual(left.maxX, center.minX)
        checkEqual(center.maxX, right.minX)
        checkEqual(right.maxX, 5120)
        checkEqual(layout.centerLeft.maxX, layout.centerRight.minX)
        checkEqual(layout.centerLeft.minX, center.minX)
        checkEqual(layout.centerRight.maxX, center.maxX)
    } else {
        check(false, "G9 with menu bar still has remainders")
    }
}

// MARK: 16:9 screen (1920 × 1080)

section("16:9 screen")
do {
    let area = CGRect(x: 0, y: 0, width: 1920, height: 1080)
    let layout = LayoutCalculator.layout(forUsableArea: area)
    checkEqual(layout.center169, area)
    check(layout.leftRemainder == nil, "no left remainder")
    check(layout.rightRemainder == nil, "no right remainder")
    check(!layout.hasRemainders, "no remainders flag")
    check(layout.frame(for: .leftRemainder) == nil, "left remainder frame is nil")
    checkEqual(layout.centerLeft, CGRect(x: 0, y: 0, width: 960, height: 1080))
    checkEqual(layout.centerRight, CGRect(x: 960, y: 0, width: 960, height: 1080))
}

// MARK: MacBook M5 screen (2880 × 1864 pixels = 1440 × 932 points at 2×)

section("MacBook M5 screen: pixels vs points")
do {
    // The MacBook M5 display is 2880 × 1864 pixels. At 2× it is 1440 × 932 points.
    // macOS window positions use points, so the layout uses 1440 × 932, not the pixel size.
    let screen = ScreenSnapshot(
        name: "Built-in Retina Display",
        cocoaFrame: CGRect(x: 0, y: 0, width: 1440, height: 932),
        cocoaVisibleFrame: CGRect(x: 0, y: 0, width: 1440, height: 895),
        pixelWidth: 2880,
        pixelHeight: 1864
    )
    checkEqual(screen.pixelWidth, 2880)
    checkEqual(screen.pixelHeight, 1864)
    checkEqual(screen.cocoaFrame.width, 1440)
    checkEqual(screen.cocoaFrame.height, 932)
    checkEqual(CGFloat(screen.pixelWidth) / screen.cocoaFrame.width, 2, "pixels are twice the points")

    let area = CGRect(x: 0, y: 0, width: 1440, height: 932)
    let layout = LayoutCalculator.layout(forUsableArea: area)
    check(layout.leftRemainder == nil, "no left remainder")
    check(layout.rightRemainder == nil, "no right remainder")
    check(!layout.hasRemainders, "no remainders flag")

    let center = layout.center169
    checkEqual(center.minX, 0)
    checkEqual(center.width, 1440)
    checkEqual(center.height, 810)
    checkEqual(center.minY, 61)
    check(abs(center.height * 16 / 9 - center.width) <= 1, "16:9 within 1 point")
    check(abs(center.minY - (area.maxY - center.maxY)) <= 1, "centered vertically")

    checkEqual(layout.centerLeft.minX, center.minX)
    checkEqual(layout.centerLeft.maxX, layout.centerRight.minX)
    checkEqual(layout.centerRight.maxX, center.maxX)
    checkEqual(layout.centerLeft.minY, center.minY)
    checkEqual(layout.centerRight.height, center.height)
    check(abs(layout.centerLeft.width - layout.centerRight.width) <= 1, "halves equal")

    checkEqual(layout.screenLeftHalf, CGRect(x: 0, y: 0, width: 720, height: 932))
    checkEqual(layout.screenRightHalf, CGRect(x: 720, y: 0, width: 720, height: 932))
}

// MARK: Custom zones

section("Custom zones")
do {
    let g9 = CGRect(x: 0, y: 0, width: 5120, height: 1440)
    let zone = CustomZone(
        name: "Quarter",
        x: 0.25,
        y: 0,
        width: 0.5,
        height: 0.5,
        shortcut: Shortcut(keyCode: 18, modifiers: [.control, .option])
    )
    checkEqual(zone.frame(in: g9), CGRect(x: 1280, y: 0, width: 2560, height: 720))

    // The same fractions work on the MacBook M5 screen (1440 × 932 points).
    let mac = CGRect(x: 0, y: 0, width: 1440, height: 932)
    let onMac = zone.frame(in: mac)
    checkEqual(onMac, CGRect(x: 360, y: 0, width: 720, height: 466))
    check(mac.contains(onMac), "custom zone inside area")

    // Negative origin display: the zone follows the usable area.
    let leftDisplay = CGRect(x: -1920, y: 37, width: 1920, height: 1080)
    let bottomLeft = CustomZone(
        name: "Bottom left",
        x: 0,
        y: 0.5,
        width: 0.5,
        height: 0.5,
        shortcut: zone.shortcut
    )
    checkEqual(bottomLeft.frame(in: leftDisplay), CGRect(x: -1920, y: 577, width: 960, height: 540))

    let clamped = CustomZone(
        name: "Edge",
        x: 0.9,
        y: 0.9,
        width: 0.5,
        height: 0.5,
        shortcut: zone.shortcut
    ).validated()
    check(abs(clamped.x - 0.5) < 0.0001, "x clamped inside area")
    check(abs(clamped.y - 0.5) < 0.0001, "y clamped inside area")
    checkEqual(clamped.width, 0.5)
    checkEqual(clamped.height, 0.5)

    let tiny = CustomZone(
        name: "Tiny",
        x: -1,
        y: 0,
        width: 0,
        height: 0,
        shortcut: zone.shortcut
    ).validated()
    checkEqual(tiny.x, 0)
    checkEqual(tiny.width, 0.05)
    checkEqual(tiny.height, 0.05)

    // Center H and Center V move only one axis at a time and keep the size.
    let corner = CustomZone(name: "Corner", x: 0, y: 0, width: 0.5, height: 0.5, shortcut: zone.shortcut)
    let centeredH = corner.centeredHorizontally()
    check(abs(centeredH.x - 0.25) < 0.0001, "center H sets x")
    checkEqual(centeredH.y, 0, "center H keeps y")
    checkEqual(centeredH.width, 0.5, "center H keeps width")
    checkEqual(centeredH.height, 0.5, "center H keeps height")
    let centeredV = corner.centeredVertically()
    checkEqual(centeredV.x, 0, "center V keeps x")
    check(abs(centeredV.y - 0.25) < 0.0001, "center V sets y")
    let centeredBoth = corner.centeredHorizontally().centeredVertically()
    check(abs(centeredBoth.x - 0.25) < 0.0001 && abs(centeredBoth.y - 0.25) < 0.0001, "center H then V")

    let unnamed = CustomZone(name: "  ", x: 0, y: 0, width: 0.5, height: 1, shortcut: zone.shortcut)
    checkEqual(unnamed.displayName, "Custom zone")

    if let data = try? JSONEncoder().encode(zone),
       let decoded = try? JSONDecoder().decode(CustomZone.self, from: data) {
        checkEqual(decoded, zone, "custom zone Codable round trip")
    } else {
        check(false, "custom zone Codable round trip failed")
    }

    let targetA = HotkeyTarget.action(.center169)
    let targetB = HotkeyTarget.customZone(zone.id)
    check(targetA != targetB, "hotkey targets differ")
    checkEqual(Set([targetA, targetB]).count, 2, "hotkey targets hash")
}

// MARK: Zone presets and fill rest

section("Zone presets")
do {
    let g9 = CGSize(width: 5120, height: 1440)
    let center = ZonePresets.center169Spec(in: g9)
    check(abs(center.x - 0.25) < 0.0001, "G9 center x")
    check(abs(center.y) < 0.0001, "G9 center y")
    check(abs(center.width - 0.5) < 0.0001, "G9 center width")
    check(abs(center.height - 1) < 0.0001, "G9 center height")

    // The preset must land on the same rectangle as LayoutCalculator on the G9.
    let g9Area = CGRect(x: 0, y: 0, width: 5120, height: 1440)
    let layout = LayoutCalculator.layout(forUsableArea: g9Area)
    let centerZone = CustomZone(
        name: center.name, x: center.x, y: center.y, width: center.width, height: center.height,
        shortcut: Shortcut(keyCode: 18, modifiers: [.control, .option])
    )
    checkEqual(centerZone.frame(in: g9Area), layout.center169, "preset center matches built-in 16:9")

    let withFill = ZonePresets.specs(for: .center169WithFill, in: g9)
    checkEqual(withFill.count, 3, "G9 gets center, left, right")
    checkEqual(withFill[0].name, "Center 16:9")
    checkEqual(withFill[1].name, "Left")
    checkEqual(withFill[2].name, "Right")

    let leftZone = CustomZone(
        name: withFill[1].name, x: withFill[1].x, y: withFill[1].y,
        width: withFill[1].width, height: withFill[1].height, shortcut: centerZone.shortcut
    )
    let rightZone = CustomZone(
        name: withFill[2].name, x: withFill[2].x, y: withFill[2].y,
        width: withFill[2].width, height: withFill[2].height, shortcut: centerZone.shortcut
    )
    checkEqual(leftZone.frame(in: g9Area), layout.leftRemainder ?? .zero, "left remainder matches built-in")
    checkEqual(rightZone.frame(in: g9Area), layout.rightRemainder ?? .zero, "right remainder matches built-in")

    // 16:9 display: the 16:9 zone is the whole screen, so there is nothing to fill.
    let wide = CGSize(width: 1920, height: 1080)
    checkEqual(ZonePresets.specs(for: .center169WithFill, in: wide).count, 1, "16:9 screen has no rest")
    let wideCenter = ZonePresets.center169Spec(in: wide)
    check(abs(wideCenter.x) < 0.0001 && abs(wideCenter.width - 1) < 0.0001, "16:9 center is full screen")

    // MacBook M5 full height (1440 × 932 pt): 16:10, so the 16:9 zone is full width
    // and the rest is a top strip and a bottom strip.
    let macFull = CGSize(width: 1440, height: 932)
    let macSpecs = ZonePresets.specs(for: .center169WithFill, in: macFull)
    checkEqual(macSpecs.count, 3, "MacBook gets center, top, bottom")
    checkEqual(macSpecs[0].name, "Center 16:9")
    checkEqual(macSpecs[1].name, "Top")
    checkEqual(macSpecs[2].name, "Bottom")
    check(abs(macSpecs[0].width - 1) < 0.0001, "MacBook center full width")
    check(abs(macSpecs[0].height - 810.0 / 932.0) < 0.0001, "MacBook center is 16:9")
    check(abs(macSpecs[0].y - (1 - 810.0 / 932.0) / 2) < 0.0001, "MacBook center is centered vertically")
    check(abs(macSpecs[1].height - macSpecs[0].y) < 0.0001, "top strip height")
    check(abs(macSpecs[2].y - (macSpecs[0].y + macSpecs[0].height)) < 0.0001, "bottom strip starts at center bottom")
    check(abs(macSpecs[1].height + macSpecs[0].height + macSpecs[2].height - 1) < 0.0001, "strips fill the height")

    // Usable area 1440 × 810 pt (16:9 exactly): no room left beside or above/below.
    let macUsable = CGSize(width: 1440, height: 810)
    checkEqual(ZonePresets.specs(for: .center169WithFill, in: macUsable).count, 1, "16:9 usable area has no rest")
}

section("Fill rest around a zone")
do {
    let shortcut = Shortcut(keyCode: 18, modifiers: [.control, .option])

    // Centered 16:9 full-height zone on the G9: left and right strips only.
    let center = CustomZone(name: "Center", x: 0.25, y: 0, width: 0.5, height: 1, shortcut: shortcut)
    let sides = ZonePresets.fillRemainders(around: center)
    checkEqual(sides.count, 2, "center full height gives left and right")
    checkEqual(sides[0].name, "Left")
    checkEqual(sides[1].name, "Right")
    check(abs(sides[0].width - 0.25) < 0.0001 && abs(sides[0].x) < 0.0001, "left strip")
    check(abs(sides[1].x - 0.75) < 0.0001 && abs(sides[1].width - 0.25) < 0.0001, "right strip")
    check(abs(sides[0].height - 1) < 0.0001, "left strip full height")

    // A zone in the middle: left, right, top and bottom fill the whole area.
    let middle = CustomZone(name: "Mid", x: 0.25, y: 0.25, width: 0.5, height: 0.5, shortcut: shortcut)
    let around = ZonePresets.fillRemainders(around: middle)
    checkEqual(around.map(\.name), ["Left", "Right", "Top", "Bottom"], "four remainders")
    let totalArea = around.reduce(0.0) { $0 + $1.width * $1.height } + middle.width * middle.height
    check(abs(totalArea - 1) < 0.0001, "zone and remainders cover the whole area")
    checkEqual(around[2].width, 1, "top strip full width")
    checkEqual(around[3].width, 1, "bottom strip full width")

    // A zone that fills the screen has no rest.
    let full = CustomZone(name: "Full", x: 0, y: 0, width: 1, height: 1, shortcut: shortcut)
    check(ZonePresets.fillRemainders(around: full).isEmpty, "full zone has no rest")

    // A zone at the left edge has only the rest to its right (and top/bottom when needed).
    let left = CustomZone(name: "Left", x: 0, y: 0, width: 0.5, height: 1, shortcut: shortcut)
    let rest = ZonePresets.fillRemainders(around: left)
    checkEqual(rest.count, 1, "left edge zone gets only right")
    checkEqual(rest[0].name, "Right")
    check(abs(rest[0].x - 0.5) < 0.0001 && abs(rest[0].width - 0.5) < 0.0001, "right half")

    // A tiny strip (under 5%) is left out because a zone cannot be that small.
    let nearlyFull = CustomZone(name: "Big", x: 0.02, y: 0, width: 0.96, height: 1, shortcut: shortcut)
    check(ZonePresets.fillRemainders(around: nearlyFull).isEmpty, "tiny strips are skipped")
}

// MARK: Odd sizes

section("Odd sizes have no gaps or overlaps")
do {
    let sizes: [(CGFloat, CGFloat)] = [
        (5121, 1440), (5123, 1399), (2561, 1441), (1729, 1117), (1367, 769), (3841, 2161),
    ]
    for (w, h) in sizes {
        let area = CGRect(x: 0, y: 0, width: w, height: h)
        let layout = LayoutCalculator.layout(forUsableArea: area)
        let center = layout.center169

        check(area.contains(center), "\(w)×\(h): center inside area")
        check(abs(center.height * 16 / 9 - center.width) <= 1, "\(w)×\(h): 16:9 within 1 point")
        checkEqual(layout.centerLeft.maxX, layout.centerRight.minX, "\(w)×\(h): halves meet")
        checkEqual(layout.centerLeft.minX, center.minX, "\(w)×\(h): left half starts at center")
        checkEqual(layout.centerRight.maxX, center.maxX, "\(w)×\(h): right half ends at center")
        checkEqual(layout.screenLeftHalf.maxX, layout.screenRightHalf.minX, "\(w)×\(h): screen halves meet")
        checkEqual(layout.screenLeftHalf.minX, 0, "\(w)×\(h): screen left starts at 0")
        checkEqual(layout.screenRightHalf.maxX, w, "\(w)×\(h): screen right ends at width")

        if let left = layout.leftRemainder, let right = layout.rightRemainder {
            checkEqual(left.minX, 0, "\(w)×\(h): left remainder starts at 0")
            checkEqual(left.maxX, center.minX, "\(w)×\(h): left remainder ends at center")
            checkEqual(center.maxX, right.minX, "\(w)×\(h): right remainder starts at center")
            checkEqual(right.maxX, w, "\(w)×\(h): right remainder ends at width")
            check(!left.intersects(center), "\(w)×\(h): left does not overlap center")
            check(!center.intersects(right), "\(w)×\(h): right does not overlap center")
        } else {
            check(!layout.hasRemainders, "\(w)×\(h): no remainders flag")
            checkEqual(center.minX, 0, "\(w)×\(h): center starts at 0")
            checkEqual(center.width, w, "\(w)×\(h): center full width")
        }
    }
}

// MARK: Negative screen origin and coordinate conversion

section("Negative screen origin")
do {
    let primary = ScreenSnapshot(
        name: "Built-in",
        cocoaFrame: CGRect(x: 0, y: 0, width: 1728, height: 1117),
        cocoaVisibleFrame: CGRect(x: 0, y: 0, width: 1728, height: 1117)
    )
    let left = ScreenSnapshot(
        name: "External",
        cocoaFrame: CGRect(x: -1920, y: 0, width: 1920, height: 1080),
        cocoaVisibleFrame: CGRect(x: -1920, y: 0, width: 1920, height: 1080)
    )
    let screens = [primary, left]
    let primaryHeight = ScreenCoordinates.primaryHeight(fromCocoaFrames: screens.map(\.cocoaFrame))
    checkEqual(primaryHeight, 1117)

    let leftAX = ScreenCoordinates.screenAXFrame(left, primaryHeight: primaryHeight)
    checkEqual(leftAX, CGRect(x: -1920, y: 37, width: 1920, height: 1080))

    let usable = ScreenCoordinates.usableAreaAX(of: left, primaryHeight: primaryHeight, fullHeight: false)
    let layout = LayoutCalculator.layout(forUsableArea: usable)
    checkEqual(layout.center169, CGRect(x: -1920, y: 37, width: 1920, height: 1080))
    checkEqual(layout.centerLeft, CGRect(x: -1920, y: 37, width: 960, height: 1080))
    checkEqual(layout.centerRight, CGRect(x: -960, y: 37, width: 960, height: 1080))

    let back = ScreenCoordinates.cocoaRect(fromAX: leftAX, primaryHeight: primaryHeight)
    checkEqual(back, left.cocoaFrame)

    let window = CGRect(x: -1800, y: 100, width: 800, height: 600)
    let chosen = ScreenCoordinates.screenContaining(window, screens: screens, primaryHeight: primaryHeight)
    check(chosen == left, "window on left display picks left display")
}

// MARK: Full-height option and visible frame

section("Full height option")
do {
    let screen = ScreenSnapshot(
        name: "G9",
        cocoaFrame: CGRect(x: 0, y: 0, width: 5120, height: 1440),
        cocoaVisibleFrame: CGRect(x: 0, y: 0, width: 5120, height: 1400)
    )
    let visibleAX = ScreenCoordinates.usableAreaAX(of: screen, primaryHeight: 1440, fullHeight: false)
    checkEqual(visibleAX, CGRect(x: 0, y: 40, width: 5120, height: 1400))

    let fullAX = ScreenCoordinates.usableAreaAX(of: screen, primaryHeight: 1440, fullHeight: true)
    checkEqual(fullAX, CGRect(x: 0, y: 0, width: 5120, height: 1440))

    let fullLayout = LayoutCalculator.layout(forUsableArea: fullAX)
    checkEqual(fullLayout.center169, CGRect(x: 1280, y: 0, width: 2560, height: 1440))
}

// MARK: Default shortcuts

section("Default shortcuts")
do {
    var map: [WindowAction: Shortcut] = [:]
    for action in WindowAction.allCases {
        let s = action.defaultShortcut
        check(s.isValid, "\(action) default shortcut is valid")
        checkEqual(s.modifiers, [.control, .option], "\(action) uses Control+Option")
        map[action] = s
    }
    check(ShortcutChecks.duplicateConflicts(in: map).isEmpty, "defaults have no clashes")
    checkEqual(WindowAction.center169.defaultShortcut.displayString, "⌃⌥C")
    checkEqual(WindowAction.leftRemainder.defaultShortcut.displayString, "⌃⌥←")
    checkEqual(WindowAction.rightRemainder.defaultShortcut.displayString, "⌃⌥→")
    checkEqual(WindowAction.centerLeft.defaultShortcut.displayString, "⌃⌥[")
    checkEqual(WindowAction.centerRight.defaultShortcut.displayString, "⌃⌥]")
    checkEqual(WindowAction.splitCenter.defaultShortcut.displayString, "⌃⌥S")
    checkEqual(WindowAction.splitScreen.defaultShortcut.displayString, "⌃⌥H")
    checkEqual(WindowAction.fullScreen.defaultShortcut.displayString, "⌃⌥F")
    checkEqual(WindowAction.fullScreen.title, "Full screen")
    checkEqual(WindowAction.undo.defaultShortcut.displayString, "⌃⌥Z")

    map[.undo] = map[.center169]
    let conflicts = ShortcutChecks.duplicateConflicts(in: map)
    checkEqual(Set(conflicts[.center169] ?? []), [.undo], "clash reported for center")
    checkEqual(Set(conflicts[.undo] ?? []), [.center169], "clash reported for undo")

    check(ShortcutChecks.systemWarning(for: Shortcut(keyCode: 12, modifiers: [.command])) != nil, "Cmd+Q warns")
    check(ShortcutChecks.systemWarning(for: Shortcut(keyCode: 8, modifiers: [])) != nil, "no modifier warns")
    check(ShortcutChecks.systemWarning(for: WindowAction.center169.defaultShortcut) == nil, "defaults do not warn")

    let original = WindowAction.splitCenter.defaultShortcut
    if let data = try? JSONEncoder().encode(original),
       let decoded = try? JSONDecoder().decode(Shortcut.self, from: data) {
        checkEqual(original, decoded, "shortcut Codable round trip")
    } else {
        check(false, "shortcut Codable round trip failed")
    }

    // Carbon modifier flags: Control 0x1000 + Option 0x0800.
    checkEqual(WindowAction.center169.defaultShortcut.modifiers.carbonFlags, 0x1800)
}

// MARK: Zone sets

section("Zone sets")
do {
    let shortcutA = Shortcut(keyCode: 18, modifiers: [.control, .option])
    let shortcutB = Shortcut(keyCode: 19, modifiers: [.control, .option])
    let zoneA = CustomZone(name: "Center", x: 0.2, y: 0, width: 0.6, height: 1, shortcut: shortcutA)
    let zoneB = CustomZone(name: "Side", x: 0, y: 0, width: 0.2, height: 1, shortcut: shortcutB)
    let set = ZoneSet(name: "  Work  ", zones: [zoneA, zoneB])
    checkEqual(set.displayName, "Work")
    checkEqual(set.zones.count, 2)
    let blank = ZoneSet(name: "   ", zones: [zoneA])
    checkEqual(blank.displayName, "Zone set")

    if let data = try? JSONEncoder().encode(set),
       let decoded = try? JSONDecoder().decode(ZoneSet.self, from: data) {
        checkEqual(decoded, set, "zone set Codable round trip")
        checkEqual(decoded.zones[0].shortcut, shortcutA, "saved shortcut kept")
    } else {
        check(false, "zone set Codable round trip failed")
    }

    // Saved zones keep their fractions, so a set lands on any display size.
    let macBook = CGRect(x: 0, y: 0, width: 1440, height: 900)
    let g9 = CGRect(x: 0, y: 0, width: 5120, height: 1400)
    let onMac = zoneA.frame(in: macBook)
    let onG9 = zoneA.frame(in: g9)
    checkEqual(onMac.width, 864)
    checkEqual(onG9.width, 3072)

    // Full screen action covers the full display frame, not the usable area.
    let screen = ScreenSnapshot(
        name: "G9",
        cocoaFrame: CGRect(x: 0, y: 0, width: 5120, height: 1440),
        cocoaVisibleFrame: CGRect(x: 0, y: 0, width: 5120, height: 1400)
    )
    let full = ScreenCoordinates.screenAXFrame(screen, primaryHeight: 1440)
    checkEqual(full, CGRect(x: 0, y: 0, width: 5120, height: 1440))
}

// MARK: Preview displays

section("Preview displays")
do {
    check(ZonePreviewDisplay.connected.previewUsableSize == nil, "connected preview uses the real display")
    check(ZonePreviewDisplay.connected.previewPixelSize == nil, "connected has no fixed pixels")

    // MacBook preview: narrower than 16:9, so the 16:9 zone is full width and centered.
    if let mac = ZonePreviewDisplay.macBook.previewUsableSize {
        checkEqual(mac, CGSize(width: 1440, height: 900))
        let layout = LayoutCalculator.layout(forUsableArea: CGRect(origin: .zero, size: mac))
        checkEqual(layout.center169, CGRect(x: 0, y: 45, width: 1440, height: 810))
        check(!layout.hasRemainders, "MacBook preview has no side remainders")
    } else {
        check(false, "MacBook preview size missing")
    }

    // 16:9 monitor preview: the 16:9 zone fills the usable area, no remainders.
    if let normal = ZonePreviewDisplay.monitor169.previewUsableSize {
        checkEqual(normal, CGSize(width: 1920, height: 1080))
        let layout = LayoutCalculator.layout(forUsableArea: CGRect(origin: .zero, size: normal))
        checkEqual(layout.center169, CGRect(origin: .zero, size: normal))
        check(!layout.hasRemainders, "16:9 preview has no side remainders")
    } else {
        check(false, "16:9 preview size missing")
    }

    // 21:9 ultrawide preview: center 16:9 with left and right remainders.
    if let wide = ZonePreviewDisplay.ultrawide219.previewUsableSize {
        checkEqual(wide, CGSize(width: 3440, height: 1400))
        let layout = LayoutCalculator.layout(forUsableArea: CGRect(origin: .zero, size: wide))
        check(layout.hasRemainders, "21:9 preview has side remainders")
        checkEqual(layout.center169.height, 1400)
        check(abs(layout.center169.width - 1400 * 16 / 9) < 1, "21:9 center is 16:9")
    } else {
        check(false, "21:9 preview size missing")
    }

    // G9 OLED preview: 5120 × 1440 display, 32:9, with side remainders.
    if let g9 = ZonePreviewDisplay.odysseyG9.previewUsableSize,
       let g9px = ZonePreviewDisplay.odysseyG9.previewPixelSize {
        checkEqual(g9px, CGSize(width: 5120, height: 1440))
        checkEqual(g9, CGSize(width: 5120, height: 1400))
        let layout = LayoutCalculator.layout(forUsableArea: CGRect(origin: .zero, size: g9))
        check(layout.hasRemainders, "G9 preview has side remainders")
        checkEqual(layout.center169.height, 1400)
        check(abs(layout.center169.width - 1400 * 16 / 9) < 1, "G9 center is 16:9")
        check(abs(layout.center169.midX - 2560) <= 0.5, "G9 center is horizontally centered")
    } else {
        check(false, "G9 preview size missing")
    }

    checkEqual(ZonePreviewDisplay.allCases.count, 5, "five preview shapes")
}

// MARK: Frame check

section("Frame check")
do {
    let target = CGRect(x: 100, y: 50, width: 800, height: 600)
    check(FrameCheck.mismatchMessage(target: target, accepted: CGRect(x: 100, y: 50, width: 800, height: 600)) == nil, "exact match ok")
    check(FrameCheck.mismatchMessage(target: target, accepted: CGRect(x: 102, y: 50, width: 798, height: 600)) == nil, "small difference ok")
    check(FrameCheck.mismatchMessage(target: target, accepted: CGRect(x: 100, y: 50, width: 500, height: 400)) != nil, "large difference warns")
    check(FrameCheck.framesMatch(target, CGRect(x: 101, y: 51, width: 800, height: 600)), "framesMatch tolerance")
}

// MARK: Drag-to-zone snapping

section("Drag-to-zone snapping")
do {
    let g9 = CGRect(x: 0, y: 0, width: 5120, height: 1440)
    func makeZone(_ name: String, _ x: Double, _ y: Double, _ w: Double, _ h: Double) -> CustomZone {
        CustomZone(
            name: name,
            x: x,
            y: y,
            width: w,
            height: h,
            shortcut: Shortcut(keyCode: 0, modifiers: [.control, .option])
        )
    }
    let zones = [
        makeZone("Left", 0, 0, 0.25, 1),
        makeZone("Center", 0.25, 0, 0.5, 1),
        makeZone("Right", 0.75, 0, 0.25, 1),
    ]
    let elsewhere = CGRect(x: 2000, y: 500, width: 800, height: 600)

    // The pointer inside a zone snaps the window to that zone.
    let hitLeft = WindowSnap.target(usableArea: g9, zones: zones, pointer: CGPoint(x: 100, y: 400), windowFrame: elsewhere)
    checkEqual(hitLeft?.zoneName, "Left")
    checkEqual(hitLeft?.frame, CGRect(x: 0, y: 0, width: 1280, height: 1440))

    let hitCenter = WindowSnap.target(usableArea: g9, zones: zones, pointer: CGPoint(x: 2500, y: 100), windowFrame: elsewhere)
    checkEqual(hitCenter?.zoneName, "Center")
    checkEqual(hitCenter?.frame, CGRect(x: 1280, y: 0, width: 2560, height: 1440))

    let hitRight = WindowSnap.target(usableArea: g9, zones: zones, pointer: CGPoint(x: 5000, y: 1300), windowFrame: elsewhere)
    checkEqual(hitRight?.zoneName, "Right")
    checkEqual(hitRight?.frame, CGRect(x: 3840, y: 0, width: 1280, height: 1440))

    // With the pointer outside every zone, the middle of the window decides.
    let gapZones = [makeZone("Left", 0, 0, 0.25, 1), makeZone("Right", 0.75, 0, 0.25, 1)]
    let windowOverLeft = CGRect(x: 100, y: 100, width: 1200, height: 800)
    let byMiddle = WindowSnap.target(
        usableArea: g9,
        zones: gapZones,
        pointer: CGPoint(x: 2500, y: 700),
        windowFrame: windowOverLeft
    )
    checkEqual(byMiddle?.zoneName, "Left")
    checkEqual(byMiddle?.frame, CGRect(x: 0, y: 0, width: 1280, height: 1440))

    // Pointer and window middle both outside every zone: no snap.
    let windowInGap = CGRect(x: 2000, y: 500, width: 800, height: 600)
    check(
        WindowSnap.target(usableArea: g9, zones: gapZones, pointer: CGPoint(x: 2500, y: 700), windowFrame: windowInGap) == nil,
        "no snap outside the zones"
    )

    // No custom zones: nothing to snap to.
    check(
        WindowSnap.target(usableArea: g9, zones: [], pointer: CGPoint(x: 100, y: 400), windowFrame: elsewhere) == nil,
        "no zones gives no snap"
    )

    // The same zone percentages work on the MacBook usable area.
    let mac = CGRect(x: 0, y: 0, width: 1440, height: 932)
    let macZone = makeZone("Right half", 0.5, 0, 0.5, 1)
    let macHit = WindowSnap.target(usableArea: mac, zones: [macZone], pointer: CGPoint(x: 1000, y: 400), windowFrame: elsewhere)
    checkEqual(macHit?.zoneName, "Right half")
    checkEqual(macHit?.frame, CGRect(x: 720, y: 0, width: 720, height: 932))

    // A display left of the primary display (negative x).
    let leftDisplay = CGRect(x: -1920, y: 0, width: 1920, height: 1080)
    let negZone = makeZone("Corner", 0, 0, 0.5, 0.5)
    let negHit = WindowSnap.target(
        usableArea: leftDisplay,
        zones: [negZone],
        pointer: CGPoint(x: -1900, y: 50),
        windowFrame: elsewhere
    )
    checkEqual(negHit?.frame, CGRect(x: -1920, y: 0, width: 960, height: 540))

    // Zones are clamped to the usable area before the hit test.
    let odd = CGRect(x: 0, y: 0, width: 1001, height: 501)
    let wideZone = makeZone("Wide", 0.9, 0, 0.5, 1)
    let clamped = WindowSnap.target(
        usableArea: odd,
        zones: [wideZone],
        pointer: CGPoint(x: 760, y: 200),
        windowFrame: .zero
    )
    checkEqual(clamped?.frame, CGRect(x: 501, y: 0, width: 500, height: 501))
    check(
        WindowSnap.target(usableArea: odd, zones: [wideZone], pointer: CGPoint(x: 400, y: 200), windowFrame: .zero) == nil,
        "clamped zone is not hit before its start"
    )

    // Empty usable area is ignored.
    check(
        WindowSnap.target(usableArea: .zero, zones: zones, pointer: .zero, windowFrame: .zero) == nil,
        "empty area gives no target"
    )
}

// MARK: Typed zone values and exact ratios

section("Typed zone values and exact ratios")
do {
    checkEqual(ZoneValueParser.parseFraction("25%"), 0.25)
    checkEqual(ZoneValueParser.parseFraction("100%"), 1.0)
    checkEqual(ZoneValueParser.parseFraction("50 %"), 0.5)
    checkEqual(ZoneValueParser.parseFraction("0.5"), 0.5)
    checkEqual(ZoneValueParser.parseFraction("0,5"), 0.5)
    if let third = ZoneValueParser.parseFraction("1/3") {
        check(abs(third - 1.0 / 3.0) < 0.0001, "1/3 fraction")
    } else {
        check(false, "1/3 should parse")
    }
    check(ZoneValueParser.parseFraction("abc") == nil, "bad fraction")
    check(ZoneValueParser.parseFraction("1/0") == nil, "zero denominator")
    check(ZoneValueParser.parseFraction("  ") == nil, "empty fraction")

    if let r = ZoneValueParser.parseAspectRatio("16:9") {
        check(abs(r - 16.0 / 9.0) < 0.0001, "16:9 ratio")
    } else {
        check(false, "16:9 should parse")
    }
    if let r = ZoneValueParser.parseAspectRatio("21:9") {
        check(abs(r - 21.0 / 9.0) < 0.0001, "21:9 ratio")
    } else {
        check(false, "21:9 should parse")
    }
    if let r = ZoneValueParser.parseAspectRatio("1/3") {
        check(abs(r - 1.0 / 3.0) < 0.0001, "1/3 ratio")
    } else {
        check(false, "1/3 ratio should parse")
    }
    check(ZoneValueParser.parseAspectRatio("0:9") == nil, "zero ratio side")
    check(ZoneValueParser.parseAspectRatio("wide") == nil, "bad ratio")

    // Exact 16:9 on a 16:9 screen: a 400 × 225 pt zone keeps its width and gets 225 pt height.
    let usable = CGSize(width: 1600, height: 900)
    let shortcut = Shortcut(keyCode: 18, modifiers: [.control, .option])
    let wideZone = CustomZone(name: "Wide", x: 0.1, y: 0.1, width: 0.25, height: 0.5, shortcut: shortcut)
    if let shaped = ZoneShape.applying(aspectRatio: 16.0 / 9.0, to: wideZone, in: usable) {
        check(abs(shaped.width - 0.25) < 0.0001, "keeps width when height fits")
        check(abs(shaped.height - 0.25) < 0.0001, "height gives 16:9 on 16:9 screen")
        check(abs(shaped.x - 0.1) < 0.0001, "keeps x")
        let frame = shaped.frame(in: CGRect(origin: .zero, size: usable))
        check(abs(frame.width / frame.height - 16.0 / 9.0) < 0.02, "frame is 16:9")
    } else {
        check(false, "16:9 shape should apply")
    }

    // A tall ratio (1/3) on a 16:9 screen shrinks width so the height stays inside.
    let tallZone = CustomZone(name: "Tall", x: 0, y: 0, width: 0.5, height: 0.5, shortcut: shortcut)
    if let shaped = ZoneShape.applying(aspectRatio: 1.0 / 3.0, to: tallZone, in: usable) {
        check(abs(shaped.height - 1.0) < 0.0001, "tall zone fills the height")
        let frame = shaped.frame(in: CGRect(origin: .zero, size: usable))
        check(abs(frame.width / frame.height - 1.0 / 3.0) < 0.02, "frame is 1:3")
        check(frame.minX >= 0 && frame.maxX <= 1600 && frame.maxY <= 900, "stays inside the usable area")
    } else {
        check(false, "1:3 shape should apply")
    }
    check(ZoneShape.applying(aspectRatio: 0, to: tallZone, in: usable) == nil, "zero ratio refused")
}

// MARK: Per-display zone sets

section("Per-display zone sets")
do {
    let shortcut = Shortcut(keyCode: 18, modifiers: [.control, .option])
    let defaultZone = CustomZone(name: "Default zone", x: 0, y: 0, width: 0.5, height: 1, shortcut: shortcut)
    let g9Zone = CustomZone(name: "G9 left", x: 0, y: 0, width: 0.25, height: 1, shortcut: shortcut)
    let laptopZone = CustomZone(name: "Laptop full", x: 0, y: 0, width: 1, height: 1, shortcut: shortcut)
    let profiles = [
        DisplayZoneProfile(displayName: "Odyssey G9", zones: [g9Zone]),
        DisplayZoneProfile(displayName: "MacBook", zones: [laptopZone]),
    ]
    let defaults = [defaultZone]

    checkEqual(DisplayZones.zones(forDisplayNamed: "Odyssey G9", profiles: profiles, defaultZones: defaults), [g9Zone])
    checkEqual(DisplayZones.zones(forDisplayNamed: "odyssey g9", profiles: profiles, defaultZones: defaults), [g9Zone], "name match ignores case")
    checkEqual(DisplayZones.zones(forDisplayNamed: "MacBook", profiles: profiles, defaultZones: defaults), [laptopZone])
    checkEqual(DisplayZones.zones(forDisplayNamed: "Unknown", profiles: profiles, defaultZones: defaults), defaults, "unknown display uses the default")
    checkEqual(DisplayZones.zones(forDisplayNamed: nil, profiles: profiles, defaultZones: defaults), defaults, "no display uses the default")

    checkEqual(
        DisplayZones.zone(withID: g9Zone.id, forDisplayNamed: "Odyssey G9", profiles: profiles, defaultZones: defaults)?.id,
        g9Zone.id
    )
    checkEqual(
        DisplayZones.zone(withID: defaultZone.id, forDisplayNamed: "Odyssey G9", profiles: profiles, defaultZones: defaults)?.id,
        defaultZone.id,
        "a default zone is still found on a display with its own set"
    )
    checkEqual(
        DisplayZones.zone(withID: laptopZone.id, forDisplayNamed: "Odyssey G9", profiles: profiles, defaultZones: defaults)?.id,
        laptopZone.id,
        "a profile zone is found by id from another display"
    )
    check(DisplayZones.zone(withID: UUID(), forDisplayNamed: "Odyssey G9", profiles: profiles, defaultZones: defaults) == nil, "unknown id gives nil")

    if let data = try? JSONEncoder().encode(profiles),
       let decoded = try? JSONDecoder().decode([DisplayZoneProfile].self, from: data) {
        checkEqual(decoded, profiles, "display profiles Codable round trip")
    } else {
        check(false, "display profiles Codable round trip failed")
    }
}

// MARK: Named window setups

section("Named window setups")
do {
    let custom = CustomZone(
        name: "Right side",
        x: 0.5, y: 0, width: 0.5, height: 1,
        shortcut: Shortcut(keyCode: 19, modifiers: [.control, .option])
    )
    let setup = WindowSetup(
        name: "Work",
        shortcut: Shortcut(keyCode: 20, modifiers: [.control, .option]),
        items: [
            WindowSetupItem(appName: "Safari", bundleIdentifier: "com.apple.Safari", target: .action(.centerLeft)),
            WindowSetupItem(appName: "Notes", bundleIdentifier: "com.apple.Notes", target: .customZone(custom.id)),
        ]
    )
    checkEqual(setup.displayName, "Work")
    checkEqual(WindowSetup(name: "  ", shortcut: setup.shortcut).displayName, "Window setup")
    if let data = try? JSONEncoder().encode(setup),
       let decoded = try? JSONDecoder().decode(WindowSetup.self, from: data) {
        checkEqual(decoded, setup, "window setup Codable round trip")
    } else {
        check(false, "window setup Codable round trip failed")
    }

    let g9 = CGRect(x: 0, y: 0, width: 5120, height: 1440)
    let layout = LayoutCalculator.layout(forUsableArea: g9)
    let displayFrame = CGRect(x: 0, y: 0, width: 5120, height: 1440)
    checkEqual(
        SetupFrames.frame(for: .action(.centerLeft), layout: layout, displayFrame: displayFrame, zones: [custom]),
        CGRect(x: 1280, y: 0, width: 1280, height: 1440)
    )
    checkEqual(
        SetupFrames.frame(for: .customZone(custom.id), layout: layout, displayFrame: displayFrame, zones: [custom]),
        CGRect(x: 2560, y: 0, width: 2560, height: 1440)
    )
    checkEqual(
        SetupFrames.frame(for: .action(.fullScreen), layout: layout, displayFrame: displayFrame, zones: [custom]),
        displayFrame
    )
    check(SetupFrames.frame(for: .action(.undo), layout: layout, displayFrame: displayFrame, zones: [custom]) == nil, "undo has no frame")
    check(SetupFrames.frame(for: .customZone(UUID()), layout: layout, displayFrame: displayFrame, zones: [custom]) == nil, "missing zone has no frame")

    let narrow = CGRect(x: 0, y: 0, width: 1440, height: 932)
    let narrowLayout = LayoutCalculator.layout(forUsableArea: narrow)
    check(
        SetupFrames.frame(for: .action(.leftRemainder), layout: narrowLayout, displayFrame: narrow, zones: []) == nil,
        "remainder does not exist on a narrow display"
    )

    let targetA = HotkeyTarget.windowSetup(setup.id)
    let targetB = HotkeyTarget.action(.center169)
    check(targetA != targetB, "setup hotkey target differs")
}

// MARK: Named presets, toggling and menu visibility

section("4 column preset")
do {
    let specs = ZonePresets.specs(for: .fourColumns, in: CGSize(width: 5120, height: 1440))
    checkEqual(specs.count, 4, "four columns")
    checkEqual(specs.map(\.name), ["Column 1", "Column 2", "Column 3", "Column 4"])
    checkEqual(specs[0].x, 0)
    checkEqual(specs[1].x, 0.25)
    checkEqual(specs[2].x, 0.5)
    checkEqual(specs[3].x, 0.75)
    for spec in specs {
        checkEqual(spec.width, 0.25, "column width")
        checkEqual(spec.height, 1, "full height")
        checkEqual(spec.y, 0, "starts at the top")
    }
    checkEqual(ZonePreset.allCases.count, 3, "three built-in presets")
    checkEqual(ZonePreset.fourColumns.title, "4 columns")
}

section("Preset toggle")
do {
    let shortcutA = Shortcut(keyCode: 18, modifiers: [.control, .option])
    let shortcutB = Shortcut(keyCode: 19, modifiers: [.control, .option])
    let zoneA = CustomZone(name: "Center", x: 0.25, y: 0, width: 0.5, height: 1, shortcut: shortcutA)
    let zoneB = CustomZone(name: "Column 1", x: 0, y: 0, width: 0.25, height: 1, shortcut: shortcutB)
    let a = ZoneSet(name: "Center + rest", zones: [zoneA], shortcut: shortcutA)
    let b = ZoneSet(name: "4 columns", zones: [zoneB], shortcut: shortcutB)
    let presets = [a, b]
    let none = PresetSelection()

    // Press A: A becomes active. Press A again: back to no preset.
    let onA = PresetZones.toggled(preset: a.id, current: none, available: presets)
    checkEqual(onA.active, a.id, "A becomes active")
    check(onA.previous == nil, "no previous preset the first time")
    let offA = PresetZones.toggled(preset: a.id, current: onA, available: presets)
    check(offA.active == nil, "A toggles off to the base zones")
    checkEqual(offA.previous, a.id, "A is remembered for the next press")
    let onAgain = PresetZones.toggled(preset: a.id, current: offA, available: presets)
    checkEqual(onAgain.active, a.id, "A toggles on again")

    // One key toggles between two presets: A, then B, then A when B's key is pressed again.
    let onB = PresetZones.toggled(preset: b.id, current: onA, available: presets)
    checkEqual(onB.active, b.id, "B becomes active")
    checkEqual(onB.previous, a.id, "A is remembered")
    let backToA = PresetZones.toggled(preset: b.id, current: onB, available: presets)
    checkEqual(backToA.active, a.id, "B's key toggles back to A")
    checkEqual(backToA.previous, b.id, "B is remembered")
    let backToB = PresetZones.toggled(preset: a.id, current: backToA, available: presets)
    checkEqual(backToB.active, b.id, "A's key toggles back to B")

    // An unknown preset changes nothing.
    checkEqual(PresetZones.toggled(preset: UUID(), current: onA, available: presets), onA, "unknown preset ignored")

    // A previous preset that was deleted is not restored.
    let stale = PresetSelection(active: a.id, previous: UUID())
    let afterStale = PresetZones.toggled(preset: a.id, current: stale, available: presets)
    check(afterStale.active == nil, "deleted previous preset is dropped")

    // Pruning removes references to deleted presets.
    let choices = [
        "": PresetSelection(active: a.id, previous: UUID()),
        "g9": PresetSelection(active: UUID(), previous: b.id),
        "other": PresetSelection(active: UUID(), previous: UUID()),
    ]
    let pruned = PresetZones.pruned(choices, available: presets)
    checkEqual(pruned[""], PresetSelection(active: a.id, previous: nil))
    checkEqual(pruned["g9"], PresetSelection(active: nil, previous: b.id))
    check(pruned["other"] == nil, "empty entries are removed")
}

section("Preset zones per display")
do {
    let shortcut = Shortcut(keyCode: 20, modifiers: [.control, .option])
    let base = CustomZone(name: "Base", x: 0, y: 0, width: 0.5, height: 1, shortcut: shortcut)
    let profile = CustomZone(name: "G9 base", x: 0, y: 0, width: 0.25, height: 1, shortcut: shortcut)
    let center = CustomZone(name: "Center", x: 0.25, y: 0, width: 0.5, height: 1, shortcut: shortcut)
    let columns = CustomZone(name: "Column 1", x: 0, y: 0, width: 0.25, height: 1, shortcut: shortcut)
    let a = ZoneSet(name: "Center + rest", zones: [center])
    let b = ZoneSet(name: "4 columns", zones: [columns])
    let profiles = [DisplayZoneProfile(displayName: "Odyssey G9", zones: [profile])]
    let defaults = [base]

    checkEqual(PresetZones.key(forDisplayNamed: " Odyssey G9 "), "odyssey g9")
    checkEqual(PresetZones.key(forDisplayNamed: nil), "")

    let noChoices: [String: PresetSelection] = [:]
    checkEqual(
        PresetZones.zones(forDisplayNamed: "Odyssey G9", presets: [a, b], choices: noChoices, profiles: profiles, defaultZones: defaults),
        [profile],
        "without a preset the display uses its own set"
    )
    checkEqual(
        PresetZones.zones(forDisplayNamed: "Unknown", presets: [a, b], choices: noChoices, profiles: profiles, defaultZones: defaults),
        defaults,
        "unknown display uses the default set"
    )

    let choices = [PresetZones.key(forDisplayNamed: "Odyssey G9"): PresetSelection(active: b.id)]
    checkEqual(
        PresetZones.zones(forDisplayNamed: "Odyssey G9", presets: [a, b], choices: choices, profiles: profiles, defaultZones: defaults),
        [columns],
        "active preset replaces the display's zones"
    )
    checkEqual(
        PresetZones.zones(forDisplayNamed: "Other", presets: [a, b], choices: choices, profiles: profiles, defaultZones: defaults),
        defaults,
        "one display's preset does not change another display"
    )
    check(PresetZones.activePreset(forDisplayNamed: "odyssey g9", presets: [a, b], choices: choices) == b, "active preset ignores case")
    check(PresetZones.activePreset(forDisplayNamed: "Other", presets: [a, b], choices: choices) == nil, "other display has no active preset")

    // A zone that is not in the active preset is still found by id.
    checkEqual(
        PresetZones.zone(withID: profile.id, forDisplayNamed: "Odyssey G9", presets: [a, b], choices: choices, profiles: profiles, defaultZones: defaults)?.id,
        profile.id
    )
    checkEqual(
        PresetZones.zone(withID: base.id, forDisplayNamed: "Odyssey G9", presets: [a, b], choices: choices, profiles: profiles, defaultZones: defaults)?.id,
        base.id
    )
    checkEqual(
        PresetZones.zone(withID: center.id, forDisplayNamed: "Odyssey G9", presets: [a, b], choices: choices, profiles: profiles, defaultZones: defaults)?.id,
        center.id,
        "a preset zone is found by id"
    )

    // Display keys cover the default, every profile, and every saved selection.
    let keys = PresetZones.displayKeys(profiles: profiles, choices: ["hdmi": PresetSelection(active: a.id)])
    check(keys.contains(""), "display keys include the default")
    check(keys.contains("odyssey g9"), "display keys include every profile")
    check(keys.contains("hdmi"), "display keys include saved selections")

    // Preset-specific fields round trip and default correctly.
    check(a.shortcut == nil, "a preset has no shortcut by default")
    check(a.showInMenu, "a preset is shown in the menu by default")
    let withShortcut = ZoneSet(name: "With key", zones: [center], shortcut: shortcut, showInMenu: false)
    if let data = try? JSONEncoder().encode(withShortcut),
       let decoded = try? JSONDecoder().decode(ZoneSet.self, from: data) {
        checkEqual(decoded, withShortcut, "preset Codable round trip")
        checkEqual(decoded.shortcut, shortcut, "preset shortcut kept")
        check(!decoded.showInMenu, "preset menu flag kept")
    } else {
        check(false, "preset Codable round trip failed")
    }
    check(HotkeyTarget.zoneSet(a.id) != HotkeyTarget.windowSetup(a.id), "preset hotkey target differs")
}

section("Older saved data still loads")
do {
    func dataWithoutKeys<T: Encodable>(_ value: T, keys: [String]) -> Data? {
        guard let data = try? JSONEncoder().encode(value),
              var object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        for key in keys { object.removeValue(forKey: key) }
        return try? JSONSerialization.data(withJSONObject: object)
    }

    let shortcut = Shortcut(keyCode: 18, modifiers: [.control, .option])
    let zone = CustomZone(name: "Old", x: 0, y: 0, width: 0.5, height: 1, shortcut: shortcut, showInMenu: false)
    if let data = dataWithoutKeys(zone, keys: ["showInMenu"]),
       let decoded = try? JSONDecoder().decode(CustomZone.self, from: data) {
        check(decoded.showInMenu, "old zones show in the menu")
        checkEqual(decoded.id, zone.id)
    } else {
        check(false, "old custom zone decode failed")
    }

    let set = ZoneSet(name: "Old", zones: [zone], shortcut: shortcut)
    if let data = dataWithoutKeys(set, keys: ["showInMenu", "shortcut"]),
       let decoded = try? JSONDecoder().decode(ZoneSet.self, from: data) {
        check(decoded.shortcut == nil, "old presets have no shortcut")
        check(decoded.showInMenu, "old presets show in the menu")
    } else {
        check(false, "old zone set decode failed")
    }

    let setup = WindowSetup(name: "Old", shortcut: shortcut, items: [], showInMenu: false)
    if let data = dataWithoutKeys(setup, keys: ["showInMenu"]),
       let decoded = try? JSONDecoder().decode(WindowSetup.self, from: data) {
        check(decoded.showInMenu, "old setups show in the menu")
    } else {
        check(false, "old window setup decode failed")
    }
}

print("")
print("\(checkCount) checks, \(failureCount) failed")
exit(failureCount == 0 ? 0 : 1)
