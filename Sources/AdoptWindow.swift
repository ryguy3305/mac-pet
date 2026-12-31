import AppKit

/// Adopting a pet in three steps: animal, color, name. Also used to change those later.
/// Runs in a process of its own, like the blocklist window, so its memory all comes back.
final class AdoptWindow: NSObject, NSWindowDelegate, NSTextFieldDelegate {
    static let adoptFlag = "--adopt", editFlag = "--edit-pet"
    private static let names = ["Miso", "Biscuit", "Pepper", "Clover", "Waffles", "Juniper", "Pickle", "Noodle", "Olive", "Tofu", "Maple", "Bean"]

    private let window: NSWindow
    private let stage = Portrait()
    private let dots = StepDots()
    private let question = NSTextField(labelWithString: "")
    private let choices = NSStackView()
    private let back = PillButton("Back", strong: false), next = PillButton("Next", strong: true)
    private let charm = Charm()
    private var field: NSTextField { charm.field }
    private var pet: Pet
    private let isNew: Bool
    private var step = 0

    static func runAsApp(editing id: String?) -> Never {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.mainMenu = SettingsWindow.editMenu()
        let adopt = AdoptWindow(editing: (Pet.saved ?? []).first { $0.id == id })
        app.activate(ignoringOtherApps: true)
        adopt.window.makeKeyAndOrderFront(nil)
        withExtendedLifetime(adopt) { app.run() }
        exit(0)
    }

    private init(editing old: Pet?) {
        pet = old ?? Pet()
        isNew = old == nil
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 420, height: 470),
                          styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: true)
        super.init()
        window.title = old.map { "Edit \($0.name)" } ?? "Adopt a Pet"
        window.appearance = NSAppearance(named: .aqua) // the window is as light at night
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.delegate = self

        question.font = .futura(24)
        question.textColor = Look.color(Look.black)
        field.delegate = self
        field.stringValue = pet.name
        charm.fit()
        back.target = self
        back.action = #selector(goBack)
        next.target = self
        next.action = #selector(goNext)
        next.keyEquivalent = "\r"
        let bar = NSView()
        for v in [back, dots, next] {
            v.translatesAutoresizingMaskIntoConstraints = false
            bar.addSubview(v)
            v.centerYAnchor.constraint(equalTo: bar.centerYAnchor).isActive = true
        }
        let stack = NSStackView(views: [stage, question, choices, bar])
        stack.orientation = .vertical
        stack.spacing = 18
        stack.setCustomSpacing(6, after: question)
        stack.setCustomSpacing(10, after: choices)
        stack.edgeInsets = NSEdgeInsets(top: 36, left: 24, bottom: 20, right: 24)
        stack.wantsLayer = true
        stack.layer?.backgroundColor = Look.paper.cgColor
        window.contentView = stack
        NSLayoutConstraint.activate([
            stage.widthAnchor.constraint(equalToConstant: Portrait.side),
            stage.heightAnchor.constraint(equalToConstant: Portrait.side),
            choices.heightAnchor.constraint(equalToConstant: 116), // the charm and its button; cards sit in the middle
            bar.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -48),
            bar.heightAnchor.constraint(equalToConstant: 34),
            back.leadingAnchor.constraint(equalTo: bar.leadingAnchor),
            next.trailingAnchor.constraint(equalTo: bar.trailingAnchor),
            dots.centerXAnchor.constraint(equalTo: bar.centerXAnchor),
            dots.widthAnchor.constraint(equalToConstant: 44),
            dots.heightAnchor.constraint(equalToConstant: 8),
            stack.widthAnchor.constraint(equalToConstant: 420),
        ])
        window.layoutIfNeeded()
        window.center()
        showStep()
    }

    func windowWillClose(_ notification: Notification) { exit(0) }

    private func showStep() {
        choices.arrangedSubviews.forEach { $0.removeFromSuperview() }
        choices.orientation = step < 2 ? .horizontal : .vertical
        choices.alignment = step < 2 ? .centerY : .centerX
        choices.spacing = step < 2 ? 10 : 8
        // As wide as the cards, so they stay centered. Stacked, that would stretch the button to the charm's width.
        choices.setHuggingPriority(step < 2 ? .required : .defaultLow, for: .horizontal)
        let animal = pet.look.species.name.lowercased()
        switch step {
        case 0:
            question.stringValue = isNew ? "Who would you like to adopt?" : "What kind of animal is \(pet.name)?"
            for s in Species.allCases {
                let card = ChoiceButton(s.name, .animal(s), chosen: s == pet.look.species)
                add(card, tag: s.rawValue, #selector(pickSpecies))
            }
        case 1:
            question.stringValue = "What color is your \(animal)?"
            for c in Look.colors {
                add(ChoiceButton(c.name, .color(c.value), chosen: c.value == pet.look.rgb), tag: c.value, #selector(pickColor))
            }
        default:
            question.stringValue = "What's your \(animal)'s name?"
            choices.addArrangedSubview(charm)
            let surprise = PillButton("Surprise Me", strong: false)
            surprise.target = self
            surprise.action = #selector(suggestName)
            choices.addArrangedSubview(surprise)
            window.makeFirstResponder(field)
            charm.swing()
        }
        back.isHidden = step == 0
        dots.step = step
        next.title = step < 2 ? "Next" : isNew ? "Adopt" : "Save"
        next.isEnabled = step < 2 || !typedName.isEmpty
        stage.show(pet.look)
    }

    private func add(_ button: ChoiceButton, tag: Int, _ action: Selector) {
        button.tag = tag
        button.target = self
        button.action = action
        choices.addArrangedSubview(button)
    }

    @objc private func pickSpecies(_ sender: NSButton) {
        pet.look.species = Species(rawValue: sender.tag) ?? .cat
        choose(sender)
    }

    @objc private func pickColor(_ sender: NSButton) {
        pet.look.rgb = sender.tag
        choose(sender)
    }

    /// Keeps the cards and only moves the outline, so quick clicks always land.
    private func choose(_ card: NSButton) {
        for case let c as ChoiceButton in choices.arrangedSubviews { c.chosen = c === card }
        stage.show(pet.look)
    }

    @objc private func suggestName() {
        let taken = Set((Pet.saved ?? []).map(\.name) + [typedName])
        field.stringValue = Self.names.filter { !taken.contains($0) }.randomElement() ?? "Miso"
        charm.fit()
        field.selectText(nil) // so typing replaces it
        charm.swing()
        next.isEnabled = true
    }

    private var typedName: String {
        String(field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Pet.longestName))
    }

    func controlTextDidChange(_ obj: Notification) {
        let typing = (field.currentEditor() as? NSTextView)?.hasMarkedText() ?? false
        if !typing, field.stringValue.count > Pet.longestName { field.stringValue = String(field.stringValue.prefix(Pet.longestName)) }
        charm.fit()
        next.isEnabled = !typedName.isEmpty
    }

    @objc private func goBack() {
        step -= 1
        showStep()
    }

    @objc private func goNext() {
        guard step == 2 else {
            step += 1
            return showStep()
        }
        guard !typedName.isEmpty else { return }
        pet.name = typedName
        var all = Pet.saved ?? []
        if let i = all.firstIndex(where: { $0.id == pet.id }) { all[i] = pet } else if isNew { all.append(pet) }
        Pet.saved = all
        exit(0)
    }
}

