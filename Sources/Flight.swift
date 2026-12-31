import CoreGraphics
import Foundation

/// The physics of carrying and throwing a pet. Plain math in screen points and seconds.
/// There is deliberately no gravity, so he can be left anywhere on the screen.
struct Flight {
    /// Where he is held: the scruff of his neck.
    var position: CGPoint
    private(set) var velocity = CGVector.zero
    /// Swing in radians; counterclockwise is positive.
    private(set) var angle: CGFloat = 0
    private var spin: CGFloat = 0
    /// Above 1 is long and thin, below 1 is squashed.
    private(set) var stretch: CGFloat = 1
    private var stretchSpeed: CGFloat = 0

    /// How far his legs and tail trail the swing, from -1 to 1.
    var limbLag: CGFloat { max(-1, min(1, -spin * 0.12 - velocity.dx * 0.0004)) }
    var isSettled: Bool { hypot(velocity.dx, velocity.dy) < 30 && abs(angle) < 0.06 && abs(spin) < 0.6 }

    init(at position: CGPoint) { self.position = position }

    /// `hand` is the cursor while he is held. Once let go he glides, and bounces off the edges of `area`.
    mutating func step(_ dt: CGFloat, hand: CGPoint?, area: CGRect) {
        guard dt > 0 else { return }
        if let hand {
            let old = position, pull = 1 - exp(-dt * 40)
            position.x += (hand.x - position.x) * pull
            position.y += (hand.y - position.y) * pull
            // Smoothed, so letting go with a steady hand doesn't throw him.
            let blend = 1 - exp(-dt * 25)
            velocity.dx += ((position.x - old.x) / dt - velocity.dx) * blend
            velocity.dy += ((position.y - old.y) / dt - velocity.dy) * blend
            let speed = hypot(velocity.dx, velocity.dy)
            if speed > 2600 { velocity.dx *= 2600 / speed; velocity.dy *= 2600 / speed }
        } else {
            position.x += velocity.dx * dt
            position.y += velocity.dy * dt
            velocity.dx *= exp(-3 * dt)
            velocity.dy *= exp(-3 * dt)
            bounce(in: area)
        }
        // Damped springs, in small steps to stay stable if a frame is late.
        let lean = max(-0.95, min(0.95, -velocity.dx * 0.0011)), pull = max(-0.2, min(0.2, velocity.dy * 0.00016))
        for _ in 0..<4 {
            let h = dt / 4
            spin += ((lean - angle) * 130 - spin * 7) * h
            angle = max(-1.3, min(1.3, angle + spin * h))
            stretchSpeed += ((1 + pull - stretch) * 320 - stretchSpeed * 14) * h
            stretch = max(0.7, min(1.3, stretch + stretchSpeed * h))
        }
    }

    private mutating func bounce(in area: CGRect) {
        let inside = CGPoint(x: max(area.minX, min(area.maxX, position.x)), y: max(area.minY, min(area.maxY, position.y)))
        if inside.x != position.x {
            if (position.x - inside.x) * velocity.dx > 0 {
                spin += velocity.dx * 0.006
                velocity.dx *= -0.55
            }
            position.x = inside.x
        }
        if inside.y != position.y {
            if (position.y - inside.y) * velocity.dy > 0 {
                stretchSpeed -= min(5, abs(velocity.dy) * 0.004)
                velocity.dy *= -0.55
            }
            position.y = inside.y
        }
    }
}
