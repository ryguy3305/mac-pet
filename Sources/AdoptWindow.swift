import AppKit

/// Adopting a pet in three steps: animal, color, name. Also used to change those later.
/// Runs in a process of its own, like the blocklist window, so its memory all comes back.
final class AdoptWindow: NSObject, NSWindowDelegate, NSTextFieldDelegate {
    static let adoptFlag = "--adopt", editFlag = "--edit-pet"
    private static let names = ["Miso", "Biscuit", "Pepper", "Clover", "Waffles", "Juniper", "Pickle", "Noodle", "Olive", "Tofu", "Maple", "Bean"]

    private let window: NSWindow
    private let stage = Spotlight()
    private let dots = StepDots()
    private let question = NSTextField(labelWithString: "")
    private let choices = NSStackView()
    private let back = NSButton(title: "Back", target: nil, action: nil)
    private let next = NSButton(title: "Next", target: nil, action: nil)
    private let field = NSTextField()
    private var puppet: Puppet?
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
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.delegate = self

        question.font = .systemFont(ofSize: 20, weight: .bold)
        choices.spacing = 10
        field.placeholderString = "Name"
        field.font = .systemFont(ofSize: 16)
        field.bezelStyle = .roundedBezel
        field.controlSize = .large
        field.alignment = .center
        field.delegate = self
        field.stringValue = pet.name
        back.target = self
        back.action = #selector(goBack)
        next.target = self
        next.action = #selector(goNext)
        next.keyEquivalent = "\r"
        for b in [back, next] { b.controlSize = .large }
        let bar = NSView()
        for v in [back, dots, next] {
            v.translatesAutoresizingMaskIntoConstraints = false
            bar.addSubview(v)
            v.centerYAnchor.constraint(equalTo: bar.centerYAnchor).isActive = true
        }
        let stack = NSStackView(views: [stage, question, choices, bar])
        stack.orientation = .vertical
        stack.spacing = 18
        stack.setCustomSpacing(14, after: question)
        stack.edgeInsets = NSEdgeInsets(top: 36, left: 24, bottom: 20, right: 24)
        window.contentView = stack
        NSLayoutConstraint.activate([
            stage.widthAnchor.constraint(equalToConstant: Spotlight.size.width),
            stage.heightAnchor.constraint(equalToConstant: Spotlight.size.height),
            choices.heightAnchor.constraint(equalToConstant: 92),
            bar.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -48),
            bar.heightAnchor.constraint(equalToConstant: 34),
            back.leadingAnchor.constraint(equalTo: bar.leadingAnchor),
            next.trailingAnchor.constraint(equalTo: bar.trailingAnchor),
            next.widthAnchor.constraint(greaterThanOrEqualToConstant: 84),
            dots.centerXAnchor.constraint(equalTo: bar.centerXAnchor),
            dots.widthAnchor.constraint(equalToConstant: 44),
            dots.heightAnchor.constraint(equalToConstant: 8),
            field.widthAnchor.constraint(equalToConstant: 210),
            stack.widthAnchor.constraint(equalToConstant: 420),
        ])
        window.layoutIfNeeded()
        window.center()
        showStep()
    }

    func windowWillClose(_ notification: Notification) { exit(0) }

    private func showStep() {
        choices.arrangedSubviews.forEach { $0.removeFromSuperview() }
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
            choices.addArrangedSubview(field)
            let surprise = NSButton(title: "Surprise Me", target: self, action: #selector(suggestName))
            surprise.controlSize = .large
            choices.addArrangedSubview(surprise)
            window.makeFirstResponder(field)
        }
        back.isHidden = step == 0
        dots.step = step
        next.title = step < 2 ? "Next" : isNew ? "Adopt" : "Save"
        next.isEnabled = step < 2 || !typedName.isEmpty
        redraw()
    }

    private func add(_ button: ChoiceButton, tag: Int, _ action: Selector) {
        button.tag = tag
        button.target = self
        button.action = action
        choices.addArrangedSubview(button)
    }

    /// Shows the pet as chosen so far, with a little wag of the tail.
    private func redraw() {
        puppet?.layer.removeFromSuperlayer()
        stage.light(for: pet.look)
        let new = Puppet(look: pet.look, size: 176, scale: 2)
        new.layer.shadowOpacity = 0 // the spotlight does this job here
        new.layer.position = CGPoint(x: Spotlight.size.width / 2 - 4, y: 101)
        stage.layer?.addSublayer(new.layer)
        let sit = Pose.sit
        new.act([Clip(keys: [(0, sit), (0.5, sit.flickingTail), (1, sit)], duration: 0.5, loops: 2)])
        puppet = new
    }

    @objc private func pickSpecies(_ sender: NSButton) {
        pet.look.species = Species(rawValue: sender.tag) ?? .cat
        showStep()
    }

    @objc private func pickColor(_ sender: NSButton) {
        pet.look.rgb = sender.tag
        showStep()
    }

    @objc private func suggestName() {
        let taken = Set((Pet.saved ?? []).map(\.name) + [typedName])
        field.stringValue = Self.names.filter { !taken.contains($0) }.randomElement() ?? "Miso"
        next.isEnabled = true
    }

    private var typedName: String {
        String(field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Pet.longestName))
    }

    func controlTextDidChange(_ obj: Notification) { next.isEnabled = !typedName.isEmpty }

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