/// The pet, large. Wags and blinks when it changes.
private final class Portrait: NSView {
    static let side: CGFloat = 196
    private let picture = CALayer()
    private var look: Look?

    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: Self.side, height: Self.side))
        wantsLayer = true
        picture.frame = bounds
        layer?.addSublayer(picture)
    }

    required init?(coder: NSCoder) { nil }

    /// The new pet shows at once. Its wag is drawn after that, a picture at a time, so it never holds up a click.
    func show(_ new: Look) {
        guard new != look else { return }
        look = new
        let still = Self.frame(new)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        picture.removeAnimation(forKey: "play")
        picture.contents = still
        CATransaction.commit()
        if let still { prepare(new, [still]) }
    }

    /// Collects the pet at rest, with its eyes shut, and then with its tail from one side to the other.
    private func prepare(_ new: Look, _ frames: [CGImage]) {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.look == new else { return } // another pet was picked meanwhile
            let n = frames.count
            guard n < 15 else { return self.play(frames) }
            let next = n == 1 ? Self.frame(new, blinking: true) : Self.frame(new, wag: sin(CGFloat(n - 8) / 12 * .pi) * 0.13)
            if let next { self.prepare(new, frames + [next]) }
        }
    }

    private func play(_ frames: [CGImage]) {
        // The tail swings evenly, so most positions come up more than once.
        let still = frames[0], half = Array(frames[2...])
        let swing = Array(half[6...12]) + half[0...11].reversed() + half[1...5]
        let play = CAKeyframeAnimation(keyPath: "contents")
        play.values = swing + swing + Array(repeating: still, count: 8) + Array(repeating: frames[1], count: 5) + [still]
        play.calculationMode = .discrete
        play.duration = Double(play.values!.count) / 36
        picture.add(play, forKey: "play")
    }

    private static func frame(_ look: Look, wag: CGFloat = 0, blinking: Bool = false) -> CGImage? {
        let whole = CGRect(x: 0, y: 0, width: side * 2, height: side * 2)
        func image(_ draw: (CGContext) -> Void) -> CGImage? {
            guard let context = CGContext(data: nil, width: Int(whole.width), height: Int(whole.height), bitsPerComponent: 8, bytesPerRow: 0,
                                          space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
            draw(context)
            NSGraphicsContext.restoreGraphicsState()
            return context.makeImage()
        }
        func pet(_ look: Look, solid: Bool) { PetArt.portrait(look, size: whole.width, wag: wag, blinking: blinking, solid: solid).draw(in: whole) }
        guard look.rgb == 0xFFFFFF else { return image { _ in pet(look, solid: false) } }
        // White on off-white needs an outline: the same shape in black, spread a little to every side.
        var ink = look
        ink.rgb = Look.black
        guard let shape = image({ _ in pet(ink, solid: true) }) else { return nil }
        return image { context in
            for (x, y) in [(4, 0), (-4, 0), (0, 4), (0, -4), (3, 3), (3, -3), (-3, 3), (-3, -3), (4, 2), (4, -2), (-4, 2), (-4, -2), (2, 4), (2, -4), (-2, 4), (-2, -4)] {
                context.draw(shape, in: whole.offsetBy(dx: CGFloat(x), dy: CGFloat(y))) // by whole pixels, which is quick
            }
            pet(look, solid: false)
        }
    }
}

