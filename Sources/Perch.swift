import AppKit

/// One pet hanging out on the desktop: a still picture in a cat-sized window. Now and then on duty
/// he grooms, meows or fidgets for a few seconds; asleep, nothing runs at all. Drag or throw him, click for the menu.
final class Perch: NSObject {
    /// Where he is held, as a fraction of the canvas.
    private static let scruff = CGPoint(x: 0.5, y: 0.56)
    private static let margin: CGFloat = 6
    /// Tallest any perch pose gets, as a fraction of the canvas. The window is no taller than this.
    private static let reach: CGFloat = 0.86
    private let window: NSPanel
    let pet: Pet, size: CGFloat
    private let onRest: (CGPoint) -> Void
    private let puppet: Puppet
    private var fidget: Timer?
    private var mood: PetArt.Mood?
    private var resting = Pose.sit
    private var bubble: Bubble?
    /// Said for as long as it is set, whenever he is at rest. Clicking the words or the pet does `onClick`.
    var plea: String? { didSet { if plea != oldValue { bubble = nil; beg() } } }
    private var onPlea = {}
    /// Asked before each fidget: true if there was something better to do.
    var onIdle: () -> Bool = { false }
    /// Adrift while Mission Control is open. `weightless` is what is wanted; `floating` lasts until the landing.
    private var weightless = false
    private var floating = false
    /// From 0 to 1, and different for everyone on screen, so that no two drift alike.
    private var lane: CGFloat = 0
    /// The middle of his canvas on screen while resting.
    private(set) var center = CGPoint.zero
    // Only while he is being carried or thrown:
    private var flight: Flight?
    private var held = false
    /// A still, click-through window he is drawn in while carried. Moving a window makes AppKit wait on
    /// the window server every time; moving a layer inside one doesn't.
    private var stage: NSWindow?
    private var screen = CGRect.zero
    private var area = CGRect.zero
    private var lastHand = CGPoint.zero
    private var lastSwing = -1
    private var swings: [Any] = []
    private var ticker: CADisplayLink?
    private var lastTick: CFTimeInterval = 0

