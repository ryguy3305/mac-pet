import AppKit
import QuartzCore

typealias PoseKeys = [(at: CGFloat, pose: Pose)]

/// A movement, optionally repeated. Repeats reuse the same frames, so they cost no extra memory.
struct Clip {
    var keys: PoseKeys, duration: Double, loops = 1
}

/// The layer that shows a pet, and the means to move it. Shared by the hop and the perch.
final class Puppet {
    let look: Look, size: CGFloat
    let layer = CALayer()
    private(set) var pose = Pose.crouch
    private let scale: CGFloat

    init(look: Look, size: CGFloat, scale: CGFloat) {
        self.look = look
        self.size = size
        self.scale = scale
        layer.bounds = CGRect(x: 0, y: 0, width: size, height: size)
        layer.shadowColor = look.shadow
        layer.shadowOpacity = 0.6
        layer.shadowRadius = 3
        layer.shadowOffset = CGSize(width: 0, height: -1)
    }

    func frames(_ keys: PoseKeys, count: Int) -> [Any] {
        (0..<count).compactMap { i in
            // Drawn once here, not again on every use. The pool frees scratch memory right away.
            autoreleasepool { PetArt.frame(Pose.at(CGFloat(i) / CGFloat(max(1, count - 1)), in: keys), look: look, size: size, scale: scale) }
        }
    }

    /// Moves his body on the spot. The frames are freed when it ends.
    func act(_ keys: PoseKeys, _ duration: Double, then: @escaping () -> Void = {}) {
        let images = frames(keys, count: max(3, Int(duration * 40)))
        play([flipbook(images)], duration, endingIn: keys.last!.pose, then) { layer.contents = images.last }
    }

    /// Plays several movements back to back.
    func act(_ clips: [Clip]) {
        let rate = 24.0
        let images = clips.flatMap { clip -> [Any] in
            let once = frames(clip.keys, count: max(2, Int(clip.duration * rate)))
            return (0..<clip.loops).flatMap { _ in once }
        }
        play([flipbook(images)], Double(images.count) / rate, endingIn: clips.last!.keys.last!.pose, {}) {
            layer.contents = images.last
        }
    }

    func flipbook(_ images: [Any]) -> CAKeyframeAnimation {
        let a = CAKeyframeAnimation(keyPath: "contents")
        a.values = images
        a.keyTimes = (0...images.count).map { NSNumber(value: Double($0) / Double(images.count)) }
        a.calculationMode = .discrete
        return a
    }

    /// `finish` sets the layer to how it should look once the animation ends.
    func play(_ animations: [CAAnimation], _ duration: Double, endingIn last: Pose,
              _ then: @escaping () -> Void, finish: () -> Void) {
        pose = last
        let group = CAAnimationGroup()
        group.animations = animations
        group.duration = duration
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        CATransaction.setCompletionBlock {
            Memory.trimSoon()
            then()
        }
        finish()
        layer.add(group, forKey: "act")
        CATransaction.commit()
    }
}