/// A collar charm, with the name written on it.
private final class Charm: NSView {
    private static let gold = Look.color(0xFFCF56)
    private static let size = CGSize(width: 280, height: 74), tall: CGFloat = 58
    private var wide: CGFloat = 0
    let field = NSTextField()

    init() {
        super.init(frame: NSRect(origin: .zero, size: Self.size))
        widthAnchor.constraint(equalToConstant: Self.size.width).isActive = true
        heightAnchor.constraint(equalToConstant: Self.size.height).isActive = true
        wantsLayer = true
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.alignment = .center
        field.textColor = Look.color(Look.black)
        field.placeholderAttributedString = {
            let middle = NSMutableParagraphStyle()
            middle.alignment = .center
            return NSAttributedString(string: "Name", attributes: [
                .font: NSFont.futura(30), .foregroundColor: Look.color(Look.black).withAlphaComponent(0.35), .paragraphStyle: middle])
        }()
        field.cell?.isScrollable = true
        field.setAccessibilityLabel("Name")
        addSubview(field)
    }

    required init?(coder: NSCoder) { nil }

    override func draw(_ dirtyRect: NSRect) {
        let tag = NSBezierPath(roundedRect: NSRect(x: bounds.midX - wide / 2, y: 1, width: wide, height: Self.tall), xRadius: Self.tall / 2, yRadius: Self.tall / 2)
        let ring = NSBezierPath(ovalIn: NSRect(x: bounds.midX - 7, y: Self.tall - 1, width: 14, height: 14))
        Self.gold.set()
        ring.lineWidth = 4
        ring.stroke()
        tag.fill()
    }

    /// Grows with the name, and past a point shrinks the writing instead.
    func fit() {
        let name = field.stringValue.isEmpty ? "Name" : field.stringValue
        func width(_ size: CGFloat) -> CGFloat { ceil((name as NSString).size(withAttributes: [.font: NSFont.futura(size)]).width) }
        var size: CGFloat = 30
        while size > 9, width(size) > bounds.width - 48 { size -= 1 }
        wide = min(bounds.width, max(92, width(size) + 48))
        field.font = .futura(size)
        let height = ceil(field.cell?.cellSize.height ?? 38)
        field.frame = NSRect(x: bounds.midX - wide / 2 + 14, y: 1 + (Self.tall - height) / 2, width: wide - 28, height: height)
        needsDisplay = true
    }

    /// Clicking anywhere on it is clicking the name.
    override func mouseDown(with event: NSEvent) { window?.makeFirstResponder(field) }

    func swing() {
        let hook = CGPoint(x: bounds.midX, y: bounds.height - 9)
        let swing = CAKeyframeAnimation(keyPath: "transform")
        swing.values = (0...40).map { i in
            let t = CGFloat(i) / 40, angle = 0.13 * sin(t * 5 * .pi) * (1 - t) * (1 - t)
            let anchor = layer.map { CGPoint(x: $0.anchorPoint.x * bounds.width, y: $0.anchorPoint.y * bounds.height) } ?? .zero
            let x = hook.x - anchor.x, y = hook.y - anchor.y
            return NSValue(caTransform3D: CATransform3DTranslate(CATransform3DRotate(CATransform3DMakeTranslation(x, y, 0), angle, 0, 0, 1), -x, -y, 0))
        }
        swing.duration = 1.1
        layer?.add(swing, forKey: "swing")
    }
}

