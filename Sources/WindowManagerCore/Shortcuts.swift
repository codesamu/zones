import CoreGraphics
import Foundation

/// Modifier keys for a shortcut.
public struct Modifiers: OptionSet, Codable, Hashable, Sendable {
    public let rawValue: UInt

    public init(rawValue: UInt) {
        self.rawValue = rawValue
    }

    public static let control = Modifiers(rawValue: 1 << 0)
    public static let option = Modifiers(rawValue: 1 << 1)
    public static let shift = Modifiers(rawValue: 1 << 2)
    public static let command = Modifiers(rawValue: 1 << 3)

    /// Carbon modifier mask for RegisterEventHotKey.
    public var carbonFlags: UInt32 {
        var flags: UInt32 = 0
        if contains(.control) { flags |= 0x1000 } // controlKey
        if contains(.option) { flags |= 0x0800 }  // optionKey
        if contains(.shift) { flags |= 0x0200 }   // shiftKey
        if contains(.command) { flags |= 0x0100 } // cmdKey
        return flags
    }

    /// Symbols in the usual macOS order.
    public var symbols: String {
        var s = ""
        if contains(.control) { s += "⌃" }
        if contains(.option) { s += "⌥" }
        if contains(.shift) { s += "⇧" }
        if contains(.command) { s += "⌘" }
        return s
    }
}

/// A key code plus modifier keys.
public struct Shortcut: Codable, Equatable, Hashable, Sendable {
    public var keyCode: UInt32
    public var modifiers: Modifiers

    public init(keyCode: UInt32, modifiers: Modifiers) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    /// A shortcut must have at least one of Control, Option, or Command.
    public var isValid: Bool {
        !modifiers.isDisjoint(with: [.control, .option, .command])
    }

    /// The key name for a virtual key code.
    public var keyName: String {
        KeyNames.name(for: keyCode)
    }

    /// Text for buttons and lists, for example "⌃⌥C".
    public var displayString: String {
        modifiers.symbols + keyName
    }
}

/// Names for macOS virtual key codes (ANSI layout).
public enum KeyNames {
    public static func name(for keyCode: UInt32) -> String {
        switch keyCode {
        case 0: return "A"
        case 1: return "S"
        case 2: return "D"
        case 3: return "F"
        case 4: return "H"
        case 5: return "G"
        case 6: return "Z"
        case 7: return "X"
        case 8: return "C"
        case 9: return "V"
        case 11: return "B"
        case 12: return "Q"
        case 13: return "W"
        case 14: return "E"
        case 15: return "R"
        case 16: return "Y"
        case 17: return "T"
        case 18: return "1"
        case 19: return "2"
        case 20: return "3"
        case 21: return "4"
        case 22: return "6"
        case 23: return "5"
        case 24: return "="
        case 25: return "9"
        case 26: return "7"
        case 27: return "-"
        case 28: return "8"
        case 29: return "0"
        case 30: return "]"
        case 31: return "O"
        case 32: return "U"
        case 33: return "["
        case 34: return "I"
        case 35: return "P"
        case 36: return "↩"
        case 37: return "L"
        case 38: return "J"
        case 39: return "'"
        case 40: return "K"
        case 41: return ";"
        case 42: return "\\"
        case 43: return ","
        case 44: return "/"
        case 45: return "N"
        case 46: return "M"
        case 47: return "."
        case 48: return "⇥"
        case 49: return "Space"
        case 50: return "`"
        case 51: return "⌫"
        case 53: return "⎋"
        case 96: return "F5"
        case 97: return "F6"
        case 98: return "F7"
        case 99: return "F3"
        case 100: return "F8"
        case 101: return "F9"
        case 103: return "F11"
        case 105: return "F13"
        case 107: return "F14"
        case 109: return "F10"
        case 111: return "F12"
        case 113: return "F15"
        case 115: return "↖"
        case 116: return "⇞"
        case 117: return "⌦"
        case 118: return "F4"
        case 119: return "↘"
        case 120: return "F2"
        case 121: return "⇟"
        case 122: return "F1"
        case 123: return "←"
        case 124: return "→"
        case 125: return "↓"
        case 126: return "↑"
        default: return "Key \(keyCode)"
        }
    }
}

/// An action the app can do, in the order they appear in the menu bar panel.
public enum WindowAction: String, CaseIterable, Codable, Sendable {
    case center169
    case leftRemainder
    case rightRemainder
    case centerLeft
    case centerRight
    case splitCenter
    case splitScreen
    case fullScreen
    case undo

    public var title: String {
        switch self {
        case .center169: return "Center 16:9"
        case .leftRemainder: return "Left"
        case .rightRemainder: return "Right"
        case .centerLeft: return "Center left"
        case .centerRight: return "Center right"
        case .splitCenter: return "Split center"
        case .splitScreen: return "Split screen"
        case .fullScreen: return "Full screen"
        case .undo: return "Undo last layout"
        }
    }

    /// True for the two actions that move two windows.
    public var isSplit: Bool {
        self == .splitCenter || self == .splitScreen
    }

    /// The default shortcut from plan section 6.1.
    public var defaultShortcut: Shortcut {
        switch self {
        case .center169: return Shortcut(keyCode: 8, modifiers: [.control, .option])
        case .leftRemainder: return Shortcut(keyCode: 123, modifiers: [.control, .option])
        case .rightRemainder: return Shortcut(keyCode: 124, modifiers: [.control, .option])
        case .centerLeft: return Shortcut(keyCode: 33, modifiers: [.control, .option])
        case .centerRight: return Shortcut(keyCode: 30, modifiers: [.control, .option])
        case .splitCenter: return Shortcut(keyCode: 1, modifiers: [.control, .option])
        case .splitScreen: return Shortcut(keyCode: 4, modifiers: [.control, .option])
        case .fullScreen: return Shortcut(keyCode: 3, modifiers: [.control, .option])
        case .undo: return Shortcut(keyCode: 6, modifiers: [.control, .option])
        }
    }
}

/// A shortcut target: a built-in action, a custom zone, a zone preset, or a named window setup.
public enum HotkeyTarget: Hashable, Sendable {
    case action(WindowAction)
    case customZone(UUID)
    case zoneSet(UUID)
    case windowSetup(UUID)
}

/// Shortcut checks.
public enum ShortcutChecks {
    /// Actions that use the same shortcut, keyed by each conflicting action.
    public static func duplicateConflicts(
        in shortcuts: [WindowAction: Shortcut]
    ) -> [WindowAction: [WindowAction]] {
        var result: [WindowAction: [WindowAction]] = [:]
        for action in WindowAction.allCases {
            guard let mine = shortcuts[action] else { continue }
            let others = WindowAction.allCases.filter { $0 != action && shortcuts[$0] == mine }
            if !others.isEmpty {
                result[action] = others
            }
        }
        return result
    }

    /// A warning about common macOS shortcuts. Returns nil when there is nothing to warn about.
    public static func systemWarning(for shortcut: Shortcut) -> String? {
        if !shortcut.isValid {
            return "Add at least Control, Option, or Command."
        }
        if shortcut.modifiers == [.command] {
            let common: Set<UInt32> = [
                0, 1, 2, 4, 6, 7, 8, 9, 11, 12, 13, 31, 32, 35, 37, 40, 46, 48, 49, 50,
            ]
            if common.contains(shortcut.keyCode) {
                return "This is a common macOS shortcut and may clash with app menus."
            }
        }
        return nil
    }
}
