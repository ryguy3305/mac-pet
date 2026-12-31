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
    var children: [AXUIElement] { attr("AXChildren") as? [AXUIElement] ?? [] }
    var role: String { attr("AXRole") as? String ?? "" }

    /// Center in Cocoa screen coordinates (AX puts the origin at the top left).
    var center: CGPoint? {
        guard let p = attr("AXPosition"), let s = attr("AXSize"),
              CFGetTypeID(p) == AXValueGetTypeID(), CFGetTypeID(s) == AXValueGetTypeID(),
              let screen = NSScreen.screens.first else { return nil }
        var point = CGPoint.zero, size = CGSize.zero
        AXValueGetValue(p as! AXValue, .cgPoint, &point)
        AXValueGetValue(s as! AXValue, .cgSize, &size)
        guard size.width > 0 else { return nil }
        return CGPoint(x: point.x + size.width / 2, y: screen.frame.height - point.y - size.height / 2)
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

    static let firefox = "org.mozilla.firefox", chrome = "com.google.Chrome"
    var isBrowser: Bool { bundleID == Self.firefox || bundleID == Self.chrome }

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
        guard bundleID == Self.firefox else { return nil }
        let page = window.find { _, role in role == "AXWebArea" }
        return (page?.attr("AXURL") as? URL)?.absoluteString
    }

    /// The x to press: the selected tab's in a browser, otherwise the window's red button.
    func closeButton() -> AXUIElement? {
        guard let window else { return nil }
        guard isBrowser, Blocklist.match(app: bundleID, in: Blocklist.apps) == nil else { return window.element("AXCloseButton") }
        let tab = window.find { e, role in
            role == "AXRadioButton" && e.attr("AXSubrole") as? String == "AXTabButton" && (e.attr("AXValue") as? Int) == 1
        }
        // A tab can also hold a mute button; the x is the rightmost one.
        return tab?.children.filter { $0.role == "AXButton" }.max { ($0.center?.x ?? 0) < ($1.center?.x ?? 0) }
    }

    /// Fallback when there is no x to press (pinned tabs, for example).
    func sendCommandW() {
        for down in [true, false] {
            let e = CGEvent(keyboardEventSource: nil, virtualKey: 13, keyDown: down)
            e?.flags = .maskCommand
            e?.postToPid(pid)
        }
    }
}
