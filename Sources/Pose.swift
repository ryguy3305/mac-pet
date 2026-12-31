import CoreGraphics

/// A pet's joints on the 100x100 canvas, facing left. Any two poses can be blended.
struct Pose {
    var head, chest, hip, nearPaw, farPaw, knee, hindPaw, tailBend, tailTip: CGPoint
    /// The far back leg, relative to the near one: just behind it, unless the legs are spread.
    var farKnee = CGPoint(x: -7, y: 0), farHindPaw = CGPoint(x: -9, y: 0)
    var tilt: CGFloat = 0
    var eye: CGFloat = 11 // under 5 is closed
    var mouth: CGFloat = 0 // 1 is a full yawn
    var pawOnFace: CGFloat = 0 // over 0.5 draws the near paw in front of the head

    static let crouch = Pose(
        head: p(33, 34), chest: p(42, 24), hip: p(66, 23), nearPaw: p(32, 9), farPaw: p(41, 9),
        knee: p(68, 13), hindPaw: p(62, 9), tailBend: p(86, 15), tailTip: p(94, 27))
    static let leap = Pose(
        head: p(29, 61), chest: p(40, 52), hip: p(67, 40), nearPaw: p(9, 45), farPaw: p(17, 36),
        knee: p(81, 29), hindPaw: p(92, 17), tailBend: p(86, 47), tailTip: p(95, 58), tilt: -0.18, eye: 13)
    static let tuck = Pose(
        head: p(29, 56), chest: p(40, 49), hip: p(67, 47), nearPaw: p(20, 32), farPaw: p(31, 29),
        knee: p(76, 33), hindPaw: p(69, 25), tailBend: p(87, 57), tailTip: p(91, 73), eye: 13)
    static let reach = Pose(
        head: p(29, 49), chest: p(40, 42), hip: p(66, 53), nearPaw: p(23, 15), farPaw: p(33, 13),
        knee: p(80, 40), hindPaw: p(83, 28), tailBend: p(82, 72), tailTip: p(92, 86), tilt: 0.14, eye: 13)
    static let windUp = Pose(
        head: p(41, 48), chest: p(48, 31), hip: p(64, 23), nearPaw: p(22, 33), farPaw: p(53, 10),
        knee: p(66, 13), hindPaw: p(59, 9), tailBend: p(86, 14), tailTip: p(94, 29), tilt: -0.1, eye: 13)
    static let swat = Pose(
        head: p(36, 45), chest: p(44, 29), hip: p(64, 23), nearPaw: p(10, 25), farPaw: p(52, 10),
        knee: p(66, 13), hindPaw: p(59, 9), tailBend: p(86, 20), tailTip: p(92, 40), tilt: 0.1, eye: 11)
    // Waiting to swat: paw raised over the x, eyes on it.
    static let hover = Pose(
        head: p(38, 46), chest: p(45, 30), hip: p(64, 23), nearPaw: p(11, 35), farPaw: p(52, 10),
        knee: p(66, 13), hindPaw: p(59, 9), tailBend: p(86, 16), tailTip: p(94, 32), eye: 13)
    static let hoverHigh = Pose(
        head: p(39, 47), chest: p(46, 31), hip: p(64, 23), nearPaw: p(14, 43), farPaw: p(52, 10),
        knee: p(66, 13), hindPaw: p(59, 9), tailBend: p(86, 18), tailTip: p(91, 37), tilt: -0.05, eye: 13)
    static let pleased = Pose(
        head: p(41, 46), chest: p(48, 29), hip: p(64, 23), nearPaw: p(39, 9), farPaw: p(53, 10),
        knee: p(66, 13), hindPaw: p(59, 9), tailBend: p(86, 14), tailTip: p(94, 31), tilt: 0.06, eye: 0)

    // On the perch.
    static let sit = pleased.with(eye: 10)
    static let startled = windUp.with(eye: 16)
    static let loaf = crouch.with(eye: 10)
    static let nap = Pose(
        head: p(34, 27), chest: p(43, 21), hip: p(65, 21), nearPaw: p(30, 9), farPaw: p(39, 9),
        knee: p(67, 12), hindPaw: p(61, 9), tailBend: p(87, 11), tailTip: p(95, 14), tilt: 0.12, eye: 0)
    static let stretch = Pose(
        head: p(32, 33), chest: p(42, 22), hip: p(68, 42), nearPaw: p(14, 9), farPaw: p(22, 9),
        knee: p(71, 25), hindPaw: p(71, 9), tailBend: p(83, 60), tailTip: p(94, 72), tilt: -0.1, eye: 0)
    static let dangle = Pose(
        head: p(43, 60), chest: p(48, 45), hip: p(59, 33), nearPaw: p(36, 30), farPaw: p(44, 28),
        knee: p(57, 22), hindPaw: p(54, 15), tailBend: p(75, 25), tailTip: p(81, 12), eye: 14)

