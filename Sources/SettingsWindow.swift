import AppKit
import UniformTypeIdentifiers

/// Add/remove list. Runs in a process of its own that ends when the window closes.
final class SettingsWindow: NSObject, NSTableViewDataSource, NSTableViewDelegate, NSWindowDelegate {
    static let flag = "--edit-blocklist"
    private let window: NSWindow
    private let table = NSTableView()
    private let field = NSTextField()
    private let onClose: () -> Void

    init(onClose: @escaping () -> Void) {
        self.onClose = onClose
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 380, height: 400),
                          styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: true)
        super.init()
        window.title = "Blocked Sites and Apps"
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.contentMinSize = NSSize(width: 340, height: 240)

        let column = NSTableColumn(identifier: .init("name"))
        column.isEditable = false
        table.addTableColumn(column)
        table.headerView = nil
        table.allowsMultipleSelection = true
        table.usesAlternatingRowBackgroundColors = true
        table.dataSource = self
        table.delegate = self
        let scroll = NSScrollView()
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder

        field.placeholderString = "Website, like example.com"
        field.target = self
        field.action = #selector(addSite)
        field.cell?.sendsActionOnEndEditing = false
        let top = NSStackView(views: [field, NSButton(title: "Add Site", target: self, action: #selector(addSite))])
        let bottom = NSStackView(views: [
            NSButton(title: "Add App…", target: self, action: #selector(addApp)),
            NSButton(title: "Remove Selected", target: self, action: #selector(remove)),
        ])
        let stack = NSStackView(views: [top, scroll, bottom])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.edgeInsets = NSEdgeInsets(top: 16, left: 16, bottom: 16, right: 16)
        window.contentView = stack
        for v in [top, scroll] { v.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -32).isActive = true }
        window.center()
    }

    static func runAsApp() -> Never {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.mainMenu = editMenu()
        let settings = SettingsWindow { exit(0) }
        settings.show()
        withExtendedLifetime(settings) { app.run() }
        exit(0)
    }

    /// Never visible, but copy, paste and Cmd-W in the settings window need it.
    static func editMenu() -> NSMenu {
        let edit = NSMenu()
        for (title, action, key) in [("Cut", "cut:", "x"), ("Copy", "copy:", "c"), ("Paste", "paste:", "v"),
                                     ("Select All", "selectAll:", "a"), ("Close", "performClose:", "w")] {
            edit.addItem(withTitle: title, action: Selector(action), keyEquivalent: key)
        }
        let main = NSMenu()
        main.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = edit
        return main
    }

    func show() {
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) { onClose() }

    @objc private func addSite() {
        let typed = field.stringValue.trimmingCharacters(in: .whitespaces)
        guard let site = Blocklist.normalize(typed) ?? Blocklist.normalize(typed + ".com") else { return NSSound.beep() }
        if !Blocklist.sites.contains(site) { Blocklist.sites.append(site) }
        field.stringValue = ""
        table.reloadData()
    }

    @objc private func addApp() {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.application]
        panel.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK, let url = panel.url, let id = Bundle(url: url)?.bundleIdentifier,
                  id != Bundle.main.bundleIdentifier else { return }
            if !Blocklist.apps.contains(id) { Blocklist.apps.append(id) }
            self?.table.reloadData()
        }
    }

    @objc private func remove() {
        let rows = table.selectedRowIndexes, siteCount = Blocklist.sites.count
        Blocklist.sites = Blocklist.sites.enumerated().filter { !rows.contains($0.offset) }.map(\.element)
        Blocklist.apps = Blocklist.apps.enumerated().filter { !rows.contains($0.offset + siteCount) }.map(\.element)
        table.reloadData()
    }

    func numberOfRows(in tableView: NSTableView) -> Int { Blocklist.sites.count + Blocklist.apps.count }

    func tableView(_ tableView: NSTableView, objectValueFor column: NSTableColumn?, row: Int) -> Any? {
        let sites = Blocklist.sites
        if row < sites.count { return sites[row] }
        guard row - sites.count < Blocklist.apps.count else { return nil }
        let id = Blocklist.apps[row - sites.count]
        let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)
        return (url?.deletingPathExtension().lastPathComponent ?? id) + " (app)"
    }
}
