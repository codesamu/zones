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
    /// True when the setup's button is shown in the menu bar panel. The shortcut still works when hidden.
    public var showInMenu: Bool

    public init(
        id: UUID = UUID(),
        name: String,
        shortcut: Shortcut,
        items: [WindowSetupItem] = [],
        showInMenu: Bool = true
    ) {
        self.id = id
        self.name = name
        self.shortcut = shortcut
        self.items = items
        self.showInMenu = showInMenu
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, shortcut, items, showInMenu
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(UUID.self, forKey: .id)
        self.name = try container.decode(String.self, forKey: .name)
        self.shortcut = try container.decode(Shortcut.self, forKey: .shortcut)
        self.items = try container.decode([WindowSetupItem].self, forKey: .items)
        self.showInMenu = try container.decodeIfPresent(Bool.self, forKey: .showInMenu) ?? true
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(shortcut, forKey: .shortcut)
        try container.encode(items, forKey: .items)
        try container.encode(showInMenu, forKey: .showInMenu)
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
