import CoreGraphics
import Foundation

/// A display shape for previewing zones in the zone editor.
///
/// Zones are stored as fractions, so the same zones can be drawn on each display shape.
/// The preview only changes the picture and the size used by the presets.
public enum ZonePreviewDisplay: String, CaseIterable, Codable, Sendable {
    case connected
    case macBook
    case monitor169
    case ultrawide219
    case odysseyG9

    /// Short label for the segmented picker.
    public var title: String {
        switch self {
        case .connected: return "Connected"
        case .macBook: return "MacBook"
        case .monitor169: return "16:9"
        case .ultrawide219: return "21:9"
        case .odysseyG9: return "G9 32:9"
        }
    }

    /// Longer name for the preview note.
    public var detail: String {
        switch self {
        case .connected: return "the connected display"
        case .macBook: return "MacBook built-in display (about 16:10)"
        case .monitor169: return "normal 16:9 monitor"
        case .ultrawide219: return "21:9 ultrawide"
        case .odysseyG9: return "Samsung Odyssey G9 OLED (32:9)"
        }
    }

    /// Representative usable area in points for the preview. Nil uses the connected display.
    public var previewUsableSize: CGSize? {
        switch self {
        case .connected: return nil
        case .macBook: return CGSize(width: 1440, height: 900)
        case .monitor169: return CGSize(width: 1920, height: 1080)
        case .ultrawide219: return CGSize(width: 3440, height: 1400)
        case .odysseyG9: return CGSize(width: 5120, height: 1400)
        }
    }

    /// Display resolution in pixels for the preview note. Nil when connected.
    public var previewPixelSize: CGSize? {
        switch self {
        case .connected: return nil
        case .macBook: return CGSize(width: 2880, height: 1864)
        case .monitor169: return CGSize(width: 1920, height: 1080)
        case .ultrawide219: return CGSize(width: 3440, height: 1440)
        case .odysseyG9: return CGSize(width: 5120, height: 1440)
        }
    }
}
