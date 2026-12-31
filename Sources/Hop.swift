import AppKit
import QuartzCore

/// One trip: from home (the menu bar or his perch) to the x, where he waits with his paw raised until told
/// to swat it or to leave, and back. The overlay window and its frames live only as long as this does.
final class Hop {
    private static let hopTime = 0.42
    private let window: NSWindow
    private let cat: Puppet
    private let size: CGFloat, perched: Bool
    /// His scale at home: he shrinks to fit the menu bar.
    private let small: CGFloat
    /// In the window's coordinates.
    private let home: CGPoint
    private var spot: CGPoint
    /// 1 faces left, as drawn; -1 faces right.
    private let heading: CGFloat
    private let onHome: () -> Void
    private var arrived = false, turnedBack = false
    private var waiting = false
    /// What to do on arrival, if that was decided on the way.
    private var next: (() -> Void)?
    private var decided = false
    private lazy var hopFrames = cat.frames(Pose.hop, count: 16)

    /// Points are in Cocoa screen coordinates. Sets off right away; `onHome` is called when he is back.
    init(look: Look, size: CGFloat, from start: CGPoint, to target: CGPoint, perched: Bool, onHome: @escaping () -> Void) {
        self.size = size
        self.perched = perched
        self.onHome = onHome
        small = perched ? 1 : 0.4
        heading = target.x > start.x ? -1 : 1
        let screen = NSScreen.screens.first { $0.frame.contains(target) }?.frame ?? CGRect(origin: target, size: .zero)
        let frame = screen.union(CGRect(origin: start, size: .zero)).insetBy(dx: -size, dy: -size).integral
        home = CGPoint(x: start.x - frame.minX, y: start.y - frame.minY)
        spot = .zero

        window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.level = .screenSaver
        window.animationBehavior = .none
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        let view = NSView(frame: NSRect(origin: .zero, size: frame.size))
        view.wantsLayer = true
        window.contentView = view
        cat = Puppet(look: look, size: size, scale: window.backingScaleFactor)
        view.layer?.addSublayer(cat.layer)
        window.setFrame(frame, display: false)
        spot = place(for: target)
        window.orderFrontRegardless()
        travel(stops(from: home, to: spot), facing: heading, scale: small, to: 1) { [self] in
            if turnedBack { return }
            arrived = true
            if let next { next() } else { wait() }
        }
    }

    /// Where his middle has to be for the swatting paw to land on the x.
    private func place(for target: CGPoint) -> CGPoint {
        let paw = Pose.swat.nearPaw
        return CGPoint(x: target.x - window.frame.minX - heading * (paw.x - 50) / 100 * size,
                       y: target.y - window.frame.minY - (paw.y - 50) / 100 * size)
    }

    /// Paw up over the x, bobbing. Core Animation repeats it, so waiting costs nothing.
    private func wait() {
        slide()
        cat.act([(0, .crouch), (1, .hover)], 0.18) { [self] in
            if let next { return next() }
            waiting = true
            let bob = cat.flipbook(cat.frames([(0, .hover), (1, .hoverHigh)], count: 10))
            bob.duration = 0.32
            bob.autoreverses = true
            bob.repeatCount = .infinity
            cat.layer.add(bob, forKey: "bob")
        }
    }

    /// The x has moved.
    func follow(_ target: CGPoint) {
        let new = place(for: target)
        guard !decided, hypot(new.x - spot.x, new.y - spot.y) > 2 else { return }
        spot = new
        if waiting { slide() }
    }

    private func slide() {
        let move = CABasicAnimation(keyPath: "position")
        move.fromValue = NSValue(point: cat.layer.position)
        move.duration = 0.2
        move.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        cat.layer.position = spot
        cat.layer.add(move, forKey: "slide")
        CATransaction.commit()
    }

    /// Swats the x, then goes home. `press` is called as the paw lands.
    func strike(press: @escaping () -> Void) {
        decide { [self] in
            cat.act([(0, .hoverHigh), (0.5, .hoverHigh), (1, .swat)], 0.18) { [self] in
                press()
                cat.act([(0, .swat), (0.3, .swat), (0.6, .pleased), (1, .pleased)], 0.55) { [self] in goHome() }
            }
        }
    }