/// A soft round light behind the pet, and the shadow it sits on.
private final class Spotlight: NSView {
    static let size = CGSize(width: 230, height: 200)
    private let light = CALayer(), ground = CAShapeLayer()

    init() {
        super.init(frame: NSRect(origin: .zero, size: Self.size))
        wantsLayer = true
        light.frame = CGRect(x: (Self.size.width - 196) / 2, y: 2, width: 196, height: 196)
        light.cornerRadius = 98
        ground.path = CGPath(ellipseIn: CGRect(x: 58, y: 18, width: 118, height: 16), transform: nil)
        layer?.addSublayer(light)
        layer?.addSublayer(ground)
    }

    required init?(coder: NSCoder) { nil }

    /// A tint that every part of the pet stands out from. The same in light and dark mode.
    func light(for look: Look) {
        let tint = switch look.rgb {
        case Look.black: 0xF4C98B // apricot
        case 0x9A9CA8: 0xFBE3A6 // butter
        case 0xF2A154: 0xCDE9DF // mint
        case 0xBBA7E8: 0xFDEBC0 // cream
        default: 0x86B6E8 // sky
        }
        light.backgroundColor = Look.color(tint).cgColor
        ground.fillColor = NSColor.black.withAlphaComponent(0.13).cgColor
    }
}

/// An animal or a color to pick, as a card that is outlined when chosen.
private final class ChoiceButton: NSButton {
    enum Picture { case animal(Species), color(Int) }
    private let picture: Picture, chosen: Bool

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

    override var focusRingMaskBounds: NSRect { bounds }
    override func drawFocusRingMask() { NSBezierPath(roundedRect: bounds, xRadius: 14, yRadius: 14).fill() }

    override func draw(_ dirtyRect: NSRect) {
        let card = NSBezierPath(roundedRect: bounds.insetBy(dx: 1.5, dy: 1.5), xRadius: 14, yRadius: 14)
        (chosen ? NSColor.controlAccentColor.withAlphaComponent(0.16) : NSColor.labelColor.withAlphaComponent(isHighlighted ? 0.12 : 0.06)).setFill()
        card.fill()
        if chosen {
            NSColor.controlAccentColor.setStroke()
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
                NSColor.labelColor.set()
                r.fill(using: .sourceAtop)
                return true
            }
            tinted.draw(in: box, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        case .color(let rgb):
            let dot = NSBezierPath(ovalIn: NSRect(x: bounds.midX - 17, y: 17, width: 34, height: 34))
            Look.color(rgb).setFill()
            dot.fill()
            NSColor.labelColor.withAlphaComponent(0.2).setStroke()
            dot.stroke()
        }
        let text = NSAttributedString(string: title, attributes: [
            .font: NSFont.systemFont(ofSize: 12, weight: chosen ? .semibold : .regular), .foregroundColor: NSColor.labelColor,
        ])
        text.draw(at: NSPoint(x: bounds.midX - text.size().width / 2, y: 64))
    }
}

/// Which of the three steps this is.
private final class StepDots: NSView {
    var step = 0 { didSet { needsDisplay = true } }

    override func draw(_ dirtyRect: NSRect) {
        for i in 0..<3 {
            (i == step ? NSColor.controlAccentColor : NSColor.labelColor.withAlphaComponent(0.2)).setFill()
            NSBezierPath(ovalIn: NSRect(x: bounds.midX - 22 + CGFloat(i) * 18, y: bounds.midY - 4, width: 8, height: 8)).fill()
        }
    }
}
