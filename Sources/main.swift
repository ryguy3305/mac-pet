import AppKit
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    /// Warning when an allowance runs out, so he never surprises you mid-scroll.
    private static let lapsedWarning = 15.0

    private let item = NSStatusBar.system.statusItem(withLength: 26)
    private lazy var watcher = Watcher { [weak self] in self?.evaluate() }
    /// The blocklist or adoption window, while one is open.
    private var helper: Process?
    private lazy var missionControl = MissionControl { [weak self] open in
        self?.perches.forEach { $0.setWeightless(open) }
        if !open { self?.evaluate() }
    }
    private var pets: [Pet] = []
    /// The pets on screen, in order of adoption.
    private var perches: [Perch] = []
    private var hop: Hop?
    /// Whose trip that is, if they left from the screen.
    private var hopper: Perch?
    private var warning: (entry: String, timer: Timer)?
    /// Ignored sites and apps, and until when (`distantFuture` is forever). Saved, so a restart doesn't make him forget.
    private var allowed: [String: Date] {
        get { UserDefaults.standard.dictionary(forKey: "allowed") as? [String: Date] ?? [:] }
        set { UserDefaults.standard.set(newValue.isEmpty ? nil : newValue, forKey: "allowed") }
    }
    private var breakUntil: Date?
    private var wakeUp: Timer?
    private var lastHome: CGPoint?

    private var focus: Bool {
        get { UserDefaults.standard.object(forKey: "focus") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "focus") }
    }
    private var onBreak: Bool { breakUntil.map { $0 > Date() } ?? false }

    func applicationDidFinishLaunching(_ note: Notification) {
        item.button?.target = self
        item.button?.action = #selector(clicked)
        item.button?.sendAction(on: [.leftMouseDown, .rightMouseDown])
        item.button?.setAccessibilityLabel("Mac Pet")
        // Sent when Accessibility permissions change, so there is no need to poll for approval.
        DistributedNotificationCenter.default().addObserver(
            forName: .init("com.apple.accessibility.api"), object: nil, queue: .main
        ) { [weak self] _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self?.watcher.stop(); self?.refresh() }
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.refresh() }
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.perches.forEach { $0.place() } }
        Pet.migrate()
        updatePets()
        refresh()
        // First things first: someone to do the job, then permission to do it.
        pets.isEmpty ? adopt() : askForPermission()
    }

    func applicationWillTerminate(_ note: Notification) {
        watcher.stop()
        helper?.terminate()
    }

    // MARK: Guard duty

    /// Starts or stops watching to match the current mode.
    private func refresh() {
        if !onBreak { breakUntil = nil }
        missionControl.watch()
        if focus, !onBreak, !pets.isEmpty, AXIsProcessTrusted() {
            watcher.start()
            evaluate()
        } else {
            watcher.stop()
            cancelWarning()
        }
        scheduleWakeUp()
        updateIcon()
    }

    /// The front window or tab may have changed.
    private func evaluate() {
        guard hop == nil, !missionControl.isOpen else { return }
        guard let entry = blockedNow() else { return cancelWarning() }
        if warning?.entry == entry { return }
        cancelWarning()
        // Still listed but no longer allowed: his time has only just run out.
        let lapsed = allowed[Blocklist.family(entry)] != nil
        let grace = max(Double(Option.warning.value), lapsed ? Self.lapsedWarning : 0)
        let timer = Timer.scheduledTimer(withTimeInterval: grace, repeats: false) { [weak self] _ in self?.pounce() }
        warning = (entry, timer)
        updateIcon()
        if lapsed { perches.first?.say("time's up! click me for more", for: grace) }
    }

    private func blockedNow() -> String? {
        guard focus, !onBreak, let entry = watcher.front?.blockedEntry() else { return nil }
        if let until = allowed[Blocklist.family(entry)], until > Date() { return nil }
        return entry
    }

    private func cancelWarning() {
        guard warning != nil else { return }
        warning?.timer.invalidate()
        warning = nil
        updateIcon()
    }

    private func pounce() {
        guard let entry = warning?.entry else { return }
        warning = nil
        // Not while everyone is floating; closing Mission Control starts the warning over.
        if missionControl.isOpen { return updateIcon() }
        guard blockedNow() == entry, let app = watcher.front else {
            updateIcon()
            return evaluate()
        }
        let target = app.closeButton()?.center ?? app.window?.element("AXCloseButton")?.center
            ?? app.window?.center ?? NSEvent.mouseLocation
        // Whoever is closest goes. If nobody is on screen, the first pet drops in from the menu bar.
        func distance(_ p: Perch) -> CGFloat { hypot(p.center.x - target.x, p.center.y - target.y) }
        hopper = perches.min { distance($0) < distance($1) }
        guard let look = hopper?.pet.look ?? pets.first?.look else { return updateIcon() }
        let hop = Hop(look: look, size: petSize, from: hopper?.center ?? homePoint(near: target), to: target, perched: hopper != nil)
        self.hop = hop
        updateIcon()
        hop.run(press: { [weak self] in
            // Look again: never close something that isn't blocked.
            guard let self, self.blockedNow() == entry, let now = self.watcher.front, now.pid == app.pid else { return }
            if let x = now.closeButton(), AXUIElementPerformAction(x, kAXPressAction as CFString) == .success { return }
            now.sendCommandW()
        }, done: { [weak self] in
            self?.hop = nil
            self?.hopper = nil
            self?.updateIcon()
            self?.evaluate()
        })
    }

    /// Where the menu bar icon is, for a pet to hop from. macOS parks the icon off-screen while placing it or hiding the menu bar;
    /// then use his last visible spot, or drop in from the top of the screen above the target.
    private func homePoint(near target: CGPoint) -> CGPoint {
        if let f = item.button?.window?.frame {
            let p = CGPoint(x: f.midX, y: f.midY)
            if NSScreen.screens.contains(where: { $0.frame.contains(p) }) { lastHome = p }
        }
        if let lastHome, NSScreen.screens.contains(where: { $0.frame.contains(lastHome) }) { return lastHome }
        let screen = NSScreen.screens.first { $0.frame.contains(target) } ?? NSScreen.screens.first
        return CGPoint(x: target.x + 150, y: (screen?.frame.maxY ?? target.y) - 12)
    }

    /// One timer for whichever comes first: the break or an allowance ending.
    private func scheduleWakeUp() {
        wakeUp?.invalidate()
        wakeUp = nil
        let current = allowed.filter { $0.value > Date() }
        if current.count != allowed.count { allowed = current }
        guard let next = (current.values.filter { $0 != .distantFuture } + [breakUntil].compactMap { $0 }).min() else { return }
        let t = Timer(fire: next.addingTimeInterval(0.5), interval: 0, repeats: false) { [weak self] _ in self?.refresh() }
        t.tolerance = 2
        RunLoop.main.add(t, forMode: .common)
        wakeUp = t
    }

    // MARK: Menu bar

    private func updateIcon() {
        guard let button = item.button else { return }
        let mood: PetArt.Mood = warning != nil ? .alert : watcher.isRunning ? .sit : .sleep
        if hop != nil, hopper == nil { button.image = nil } // out on a trip
        else if let first = pets.first { button.image = PetArt.icon(mood, size: 20, species: first.look.species) }
        else { button.image = PetArt.paw(size: 18) }
        button.highlight(warning != nil)
        for perch in perches { perch === hopper ? perch.hide() : perch.show(mood) }
        button.toolTip = warning.map { "Click to ignore \($0.entry)" }
    }

    /// Clicking him mid-warning allows the site; returns false if there was no warning.
    private func allowIfWarning(_ clicked: Perch? = nil) -> Bool {
        guard let entry = warning?.entry else { return false }
        let until = switch Option.allowance.value {
        case 0: Date.distantFuture
        case 1440: Calendar.current.nextDate(after: Date(), matching: DateComponents(hour: 0), matchingPolicy: .nextTime)!
        case let minutes: Date().addingTimeInterval(Double(minutes) * 60)
        }
        allowed[Blocklist.family(entry)] = until
        cancelWarning()
        scheduleWakeUp()
        (clicked ?? perches.first)?.say(until == .distantFuture ? "ok, I'll ignore it" : "ok, until \(Self.clock(until))", for: 2.5)
        return true
    }

    @objc private func clicked() {
        if allowIfWarning() { return }
        item.menu = makeMenu()
        item.menu?.delegate = self
        item.button?.performClick(nil)
    }

    // MARK: Pets

    private var petSize: CGFloat { CGFloat(Option.size.value) }

    /// Matches who is on screen to the saved pets, leaving anyone unchanged alone.
    private func updatePets() {
        pets = Pet.saved ?? []
        let old = perches
        perches = []
        for pet in pets where pet.hangsOut {
            if let same = old.first(where: { $0.pet == pet && $0.size == petSize }) { perches.append(same); continue }
            let spot = old.first { $0.pet.id == pet.id }?.center ?? pet.spot ?? freeSpot()
            var perch: Perch!
            perch = Perch(pet, size: petSize, at: spot, onRest: { pet.spot = $0 }, onClick: { [weak self, unowned perch] view in
                guard let self, !self.allowIfWarning(perch) else { return }
                self.makeMenu().popUp(positioning: nil, at: NSPoint(x: 0, y: view.bounds.maxY), in: view)
                Memory.trimSoon()
            })
            if pet.spot == nil { pet.spot = perch.center }
            perches.append(perch)
        }
        for gone in old where !perches.contains(where: { $0 === gone }) { gone.hide() }
        updateIcon()
    }

    /// Along the bottom from the right corner, beside anyone already there.
    private func freeSpot() -> CGPoint {
        let area = NSScreen.screens.first?.visibleFrame ?? .zero, taken = pets.compactMap(\.spot)
        for i in 0..<20 {
            let p = CGPoint(x: area.maxX - petSize * (1 + 1.15 * CGFloat(i)), y: area.minY + petSize * 0.455)
            if p.x > area.minX, !taken.contains(where: { hypot($0.x - p.x, $0.y - p.y) < petSize }) { return p }
        }
        return CGPoint(x: area.midX, y: area.minY)
    }

    private func pet(_ sender: NSMenuItem) -> Pet? { pets.first { $0.id == sender.representedObject as? String } }

    @objc private func toggleHangOut(_ sender: NSMenuItem) {
        guard let pet = pet(sender) else { return }
        pet.hangsOut.toggle()
        updatePets()
    }

    @objc private func release(_ sender: NSMenuItem) {
        pet(sender)?.release()
        updatePets()
        refresh()
    }

    @objc private func edit(_ sender: NSMenuItem) {
        guard let pet = pet(sender) else { return }
        openHelper([AdoptWindow.editFlag, pet.id])
    }

    @objc private func adopt() { openHelper([AdoptWindow.adoptFlag]) }

    private func askForPermission() {
        AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }

    private func petMenu(_ pet: Pet) -> NSMenu {
        let menu = NSMenu()
        func add(_ title: String, _ action: Selector, to menu: NSMenu, on: Bool = false) {
            let i = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
            i.target = self
            i.representedObject = pet.id
            i.state = on ? .on : .off
        }
        add("Hang Out on Screen", #selector(toggleHangOut), to: menu, on: pet.hangsOut)
        add("Change Look or Name…", #selector(edit), to: menu)
        menu.addItem(.separator())
        let goodbye = NSMenu()
        add("Yes, Say Goodbye to \(pet.name)", #selector(release), to: goodbye)
        menu.addItem(withTitle: "Say Goodbye", action: nil, keyEquivalent: "").submenu = goodbye
        return menu
    }

    private static func clock(_ date: Date) -> String { date.formatted(date: .omitted, time: .shortened) }

    @objc private func stopIgnoring(_ sender: NSMenuItem) {
        guard let entry = sender.representedObject as? String else { return }
        allowed[entry] = nil
        refresh()
    }

    private func makeMenu() -> NSMenu {
        let menu = NSMenu()
        for (entry, until) in allowed.sorted(by: { $0.key < $1.key }) where until > Date() {
            let name = entry.hasPrefix("com.") ? NSWorkspace.shared.urlForApplication(withBundleIdentifier: entry)?
                .deletingPathExtension().lastPathComponent ?? entry : entry
            let i = menu.addItem(withTitle: "Ignoring \(name)" + (until == .distantFuture ? "" : " Until \(Self.clock(until))"), action: #selector(stopIgnoring), keyEquivalent: "")
            i.target = self
            i.representedObject = entry
            i.state = .on
            i.toolTip = "Click to stop ignoring it"
        }
        if menu.numberOfItems > 0 { menu.addItem(.separator()) }
        func add(_ title: String, _ action: Selector, key: String = "", on: Bool = false) {
            let i = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
            i.target = self
            i.state = on ? .on : .off
        }
        if !AXIsProcessTrusted() {
            add("Grant Accessibility Access…", #selector(openPermissions))
            menu.addItem(.separator())
        }
        add("Focus Mode", #selector(toggleFocus), on: focus)
        if focus { add(onBreak ? "End Break" : "Take a \(Option.breakLength.value)-Minute Break", #selector(toggleBreak)) }
        menu.addItem(.separator())
        for pet in pets {
            let i = menu.addItem(withTitle: pet.name, action: nil, keyEquivalent: "")
            i.image = PetArt.icon(.sit, size: 16, species: pet.look.species)
            i.submenu = petMenu(pet)
        }
        if pets.count < Pet.most { add("Adopt a Pet…", #selector(adopt)) }
        menu.addItem(.separator())
        menu.addItem(withTitle: "Customize", action: nil, keyEquivalent: "").submenu = customizeMenu()
        add("Edit Blocklist…", #selector(openSettings), key: ",")
        add("Launch at Login", #selector(toggleLogin), on: SMAppService.mainApp.status == .enabled)
        menu.addItem(.separator())
        add("Quit Mac Pet", #selector(quit), key: "q")
        return menu
    }

    func menuDidClose(_ menu: NSMenu) {
        // Detach so the next click reaches clicked() again.
        DispatchQueue.main.async { self.item.menu = nil }
        Memory.trimSoon()
    }

    private func customizeMenu() -> NSMenu {
        let menu = NSMenu()
        for (index, option) in Option.all.enumerated() {
            let choices = NSMenu()
            for choice in option.choices {
                let i = choices.addItem(withTitle: choice.name, action: #selector(choose), keyEquivalent: "")
                i.target = self
                i.tag = choice.value
                i.representedObject = index
                i.state = choice.value == option.value ? .on : .off
            }
            menu.addItem(withTitle: option.title, action: nil, keyEquivalent: "").submenu = choices
        }
        return menu
    }

    @objc private func choose(_ sender: NSMenuItem) {
        guard let index = sender.representedObject as? Int else { return }
        UserDefaults.standard.set(sender.tag, forKey: Option.all[index].key)
        updatePets()
    }

    @objc private func toggleFocus() { focus.toggle(); breakUntil = nil; refresh() }
    @objc private func toggleBreak() {
        breakUntil = onBreak ? nil : Date().addingTimeInterval(Double(Option.breakLength.value) * 60)
        refresh()
    }
    @objc private func openSettings() { openHelper([SettingsWindow.flag]) }

    /// Windows run in a process of their own. AppKit keeps about 11 MB for good once one like that has
    /// been shown, so letting the process end is the only way to get it back.
    private func openHelper(_ arguments: [String]) {
        if let helper, helper.isRunning {
            NSRunningApplication(processIdentifier: helper.processIdentifier)?.activate()
            return
        }
        let process = Process()
        process.executableURL = Bundle.main.executableURL
        process.arguments = arguments
        process.terminationHandler = { [weak self] _ in
            DispatchQueue.main.async { self?.helperClosed() }
        }
        do {
            try process.run()
            helper = process
        } catch { NSAlert(error: error).runModal() }
    }

    /// Picks up whatever the window changed: the blocklist or the pets.
    private func helperClosed() {
        helper = nil
        let known = Set(pets.map(\.id))
        updatePets()
        watcher.stop() // re-attach with the edited list
        refresh()
        guard let new = pets.first(where: { !known.contains($0.id) }) else { return }
        if known.isEmpty { askForPermission() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            self?.perches.first { $0.pet.id == new.id }?.say("hi, I'm \(new.name)!", for: 3)
        }
    }
    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
        } catch { NSAlert(error: error).runModal() }
    }
    @objc private func openPermissions() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }
    @objc private func quit() { NSApp.terminate(nil) }
}

switch CommandLine.arguments.dropFirst().first {
case SettingsWindow.flag: SettingsWindow.runAsApp()
case AdoptWindow.adoptFlag: AdoptWindow.runAsApp(editing: nil)
case AdoptWindow.editFlag: AdoptWindow.runAsApp(editing: CommandLine.arguments.last)
default: break
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
