import AppKit
import Carbon.HIToolbox

/// The key that calls off a closing.
struct Shortcut {
    var code: UInt32, modifiers: UInt32, name: String

    static let standard = Shortcut(code: UInt32(kVK_Escape), modifiers: UInt32(controlKey), name: "⌃Esc")

    static var saved: Shortcut {
        get {
            guard let d = UserDefaults.standard.dictionary(forKey: "cancelKey"), let code = d["code"] as? Int,
                  let modifiers = d["modifiers"] as? Int, let name = d["name"] as? String else { return standard }
            return Shortcut(code: UInt32(code), modifiers: UInt32(modifiers), name: name)
        }
        set {
            UserDefaults.standard.set(["code": Int(newValue.code), "modifiers": Int(newValue.modifiers), "name": newValue.name], forKey: "cancelKey")
        }
    }

    init(code: UInt32, modifiers: UInt32, name: String) {
        self.code = code
        self.modifiers = modifiers
        self.name = name
    }

    /// Nil for a key that is part of ordinary typing.
    init?(_ event: NSEvent) {
        let special = [kVK_Escape: "Esc", kVK_Space: "Space", kVK_Return: "Return", kVK_Tab: "Tab", kVK_Delete: "Delete",
                       kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓"]
        let function = [kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10, kVK_F11, kVK_F12,
                        kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20].firstIndex(of: Int(event.keyCode))
        let key = special[Int(event.keyCode)] ?? function.map { "F\($0 + 1)" }
            ?? (event.characters(byApplyingModifiers: []) ?? "").uppercased()
        let flags = event.modifierFlags
        guard !key.isEmpty, function != nil || Int(event.keyCode) == kVK_Escape
                || !flags.isDisjoint(with: [.command, .option, .control]) else { return nil }
        var modifiers = 0, name = ""
        for (flag, carbon, symbol) in [(NSEvent.ModifierFlags.control, controlKey, "⌃"), (.option, optionKey, "⌥"),
                                       (.shift, shiftKey, "⇧"), (.command, cmdKey, "⌘")] where flags.contains(flag) {
            modifiers |= carbon
            name += symbol
        }
        self.init(code: UInt32(event.keyCode), modifiers: UInt32(modifiers), name: name + key)
    }
}

/// Listens for a shortcut in every app, for as long as this exists. Needs no permission, and sees no other keys.
final class Hotkey {
    private let onPress: () -> Void
    private var key: EventHotKeyRef?
    private var handler: EventHandlerRef?

    /// Nil if the shortcut cannot be had.
    init?(_ shortcut: Shortcut, onPress: @escaping () -> Void) {
        self.onPress = onPress
        var pressed = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, me in
            let action = Unmanaged<Hotkey>.fromOpaque(me!).takeUnretainedValue().onPress
            DispatchQueue.main.async(execute: action) // afterwards, since it takes this listener away
            return noErr
        }, 1, &pressed, Unmanaged.passUnretained(self).toOpaque(), &handler)
        guard RegisterEventHotKey(shortcut.code, shortcut.modifiers, EventHotKeyID(signature: 0x5045_5421, id: 1),
                                  GetApplicationEventTarget(), 0, &key) == noErr else { return nil }
    }

    deinit {
        if let key { UnregisterEventHotKey(key) }
        if let handler { RemoveEventHandler(handler) }
    }
}

/// Asks for a new shortcut. Runs in a process of its own, like the other windows.
final class ShortcutWindow: NSObject, NSWindowDelegate {
    static let flag = "--edit-shortcut"
    private let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 430, height: 170),
                                  styleMask: [.titled, .closable], backing: .buffered, defer: true)
    private let current = NSTextField(labelWithString: Shortcut.saved.name)
    private let hint = NSTextField(labelWithString: "Press the keys you want to use.")

    override init() {
        super.init()
        window.title = "Shortcut to Ignore"
        window.isReleasedWhenClosed = false
        window.delegate = self
        current.font = .systemFont(ofSize: 34, weight: .semibold)
        hint.textColor = .secondaryLabelColor
        let done = NSButton(title: "Done", target: window, action: #selector(NSWindow.performClose))
        done.keyEquivalent = "\r"
        let buttons = NSStackView(views: [NSButton(title: "Use \(Shortcut.standard.name)", target: self, action: #selector(reset)), done])
        let stack = NSStackView(views: [current, hint, buttons])
        stack.orientation = .vertical
        stack.spacing = 16
        stack.edgeInsets = NSEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)
        window.contentView = stack
        window.setContentSize(NSSize(width: 430, height: 170))
        window.center()
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] in self?.pressed($0) }
    }

    static func runAsApp() -> Never {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let me = ShortcutWindow()
        app.activate(ignoringOtherApps: true)
        me.window.makeKeyAndOrderFront(nil)
        withExtendedLifetime(me) { app.run() }
        exit(0)
    }

    private func pressed(_ event: NSEvent) -> NSEvent? {
        guard let new = Shortcut(event) else {
            if event.keyCode == kVK_Return { return event } // Done
            hint.stringValue = "Add ⌃, ⌥ or ⌘ to that, so it isn't used up by typing."
            return nil
        }
        choose(new)
        return nil
    }

    private func choose(_ new: Shortcut) {
        Shortcut.saved = new
        current.stringValue = new.name
        hint.stringValue = "Saved. It only works while a pet is about to close something."
    }

    @objc private func reset() { choose(.standard) }
    func windowWillClose(_ notification: Notification) { exit(0) }
}
