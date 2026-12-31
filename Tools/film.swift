import AppKit

// Animates the short demo film from the pets themselves, as raw frames for ffmpeg. See Tools/film.sh.
@main enum Film {
    static let size = CGSize(width: 1440, height: 1080), fps = 60.0
    static let ink = Look.color(Look.black), gold = Look.color(0xFFCF56)
    static let orange = Look(species: .cat, rgb: 0xF2A154)
    static let link = CommandLine.arguments.count > 2 ? CommandLine.arguments[2] : ""

    // MARK: Timing

    static func clamp(_ x: Double) -> Double { min(1, max(0, x)) }
    /// How far `t` is from `a` to `b`, eased.
    static func ease(_ t: Double, _ a: Double, _ b: Double) -> CGFloat { let u = clamp((t - a) / (b - a)); return u * u * (3 - 2 * u) }
    /// Arrives with a little overshoot.
    static func pop(_ t: Double, _ a: Double, _ d: Double = 0.4) -> CGFloat {
        let u = clamp((t - a) / d) - 1
        return t < a ? 0 : 1 + 2.4 * u * u * u + 1.4 * u * u
    }

    // MARK: Drawing

    static var context: CGContext { NSGraphicsContext.current!.cgContext }
    static func scoped(_ draw: () -> Void) { NSGraphicsContext.saveGraphicsState(); draw(); NSGraphicsContext.restoreGraphicsState() }
    static func faded(_ alpha: CGFloat, _ draw: () -> Void) {
        guard alpha > 0.003 else { return }
        scoped { context.setAlpha(min(1, alpha)); context.beginTransparencyLayer(auxiliaryInfo: nil); draw(); context.endTransparencyLayer() }
    }
    static func around(_ p: CGPoint, scale: CGFloat = 1, turn: CGFloat = 0, _ draw: () -> Void) {
        scoped { context.translateBy(x: p.x, y: p.y); context.rotate(by: turn); context.scaleBy(x: scale, y: scale); draw() }
    }
    static func box(_ r: CGRect, _ radius: CGFloat, _ color: NSColor) { color.setFill(); NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius).fill() }
    static func shadow(_ color: CGColor, _ alpha: CGFloat, _ blur: CGFloat, _ y: CGFloat = 0) {
        context.setShadow(offset: CGSize(width: 0, height: y), blur: blur, color: color.copy(alpha: alpha))
    }
    static func futura(_ size: CGFloat) -> NSFont { .futura(size) }
    enum Side { case left, middle }
    static func words(_ s: String, _ font: NSFont, at p: CGPoint, _ color: NSColor = ink, _ side: Side = .middle) {
        let text = NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: color]), size = text.size()
        text.draw(at: CGPoint(x: side == .left ? p.x : p.x - size.width / 2, y: p.y - size.height / 2))
    }
    static func caption(_ s: String, _ t: Double, _ a: Double, _ b: Double) {
        let up = pop(t, a, 0.45)
        faded(ease(t, a, a + 0.2) * (1 - ease(t, b - 0.2, b))) { words(s, futura(58), at: CGPoint(x: 720, y: 985 - 24 * (1 - up))) }
    }

    /// `at` is the middle of the pet's canvas. Faces left unless flipped.
    static func pet(_ pose: Pose, _ look: Look, _ side: CGFloat, at p: CGPoint, flipped: Bool = false) {
        guard let image = PetArt.frame(pose, look: look, size: side, scale: 2) else { return }
        scoped {
            context.translateBy(x: p.x, y: p.y)
            if flipped { context.scaleBy(x: -1, y: 1) }
            shadow(look.shadow, 0.35, 7)
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: -side / 2, y: -side / 2, width: side, height: side))
        }
    }
    /// Drawn large first, which keeps the edges smooth when turned.
    static func picture(_ side: CGFloat, _ image: NSImage, at p: CGPoint, turn: CGFloat = 0, scale: CGFloat = 1) {
        let n = Int(side * 2)
        let c = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        scoped {
            NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
            image.draw(in: NSRect(x: 0, y: 0, width: n, height: n))
        }
        around(p, scale: scale, turn: turn) {
            context.interpolationQuality = .high
            context.draw(c.makeImage()!, in: CGRect(x: -side / 2, y: -side / 2, width: side, height: side))
        }
    }

    // MARK: The browser

    static let page = CGRect(x: 110, y: 70, width: 1220, height: 820)
    static let cross = CGPoint(x: 778, y: 858), perch = CGPoint(x: 1236, y: 140), petSide: CGFloat = 200

    /// `open` is how far the second tab is out.
    static func browser(open: CGFloat, showing feed: Bool, scroll: CGFloat, pressed: CGFloat = 0) {
        scoped { shadow(.black, 0.16, 30, -8); box(page, 22, .white) }
        scoped {
            NSBezierPath(roundedRect: page, xRadius: 22, yRadius: 22).addClip()
            box(CGRect(x: page.minX, y: page.maxY - 64, width: page.width, height: 64), 0, Look.color(0xE9E4DA))
            for (i, c) in [0xF26D64, 0xF5BE4F, 0x63C654].enumerated() {
                Look.color(c).setFill()
                NSBezierPath(ovalIn: CGRect(x: page.minX + 26 + 32 * CGFloat(i), y: page.maxY - 42, width: 19, height: 19)).fill()
            }
            func tab(_ x: CGFloat, _ width: CGFloat, _ name: String, active: Bool) {
                let r = CGRect(x: x, y: page.maxY - 64, width: width, height: 54)
                scoped {
                    NSBezierPath(rect: r).addClip()
                    if active { box(r.insetBy(dx: 0, dy: 0), 14, .white); box(CGRect(x: x, y: page.maxY - 64, width: width, height: 24), 0, .white) }
                    words(name, futura(23), at: CGPoint(x: x + 22, y: cross.y), active ? ink : ink.withAlphaComponent(0.5), .left)
                }
            }
            tab(240, 262, "Essay draft", active: !feed)
            if open > 0.01 {
                tab(506, 300 * open, "instagram.com", active: feed)
                if open > 0.95 {
                    let r: CGFloat = 16 - 4 * pressed
                    ink.withAlphaComponent(0.1 + 0.25 * pressed).setFill()
                    NSBezierPath(ovalIn: CGRect(x: cross.x - r, y: cross.y - r, width: r * 2, height: r * 2)).fill()
                    let x = NSBezierPath()
                    x.lineWidth = 3
                    x.lineCapStyle = .round
                    for m in [-1.0, 1] { x.move(to: CGPoint(x: cross.x - 5.5, y: cross.y - 5.5 * m)); x.line(to: CGPoint(x: cross.x + 5.5, y: cross.y + 5.5 * m)) }
                    ink.setStroke()
                    x.stroke()
                }
            }
            // The page itself.
            let inside = CGRect(x: page.minX, y: page.minY, width: page.width, height: page.height - 64)
            NSBezierPath(rect: inside).addClip()
            if feed {
                // Photo posts, one under the other.
                for i in 0..<5 {
                    let top = inside.maxY - 34 - CGFloat(i) * 610 + scroll, left: CGFloat = 490, wide: CGFloat = 460
                    guard top > inside.minY, top - 610 < inside.maxY else { continue }
                    Look.color(0xDAD6CE).setFill()
                    NSBezierPath(ovalIn: CGRect(x: left, y: top - 46, width: 46, height: 46)).fill()
                    box(CGRect(x: left + 60, y: top - 30, width: 150, height: 14), 7, Look.color(0xC9C4BA))
                    let photo = CGRect(x: left, y: top - 62 - 430, width: wide, height: 430)
                    scoped {
                        NSBezierPath(roundedRect: photo, xRadius: 18, yRadius: 18).addClip()
                        box(photo, 0, Look.color([0xCDE9DF, 0xD9CCF4, 0xFBE3A6, 0xF4C98B][i % 4]))
                        Look.color([0xFFF3CF, 0xFFFFFF, 0xFFFFFF, 0xFFF0DC][i % 4]).setFill()
                        NSBezierPath(ovalIn: CGRect(x: photo.maxX - 150, y: photo.maxY - 150, width: 84, height: 84)).fill()
                        Look.color([0xA9D6C6, 0xBBA7E8, 0xEDCB74, 0xE5AC62][i % 4]).setFill()
                        for (x, r) in [(110.0, 170.0), (350, 210)] { NSBezierPath(ovalIn: CGRect(x: photo.minX + x - r, y: photo.minY - r * 1.15, width: r * 2, height: r * 2)).fill() }
                    }
                    box(CGRect(x: left, y: photo.minY - 32, width: 300, height: 14), 7, Look.color(0xC9C4BA))
                    box(CGRect(x: left, y: photo.minY - 58, width: 400, height: 12), 6, Look.color(0xE6E2DA))
                }
            } else {
                words("Why I Always Finish on Time", futura(42), at: CGPoint(x: 300, y: 740), ink, .left)
                let widths: [CGFloat] = [820, 790, 835, 560, 0, 810, 836, 770, 400]
                for (i, w) in widths.enumerated() where w > 0 { box(CGRect(x: 300, y: 660 - CGFloat(i) * 42, width: w, height: 15), 7, Look.color(0xE3DFD6)) }
            }
        }
    }

    /// The app's own countdown card.
    static func notice(_ t: Double, from a: Double, seconds: Double, to end: Double) {
        guard t > a, t < end + 0.15 else { return }
        let left = max(0, seconds - (t - a)), n = Int(ceil(left)), card = CGRect(x: -330, y: -52, width: 660, height: 104)
        faded(ease(t, a, a + 0.15) * (1 - ease(t, end, end + 0.15))) {
            around(CGPoint(x: 720, y: 700 + 44 * (1 - pop(t, a, 0.5)))) {
                scoped { shadow(.black, 0.35, 16, -4); box(card, 30, orange.color) }
                let head = PetArt.icon(.sit, size: 62, species: .cat)
                NSImage(size: NSSize(width: 62, height: 62), flipped: false) { r in head.draw(in: r); ink.set(); r.fill(using: .sourceAtop); return true }
                    .draw(in: CGRect(x: card.minX + 24, y: -31, width: 62, height: 62))
                words("Miso is closing instagram.com", .systemFont(ofSize: 28, weight: .bold), at: CGPoint(x: card.minX + 108, y: 19), ink, .left)
                words("Click here or press ⌃Esc to ignore this tab", .systemFont(ofSize: 20.5, weight: .medium), at: CGPoint(x: card.minX + 108, y: -18), ink, .left)
                let c = CGPoint(x: card.maxX - 56, y: 0)
                for (part, alpha) in [(1.0, 0.2), (left / seconds, 1)] where part > 0.001 {
                    let ring = NSBezierPath()
                    ring.appendArc(withCenter: c, radius: 28, startAngle: 90, endAngle: 90 - 360 * part, clockwise: true)
                    ring.lineWidth = 5.5
                    ring.lineCapStyle = .round
                    ink.withAlphaComponent(alpha).setStroke()
                    ring.stroke()
                }
                words("\(max(1, n))", .monospacedDigitSystemFont(ofSize: 27, weight: .bold), at: c)
            }
        }
    }

    // MARK: The trip

    static let hover: CGPoint = {
        let paw = Pose.swat.nearPaw
        return CGPoint(x: cross.x - (paw.x - 50) / 100 * petSide, y: cross.y - (paw.y - 50) / 100 * petSide)
    }()
    static let hopTime = 0.42, hops = 3

    /// The same hops as in the app. Nil once he has arrived.
    static func travel(_ t: Double, _ a: CGPoint, _ b: CGPoint) -> (Pose, CGPoint)? {
        let h = Int(t / hopTime)
        guard t >= 0, h < hops else { return nil }
        let u = CGFloat(t / hopTime - Double(h)), air = max(0, (u - Pose.takeoff) / (1 - Pose.takeoff))
        func stop(_ i: Int) -> CGPoint { let f = CGFloat(i) / CGFloat(hops); return CGPoint(x: a.x + (b.x - a.x) * f, y: a.y + (b.y - a.y) * f) }
        let p = stop(h), q = stop(h + 1)
        return (Pose.at(u, in: Pose.hop), CGPoint(x: p.x + (q.x - p.x) * air, y: p.y + (q.y - p.y) * air + 75 * 4 * air * (1 - air)))
    }
    static func atHome(_ t: Double) -> Pose {
        let blink = t.truncatingRemainder(dividingBy: 2.3)
        return blink > 2.1 ? Pose.sit.with(eye: 0) : fmod(t, 1.6) > 0.8 ? Pose.sit.blend(Pose.sit.flickingTail, ease(fmod(t, 1.6), 0.8, 1.0) - ease(fmod(t, 1.6), 1.2, 1.5)) : .sit
    }
    static func bobbing(_ t: Double) -> Pose { Pose.hover.blend(.hoverHigh, CGFloat(0.5 - 0.5 * cos(t / 0.32 * .pi))) }

    static func bubble(_ s: String, at p: CGPoint, _ show: CGFloat) {
        guard show > 0.01 else { return }
        let text = NSAttributedString(string: s, attributes: [.font: NSFont.systemFont(ofSize: 32, weight: .bold), .foregroundColor: ink]), n = text.size()
        around(p, scale: show) {
            let r = CGRect(x: -n.width - 60, y: -n.height / 2 - 8, width: n.width + 40, height: n.height + 16)
            scoped {
                shadow(.black, 0.3, 6)
                let shape = NSBezierPath(roundedRect: r, xRadius: r.height / 2, yRadius: r.height / 2)
                context.beginTransparencyLayer(auxiliaryInfo: nil)
                orange.color.setFill()
                shape.fill()
                let tip = NSBezierPath()
                tip.move(to: CGPoint(x: r.maxX - 14, y: 8))
                tip.line(to: CGPoint(x: 0, y: r.minY + 4))
                tip.line(to: CGPoint(x: r.maxX - 26, y: r.minY + 2))
                tip.fill()
                context.endTransparencyLayer()
            }
            text.draw(at: CGPoint(x: r.minX + 20, y: -n.height / 2))
        }
    }

    // MARK: Scenes. Each runs on its own clock.

    /// A tab opens, and does not stay open.
    static func swat(_ t: Double) {
        let opened = 0.9, seen = 1.7, off = 2.2, arrive = off + hopTime * Double(hops), hit = 5.2, closed = hit + 0.1, back = closed + 0.75
        let feed = t > opened && t < closed
        browser(open: t < closed ? pop(t, opened, 0.25) : 1 - ease(t, closed, closed + 0.16), showing: feed,
                scroll: 330 * ease(t, 1.1, 2.0) + 300 * ease(t, 2.5, 3.2), pressed: ease(t, hit, hit + 0.06))
        caption("Open Instagram “for one quick thing”…", t, 0.15, 2.35)
        caption("…and your pet has other plans", t, 2.4, closed + 0.1)
        caption("Back to work.", t, closed + 0.15, length(0))
        notice(t, from: seen, seconds: 3.5, to: hit)
        if t < seen { pet(atHome(t), orange, petSide, at: perch) }
        else if t < off { pet(Pose.sit.blend(.startled, ease(t, seen, seen + 0.12)).blend(.crouch, ease(t, off - 0.16, off)), orange, petSide, at: perch) }
        else if let (pose, p) = travel(t - off, perch, hover) { pet(pose, orange, petSide, at: p) }
        else if t < hit - 0.1 { pet(t < arrive + 0.18 ? Pose.crouch.blend(.hover, ease(t, arrive, arrive + 0.18)) : bobbing(t - arrive - 0.18), orange, petSide, at: hover) }
        else if t < back - 0.12 {
            let up = Pose.hover.blend(.hoverHigh, ease(t, hit - 0.1, hit)), down = up.blend(.swat, ease(t, hit, hit + 0.08))
            pet(down.blend(.pleased, ease(t, closed + 0.2, closed + 0.36)), orange, petSide, at: hover)
        } else if t < back { pet(Pose.pleased.blend(.crouch, ease(t, back - 0.12, back)), orange, petSide, at: hover) }
        else if let (pose, p) = travel(t - back, hover, perch) { pet(pose, orange, petSide, at: p, flipped: true) }
        else { pet(atHome(t), orange, petSide, at: perch) }
    }

    /// The same again, but called off.
    static func callOff(_ t: Double) {
        let press = 1.7, back = press + 0.25
        browser(open: 1, showing: true, scroll: 120 + 260 * ease(t, 2.6, 3.6))
        caption("Actually need it? Call them off.", t, 0.1, length(1))
        notice(t + 1.4, from: 0, seconds: 5, to: press + 1.4)
        if t < press { pet(bobbing(t), orange, petSide, at: hover) }
        else if t < back { pet(Pose.hover.blend(.crouch, ease(t, press, back)), orange, petSide, at: hover) }
        else if let (pose, p) = travel(t - back, hover, perch) { pet(pose, orange, petSide, at: p, flipped: true) }
        else {
            pet(atHome(t), orange, petSide, at: perch)
            bubble("ok, I'll ignore it", at: CGPoint(x: perch.x - 78, y: perch.y + 16), pop(t, back + hopTime * Double(hops) + 0.1, 0.3))
        }
        let shown = pop(t, 0.7, 0.35), down = ease(t, press - 0.12, press) - ease(t, press + 0.16, press + 0.3)
        faded(1 - ease(t, press + 0.6, press + 0.85)) {
            around(CGPoint(x: 720, y: 330), scale: max(0.001, shown)) {
                for (x, w, name) in [(-112.0, 190.0, "control"), (104, 160, "esc")] {
                    let key = CGRect(x: x - w / 2, y: -62 - 12 * down, width: w, height: 124)
                    scoped { shadow(.black, 0.22, 20, -6); box(CGRect(x: key.minX, y: -76, width: w, height: 124), 24, Look.color(0x000005)) }
                    box(key, 24, ink)
                    words(name, futura(34), at: CGPoint(x: key.midX, y: key.midY), .white)
                }
            }
        }
    }

    /// Picking one, and writing the name on the charm.
    static func adopt(_ t: Double) {
        let picks: [(Double, Look)] = [(0, Look(species: .dog, rgb: Look.black)), (0.85, Look(species: .fox, rgb: 0x9A9CA8)),
                                       (1.7, Look(species: .cat, rgb: 0xF2A154)), (2.55, Look(species: .bunny, rgb: 0xBBA7E8))]
        let (since, look) = picks.last { $0.0 <= t }!
        caption("Adopt a cat, dog, bunny or fox", t, 0.1, 2.75)
        caption("Give them a name", t, 2.85, length(2))
        let wag = 0.13 * sin((t - since) * 2 * .pi / 0.66), shut = t - since > 1.5 && t - since < 1.64
        let squash = 1 + 0.07 * (1 - pop(t, since, 0.3))
        picture(620, PetArt.portrait(look, size: 620, wag: CGFloat(wag), blinking: shut), at: CGPoint(x: 738, y: 590), scale: squash)
        let start = 3.0, name = "Pickle", n = Int(max(0, (t - start - 0.45) / 0.13)), typed = String(name.prefix(n))
        guard t > start else {
            // Which one is picked.
            for (i, s) in [Species.dog, .fox, .cat, .bunny].enumerated() {
                let on = s == look.species, card = CGRect(x: 720 - 318 + CGFloat(i) * 164, y: 84, width: 144, height: 136)
                box(card, 26, on ? .white : ink.withAlphaComponent(0.05))
                if on { let edge = NSBezierPath(roundedRect: card, xRadius: 26, yRadius: 26); edge.lineWidth = 4; ink.setStroke(); edge.stroke() }
                let head = PetArt.icon(.sit, size: 88, species: s)
                NSImage(size: NSSize(width: 88, height: 88), flipped: false) { r in head.draw(in: r); ink.set(); r.fill(using: .sourceAtop); return true }
                    .draw(in: card.insetBy(dx: 28, dy: 24))
            }
            return
        }
        let swing = 0.14 * sin((t - start) * 9) * exp(-(t - start) * 1.7), font = futura(68)
        let wide = max(210, (typed as NSString).size(withAttributes: [.font: font]).width + 110)
        around(CGPoint(x: 720, y: 228), scale: max(0.001, pop(t, start, 0.35)), turn: CGFloat(swing)) {
            gold.set()
            let ring = NSBezierPath(ovalIn: CGRect(x: -15, y: -18, width: 30, height: 30))
            ring.lineWidth = 9
            ring.stroke()
            box(CGRect(x: -wide / 2, y: -146, width: wide, height: 130), 65, gold)
            words(typed, font, at: CGPoint(x: 0, y: -81))
            let width = (typed as NSString).size(withAttributes: [.font: font]).width
            if fmod(t, 0.8) < 0.5 || n < name.count { box(CGRect(x: width / 2 + 5, y: -112, width: 5, height: 62), 2, ink) }
        }
    }

    static let crew = [Look(species: .cat, rgb: 0xF2A154), Look(species: .dog, rgb: Look.black), Look(species: .bunny, rgb: 0xBBA7E8), Look(species: .fox, rgb: 0x9A9CA8)]

    /// Mission Control, where nothing weighs anything.
    static func float(_ t: Double) {
        caption("They float in Mission Control", t, 0.1, length(3))
        let small = ease(t, 0.1, 0.6)
        for (i, r) in [CGRect(x: 170, y: 520, width: 500, height: 330), CGRect(x: 770, y: 520, width: 500, height: 330),
                       CGRect(x: 170, y: 130, width: 500, height: 330), CGRect(x: 770, y: 130, width: 500, height: 330)].enumerated() {
            around(CGPoint(x: r.midX, y: r.midY), scale: 1.12 - 0.12 * small) {
                let w = CGRect(x: -r.width / 2, y: -r.height / 2, width: r.width, height: r.height)
                scoped { shadow(.black, 0.14, 20, -5); box(w, 16, .white) }
                scoped {
                    NSBezierPath(roundedRect: w, xRadius: 16, yRadius: 16).addClip()
                    box(CGRect(x: w.minX, y: w.maxY - 34, width: w.width, height: 34), 0, Look.color(0xE9E4DA))
                    for j in 0..<3 { box(CGRect(x: w.minX + 14 + 18 * CGFloat(j), y: w.maxY - 22, width: 10, height: 10), 5, Look.color(0xCFC9BD)) }
                    for j in 0..<5 { box(CGRect(x: w.minX + 40, y: w.maxY - 90 - 42 * CGFloat(j), width: [380, 420, 300, 400, 220][(j + i) % 5], height: 14), 7, Look.color(0xEAE6DE)) }
                }
            }
        }
        // Where each one drifts, how it is turned, and its own speed for rising, bobbing and spinning.
        let homes: [(CGFloat, CGFloat, CGFloat, Double, Double, Double)] = [
            (330, 640, 0.4, 0.9, 2.1, 0.34), (1130, 730, -0.5, 1.6, 1.2, -0.2), (470, 250, -2.7, 0.65, 1.6, 0.16), (1010, 330, 2.4, 1.2, 0.8, -0.42)]
        for (i, look) in crew.enumerated() {
            let (x, y, turn, rise, bob, roll) = homes[i], wait = [0.3, 0.1, 0.45, 0.2][i], lift = ease(t, wait, wait + rise), phase = Double(i) * 1.7
            let p = CGPoint(x: x + 30 * sin(t * (2.2 - bob) + phase), y: 150 + (y - 150) * lift + 38 * lift * sin(t * bob + phase))
            let spin = turn * lift + CGFloat(t * roll)
            scoped { shadow(look.shadow, 0.25, 9); picture(290, PetArt.floating(look, size: 290, wave: CGFloat(sin(t * (1.9 + bob) + phase))), at: p, turn: spin) }
        }
    }

    static func end(_ t: Double) {
        for (i, look) in crew.enumerated() {
            let up = pop(t, 0.05 + 0.1 * Double(i), 0.4), wag = 0.13 * sin(t * 2 * .pi / 0.66 + Double(i)), shut = abs(t - 2 - 0.15 * Double(i)) < 0.07
            guard up > 0.01 else { continue }
            picture(330, PetArt.portrait(look, size: 330, wag: CGFloat(wag), blinking: shut), at: CGPoint(x: 252 + CGFloat(i) * 318, y: 720 - 60 * (1 - up)), scale: max(0.01, up))
        }
        faded(ease(t, 0.45, 0.7)) { words("Mac Pet", futura(150), at: CGPoint(x: 720, y: 420)) }
        faded(ease(t, 0.75, 1.0)) { words("Free, tiny, and about 11 MB of memory", futura(46), at: CGPoint(x: 720, y: 285)) }
        faded(ease(t, 1.0, 1.25)) { if !link.isEmpty { words(link, futura(40), at: CGPoint(x: 720, y: 190), ink.withAlphaComponent(0.55)) } }
    }

    static let scenes: [(Double, (Double) -> Void)] = [(8.4, swat), (4.9, callOff), (5.0, adopt), (4.2, float), (4.3, end)]
    static func length(_ i: Int) -> Double { [8.4, 4.9, 5.0, 4.2, 4.3][i] }

    static func draw(_ t: Double) {
        Look.paper.setFill()
        NSRect(origin: .zero, size: size).fill()
        var start = 0.0
        for (i, (long, scene)) in scenes.enumerated() {
            let last = i == scenes.count - 1
            if t < start + long || last {
                let u = t - start
                faded(i == 0 ? 1 : ease(u, 0, 0.18)) { scene(u) }
                return
            }
            start += long
        }
    }

    /// `film -` writes every frame to standard output; `film <file.png>` draws one sheet of stills.
    static func main() {
        let total = scenes.map(\.0).reduce(0, +)
        func canvas(_ w: Int, _ h: Int) -> CGContext {
            CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
        }
        let c = canvas(Int(size.width), Int(size.height))
        NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
        if CommandLine.arguments[1] == "-" {
            for i in 0..<Int(total * fps) {
                autoreleasepool { draw(Double(i) / fps) }
                FileHandle.standardOutput.write(Data(bytes: c.data!, count: c.bytesPerRow * c.height))
            }
        } else {
            let times = CommandLine.arguments[3].split(separator: ",").map { Double($0)! }, rows = (times.count + 3) / 4
            let sheet = canvas(4 * 480, rows * 360)
            sheet.interpolationQuality = .high
            for (i, t) in times.enumerated() { draw(t); sheet.draw(c.makeImage()!, in: CGRect(x: (i % 4) * 480, y: (rows - 1 - i / 4) * 360, width: 476, height: 356)) }
            try! NSBitmapImageRep(cgImage: sheet.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
        }
    }
}