    /// Legs and tail swept sideways, for swinging. `amount` runs from -1 to 1.
    func trailing(_ amount: CGFloat) -> Pose {
        var p = self
        p.nearPaw.x += amount * 7
        p.farPaw.x += amount * 7
        p.knee.x += amount * 4
        p.hindPaw.x += amount * 11
        p.tailBend.x += amount * 7
        p.tailTip.x += amount * 17
        p.tailTip.y += abs(amount) * 4
        return p
    }
    func with(eye: CGFloat) -> Pose { changed { $0.eye = eye } }
    var flickingTail: Pose {
        var p = self
        p.tailBend.y += 6
        p.tailTip = CGPoint(x: p.tailTip.x - 10, y: p.tailTip.y + 16)
        return p
    }

    // Grooming: lick the paw, then rub it over the face.
    static let lick = sit.changed { $0.nearPaw = p(35, 35); $0.head = p(41, 44); $0.tilt = 0.16; $0.eye = 0; $0.pawOnFace = 1 }
    static let lickDown = lick.changed { $0.nearPaw = p(34, 31); $0.head = p(40, 47); $0.tilt = 0.04 }
    static let rub = lick.changed { $0.nearPaw = p(34, 52); $0.head = p(42, 43); $0.tilt = 0.24 }
    static let rubDown = lick.changed { $0.nearPaw = p(33, 41); $0.head = p(41, 45); $0.tilt = 0.1 }

    // These work from any resting pose.
    var meowing: Pose { changed { $0.mouth = 0.6; $0.head.y += 2; $0.tilt -= 0.14 } }
    var yawning: Pose { changed { $0.mouth = 1; $0.eye = 0; $0.head.x += 1; $0.head.y += 3; $0.tilt -= 0.3 } }
    var lookingBack: Pose { changed { $0.head.x += 6; $0.head.y += 1; $0.tilt -= 0.16 } }
    var lookingAhead: Pose { changed { $0.head.x -= 3; $0.head.y -= 1; $0.tilt += 0.14 } }

    func changed(_ edit: (inout Pose) -> Void) -> Pose { var p = self; edit(&p); return p }

    // Weightless: seen from the front, spread out like a starfish and waving slowly between the two.
    // Body and legs are as long as in the other poses, and the legs keep their length as they wave.
    static let adrift = Pose(
        head: p(50, 64), chest: p(50, 47), hip: p(50, 31), nearPaw: p(24, 58), farPaw: p(76, 58),
        knee: p(61, 22), hindPaw: p(71, 12), tailBend: p(69, 30), tailTip: p(79, 42),
        farKnee: p(-22, 0), farHindPaw: p(-42, 0), eye: 11)
    static let paddle = Pose(
        head: p(50, 64), chest: p(50, 47), hip: p(50, 31), nearPaw: p(22, 49), farPaw: p(78, 49),
        knee: p(62, 25), hindPaw: p(74, 17), tailBend: p(69, 29), tailTip: p(81, 38),
        farKnee: p(-24, 0), farHindPaw: p(-48, 0), eye: 11)

    /// One hop: crouch, spring, stretch, tuck, reach for the ground, land. Loops cleanly.
    static let hop: PoseKeys = [
        (0, .crouch), (0.14, .crouch), (0.34, .leap), (0.6, .tuck), (0.84, .reach), (1, .crouch),
    ]
    /// Fraction of the hop spent on the ground before takeoff.
    static let takeoff: CGFloat = 0.16

    static func at(_ t: CGFloat, in keys: PoseKeys) -> Pose {
        guard let i = keys.lastIndex(where: { $0.at <= t }), i + 1 < keys.count else { return keys.last!.pose }
        let a = keys[i], b = keys[i + 1], u = (t - a.at) / (b.at - a.at)
        return a.pose.blend(b.pose, u * u * (3 - 2 * u))
    }

    func blend(_ o: Pose, _ t: CGFloat) -> Pose {
        func mix(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * t }
        func mix(_ a: CGPoint, _ b: CGPoint) -> CGPoint { CGPoint(x: mix(a.x, b.x), y: mix(a.y, b.y)) }
        return Pose(
            head: mix(head, o.head), chest: mix(chest, o.chest), hip: mix(hip, o.hip),
            nearPaw: mix(nearPaw, o.nearPaw), farPaw: mix(farPaw, o.farPaw),
            knee: mix(knee, o.knee), hindPaw: mix(hindPaw, o.hindPaw),
            tailBend: mix(tailBend, o.tailBend), tailTip: mix(tailTip, o.tailTip),
            farKnee: mix(farKnee, o.farKnee), farHindPaw: mix(farHindPaw, o.farHindPaw),
            tilt: mix(tilt, o.tilt), eye: mix(eye, o.eye),
            mouth: mix(mouth, o.mouth), pawOnFace: mix(pawOnFace, o.pawOnFace))
    }

    private static func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
}
