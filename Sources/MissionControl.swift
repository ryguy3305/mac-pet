import AppKit
import ApplicationServices

/// Tells when Mission Control opens and closes. The Dock runs it, and announces both through Accessibility.
final class MissionControl {
    private(set) var isOpen = false
    private let onChange: (Bool) -> Void
    private var observer: AXObserver?
    private var dock: pid_t = 0

    init(onChange: @escaping (Bool) -> Void) {
        self.onChange = onChange
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            if app?.bundleIdentifier == "com.apple.dock" { self?.watch() } // the Dock restarted
        }
    }

    /// Safe to call again: does nothing if already watching this Dock, or without permission.
    func watch() {
        guard AXIsProcessTrusted(),
              let pid = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first?.processIdentifier,
              pid != dock else { return }
        var created: AXObserver?
        AXObserverCreate(pid, { _, _, name, me in
            Unmanaged<MissionControl>.fromOpaque(me!).takeUnretainedValue().changed(to: name as String == "AXExposeShowAllWindows")
        }, &created)
        guard let created else { return }
        let me = Unmanaged.passUnretained(self).toOpaque(), app = AXUIElementCreateApplication(pid)
        for name in ["AXExposeShowAllWindows", "AXExposeExit"] {
            guard AXObserverAddNotification(created, app, name as CFString, me) == .success else { return }
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(created), .commonModes)
        observer = created // the old one, if any, went with the old Dock
        dock = pid
        changed(to: false)
    }

    private func changed(to open: Bool) {
        guard open != isOpen else { return }
        isOpen = open
        onChange(open)
    }
}
