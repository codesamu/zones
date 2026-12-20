#!/usr/bin/env swift
// Draws the Window Manager app icon into an .iconset folder.
// Usage: swift scripts/make-icon.swift <output.iconset>
// Then: iconutil -c icns <output.iconset> -o Resources/AppIcon.icns

import AppKit

func drawIcon(size: Int) -> Data {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: size,
        pixelsHigh: size,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    rep.size = NSSize(width: size, height: size)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    let ctx = NSGraphicsContext.current!.cgContext
    let s = CGFloat(size) / 1024.0
    ctx.scaleBy(x: s, y: s)

    // Rounded background with a blue vertical gradient.
    let bgRect = CGRect(x: 100, y: 100, width: 824, height: 824)
    let bgPath = CGPath(roundedRect: bgRect, cornerWidth: 185, cornerHeight: 185, transform: nil)
    ctx.saveGState()
    ctx.addPath(bgPath)
    ctx.clip()
    let space = CGColorSpaceCreateDeviceRGB()
    let colors = [
        CGColor(red: 0.36, green: 0.60, blue: 1.00, alpha: 1.0),
        CGColor(red: 0.09, green: 0.24, blue: 0.86, alpha: 1.0),
    ] as CFArray
    let locations: [CGFloat] = [0.0, 1.0]
    if let gradient = CGGradient(colorsSpace: space, colors: colors, locations: locations) {
        ctx.drawLinearGradient(
            gradient,
            start: CGPoint(x: 512, y: 924),
            end: CGPoint(x: 512, y: 100),
            options: []
        )
    }
    ctx.restoreGState()

    // Zone columns: left remainder, center 16:9, right remainder.
    let top: CGFloat = 854
    let height: CGFloat = 684
    let sideW: CGFloat = 152.4
    let centerW: CGFloat = 335.2
    let gap: CGFloat = 22
    let leftX: CGFloat = 170
    let centerX = leftX + sideW + gap
    let rightX = centerX + centerW + gap

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 26, color: CGColor(red: 0, green: 0, blue: 0.25, alpha: 0.35))

    let sidePath = CGMutablePath()
    sidePath.addRoundedRect(in: CGRect(x: leftX, y: top - height, width: sideW, height: height), cornerWidth: 26, cornerHeight: 26)
    sidePath.addRoundedRect(in: CGRect(x: rightX, y: top - height, width: sideW, height: height), cornerWidth: 26, cornerHeight: 26)
    ctx.addPath(sidePath)
    ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.55))
    ctx.fillPath()

    let centerPath = CGPath(
        roundedRect: CGRect(x: centerX, y: top - height, width: centerW, height: height),
        cornerWidth: 26,
        cornerHeight: 26,
        transform: nil
    )
    ctx.addPath(centerPath)
    ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1.0))
    ctx.fillPath()
    ctx.restoreGState()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let args = CommandLine.arguments
guard args.count >= 2 else {
    fputs("usage: make-icon.swift <output.iconset>\n", stderr)
    exit(1)
}
let outDir = URL(fileURLWithPath: args[1])
try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

let entries: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024),
]

for (name, size) in entries {
    let data = drawIcon(size: size)
    try data.write(to: outDir.appendingPathComponent(name))
}
print("Wrote \(entries.count) icon files to \(outDir.path)")
