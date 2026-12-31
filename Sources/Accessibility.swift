import AppKit
import ApplicationServices

/// Thin helpers over the C Accessibility API.
extension AXUIElement {
    func attr(_ name: String) -> CFTypeRef? {
        var v: CFTypeRef?
        return AXUIElementCopyAttributeValue(self, name as CFString, &v) == .success ? v : nil
    }
    func element(_ name: String) -> AXUIElement? {
        guard let v = attr(name), CFGetTypeID(v) == AXUIElementGetTypeID() else { return nil }
        return (v as! AXUIElement)
    }
    var pid: pid_t {
        var pid: pid_t = 0
        AXUIElementGetPid(self, &pid)
        return pid
    }
    /// Whether it has been closed. A browser that is merely slow to answer doesn't count.
    var isGone: Bool {
        var v: CFTypeRef?
        return kill(pid, 0) != 0 || AXUIElementCopyAttributeValue(self, "AXRole" as CFString, &v) == .invalidUIElement
    }
    var children: [AXUIElement] { attr("AXChildren") as? [AXUIElement] ?? [] }
    var role: String { attr("AXRole") as? String ?? "" }

    var center: CGPoint? { frame.map { CGPoint(x: $0.midX, y: $0.midY) } }

    /// In Cocoa screen coordinates (AX puts the origin at the top left).
    var frame: CGRect? {
        guard let p = attr("AXPosition"), let s = attr("AXSize"),
              CFGetTypeID(p) == AXValueGetTypeID(), CFGetTypeID(s) == AXValueGetTypeID(),
              let screen = NSScreen.screens.first else { return nil }
        var point = CGPoint.zero, size = CGSize.zero
        AXValueGetValue(p as! AXValue, .cgPoint, &point)
        AXValueGetValue(s as! AXValue, .cgSize, &size)
        guard size.width > 0 else { return nil }
        return CGRect(x: point.x, y: screen.frame.height - point.y - size.height, width: size.width, height: size.height)
    }

    /// Breadth-first search of the browser's own controls. Never enters page content.
    func find(where test: (AXUIElement, String) -> Bool) -> AXUIElement? {
        var queue = [self], i = 0
        while i < queue.count, i < 400 {
            let e = queue[i], role = e.role
            if test(e, role) { return e }
            if role != "AXWebArea" { queue += e.children }
            i += 1
        }
        return nil
    }
}

/// The frontmost app, if it is a browser or a blocked app.
struct FrontApp {
    let pid: pid_t
    let bundleID: String
    let ax: AXUIElement

    static let firefox = "org.mozilla.firefox", safari = "com.apple.Safari"
    /// Chrome, and those built on it that describe their tabs the same way.
    static let chromes = ["com.google.Chrome", "com.brave.Browser", "com.microsoft.edgemac"]
    var isSafari: Bool { bundleID == Self.safari }
    var isBrowser: Bool { bundleID == Self.firefox || isSafari || Self.chromes.contains(bundleID) }

    init?(_ app: NSRunningApplication?) {
        guard let app, let id = app.bundleIdentifier else { return nil }
        pid = app.processIdentifier
        bundleID = id
        ax = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(ax, 1)
    }

    var window: AXUIElement? { ax.element("AXFocusedWindow") ?? ax.element("AXMainWindow") }

    /// Firefox only describes its tabs and address when asked to.
    func setDetailed(_ on: Bool) {
        guard bundleID == Self.firefox else { return }
        AXUIElementSetAttributeValue(ax, "AXEnhancedUserInterface" as CFString, on ? kCFBooleanTrue : kCFBooleanFalse)
    }

    /// The blocklist entry that the front tab or window falls under.
    func blockedEntry() -> String? {
        guard let window else { return nil }
        if let app = Blocklist.match(app: bundleID, in: Blocklist.apps) { return app }
        guard isBrowser, let url = url(of: window) else { return nil }
        return Blocklist.match(url: url, in: Blocklist.sites)
    }

