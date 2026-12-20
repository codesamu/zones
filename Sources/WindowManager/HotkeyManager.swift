import AppKit
import Carbon
import WindowManagerCore

/// Registers global shortcuts with the Carbon hotkey API. This needs no Input Monitoring.
final class HotkeyManager {
    private var handlerRef: EventHandlerRef?
    private var hotkeyRefs: [HotkeyTarget: EventHotKeyRef] = [:]
    private var idToTarget: [UInt32: HotkeyTarget] = [:]
    private var nextID: UInt32 = 1

    /// Called on the main thread when a shortcut is pressed.
    var onTarget: ((HotkeyTarget) -> Void)?

    init() {
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, userData in
                guard let event, let userData else { return noErr }
                let manager = Unmanaged<HotkeyManager>.fromOpaque(userData).takeUnretainedValue()
                var hotkeyID = EventHotKeyID()
                let status = GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hotkeyID
                )
                if status == noErr {
                    manager.handle(id: hotkeyID.id)
                }
                return noErr
            },
            1,
            &eventType,
            Unmanaged.passUnretained(self).toOpaque(),
            &handlerRef
        )
    }

    deinit {
        unregisterAll()
        if let handlerRef {
            RemoveEventHandler(handlerRef)
        }
    }

    private func handle(id: UInt32) {
        guard let target = idToTarget[id] else { return }
        DispatchQueue.main.async { [weak self] in
            self?.onTarget?(target)
        }
    }

    func unregisterAll() {
        for (_, ref) in hotkeyRefs {
            UnregisterEventHotKey(ref)
        }
        hotkeyRefs.removeAll()
        idToTarget.removeAll()
    }

    /// Registers every shortcut. Returns error text for the targets that failed to register.
    @discardableResult
    func register(shortcuts: [HotkeyTarget: Shortcut]) -> [HotkeyTarget: String] {
        unregisterAll()
        var failures: [HotkeyTarget: String] = [:]
        let signature = OSType(0x574D4752) // 'WMGR'

        for (target, shortcut) in shortcuts {
            guard shortcut.isValid else { continue }
            let id = nextID
            let hotkeyID = EventHotKeyID(signature: signature, id: id)
            var ref: EventHotKeyRef?
            let status = RegisterEventHotKey(
                shortcut.keyCode,
                shortcut.modifiers.carbonFlags,
                hotkeyID,
                GetApplicationEventTarget(),
                0,
                &ref
            )
            if status == noErr, let ref {
                hotkeyRefs[target] = ref
                idToTarget[id] = target
                nextID += 1
            } else {
                failures[target] = "Could not register \(shortcut.displayString). Another app may use it."
            }
        }
        return failures
    }
}
