import AppKit
import QuartzCore

/// One trip: home -> x -> home, where home is the menu bar or his perch. The overlay window and its frames live only as long as this does.
final class Hop {
    private static let hopTime = 0.42
    private let window: NSWindow
    private let cat: Puppet
    /// His scale at home: he shrinks to fit the menu bar.
    private let small: CGFloat
    private let stops: [CGPoint]
    /// 1 faces left, as drawn; -1 faces right.
    private let heading: CGFloat
    private lazy var hopFrames = cat.frames(Pose.hop, count: 16)

    /// Points are in Cocoa screen coordinates.
    init(look: Look, size: CGFloat, from home: CGPoint, to target: CGPoint, perched: Bool) {
        small = perched ? 1 : 0.4
        heading = target.x > home.x ? -1 : 1
        // Where his middle has to be for the swatting paw to land on the x.
        let paw = Pose.swat.nearPaw
        let perch = CGPoint(x: target.x - heading * (paw.x - 50) / 100 * size, y: target.y - (paw.y - 50) / 100 * size)
        // From the menu bar: drop below it, bound along, then spring up to the x. From a perch: straight there.
        let ground = min(home.y, target.y) - 65
        let distance = perched ? hypot(perch.x - home.x, perch.y - home.y) : abs(perch.x - home.x)
        let bounds = max(1, min(3, Int(distance / 260)))
        var points = [home]
        for i in 1...bounds {
            let t = CGFloat(i) / CGFloat(bounds + 1)
            points.append(CGPoint(x: home.x + (perch.x - home.x) * t, y: perched ? home.y + (perch.y - home.y) * t : ground))
        }
        points.append(perch)

        let xs = points.map(\.x), ys = points.map(\.y)
        let frame = NSRect(x: xs.min()!, y: ys.min()!, width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!)
            .insetBy(dx: -size, dy: -size).integral
        stops = points.map { CGPoint(x: $0.x - frame.minX, y: $0.y - frame.minY) }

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
    }

    func run(press: @escaping () -> Void, done: @escaping () -> Void) {
        window.orderFrontRegardless()
        travel(stops, facing: heading, leavingHome: true) { [self] in
            cat.act([(0, .crouch), (0.65, .windUp), (1, .windUp)], 0.3) { [self] in
                cat.act([(0, .windUp), (1, .swat)], 0.09) { [self] in
                    press()
                    cat.act([(0, .swat), (0.3, .swat), (0.6, .pleased), (1, .pleased)], 0.55) { [self] in
                        cat.act([(0, .pleased), (1, .crouch)], 0.12) { [self] in
                            travel(stops.reversed(), facing: -heading, leavingHome: false) { [self] in
                                window.orderOut(nil)
                                done()
                            }
                        }
                    }
                }
            }
        }
    }

    private func travel(_ points: [CGPoint], facing: CGFloat, leavingHome: Bool, then: @escaping () -> Void) {
        let hops = points.count - 1, steps = 24
        var path: [CGPoint] = [], sizes: [CATransform3D] = []
        for h in 0..<hops {
            let a = points[h], b = points[h + 1]
            // He grows as he leaves the menu bar, and shrinks as he climbs back in.
            let resizing = leavingHome ? h == 0 : h == hops - 1
            for i in (h == 0 ? 0 : 1)...steps {
                let t = CGFloat(i) / CGFloat(steps)
                let air = max(0, (t - Pose.takeoff) / (1 - Pose.takeoff))
                path.append(CGPoint(x: a.x + (b.x - a.x) * air, y: a.y + (b.y - a.y) * air + 30 * 4 * air * (1 - air)))
                let grown = resizing ? small + (1 - small) * (leavingHome ? air : 1 - air) : 1
                sizes.append(CATransform3DMakeScale(facing * grown, grown, 1))
            }
        }
        let move = CAKeyframeAnimation(keyPath: "position")
        move.values = path.map { NSValue(point: $0) }
        let resize = CAKeyframeAnimation(keyPath: "transform")
        resize.values = sizes.map { NSValue(caTransform3D: $0) }
        let images = (0..<hops).flatMap { _ in hopFrames }
        cat.play([move, resize, cat.flipbook(images)], Self.hopTime * Double(hops), endingIn: .crouch, then) {
            cat.layer.position = path.last!
            cat.layer.transform = sizes.last!
            cat.layer.contents = images.last
        }
    }
}
