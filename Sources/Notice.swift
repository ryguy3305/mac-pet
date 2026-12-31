import AppKit
import QuartzCore

/// The warning, on the page that is about to close: who is coming, for what, and how long is left.
/// Click it to call them off. Drawn as pictures, since text fields would cost memory for good.
final class Notice {
    private static let margin: CGFloat = 16, height: CGFloat = 60, widest: CGFloat = 340
    private let window: NSPanel

    /// `page` is the window about to be closed, in Cocoa screen coordinates.
    init(_ title: String, detail: String, look: Look, over page: CGRect, seconds: Int, onClick: @escaping () -> Void) {
        let ink = look.rgb == Look.black ? NSColor.white : Look.color(Look.black)
        let cut = NSMutableParagraphStyle()
        cut.lineBreakMode = .byTruncatingMiddle
        let top = NSAttributedString(string: title, attributes: [
            .font: NSFont.systemFont(ofSize: 16, weight: .bold), .foregroundColor: ink, .paragraphStyle: cut])
        let bottom = NSAttributedString(string: detail, attributes: [
            .font: NSFont.systemFont(ofSize: 12.5, weight: .medium), .foregroundColor: ink, .paragraphStyle: cut])
        let textWidth = min(Self.widest, ceil(max(top.size().width, bottom.size().width)) + 2)
        let card = CGRect(x: Self.margin, y: Self.margin, width: 62 + textWidth + 64, height: Self.height)
        let size = CGSize(width: card.maxX + Self.margin, height: card.maxY + Self.margin)

        // Near the top of the page, below the browser's own bars, and always on the screen.
        let middle = CGPoint(x: page.midX, y: page.midY)
        let area = (NSScreen.screens.first { $0.frame.contains(middle) } ?? NSScreen.screens.first)?.visibleFrame ?? page
        let x = min(max(page.midX - size.width / 2, area.minX), area.maxX - size.width)
        let y = min(max(page.maxY - 115 - size.height, area.minY), area.maxY - size.height)
        window = NSPanel(contentRect: NSRect(origin: CGPoint(x: x.rounded(), y: y.rounded()), size: size),
                         styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.hidesOnDeactivate = false
        window.level = .statusBar
        window.animationBehavior = .none
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        let view = NoticeView(frame: NSRect(origin: .zero, size: size))
        view.wantsLayer = true
        view.onClick = onClick
        view.setAccessibilityElement(true)
        view.setAccessibilityRole(.button)
        view.setAccessibilityLabel("\(title). \(detail)")
        window.contentView = view

        let scale = NSScreen.screens.map(\.backingScaleFactor).max() ?? 2
        func picture(_ size: CGSize, _ draw: @escaping () -> Void) -> CGImage? {
            var rect = CGRect(x: 0, y: 0, width: size.width * scale, height: size.height * scale)
            return NSImage(size: size, flipped: false) { _ in draw(); return true }.cgImage(forProposedRect: &rect, context: nil, hints: nil)
        }

        let layer = CALayer()
        layer.frame = view.bounds
        layer.contents = picture(size) {
            look.color.setFill()
            NSBezierPath(roundedRect: card, xRadius: 18, yRadius: 18).fill()
            let head = PetArt.icon(.sit, size: 36, species: look.species)
            NSImage(size: NSSize(width: 36, height: 36), flipped: false) { r in
                head.draw(in: r)
                ink.set()
                r.fill(using: .sourceAtop)
                return true
            }.draw(in: NSRect(x: card.minX + 14, y: card.midY - 18, width: 36, height: 36))
            top.draw(in: NSRect(x: card.minX + 62, y: card.midY - 1, width: textWidth, height: 21))
            bottom.draw(in: NSRect(x: card.minX + 62, y: card.midY - 20, width: textWidth, height: 17))
        }
        layer.shadowColor = look.shadow
        layer.shadowOpacity = 0.5
        layer.shadowRadius = 7
        layer.shadowOffset = CGSize(width: 0, height: -2)
        view.layer?.addSublayer(layer)

        // The seconds left, inside a ring that runs out. Core Animation counts, so no timer is needed.
        let dial = CGRect(x: card.maxX - 50, y: card.midY - 18, width: 36, height: 36)
        let circle = CGMutablePath()
        circle.addArc(center: CGPoint(x: dial.midX, y: dial.midY), radius: 16, startAngle: .pi / 2, endAngle: -.pi * 1.5, clockwise: true)
        for faint in [true, false] {
            let ring = CAShapeLayer()
            ring.path = circle
            ring.fillColor = nil
            ring.strokeColor = ink.withAlphaComponent(faint ? 0.2 : 1).cgColor
            ring.lineWidth = 3
            ring.lineCap = .round
            layer.addSublayer(ring)
            if faint { continue }
            ring.strokeEnd = 0
            let drain = CABasicAnimation(keyPath: "strokeEnd")
            drain.fromValue = 1
            drain.toValue = 0
            drain.duration = Double(seconds)
            ring.add(drain, forKey: "drain")
        }
        let numbers = (1...max(1, seconds)).reversed().compactMap { n in
            picture(dial.size) {
                let text = NSAttributedString(string: "\(n)", attributes: [
                    .font: NSFont.monospacedDigitSystemFont(ofSize: 15, weight: .bold), .foregroundColor: ink])
                text.draw(at: NSPoint(x: 18 - text.size().width / 2, y: 18 - text.size().height / 2))
            }
        }
        let number = CALayer()
        number.frame = dial
        number.contents = numbers.last
        layer.addSublayer(number)
        let count = CAKeyframeAnimation(keyPath: "contents")
        count.values = numbers
        count.keyTimes = (0...numbers.count).map { NSNumber(value: Double($0) / Double(numbers.count)) }
        count.calculationMode = .discrete
        count.duration = Double(seconds)
        number.add(count, forKey: "count")

        let fall = CASpringAnimation(keyPath: "transform.translation.y")
        fall.fromValue = 26
        fall.toValue = 0
        fall.damping = 14
        fall.stiffness = 260
        fall.duration = fall.settlingDuration
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0
        fade.duration = 0.15
        layer.add(fall, forKey: "fall")
        layer.add(fade, forKey: "fade")
        window.orderFrontRegardless()
    }

    deinit { window.orderOut(nil) }
}

private final class NoticeView: NSView {
    var onClick = {}
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) { click() }
    }
    override func accessibilityPerformPress() -> Bool { click(); return true }
    /// After the event is dealt with, since clicking takes this view away.
    private func click() { DispatchQueue.main.async(execute: onClick) }
}
