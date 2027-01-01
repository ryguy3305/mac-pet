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
        let perches = self?.perches.shuffled() ?? []
        for (i, perch) in perches.enumerated() { perch.setWeightless(open, lane: CGFloat(i) / CGFloat(perches.count)) }
        // Nobody pounces while floating; closing it starts the warning over.
        open ? self?.cancelWarning() : self?.evaluate()
    }
    private var pets: [Pet] = []
    /// The pets on screen, in order of adoption.
    private var perches: [Perch] = []
    private var hop: Hop?
    /// Whose trip that is, if they left from the screen.
    private var hopper: Perch?
    private var warning: (entry: String, tab: AXUIElement?, timer: Timer)?
    /// Shown on the page for as long as the warning lasts.
    private var notice: Notice?
    private var cancelKey: Hotkey?
    /// What he says once he is back, if he was called off.
    private var farewell: String?
    /// A site ignored in one tab, or a whole app, and until when. `distantFuture` is for as long as it is open.
    private struct Allowance {
        let entry: String
        var tab: AXUIElement
        let until: Date
        var isCurrent: Bool { until > Date() }
    }
    private var allowed: [Allowance] = []
    private var breakUntil: Date?
    private var wakeUp: Timer?
    private var lastHome: CGPoint?
    private var lastLesson = Date()
    /// Whether the pet on its way home has just closed something.
    private var hasStruck = false
    /// Whether a pet is asking for the permission it needs.
    private var isAsking = false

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
        ) { [weak self] _ in
            self?.perches.forEach { $0.plea = nil; $0.place() }
            self?.updateIcon()
        }
        Pet.migrate()
        UserDefaults.standard.removeObject(forKey: "allowed") // from when whole sites were ignored
        updatePets()
        refresh()
        // First things first: someone to do the job, then permission to do it.
        pets.isEmpty ? adopt() : askForPermission()
    }

    /// Opened again while running: a way in for when the menu bar has no room to show the icon.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        DispatchQueue.main.async { self.makeMenu().popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil) }
        return false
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
        guard !missionControl.isOpen else { return }
        forgetClosedTabs()
        let entry = blockedNow()
        // Another tab with the same site gets a countdown of its own.
        func sameTab(_ a: AXUIElement?, _ b: AXUIElement?) -> Bool { a.flatMap { a in b.map { CFEqual(a, $0) } } ?? true }
        if let warning, warning.entry == entry, sameTab(warning.tab, watcher.front?.ignorable()) {
            if let x = watcher.front?.closeButton()?.center { hop?.follow(x) }
            return
        }
        cancelWarning()
        // If someone is still on their way home, this runs again once they are back.
        guard hop == nil, let entry, let app = watcher.front else { return }
        // Still listed but no longer allowed: his time has only just run out.
        let lapsed = allowance(for: entry, in: app) != nil
        let grace = max(Double(Option.warning.value), lapsed ? Self.lapsedWarning : 0)

        // Whoever is closest goes. If nobody is on screen, the first pet drops in from the menu bar.
        let x = target(in: app)
        hopper = nearest(to: x)
        guard let pet = hopper?.pet ?? pets.first else { return }
        let timer = Timer.scheduledTimer(withTimeInterval: grace, repeats: false) { [weak self] _ in self?.pounce() }
        warning = (entry, app.ignorable(), timer)
        hop = Hop(look: pet.look, size: petSize, from: hopper?.center ?? homePoint(near: x), to: x, perched: hopper != nil) { [weak self] in
            guard let self else { return }
            let back = self.hopper
            self.hop = nil
            self.hopper = nil
            self.updateIcon()
            let struck = self.hasStruck
            self.hasStruck = false
            if let farewell = self.farewell { back?.say(farewell, for: 2.5) }
            self.farewell = nil
            self.evaluate()
            // A word in place of what was closed.
            if struck, self.hop == nil, let back, Option.lessons.value > 0 { self.teach(back) }
        }
        let shortcut = Shortcut.saved
        cancelKey = Hotkey(shortcut) { [weak self] in _ = self?.allowIfWarning() }
        notice = Notice("\(pet.name) is closing \(Self.title(of: entry))",
                        detail: (lapsed ? "Time's up. " : "") + "Click here" + (cancelKey == nil ? "" : " or press \(shortcut.name)") + " to ignore \(Blocklist.apps.contains(entry) ? "it" : "this tab")",
                        look: pet.look, over: app.window?.frame ?? NSScreen.main?.visibleFrame ?? .zero,
                        seconds: Int(grace)) { [weak self] in _ = self?.allowIfWarning() }
        updateIcon()
    }

    /// What to press, or as near to it as can be found.
    private func target(in app: FrontApp) -> CGPoint {
        app.closeButton()?.center ?? app.window?.element("AXCloseButton")?.center ?? app.window?.center ?? NSEvent.mouseLocation
    }

    private func nearest(to target: CGPoint) -> Perch? {
        func distance(_ p: Perch) -> CGFloat { hypot(p.center.x - target.x, p.center.y - target.y) }
        return perches.min { distance($0) < distance($1) }
    }

    /// A site as it is, an app by its name.
    private static func title(of entry: String) -> String {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: entry)?.deletingPathExtension().lastPathComponent ?? entry
    }

    private func blockedNow() -> String? {
        guard focus, !onBreak, let entry = watcher.front?.blockedEntry() else { return nil }
        if let front = watcher.front, allowance(for: entry, in: front)?.isCurrent == true { return nil }
        return entry
    }

    /// Drops what was ignored in tabs that are gone, but not on the word of a browser that is out of sight:
    /// Safari's tabs also vanish when only one is left.
    private func forgetClosedTabs() {
        allowed = allowed.compactMap { a in
            var a = a
            if let front = watcher.front, front.pid == a.tab.pid {
                guard let tab = front.following(a.tab, ignoring: a.entry) else { return nil }
                a.tab = tab
            } else if a.tab.isGone, kill(a.tab.pid, 0) != 0 || NSRunningApplication(processIdentifier: a.tab.pid)?.bundleIdentifier != FrontApp.safari { return nil }
            return a
        }
    }

    private func allowance(for entry: String, in app: FrontApp) -> Allowance? {
        let same = allowed.filter { $0.entry == Blocklist.family(entry) && $0.tab.pid == app.pid }
        guard !same.isEmpty else { return nil }
        // With the tabs hidden, in full screen for one, this can't be told: give it the benefit of the doubt.
        guard let tab = app.ignorable() else { return same.max { $0.until < $1.until } }
        return same.first { CFEqual($0.tab, tab) }
    }

    /// Calls off whoever is on their way, if anyone is.
    private func cancelWarning() {
        guard warning != nil else { return }
        endWarning()
        hop?.leave()
        updateIcon()
    }

    private func endWarning() {
        warning?.timer.invalidate()
        warning = nil
        notice = nil
        cancelKey = nil
    }

    private func pounce() {
        guard let entry = warning?.entry else { return }
        guard blockedNow() == entry, let app = watcher.front else { return cancelWarning() }
        endWarning()
        updateIcon()
        hop?.strike { [weak self] in
            // Look again: never close something that isn't blocked.
            guard let self, self.blockedNow() == entry, let now = self.watcher.front, now.pid == app.pid else { return }
            self.hasStruck = true
            if now.closeButton()?.press() == true { return }
            // Some apps have nothing to close, games especially. Those are put out of sight.
            if now.isBlockedApp { NSRunningApplication(processIdentifier: now.pid)?.hide() } else { now.sendCommandW() }
        }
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
        forgetClosedTabs()
        allowed.removeAll { !$0.isCurrent }
        guard let next = (allowed.map(\.until).filter { $0 != .distantFuture } + [breakUntil].compactMap { $0 }).min() else { return }
        let t = Timer(fire: next.addingTimeInterval(0.5), interval: 0, repeats: false) { [weak self] _ in self?.refresh() }
        t.tolerance = 2
        RunLoop.main.add(t, forMode: .common)
        wakeUp = t
    }

    // MARK: Chinese

    /// Lessons ride along with the fidgets of whoever is awake, so they need no timer of their own.
    private func teachIfTime(_ perch: Perch) -> Bool {
        let minutes = Option.lessons.value
        guard minutes > 0, hop == nil, Date().timeIntervalSince(lastLesson) >= Double(minutes) * 60,
              !perches.contains(where: \.isTalking),
              // Not to an empty chair.
              CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!) < 60 else { return false }
        return teach(perch)
    }

    /// Shows a new word, or asks for one from before. False if there is nothing to teach yet.
    @discardableResult
    private func teach(_ perch: Perch, eager: Bool = false) -> Bool {
        guard perch.canTalk else { return false }
        lastLesson = Date()
        var progress = Chinese.progress
        switch Chinese.next(in: Chinese.words, progress, eager: eager) {
        case .new(let word):
            Chinese.shown(word, in: &progress)
            Chinese.progress = progress
            perch.openMouth()
            show(word, on: perch, for: 10)
        case .question(let word, let reversed):
            perch.openMouth()
            perch.say(reversed ? "in Chinese?" : "what's this?", title: reversed ? word.meaning : word.hanzi, for: 20) { [weak self, weak perch] in
                if let perch { self?.ask(word, reversed: reversed, perch) }
            }
        case nil: return false
        }
        return true
    }

    /// The word and its meaning. Clicking it reads it out.
    private func show(_ word: Word, _ verdict: String = "", on perch: Perch, for seconds: Double) {
        perch.say("\(verdict)\(word.pinyin) · \(word.meaning)", title: word.hanzi, for: seconds) {
            if Option.voice.value == 1 { Chinese.speak(word) }
        }
    }

    /// Four answers to pick from, in a menu, which is lighter than a window.
    private func ask(_ word: Word, reversed: Bool, _ perch: Perch) {
        let menu = NSMenu()
        menu.autoenablesItems = false
        let choices = Chinese.choices(for: word, in: Chinese.words, Chinese.progress)
        for choice in choices {
            let i = menu.addItem(withTitle: reversed ? "\(choice.hanzi)  \(choice.pinyin)" : choice.meaning, action: #selector(pick), keyEquivalent: "")
            i.target = self
        }
        menu.addItem(.separator())
        menu.addItem(withTitle: "I Don't Know", action: #selector(pick), keyEquivalent: "").target = self
        onPick = { [weak self, weak perch] index in
            let right = choices.indices.contains(index) && choices[index] == word
            var progress = Chinese.progress
            Chinese.answered(word, correctly: right, in: &progress)
            Chinese.progress = progress
            self?.lastLesson = Date()
            if let perch { self?.show(word, right ? "对! " : "", on: perch, for: right ? 5 : 10) }
            if Option.voice.value == 1 { Chinese.speak(word) }
        }
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
        Memory.trimSoon()
    }

    private var onPick: (Int) -> Void = { _ in }
    @objc private func pick(_ sender: NSMenuItem) {
        onPick(sender.menu?.index(of: sender) ?? -1)
        onPick = { _ in }
    }

    @objc private func teachNow(_ sender: NSMenuItem) {
        let asked = perches.first { $0.pet.id == sender.representedObject as? String }
        if let perch = asked ?? perches.filter(\.canTalk).randomElement() { teach(perch, eager: true) }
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
        // Without permission nothing works, and nothing else would say so.
        let trusted = AXIsProcessTrusted(), asked = isAsking
        isAsking = !trusted && focus && !onBreak && !pets.isEmpty
        for perch in perches { perch.plea = isAsking && perch === perches.first ? "I can't close tabs yet, click me!" : nil }
        if asked, trusted { perches.first?.say("thanks, I'm on it!", for: 3) }
        button.title = isAsking ? "!" : ""
        button.imagePosition = isAsking ? .imageLeft : .imageOnly
        button.font = .systemFont(ofSize: 15, weight: .bold)
        item.length = isAsking ? 40 : 26
        button.toolTip = isAsking ? "Mac Pet needs permission to close tabs" : warning.map { "Click to ignore \(Self.title(of: $0.entry))" }
    }

    /// Clicking him mid-warning allows the site; returns false if there was no warning.
    private func allowIfWarning(_ clicked: Perch? = nil) -> Bool {
        guard let entry = warning?.entry else { return false }
        // The tab may have changed a moment ago: only ever ignore the one that was asked about.
        guard blockedNow() == entry, let app = watcher.front, let tab = app.ignorable() ?? app.window else {
            cancelWarning()
            return true
        }
        let until = switch Option.allowance.value {
        case 0: Date.distantFuture
        case 1440: Calendar.current.nextDate(after: Date(), matching: DateComponents(hour: 0), matchingPolicy: .nextTime)!
        case let minutes: Date().addingTimeInterval(Double(minutes) * 60)
        }
        let family = Blocklist.family(entry)
        allowed.removeAll { $0.entry == family && CFEqual($0.tab, tab) }
        allowed.append(Allowance(entry: family, tab: tab, until: until))
        let answer = until == .distantFuture ? "ok, I'll ignore it" : "ok, until \(Self.clock(until))"
        if let clicked { clicked.say(answer, for: 2.5) } else { farewell = answer }
        cancelWarning()
        scheduleWakeUp()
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
            let perch = Perch(pet, size: petSize, at: spot, onRest: { pet.spot = $0 }, onClick: { [weak self] view in
                guard let self else { return }
                let perch = self.perches.first { $0.pet.id == pet.id }
                if self.allowIfWarning(perch) { return }
                if perch?.plea != nil { return self.openPermissions() }
                self.makeMenu(for: pet).popUp(positioning: nil, at: NSPoint(x: 0, y: view.bounds.maxY), in: view)
                Memory.trimSoon()
            })
            perch.onIdle = { [weak self, weak perch] in perch.map { self?.teachIfTime($0) ?? false } ?? false }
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
        allowed.removeAll { $0.entry == entry }
        refresh()
    }

    /// `pet` is whoever was clicked, if anyone was.
    private func makeMenu(for pet: Pet? = nil) -> NSMenu {
        let menu = NSMenu()
        forgetClosedTabs()
        for (entry, tabs) in Dictionary(grouping: allowed.filter(\.isCurrent), by: \.entry).sorted(by: { $0.key < $1.key }) {
            let until = tabs.map(\.until).max()!
            let i = menu.addItem(withTitle: "Ignoring \(Self.title(of: entry))" + (tabs.count > 1 ? " in \(tabs.count) Tabs" : "") + (until == .distantFuture ? "" : " Until \(Self.clock(until))"), action: #selector(stopIgnoring), keyEquivalent: "")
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
            add("Allow Mac Pet to Close Tabs…", #selector(openPermissions))
            menu.addItem(.separator())
        }
        add("Focus Mode", #selector(toggleFocus), on: focus)
        if focus { add(onBreak ? "End Break" : "Take a \(Option.breakLength.value)-Minute Break", #selector(toggleBreak)) }
        menu.addItem(.separator())
        if !perches.isEmpty {
            let learned = Chinese.progress.values.filter { $0.step >= Chinese.learnedStep }.count
            add("Teach Me Chinese" + (learned > 0 ? " (\(learned) Learned)" : ""), #selector(teachNow))
            menu.items.last?.representedObject = pet?.id
            menu.addItem(.separator())
        }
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
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        add("Mac Pet \(version) on GitHub", #selector(openPage))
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
        menu.addItem(.separator())
        menu.addItem(withTitle: "Shortcut to Ignore: \(Shortcut.saved.name)…", action: #selector(editShortcut), keyEquivalent: "").target = self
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
    @objc private func editShortcut() { openHelper([ShortcutWindow.flag]) }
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
    @objc private func openPage() { NSWorkspace.shared.open(URL(string: "https://github.com/ryguy3305/mac-pet")!) }
    @objc private func openPermissions() {
        guard !AXIsProcessTrusted() else { return refresh() }
        // After an update macOS can go on showing the old version as allowed, though it no longer counts.
        // Clearing this app's own entry and asking again puts a fresh one in the list.
        if let id = Bundle.main.bundleIdentifier, let reset = try? Process.run(URL(fileURLWithPath: "/usr/bin/tccutil"), arguments: ["reset", "Accessibility", id]) {
            reset.waitUntilExit()
        }
        askForPermission()
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }
    @objc private func quit() { NSApp.terminate(nil) }
}

switch CommandLine.arguments.dropFirst().first {
case SettingsWindow.flag: SettingsWindow.runAsApp()
case ShortcutWindow.flag: ShortcutWindow.runAsApp()
case AdoptWindow.adoptFlag: AdoptWindow.runAsApp(editing: nil)
case AdoptWindow.editFlag: AdoptWindow.runAsApp(editing: CommandLine.arguments.last)
default: break
}

// One at a time, even if there are two copies of the app. Let go of by the system when this ends, however it ends.
let lock = open(NSTemporaryDirectory() + (Bundle.main.bundleIdentifier ?? "MacPet") + ".lock", O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
if lock >= 0, flock(lock, LOCK_EX | LOCK_NB) != 0 { exit(0) }

// Permission given to a copy on the installer's disk would be gone once that is ejected.
if (try? Bundle.main.bundleURL.resourceValues(forKeys: [.volumeIsReadOnlyKey]))?.volumeIsReadOnly == true {
    let alert = NSAlert()
    alert.messageText = "Move Mac Pet to Applications first"
    alert.informativeText = "Drag Mac Pet into your Applications folder, then open it from there."
    NSApplication.shared.setActivationPolicy(.accessory)
    NSApplication.shared.activate(ignoringOtherApps: true)
    alert.runModal()
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
