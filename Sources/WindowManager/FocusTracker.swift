import AppKit

/// Remembers the last front app that is not this app.
final class FocusTracker {
    private(set) var lastOtherApp: NSRunningApplication?
    private let ownPid = ProcessInfo.processInfo.processIdentifier
    private var observer: NSObjectProtocol?

    init() {
        if let front = NSWorkspace.shared.frontmostApplication, front.processIdentifier != ownPid {
            lastOtherApp = front
        }
        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let self else { return }
            if let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
               app.processIdentifier != self.ownPid {
                self.lastOtherApp = app
            }
        }
    }

    deinit {
        if let observer {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
    }
}
