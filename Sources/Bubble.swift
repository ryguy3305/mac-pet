import AppKit
import QuartzCore

/// A little "meow" beside his face: one flat shape with the word cut out. Exists only while it shows.
/// Lets clicks through unless it has something to do with them.
final class Bubble {
    private let window: NSPanel

    /// `mouth` is in screen points; `direction` is -1 to sit to its left, 1 to its right. `title` goes above, larger.
    init(_ word: String, title: String? = nil, look: Look, mouth: CGPoint, direction: CGFloat, catSize: CGFloat, duration: Double, onClick: (() -> Void)? = nil) {
        let font = NSFont.systemFont(ofSize: max(10, catSize * 0.2), weight: .bold)
        let middle = NSMutableParagraphStyle()
        middle.alignment = .center
        let text = NSMutableAttributedString(string: word, attributes: [.font: font, .paragraphStyle: middle])
        if let title {
            text.insert(NSAttributedString(string: title + "\n", attributes: [
                .font: NSFont.systemFont(ofSize: max(20, catSize * 0.44), weight: .bold), .paragraphStyle: middle]), at: 0)
        }
        let inner = text.size(), tip = catSize * 0.09, pad: CGFloat = 5
        let box = CGSize(width: ceil(inner.width) + 14, height: ceil(inner.height) + 5)
        let size = NSSize(width: box.width + tip + 2 * pad, height: box.height + 2 * pad)
        let color = look.color
        let image = NSImage(size: size, flipped: false) { _ in
            let left = direction < 0
            let rect = NSRect(x: left ? pad : pad + tip, y: pad, width: box.width, height: box.height)
            color.setFill()
            let round = min(box.height / 2, 14)
            NSBezierPath(roundedRect: rect, xRadius: round, yRadius: round).fill()
            let edge = left ? rect.maxX : rect.minX, out: CGFloat = left ? 1 : -1
            let tail = NSBezierPath()
            tail.move(to: NSPoint(x: edge - out * 6, y: min(rect.midY, rect.minY + 11) + 3))
            tail.line(to: NSPoint(x: edge + out * tip, y: rect.minY))
            tail.line(to: NSPoint(x: edge - out * 9, y: rect.minY + 1))
            tail.fill()
            NSGraphicsContext.current?.cgContext.setBlendMode(.destinationOut)
            text.draw(in: NSRect(x: rect.midX - ceil(inner.width) / 2, y: rect.midY - inner.height / 2, width: ceil(inner.width), height: inner.height))
            return true
        }

        window = NSPanel(contentRect: NSRect(x: direction < 0 ? mouth.x - size.width : mouth.x, y: mouth.y - pad,
                                              width: size.width, height: size.height),
                         styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = onClick == nil
        window.hidesOnDeactivate = false
        window.level = .floating
        window.animationBehavior = .none
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        let view = BubbleView(frame: NSRect(origin: .zero, size: size))
        view.onClick = onClick ?? {}
        view.wantsLayer = true
        window.contentView = view

        let layer = CALayer()
        let scale = window.backingScaleFactor
        var rect = CGRect(x: 0, y: 0, width: size.width * scale, height: size.height * scale)
        layer.contents = image.cgImage(forProposedRect: &rect, context: nil, hints: nil)
        layer.frame = view.bounds
        look.addEdge(to: layer)
        layer.opacity = duration.isFinite ? 0 : 1 // stays until it is let go of
        view.layer?.addSublayer(layer)
        window.orderFrontRegardless()

        guard duration.isFinite else {
            let appear = CABasicAnimation(keyPath: "opacity")
            appear.fromValue = 0
            appear.duration = 0.2
            layer.add(appear, forKey: "show")
            return
        }
        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = [0, 1, 1, 0]
        fade.keyTimes = [0, NSNumber(value: 0.13 / duration), NSNumber(value: 1 - 0.26 / duration), 1]
        let rise = CABasicAnimation(keyPath: "transform.translation.y")
        rise.fromValue = -3
        rise.toValue = 3
        let both = CAAnimationGroup()
        both.animations = [fade, rise]
        both.duration = duration
        layer.add(both, forKey: "show")
    }

    deinit { window.orderOut(nil) }
}

private final class BubbleView: NSView {
    var onClick = {}
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) { DispatchQueue.main.async(execute: onClick) }
}
