import AppKit
import SwiftUI
import WindowManagerCore

/// Converts NSEvent modifier flags to our Modifiers type.
enum KeyRecorder {
    static func modifiers(from flags: NSEvent.ModifierFlags) -> Modifiers {
        var result: Modifiers = []
        if flags.contains(.control) { result.insert(.control) }
        if flags.contains(.option) { result.insert(.option) }
        if flags.contains(.shift) { result.insert(.shift) }
        if flags.contains(.command) { result.insert(.command) }
        return result
    }
}

/// An invisible view that takes key presses while recording a shortcut.
struct KeyCaptureView: NSViewRepresentable {
    var isActive: Bool
    var onKey: (UInt32, Modifiers) -> Void
    var onCancel: () -> Void

    func makeNSView(context: Context) -> KeyCaptureNSView {
        let view = KeyCaptureNSView()
        view.onKey = onKey
        view.onCancel = onCancel
        return view
    }

    func updateNSView(_ nsView: KeyCaptureNSView, context: Context) {
        nsView.onKey = onKey
        nsView.onCancel = onCancel
        nsView.isActive = isActive
        if isActive, let window = nsView.window, window.firstResponder !== nsView {
            DispatchQueue.main.async {
                window.makeFirstResponder(nsView)
            }
        }
    }
}

final class KeyCaptureNSView: NSView {
    var onKey: ((UInt32, Modifiers) -> Void)?
    var onCancel: (() -> Void)?
    var isActive = false

    override var acceptsFirstResponder: Bool { isActive }

    override func becomeFirstResponder() -> Bool { isActive }

    override func keyDown(with event: NSEvent) {
        guard isActive else {
            super.keyDown(with: event)
            return
        }
        if event.keyCode == 53 {
            onCancel?()
            return
        }
        let modifiers = KeyRecorder.modifiers(from: event.modifierFlags)
        onKey?(UInt32(event.keyCode), modifiers)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard isActive, event.type == .keyDown else {
            return super.performKeyEquivalent(with: event)
        }
        if event.keyCode == 53 {
            onCancel?()
            return true
        }
        let modifiers = KeyRecorder.modifiers(from: event.modifierFlags)
        onKey?(UInt32(event.keyCode), modifiers)
        return true
    }
}