    /// Called off: lowers his paw and goes home, or turns around on the spot if he is still on his way.
    func leave() {
        if arrived { return decide { [self] in goHome() } }
        guard !decided else { return }
        decided = true
        turnedBack = true
        let now = cat.layer.presentation()
        travel(stops(from: now?.position ?? home, to: home, returning: true), facing: -heading,
               scale: now?.transform.m22 ?? small, to: small, airborne: true, then: finish)
    }

    /// The first decision stands.
    private func decide(_ action: @escaping () -> Void) {
        guard !decided else { return }
        decided = true
        next = action
        guard waiting else { return }
        waiting = false
        cat.layer.removeAnimation(forKey: "bob")
        action()
    }

    private func goHome() {
        cat.act([(0, cat.pose), (1, .crouch)], 0.12) { [self] in
            travel(stops(from: cat.layer.position, to: home), facing: -heading, scale: 1, to: small, then: finish)
        }
    }

    private func finish() {
        window.orderOut(nil)
        next = nil
        onHome()
    }

    /// From the menu bar: drop below it, bound along, then spring up to the x. From a perch: straight there.
    /// `returning` is from somewhere along the way, which may be close to home or already on the ground.
    private func stops(from a: CGPoint, to b: CGPoint, returning: Bool = false) -> [CGPoint] {
        let ground = returning ? min(a.y, b.y - 65) : min(a.y, b.y) - 65
        let distance = perched ? hypot(b.x - a.x, b.y - a.y) : abs(b.x - a.x)
        let bounds = max(returning ? 0 : 1, min(3, Int(distance / 260)))
        return [a] + (0..<bounds).map { i in
            let t = CGFloat(i + 1) / CGFloat(bounds + 1)
            return CGPoint(x: a.x + (b.x - a.x) * t, y: perched ? a.y + (b.y - a.y) * t : ground)
        } + [b]
    }

    /// Hops from point to point, changing size in the first hop and the last. If `airborne`, the first has no run-up.
    private func travel(_ points: [CGPoint], facing: CGFloat, scale first: CGFloat, to last: CGFloat,
                        airborne: Bool = false, then: @escaping () -> Void) {
        let hops = points.count - 1, steps = 24
        var path: [CGPoint] = [], sizes: [CATransform3D] = []
        for h in 0..<hops {
            let a = points[h], b = points[h + 1]
            let from = h == 0 ? first : 1, to = h == hops - 1 ? last : 1
            for i in (h == 0 ? 0 : 1)...steps {
                let t = CGFloat(i) / CGFloat(steps)
                let air = max(0, (t - Pose.takeoff) / (1 - Pose.takeoff))
                path.append(CGPoint(x: a.x + (b.x - a.x) * air, y: a.y + (b.y - a.y) * air + 30 * 4 * air * (1 - air)))
                let grown = from + (to - from) * air
                sizes.append(CATransform3DMakeScale(facing * grown, grown, 1))
            }
        }
        var images = (0..<hops).flatMap { _ in hopFrames }
        var duration = Self.hopTime * Double(hops)
        if airborne {
            path.removeFirst(Int(Pose.takeoff * CGFloat(steps)))
            sizes.removeFirst(Int(Pose.takeoff * CGFloat(steps)))
            images.removeFirst(Int(Pose.takeoff * CGFloat(hopFrames.count)))
            duration -= Self.hopTime * Double(Pose.takeoff)
        }
        let move = CAKeyframeAnimation(keyPath: "position")
        move.values = path.map { NSValue(point: $0) }
        let resize = CAKeyframeAnimation(keyPath: "transform")
        resize.values = sizes.map { NSValue(caTransform3D: $0) }
        cat.play([move, resize, cat.flipbook(images)], duration, endingIn: .crouch, then) {
            cat.layer.position = path.last!
            cat.layer.transform = sizes.last!
            cat.layer.contents = images.last
        }
    }
}
