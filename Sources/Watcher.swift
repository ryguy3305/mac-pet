import AppKit
import ApplicationServices

/// Reports when the front app, window or tab may have changed. Event driven: no polling.
final class Watcher {
    private(set) var front: FrontApp?
    private let onChange: () -> Void
    private var activation: NSObjectProtocol?
    private var observer: AXObserver?
    private var pending: DispatchWorkItem?
    var isRunning: Bool { activation != nil }

    init(onChange: @escaping () -> Void) { self.onChange = onChange }

    func start() {
        guard activation == nil else { return }
        activation = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            self?.attach(note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)
        }
        attach(NSWorkspace.shared.frontmostApplication)
    }

    func stop() {
        if let activation { NSWorkspace.shared.notificationCenter.removeObserver(activation) }
        activation = nil
        pending?.cancel()
        front?.setDetailed(false)
        detach()
    }

    private func detach() {
        if let observer { CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes) }
        observer = nil
        front = nil
    }

    private func attach(_ running: NSRunningApplication?, triesLeft: Int = 5) {
        detach()
        guard let running, let app = FrontApp(running),
              app.isBrowser || Blocklist.match(app: app.bundleID, in: Blocklist.apps) != nil else { return changed() }
        front = app
        app.setDetailed(true)

        var created: AXObserver?
        AXObserverCreate(app.pid, { _, _, _, me in
            Unmanaged<Watcher>.fromOpaque(me!).takeUnretainedValue().changed()
        }, &created)
        guard let created else { return }
        let me = Unmanaged.passUnretained(self).toOpaque()
        var ok = true
        var names = [kAXFocusedWindowChangedNotification, kAXTitleChangedNotification, kAXWindowCreatedNotification]
        // Safari says nothing about the title when switching between tabs that share one.
        if app.isSafari { names.append(kAXFocusedUIElementChangedNotification) }
        for name in names {
            let r = AXObserverAddNotification(created, app.ax, name as CFString, me)
            if r == .cannotComplete { ok = false }
        }
        guard ok else {
            // Still launching: try again shortly.
            if triesLeft > 0 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
                    // Asked of the system, since an app that has quit can go on calling itself active.
                    guard let self, self.activation != nil,
                          NSWorkspace.shared.frontmostApplication?.processIdentifier == running.processIdentifier else { return }
                    self.attach(running, triesLeft: triesLeft - 1)
                }
            }
            return
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(created), .commonModes)
        observer = created
        changed()
    }

    /// Coalesces bursts, and gives the browser a moment to update its URL after the title.
    private func changed() {
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.onChange() }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: work)
    }
}