    /// `onRest` is told where the pet ends up each time it is moved.
    init(_ pet: Pet, size: CGFloat, at spot: CGPoint, onRest: @escaping (CGPoint) -> Void, onClick: @escaping (NSView) -> Void) {
        self.pet = pet
        self.size = size
        self.onRest = onRest
        center = spot
        let bounds = NSRect(x: 0, y: 0, width: size + 2 * Self.margin, height: Self.margin + size * Self.reach)
        // Non-activating, so touching him never takes focus from the app you are in.
        window = PerchPanel(contentRect: bounds,
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.hidesOnDeactivate = false
        window.level = .floating
        window.animationBehavior = .none
        // On every desktop, but not over full-screen apps.
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        puppet = Puppet(look: pet.look, size: size, scale: NSScreen.screens.map(\.backingScaleFactor).max() ?? 2)
        let view = PerchView(frame: bounds)
        super.init()
        view.wantsLayer = true
        view.layer?.addSublayer(puppet.layer)
        window.contentView = view
        view.onClick = { [unowned view] in onClick(view) }
        onPlea = { [unowned view] in onClick(view) }
        view.onLift = { [weak self] in self?.lift() }
        view.onDrop = { [weak self] in self?.held = false; self?.wake() }
        view.onMove = { [weak self] in self?.wake() }
        view.isFlying = { [weak self] in self?.flight != nil }
        place()
    }

    func show(_ mood: PetArt.Mood) {
        let returning = !window.isVisible
        guard returning || mood != self.mood else { return }
        self.mood = mood
        if flight != nil || floating { return } // he reacts once he lands
        settle(from: returning ? .crouch : puppet.pose)
        if returning { window.orderFrontRegardless() }
        if returning, weightless { drift() }
        beg()
    }

    func hide() {
        stopFidgeting()
        if flight != nil { endFlight() }
        if floating { endFloat() }
        window.orderOut(nil)
    }

    /// Where his middle can be: by where he visibly is when resting, so he can touch every edge.
    private func range(near point: CGPoint) -> CGRect {
        let screen = NSScreen.screens.first { $0.frame.contains(point) } ?? NSScreen.screens.first
        guard let area = screen?.visibleFrame else { return CGRect(origin: point, size: .zero) }
        return CGRect(x: area.minX + size * 0.4, y: area.minY + size * 0.455,
                      width: area.width - size * 0.8, height: area.height - size * (pet.look.species.earTip - 0.045))
    }

    /// Fits the window around him at his resting spot, keeping him on a screen.
    func place() {
        guard flight == nil, !floating else { return }
        let range = range(near: center)
        center = CGPoint(x: min(max(center.x, range.minX), range.maxX), y: min(max(center.y, range.minY), range.maxY))
        window.setFrame(NSRect(x: center.x - size / 2 - Self.margin, y: center.y - size / 2 - Self.margin,
                               width: size + 2 * Self.margin, height: Self.margin + size * Self.reach), display: false)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        puppet.layer.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        puppet.layer.position = CGPoint(x: size / 2 + Self.margin, y: size / 2 + Self.margin)
        puppet.layer.transform = CATransform3DMakeScale(facing, 1, 1)
        CATransaction.commit()
    }

    /// Looks toward the middle of the screen: 1 is left, as drawn; -1 is right.
    private var facing: CGFloat { center.x > range(near: center).midX ? 1 : -1 }

    // MARK: Carrying and throwing

    private func lift() {
        held = true
        guard flight == nil else { return wake() } // caught in mid-air
        if floating { endFloat() }
        stopFidgeting()
        let grip = CGPoint(x: center.x, y: center.y + (Self.scruff.y - 0.5) * size)
        flight = Flight(at: grip)
        swings = puppet.frames([(0, Pose.dangle.trailing(-1)), (1, Pose.dangle.trailing(1))], count: 9)
        puppet.layer.removeAllAnimations()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        puppet.layer.anchorPoint = Self.scruff
        CATransaction.commit()
        lastTick = 0
        lastSwing = -1
        screen = .zero
        ticker = window.contentView?.displayLink(target: self, selector: #selector(tick))
        ticker?.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
        ticker?.add(to: .main, forMode: .common)
    }

    /// Resumes the physics after a pause.
    private func wake() {
        guard let ticker, ticker.isPaused else { return }
        lastTick = 0
        ticker.isPaused = false
    }

    @objc private func tick(_ link: CADisplayLink) {
        guard var f = flight else { return }
        let dt = lastTick == 0 ? 1.0 / 60 : min(link.timestamp - lastTick, 1.0 / 20)
        lastTick = link.timestamp
        let lift = (Self.scruff.y - 0.5) * size
        let hand = NSEvent.mouseLocation
        let entered = !screen.contains(f.position)
        if entered {
            screen = NSScreen.screens.first { $0.frame.contains(f.position) }?.frame ?? screen
            area = range(near: f.position).offsetBy(dx: 0, dy: lift)
        }
        f.step(dt, hand: held ? hand : nil, area: area)
        flight = f
        center = CGPoint(x: f.position.x, y: f.position.y - lift)
        if !held, f.isSettled { return land() }
        // Held still: nothing to animate until the hand moves again.
        if held, hand == lastHand, f.isSettled, hypot(hand.x - f.position.x, hand.y - f.position.y) < 0.5 {
            link.isPaused = true
        }
        lastHand = hand

        let layer = puppet.layer
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let origin: CGPoint
        if held {
            if stage == nil || entered { showStage() }
            origin = screen.origin
        } else {
            // Thrown: his own window goes along so he can be caught. Move it while empty, then step in.
            let side = (size * 2.2).rounded()
            window.setFrame(NSRect(x: (f.position.x - side / 2).rounded(), y: (f.position.y - side / 2).rounded(),
                                   width: side, height: side), display: false)
            if stage != nil { window.contentView?.layer?.addSublayer(layer) }
            origin = window.frame.origin
        }
        let face: CGFloat = f.position.x > area.midX ? 1 : -1
        layer.position = CGPoint(x: f.position.x - origin.x, y: f.position.y - origin.y)
        layer.transform = CATransform3DConcat(CATransform3DMakeScale(face / f.stretch, f.stretch, 1),
                                              CATransform3DMakeRotation(f.angle, 0, 0, 1))
        let swing = Int(((f.limbLag * face + 1) / 2 * CGFloat(swings.count - 1)).rounded())
        if swing != lastSwing, swings.indices.contains(swing) {
            layer.contents = swings[swing]
            lastSwing = swing
        }
        CATransaction.commit()
        if !held { hideStage() }
    }

    /// Covers the screen he is on, and moves him into it.
    private func showStage() {
        let new = stage ?? NSWindow(contentRect: screen, styleMask: .borderless, backing: .buffered, defer: false)
        if stage == nil {
            new.isReleasedWhenClosed = false
            new.isOpaque = false
            new.backgroundColor = .clear
            new.hasShadow = false
            new.ignoresMouseEvents = true
            new.level = .floating
            new.animationBehavior = .none
            new.collectionBehavior = window.collectionBehavior
            let view = NSView(frame: NSRect(origin: .zero, size: screen.size))
            view.wantsLayer = true
            new.contentView = view
            stage = new
        }
        new.setFrame(screen, display: false)
        new.contentView?.layer?.addSublayer(puppet.layer)
        new.orderFrontRegardless()
    }

    private func hideStage() {
        stage?.orderOut(nil)
        stage = nil
    }

    private func land() {
        endFlight()
        settle(from: .dangle, through: .crouch)
    }

    /// Stops the physics and remembers where he ended up.
    private func endFlight() {
        ticker?.invalidate()
        ticker = nil
        flight = nil
        held = false
        swings = []
        place()
        if stage != nil {
            window.contentView?.layer?.addSublayer(puppet.layer)
            hideStage()
        }
        onRest(center)
    }

    // MARK: Zero gravity

    /// Sets the pet adrift, or lets it fall. Core Animation does all the moving, so
    /// the app itself has nothing to do in between.
    func setWeightless(_ on: Bool, lane: CGFloat = 0) {
        weightless = on
        self.lane = lane
        if on, !floating, flight == nil, window.isVisible { drift() } else if !on, floating { drop() }
    }

    private func drift() {
        stopFidgeting()
        floating = true
        screen = NSScreen.screens.first { $0.frame.contains(center) }?.frame ?? .zero
        let layer = puppet.layer, face = facing, area = range(near: center).insetBy(dx: size * 0.3, dy: size * 0.3)
        let home = CGPoint(x: center.x - screen.minX, y: center.y - screen.minY)

        // Rises to a height of its own, then bobs and sways around there to its own rhythm.
        // Steps of 0.38 keep pets with different lanes apart in every way at once.
        func mixed(_ step: CGFloat) -> CGFloat { (lane + step * 0.382).truncatingRemainder(dividingBy: 1) }
        let up: CGFloat = center.y > area.midY ? -1 : 1, phase = 2 * .pi * lane, other = CGFloat.random(in: 0...(2 * .pi))
        let height = up * (90 + 230 * mixed(1)), bob = 40 + 45 * mixed(2), sway = CGFloat.random(in: 40...110)
        let lap = Double(15 + 21 * mixed(3)), rise = Double(2.4 + 2.4 * mixed(4))
        func spot(_ seconds: Double) -> CGPoint {
            let t = CGFloat(seconds / lap) * 2 * .pi
            let x = center.x + sway * sin(2 * t + other), y = center.y + height + bob * (sin(3 * t + phase) + 0.35 * sin(5 * t + other))
            return CGPoint(x: min(max(x, area.minX), area.maxX) - screen.minX, y: min(max(y, area.minY), area.maxY) - screen.minY)
        }
        let start = layer.convertTime(CACurrentMediaTime(), from: nil) + Double(mixed(5)) * 0.5
        let lift = CAKeyframeAnimation(keyPath: "position")
        lift.values = (0...30).map { i in
            let u = CGFloat(i) / 30, on = spot(Double(u - 1) * rise), eased = u * u * (3 - 2 * u)
            return NSValue(point: CGPoint(x: home.x + (on.x - home.x) * eased, y: home.y + (on.y - home.y) * eased))
        }
        lift.duration = rise
        lift.beginTime = start
        let move = CAKeyframeAnimation(keyPath: "position")
        move.values = (0...90).map { NSValue(point: spot(Double($0) / 90 * lap)) }
        move.duration = lap
        move.beginTime = start + rise
        move.repeatCount = .infinity
        let turn: CGFloat = Bool.random() ? 1 : -1
        let tumble = CAKeyframeAnimation(keyPath: "transform")
        tumble.values = (0...24).map { NSValue(caTransform3D: Self.turned(turn * .pi * 2 * CGFloat($0) / 24, face)) }
        tumble.duration = .random(in: 10...24)
        tumble.beginTime = start
        tumble.repeatCount = .infinity

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        showStage()
        layer.position = home
        layer.add(lift, forKey: "lift")
        layer.add(move, forKey: "drift")
        layer.add(tumble, forKey: "tumble")
        CATransaction.commit()

        let asleep = mood == .sleep
        let a = asleep ? Pose.adrift.with(eye: 0) : .adrift, b = asleep ? Pose.paddle.with(eye: 0) : .paddle
        puppet.act([(0, puppet.pose), (1, a)], 0.5) { [weak self] in
            guard let self, self.floating, self.weightless else { return }
            let paddle = self.puppet.flipbook(self.puppet.frames([(0, a), (1, b)], count: 20))
            paddle.duration = .random(in: 1.2...2.4)
            paddle.autoreverses = true
            paddle.repeatCount = .infinity
            layer.add(paddle, forKey: "paddle")
        }
    }

    /// Gravity is back: straight down from wherever it has drifted to, landing on its feet. It stays where it lands.
    private func drop() {
        let layer = puppet.layer, face = facing
        let from = layer.presentation() ?? layer
        let start = from.position, angle = atan2(from.transform.m12 * face, from.transform.m11 * face)
        center = CGPoint(x: start.x + screen.minX, y: range(near: center).minY)
        onRest(center)
        let floor = CGPoint(x: start.x, y: center.y - screen.minY)
        let duration = max(0.2, sqrt(2 * Double(max(0, start.y - floor.y)) / 2600))

        let fall = CABasicAnimation(keyPath: "position")
        fall.fromValue = NSValue(point: start)
        fall.toValue = NSValue(point: floor)
        fall.timingFunction = CAMediaTimingFunction(controlPoints: 1 / 3, 0, 2 / 3, 1 / 3) // exactly t², as gravity does
        let right = CAKeyframeAnimation(keyPath: "transform")
        right.values = (0...8).map { NSValue(caTransform3D: Self.turned(angle * (1 - CGFloat($0) / 8), face)) }
        let tuck = puppet.frames([(0, puppet.pose), (0.5, .dangle), (1, .dangle)], count: max(6, Int(duration * 30)))
        for key in ["lift", "drift", "tumble", "paddle"] { layer.removeAnimation(forKey: key) }
        puppet.play([fall, right, puppet.flipbook(tuck)], duration, endingIn: .dangle, { [weak self] in
            guard let self, self.floating else { return }
            self.endFloat()
            self.settle(from: .dangle, through: .crouch)
            if self.weightless { self.drift() } // opened again on the way down
        }) {
            layer.contents = tuck.last
            layer.position = floor
            layer.transform = Self.turned(0, face)
        }
    }

    private static func turned(_ angle: CGFloat, _ face: CGFloat) -> CATransform3D {
        CATransform3DConcat(CATransform3DMakeScale(face, 1, 1), CATransform3DMakeRotation(angle, 0, 0, 1))
    }

    private func endFloat() {
        floating = false
        puppet.layer.removeAllAnimations()
        place()
        window.contentView?.layer?.addSublayer(puppet.layer)
        hideStage()
    }

    private func settle(from start: Pose, through middle: Pose? = nil) {
        stopFidgeting()
        let end: Pose = switch mood {
        case .alert: .startled
        case .sleep: .nap
        default: resting
        }
        let keys: PoseKeys = [(0, start)] + (middle.map { [(0.45, $0)] } ?? []) + [(1, end)]
        puppet.act(keys, mood == .alert ? 0.15 : 0.35)
        if mood == .sit { scheduleFidget() }
        beg()
    }

    private func stopFidgeting() {
        fidget?.invalidate()
        fidget = nil
        bubble = nil
    }

    private func scheduleFidget() {
        let t = Timer(timeInterval: .random(in: 6...16), repeats: false) { [weak self] _ in
            guard let self else { return }
            if self.window.occlusionState.contains(.visible) { self.fidgetNow() }
            self.scheduleFidget()
        }
        t.tolerance = 3 // lets macOS batch it with other wakeups
        RunLoop.main.add(t, forMode: .common)
        fidget = t
    }

    var canTalk: Bool { window.isVisible && flight == nil && !floating }
    var isTalking: Bool { bubble != nil }

    /// Shows a speech bubble beside his face. `title` goes above the words, larger.
    func say(_ words: String, title: String? = nil, for duration: Double, onClick: (() -> Void)? = nil) {
        guard canTalk else { return }
        let head = puppet.pose.head
        let new = Bubble(words, title: title, look: pet.look, mouth: CGPoint(x: center.x + facing * (head.x - 71) / 100 * size,
                                               y: center.y + (head.y - 50) / 100 * size),
                         direction: -facing, catSize: size, duration: duration, onClick: onClick ?? (duration.isFinite ? nil : onPlea))
        bubble = new
        guard duration.isFinite else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + duration) { [weak self, weak new] in
            if let self, let new, self.bubble === new { self.bubble = nil; self.beg() }
        }
    }

    private func beg() { if let plea, bubble == nil { say(plea, for: .infinity) } }

    enum Fidget: CaseIterable { case blink, tail, look, groom, meow, yawn, stretch, shift }

    private func fidgetNow() {
        if isTalking || onIdle() { return }
        // Bigger routines come up less often than small movements.
        let picks: [Fidget] = [.blink, .blink, .tail, .tail, .look, .look, .groom, .groom, .groom, .meow, .meow, .yawn, .stretch, .shift]
        perform(picks.randomElement()!)
    }

    func perform(_ fidget: Fidget) {
        let rest = resting
        bubble = nil
        switch fidget {
        case .blink:
            let shut = rest.with(eye: 0)
            puppet.act([Clip(keys: [(0, rest), (0.4, shut), (0.6, shut), (1, rest)], duration: 0.3, loops: .random(in: 1...2))])
        case .tail:
            puppet.act([Clip(keys: [(0, rest), (0.5, rest.flickingTail), (1, rest)], duration: 0.6, loops: 3)])
        case .look:
            let a = rest.lookingBack, b = rest.lookingAhead
            puppet.act([Clip(keys: [(0, rest), (0.12, a), (0.42, a), (0.58, b), (0.88, b), (1, rest)], duration: 2.4)])
        case .groom:
            resting = .sit
            puppet.act([
                Clip(keys: [(0, rest), (1, .lick)], duration: 0.4),
                Clip(keys: [(0, .lick), (0.5, .lickDown), (1, .lick)], duration: 0.45, loops: 4),
                Clip(keys: [(0, .lick), (1, .rub)], duration: 0.25),
                Clip(keys: [(0, .rub), (0.5, .rubDown), (1, .rub)], duration: 0.5, loops: 3),
                Clip(keys: [(0, .rub), (0.4, .lick), (1, .sit)], duration: 0.6),
            ])
        case .meow:
            openMouth()
            say(pet.look.species.noises.randomElement()!, for: 1.3)
        case .yawn:
            let wide = rest.yawning
            puppet.act([Clip(keys: [(0, rest), (0.3, wide), (0.65, wide), (0.85, rest.with(eye: 0)), (1, rest)], duration: 1.7)])
        case .stretch:
            puppet.act([Clip(keys: [(0, rest), (0.3, .stretch), (0.7, .stretch), (1, rest)], duration: 1.8)])
        case .shift:
            resting = rest.head.y > 40 ? .loaf : .sit
            puppet.act([Clip(keys: [(0, rest), (1, resting)], duration: 0.5)])
        }
    }

    /// Not while asleep: he would be left sitting up.
    func openMouth() {
        guard mood != .sleep else { return }
        let rest = resting, open = rest.meowing
        puppet.act([Clip(keys: [(0, rest), (0.15, open), (0.6, open), (0.8, rest), (1, rest)], duration: 1)])
    }

    deinit {
        fidget?.invalidate()
        ticker?.invalidate()
    }
}

private final class PerchPanel: NSPanel {
    // macOS would keep the empty space above his ears below the menu bar; Perch.place() handles the edges.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

private final class PerchView: NSView {
    var onClick = {}, onLift = {}, onDrop = {}, onMove = {}, isFlying = { false }
    private var grab: CGPoint?
    private var lifted = false

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func rightMouseDown(with event: NSEvent) { if !isFlying() { onClick() } }

    override func mouseDown(with event: NSEvent) {
        grab = NSEvent.mouseLocation
        lifted = isFlying()
        if lifted { onLift() }
    }

    override func mouseDragged(with event: NSEvent) {
        if lifted { return onMove() }
        guard let grab else { return }
        let now = NSEvent.mouseLocation
        if hypot(now.x - grab.x, now.y - grab.y) >= 4 { lifted = true; onLift() }
    }

    override func mouseUp(with event: NSEvent) {
        guard grab != nil else { return }
        grab = nil
        lifted ? onDrop() : onClick()
    }
}
