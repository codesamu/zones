import CoreGraphics
import Foundation

/// Where a window in a named window setup goes.
public enum SetupTarget: Codable, Equatable, Hashable, Sendable {
    case action(WindowAction)
    case customZone(UUID)
}

/// One app window in a named setup and the zone it should fill.
public struct WindowSetupItem: Codable, Equatable, Hashable, Sendable {
    public var appName: String
    public var bundleIdentifier: String
    public var target: SetupTarget

    public init(appName: String, bundleIdentifier: String, target: SetupTarget) {
        self.appName = appName
        self.bundleIdentifier = bundleIdentifier
        self.target = target
    }

    /// App name for messages. Falls back to the bundle identifier.
    public var displayAppName: String {
        let trimmed = appName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        return bundleIdentifier
    }
}

/// A named window setup with its own shortcut: each app window goes to its zone.
public struct WindowSetup: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var shortcut: Shortcut
    public var items: [WindowSetupItem]

    public init(
        id: UUID = UUID(),
        name: String,
        shortcut: Shortcut,
        items: [WindowSetupItem] = []
    ) {
        self.id = id
        self.name = name
        self.shortcut = shortcut
        self.items = items
    }

    /// Name for menus and lists. Falls back when the name is empty.
    public var displayName: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Window setup" : trimmed
    }
}

public extension WindowAction {
    /// The built-in single-window zone this action fills, if any.
    var zone: Zone? {
        switch self {
        case .center169: return .center169
        case .leftRemainder: return .leftRemainder
        case .rightRemainder: return .rightRemainder
        case .centerLeft: return .centerLeft
        case .centerRight: return .centerRight
        case .splitCenter: return nil
        case .splitScreen: return nil
        case .fullScreen: return nil
        case .undo: return nil
        }
    }
}

/// Resolves the target frame of a setup item. Pure math. No window or screen access.
public enum SetupFrames {
    public static func frame(
        for target: SetupTarget,
        layout: ZoneLayout,
        displayFrame: CGRect,
        zones: [CustomZone]
    ) -> CGRect? {
        switch target {
        case .action(let action):
            if action == .fullScreen { return displayFrame }
            guard let zone = action.zone else { return nil }
            return layout.frame(for: zone)
        case .customZone(let id):
            guard let zone = zones.first(where: { $0.id == id }) else { return nil }
            return zone.frame(in: layout.usableArea)
        }
    }
}