    private func url(of window: AXUIElement) -> String? {
        if let doc = window.attr("AXDocument") as? String, !doc.isEmpty { return doc }
        // Not from Safari's address box, which also holds whatever is being typed.
        guard bundleID == Self.firefox || isSafari else { return nil }
        let page = window.find { _, role in role == "AXWebArea" }
        return (page?.attr("AXURL") as? URL)?.absoluteString
    }

    /// Blocked as a whole, rather than for a site in it.
    var isBlockedApp: Bool { !isBrowser || Blocklist.match(app: bundleID, in: Blocklist.apps) != nil }

    private func selectedTab(in window: AXUIElement) -> AXUIElement? {
        window.find { e, role in
            role == "AXRadioButton" && e.attr("AXSubrole") as? String == "AXTabButton" && (e.attr("AXValue") as? Int) == 1
        }
    }

    /// What ignoring applies to: the selected tab, or all of a blocked app until it quits.
    /// Nil if the tab can't be found, as when the browser hides its tabs.
    /// Safari has no tab to give when it is the only one in its window, so there the window stands in for it.
    func ignorable() -> AXUIElement? {
        isBlockedApp ? ax : window.flatMap { selectedTab(in: $0) ?? (isSafari ? $0 : nil) }
    }

    /// Keeps track of an ignored Safari tab as its window goes from one tab to several and back.
    /// Nil once the tab has been closed.
    func following(_ tab: AXUIElement, ignoring entry: String) -> AXUIElement? {
        guard isSafari, !isBlockedApp, let window else { return tab.isGone ? nil : tab }
        let first = window.find { e, role in role == "AXRadioButton" && e.attr("AXSubrole") as? String == "AXTabButton" }
        if CFEqual(tab, window) { return first ?? tab } // new tabs open after it
        guard tab.isGone else { return tab }
        // Down to one tab. If it shows the ignored site, it is the ignored one: the pets close any other.
        guard first == nil, let url = url(of: window), let match = Blocklist.match(url: url, in: Blocklist.sites) else { return nil }
        return Blocklist.family(match) == entry ? window : nil
    }

    /// Something that closes a tab or window when pressed, and where its x is.
    struct Closer {
        let element: AXUIElement, action: String, center: CGPoint?
        init(_ element: AXUIElement, action: String = kAXPressAction, center: CGPoint? = nil) {
            self.element = element
            self.action = action
            self.center = center ?? element.center
        }
        func press() -> Bool { !action.isEmpty && AXUIElementPerformAction(element, action as CFString) == .success }
    }

    /// The x to press: the selected tab's in a browser, otherwise the window's red button.
    func closeButton() -> Closer? {
        guard let window else { return nil }
        guard !isBlockedApp else { return window.element("AXCloseButton").map { Closer($0) } }
        let tab = selectedTab(in: window)
        if isSafari {
            // Its x only shows under the mouse, at the left end of the tab, but the tab can close itself.
            // The name of that is translated; where it isn't found, pressing fails and Command-W is used.
            guard let tab else { return nil }
            var names: CFArray?
            AXUIElementCopyActionNames(tab, &names)
            let close = (names as? [String])?.first { $0.hasPrefix("Name:close tab") }
            return Closer(tab, action: close ?? "", center: tab.frame.map { CGPoint(x: $0.minX + 16, y: $0.midY) })
        }
        // A tab can also hold a mute button; the x is the rightmost one.
        return tab?.children.filter { $0.role == "AXButton" }.max { ($0.center?.x ?? 0) < ($1.center?.x ?? 0) }.map { Closer($0) }
    }

    /// Fallback when there is no x to press (pinned tabs, for example).
    func sendCommandW() {
        // Where W is depends on the keyboard layout.
        let w = (0..<50).first { key in
            CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: true).flatMap(NSEvent.init)?.characters(byApplyingModifiers: [])?.lowercased() == "w"
        } ?? 13
        for down in [true, false] {
            let e = CGEvent(keyboardEventSource: nil, virtualKey: w, keyDown: down)
            e?.flags = .maskCommand
            e?.postToPid(pid)
        }
    }
}