/// Dark for the main button, pale for the others.
private final class PillButton: NSButton {
    private let strong: Bool

    init(_ name: String, strong: Bool) {
        self.strong = strong
        super.init(frame: .zero)
        title = name
        isBordered = false
        setButtonType(.momentaryChange)
    }

    required init?(coder: NSCoder) { nil }

    private var label: NSAttributedString {
        NSAttributedString(string: title, attributes: [
            .font: NSFont.futura(15), .foregroundColor: strong ? NSColor.white : Look.color(Look.black),
        ])
    }
    override var intrinsicContentSize: NSSize { NSSize(width: ceil(label.size().width) + 36, height: 34) }
    override var title: String { didSet { invalidateIntrinsicContentSize() } }
    override var focusRingMaskBounds: NSRect { bounds }
    override func drawFocusRingMask() { NSBezierPath(roundedRect: bounds, xRadius: 17, yRadius: 17).fill() }

    override func draw(_ dirtyRect: NSRect) {
        let fill = strong ? Look.color(Look.black).withAlphaComponent(!isEnabled ? 0.3 : isHighlighted ? 0.75 : 1)
            : Look.color(Look.black).withAlphaComponent(isHighlighted ? 0.14 : 0.07)
        fill.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 17, yRadius: 17).fill()
        let size = label.size()
        label.draw(at: NSPoint(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2))
    }
}

/// An animal or a color to pick, as a card that is outlined when chosen.
private final class ChoiceButton: NSButton {
    enum Picture { case animal(Species), color(Int) }
    private let picture: Picture
    var chosen: Bool {
        didSet {
            guard chosen != oldValue else { return }
            needsDisplay = true
            setAccessibilityValue(chosen ? "selected" : nil)
        }
    }

    init(_ name: String, _ picture: Picture, chosen: Bool) {
        self.picture = picture
        self.chosen = chosen
        super.init(frame: .zero)
        title = name
        isBordered = false
        setButtonType(.momentaryChange)
        setAccessibilityValue(chosen ? "selected" : nil)
        let isAnimal = if case .animal = picture { true } else { false }
        widthAnchor.constraint(equalToConstant: isAnimal ? 84 : 66).isActive = true
        heightAnchor.constraint(equalToConstant: 90).isActive = true
    }

    required init?(coder: NSCoder) { nil }

    /// Picks on the press, without waiting for the release.
    override func mouseDown(with event: NSEvent) { sendAction(action, to: target) }

    override var focusRingMaskBounds: NSRect { bounds }
    override func drawFocusRingMask() { NSBezierPath(roundedRect: bounds, xRadius: 14, yRadius: 14).fill() }

    override func draw(_ dirtyRect: NSRect) {
        let card = NSBezierPath(roundedRect: bounds.insetBy(dx: 1.5, dy: 1.5), xRadius: 14, yRadius: 14)
        (chosen ? NSColor.white : Look.color(Look.black).withAlphaComponent(isHighlighted ? 0.1 : 0.05)).setFill()
        card.fill()
        if chosen {
            Look.color(Look.black).setStroke()
            card.lineWidth = 2
            card.stroke()
        }
        // Flipped: y runs down from the top.
        switch picture {
        case .animal(let species):
            let box = NSRect(x: bounds.midX - 22, y: 13, width: 44, height: 44)
            let head = PetArt.icon(.sit, size: 44, species: species)
            let tinted = NSImage(size: box.size, flipped: false) { r in
                head.draw(in: r)
                Look.color(Look.black).set()
                r.fill(using: .sourceAtop)
                return true
            }
            tinted.draw(in: box, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        case .color(let rgb):
            let dot = NSBezierPath(ovalIn: NSRect(x: bounds.midX - 17, y: 17, width: 34, height: 34))
            Look.color(rgb).setFill()
            dot.fill()
            NSColor.black.withAlphaComponent(0.2).setStroke()
            dot.stroke()
        }
        let text = NSAttributedString(string: title, attributes: [
            .font: NSFont.futura(13), .foregroundColor: Look.color(Look.black),
        ])
        text.draw(at: NSPoint(x: bounds.midX - text.size().width / 2, y: 64))
    }
}

/// Which of the three steps this is.
private final class StepDots: NSView {
    var step = 0 { didSet { needsDisplay = true } }

    override func draw(_ dirtyRect: NSRect) {
        for i in 0..<3 {
            Look.color(Look.black).withAlphaComponent(i == step ? 1 : 0.2).setFill()
            NSBezierPath(ovalIn: NSRect(x: bounds.midX - 22 + CGFloat(i) * 18, y: bounds.midY - 4, width: 8, height: 8)).fill()
        }
    }
}
