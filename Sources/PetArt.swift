import AppKit

/// The pets as a flat one-color glyph, drawn in code on a 100x100 canvas so there are no image files to load.
/// Details are cut-outs, like the system's own menu bar icons.
enum PetArt {
    enum Mood { case sit, alert, sleep }

    /// The menu bar version: just the head, tinted by macOS to match the other icons.
    static func icon(_ mood: Mood, size: CGFloat, species: Species) -> NSImage {
        let look = Look(species: species)
        let image = render(size) { context in
            let head = look.species.head, scale = min(1.45, 96 / max(head.width, head.height))
            context.translateBy(x: 50 - head.midX * scale, y: 50 - head.midY * scale)
            context.scaleBy(x: scale, y: scale)
            drawHead(look, eye: mood == .alert ? 14 : 10, closed: mood == .sleep, gap: 0)
        }
        image.isTemplate = true
        return image
    }

    /// Shown in the menu bar until someone is adopted.
    static func paw(size: CGFloat) -> NSImage {
        let image = render(size) { _ in
            NSColor.white.setFill()
            oval(50, 34, 46, 38).fill()
            for (x, y) in [(19.0, 55.0), (38, 75), (62, 75), (81, 55)] { oval(x, y, 18, 24).fill() }
        }
        image.isTemplate = true
        return image
    }

    /// The hopping version, seen from the side and facing left.
    static func body(_ pose: Pose, look: Look, size: CGFloat) -> NSImage {
        render(size) { draw(pose, look, in: $0) }
    }

    /// The same as pixels, for animation frames. Skips NSImage, which keeps extra copies around.
    static func frame(_ pose: Pose, look: Look, size: CGFloat, scale: CGFloat) -> CGImage? {
        let side = Int(size * scale)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        else { return nil }
        context.scaleBy(x: CGFloat(side) / 100, y: CGFloat(side) / 100)
        let previous = NSGraphicsContext.current
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        draw(pose, look, in: context)
        NSGraphicsContext.current = previous
        return context.makeImage()
    }

