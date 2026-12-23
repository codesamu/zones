import CoreGraphics
import Foundation

/// Parses typed zone values (percent, fraction, decimal) and aspect ratios.
public enum ZoneValueParser {
    /// Parses a value as a fraction of the usable area (0...1).
    ///
    /// Accepts "25%", "1/3", "0.25", and "0,25". Returns nil for other text.
    public static func parseFraction(_ text: String) -> Double? {
        var s = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }
        s = s.replacingOccurrences(of: ",", with: ".")
        if s.hasSuffix("%") {
            let number = s.dropLast().trimmingCharacters(in: .whitespaces)
            guard let value = Double(number), value.isFinite else { return nil }
            return value / 100
        }
        if s.contains("/") {
            let parts = s.split(separator: "/")
            guard parts.count == 2,
                  let a = Double(parts[0].trimmingCharacters(in: .whitespaces)),
                  let b = Double(parts[1].trimmingCharacters(in: .whitespaces)),
                  a.isFinite, b.isFinite, b != 0 else { return nil }
            return a / b
        }
        guard let value = Double(s), value.isFinite else { return nil }
        return value
    }

    /// Parses an aspect ratio like "16:9", "21:9", "16/9", or a plain number.
    ///
    /// The result is width divided by height.
    public static func parseAspectRatio(_ text: String) -> Double? {
        let s = text.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")
        guard !s.isEmpty else { return nil }
        for separator in [":", "/"] as [Character] where s.contains(separator) {
            let parts = s.split(separator: separator)
            guard parts.count == 2,
                  let a = Double(parts[0].trimmingCharacters(in: .whitespaces)),
                  let b = Double(parts[1].trimmingCharacters(in: .whitespaces)),
                  a.isFinite, b.isFinite, a > 0, b > 0 else { return nil }
            return a / b
        }
        guard let value = Double(s), value.isFinite, value > 0 else { return nil }
        return value
    }
}

/// Pure math for an exact aspect ratio typed in the zone editor.
public enum ZoneShape {
    /// Changes the zone's size so its shape on a display of `usableSize` matches `ratio`
    /// (width divided by height). The top-left corner stays put, and the zone stays inside
    /// the usable area. Width is kept when the height fits; otherwise height fills the area
    /// and width shrinks to match.
    public static func applying(aspectRatio ratio: Double, to zone: CustomZone, in usableSize: CGSize) -> CustomZone? {
        guard ratio.isFinite, ratio > 0, usableSize.width > 0, usableSize.height > 0 else { return nil }
        var copy = zone.validated()
        let usableW = Double(usableSize.width)
        let usableH = Double(usableSize.height)
        let pixelW = copy.width * usableW
        var pixelH = pixelW / ratio
        if pixelH > usableH {
            pixelH = usableH
            copy.width = min(1, (pixelH * ratio) / usableW)
        }
        copy.height = min(1, pixelH / usableH)
        copy.x = min(max(copy.x, 0), max(0, 1 - copy.width))
        copy.y = min(max(copy.y, 0), max(0, 1 - copy.height))
        return copy.validated()
    }
}