    private static func render(_ size: CGFloat, _ draw: @escaping (CGContext) -> Void) -> NSImage {
        NSImage(size: NSSize(width: size, height: size), flipped: false) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.scaleBy(x: size / 100, y: size / 100)
            // Keeps the cut-outs from erasing whatever is behind the cat.
            context.beginTransparencyLayer(auxiliaryInfo: nil)
            draw(context)
            context.endTransparencyLayer()
            return true
        }
    }

    private static func draw(_ p: Pose, _ look: Look, in context: CGContext) {
        look.color.set()
        drawTail(p, look)
        limb([p.hip, p.knee, p.hindPaw], 8.5)
        limb([p.hip, CGPoint(x: p.knee.x + p.farKnee.x, y: p.knee.y + p.farKnee.y),
              CGPoint(x: p.hindPaw.x + p.farHindPaw.x, y: p.hindPaw.y + p.farHindPaw.y)], 8)
        limb([p.chest, p.farPaw], 8)
        if p.pawOnFace <= 0.5 { limb([p.chest, p.nearPaw], 8.5) }
        // Torso: a round chest and a slightly bigger rump, joined by a belly.
        limb([p.chest, p.hip], 21)
        oval(p.chest.x, p.chest.y, 22, 22).fill()
        oval(p.hip.x, p.hip.y, 26, 26).fill()

        context.saveGState()
        context.translateBy(x: p.head.x, y: p.head.y)
        context.rotate(by: p.tilt)
        context.scaleBy(x: 0.54, y: 0.54)
        context.translateBy(x: -50, y: -62)
        drawHead(look, eye: p.eye, closed: p.eye < 5, mouth: p.mouth, gap: 7)
        context.restoreGState()
        if p.pawOnFace > 0.5 {
            // Bent at the elbow, with a gap to set it off from the face.
            let arm = [p.chest, CGPoint(x: (p.chest.x + p.nearPaw.x) / 2 - 5, y: (p.chest.y + p.nearPaw.y) / 2 - 4), p.nearPaw]
            erase { limb(arm, 12.5) }
            look.color.set()
            limb(arm, 8.5)
        }
    }

    private static func drawTail(_ p: Pose, _ look: Look) {
        /// A point part of the way out from the hip.
        func out(_ q: CGPoint, _ f: CGFloat) -> CGPoint { CGPoint(x: p.hip.x + (q.x - p.hip.x) * f, y: p.hip.y + (q.y - p.hip.y) * f) }
        switch look.species {
        case .cat: limb([p.hip, p.tailBend, p.tailTip], 6)
        case .dog: limb([p.hip, out(p.tailBend, 0.85), out(p.tailTip, 0.85)], 8)
        case .bunny:
            let puff = out(p.tailBend, 0.68)
            oval(puff.x, puff.y + 3, 15, 15).fill()
        case .fox:
            // A brush made of two smooth curves that meet in a point, fullest toward the tip.
            let tip = out(p.tailTip, 0.96), bend = out(p.tailBend, 0.86)
            let along = CGVector(dx: tip.x - p.hip.x, dy: tip.y - p.hip.y), length = max(1, hypot(along.dx, along.dy))
            let c = CGPoint(x: 2 * bend.x - (p.hip.x + tip.x) / 2 + along.dx * 0.12, y: 2 * bend.y - (p.hip.y + tip.y) / 2 + along.dy * 0.12)
            func edge(_ side: CGFloat) -> CGPoint { CGPoint(x: c.x - along.dy / length * side, y: c.y + along.dx / length * side) }
            func curve(_ path: NSBezierPath, from a: CGPoint, to b: CGPoint, by q: CGPoint) {
                path.curve(to: b, controlPoint1: CGPoint(x: (a.x + 2 * q.x) / 3, y: (a.y + 2 * q.y) / 3),
                           controlPoint2: CGPoint(x: (b.x + 2 * q.x) / 3, y: (b.y + 2 * q.y) / 3))
            }
            let brush = NSBezierPath()
            brush.move(to: p.hip)
            curve(brush, from: p.hip, to: tip, by: edge(15))
            curve(brush, from: tip, to: p.hip, by: edge(-15))
            brush.fill()
        }
    }

    private static func drawHead(_ look: Look, eye: CGFloat, closed: Bool, mouth: CGFloat = 0, gap: CGFloat) {
        /// `m` is -1 for the left side and 1 for the right.
        func shape(_ m: CGFloat, _ pts: [CGFloat]) -> NSBezierPath {
            let p = NSBezierPath()
            p.move(to: NSPoint(x: 50 + m * pts[0], y: pts[1]))
            for i in stride(from: 2, to: pts.count, by: 2) { p.line(to: NSPoint(x: 50 + m * pts[i], y: pts[i + 1])) }
            p.close()
            p.lineJoinStyle = .round
            return p
        }
        func bar(_ m: CGFloat, _ from: CGPoint, _ to: CGPoint, _ width: CGFloat) -> NSBezierPath {
            let line = CGMutablePath()
            line.move(to: CGPoint(x: 50 + m * from.x, y: from.y))
            line.addLine(to: CGPoint(x: 50 + m * to.x, y: to.y))
            return NSBezierPath(cgPath: line.copy(strokingWithWidth: width, lineCap: .round, lineJoin: .round, miterLimit: 1))
        }
        let pet = look.species
        let parts: [NSBezierPath]
        switch pet {
        case .cat:
            let ear: [CGFloat] = [29, 66, 25, 95, 6, 82]
            parts = [shape(-1, ear), shape(1, ear), oval(50, 62, 62, 46)]
        case .dog:
            parts = [oval(50, 63, 58, 48), oval(50, 50, 34, 24)]
        case .bunny:
            let from = CGPoint(x: 11, y: 78), to = CGPoint(x: 14, y: 111)
            parts = [bar(-1, from, to, 14), bar(1, from, to, 14), oval(50, 62, 58, 46)]
        case .fox:
            // Wide cheeks narrowing to a pointed chin.
            let face = NSBezierPath()
            face.move(to: NSPoint(x: 50, y: 84))
            face.curve(to: NSPoint(x: 15, y: 60), controlPoint1: NSPoint(x: 30, y: 84), controlPoint2: NSPoint(x: 19, y: 76))
            face.curve(to: NSPoint(x: 50, y: 35), controlPoint1: NSPoint(x: 28, y: 55), controlPoint2: NSPoint(x: 38, y: 35))
            face.curve(to: NSPoint(x: 85, y: 60), controlPoint1: NSPoint(x: 62, y: 35), controlPoint2: NSPoint(x: 72, y: 55))
            face.curve(to: NSPoint(x: 50, y: 84), controlPoint1: NSPoint(x: 81, y: 76), controlPoint2: NSPoint(x: 70, y: 84))
            let ear: [CGFloat] = [31, 66, 29, 99, 6, 81]
            parts = [shape(-1, ear), shape(1, ear), face]
        }
        if gap > 0 { erase { for p in parts { p.lineWidth = gap; p.stroke() } } }
        look.color.setFill()
        parts.forEach { $0.fill() }

        if pet == .dog {
            // Floppy ears lie over the head, so they need a gap of their own.
            let from = CGPoint(x: 25, y: 77), to = CGPoint(x: 30, y: 57)
            let ears = [bar(-1, from, to, 14), bar(1, from, to, 14)]
            erase { for e in ears { e.lineWidth = 7; e.stroke() } }
            look.color.setFill()
            ears.forEach { $0.fill() }
        }
        switch pet {
        case .cat: break
        case .dog: erase { oval(50, 53, 12, 8).fill() }
        case .bunny: erase { oval(50, 53, 7, 5).fill() }
        case .fox: erase { oval(50, 41, 9, 7).fill() }
        }
        let eyes: [CGFloat] = pet == .dog ? [39, 61] : [36, 64]
        let mouthY: CGFloat = pet == .cat ? 48 : pet == .fox ? 50 : 45
        if mouth > 0.1 { erase { oval(50, mouthY, 8 + 6 * mouth, (pet == .cat ? 13 : 9) * mouth).fill() } }
        for x in eyes {
            if closed {
                let lid = NSBezierPath()
                lid.move(to: NSPoint(x: x - 6, y: 61))
                lid.curve(to: NSPoint(x: x + 6, y: 61), controlPoint1: NSPoint(x: x - 3, y: 56), controlPoint2: NSPoint(x: x + 3, y: 56))
                lid.lineWidth = 5
                lid.lineCapStyle = .round
                erase { lid.stroke() }
            } else {
                erase { oval(x, 60, eye, eye * 1.25).fill() }
            }
        }
    }

    private static func oval(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> NSBezierPath {
        NSBezierPath(ovalIn: NSRect(x: x - w / 2, y: y - h / 2, width: w, height: h))
    }

    private static func erase(_ draw: () -> Void) {
        let context = NSGraphicsContext.current
        context?.compositingOperation = .clear
        draw()
        context?.compositingOperation = .sourceOver
    }

    /// A round-ended stroke; three points bend smoothly through the middle one.
    private static func limb(_ pts: [CGPoint], _ width: CGFloat) {
        let p = NSBezierPath()
        p.move(to: pts[0])
        if pts.count == 3 {
            // Quadratic curve that passes through the middle point at its halfway mark.
            let c = CGPoint(x: 2 * pts[1].x - (pts[0].x + pts[2].x) / 2, y: 2 * pts[1].y - (pts[0].y + pts[2].y) / 2)
            p.curve(to: pts[2],
                    controlPoint1: CGPoint(x: (pts[0].x + 2 * c.x) / 3, y: (pts[0].y + 2 * c.y) / 3),
                    controlPoint2: CGPoint(x: (pts[2].x + 2 * c.x) / 3, y: (pts[2].y + 2 * c.y) / 3))
        } else {
            p.line(to: pts[1])
        }
        p.lineWidth = width
        p.lineCapStyle = .round
        p.stroke()
    }
}
