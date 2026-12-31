import AppKit

/// Adopting a pet in three steps: animal, color, name. Also used to change those later.
/// Runs in a process of its own, like the blocklist window, so its memory all comes back.
final class AdoptWindow: NSObject, NSWindowDelegate, NSTextFieldDelegate {
    static let adoptFlag = "--adopt", editFlag = "--edit-pet"
    private static let names = ["Miso", "Biscuit", "Pepper", "Clover", "Waffles", "Juniper", "Pickle", "Noodle", "Olive", "Tofu", "Maple", "Bean"]

    private let window: NSWindow
    private let stage = NSView()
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
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 420, height: 400),
                          styleMask: [.titled, .closable], backing: .buffered, defer: true)
        super.init()
        window.title = old.map { "Edit \($0.name)" } ?? "Adopt a Pet"
        window.isReleasedWhenClosed = false
        window.delegate = self

        // A mid-tone backdrop, so every color shows up in light and dark mode.
        stage.wantsLayer = true
        stage.layer?.backgroundColor = Look.color(0x55698F).cgColor
        stage.layer?.cornerRadius = 14
        question.font = .systemFont(ofSize: 17, weight: .semibold)
        choices.spacing = 10
        field.placeholderString = "Name"
        field.font = .systemFont(ofSize: 15)
        field.alignment = .center
        field.delegate = self
        field.stringValue = pet.name
        back.target = self
        back.action = #selector(goBack)
        next.target = self
        next.action = #selector(goNext)
        next.keyEquivalent = "\r"
        let gap = NSView()
        gap.setContentHuggingPriority(.init(1), for: .horizontal)
        let buttons = NSStackView(views: [back, gap, next])
        let stack = NSStackView(views: [stage, question, choices, buttons])
        stack.orientation = .vertical
        stack.spacing = 16
        stack.edgeInsets = NSEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)
        window.contentView = stack
        NSLayoutConstraint.activate([
            stage.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -40),
            stage.heightAnchor.constraint(equalToConstant: 170),
            choices.heightAnchor.constraint(equalToConstant: 84),
            buttons.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -40),
            field.widthAnchor.constraint(equalToConstant: 200),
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
                let image = PetArt.icon(.sit, size: 40, species: s)
                choices.addArrangedSubview(choice(s.name, image, tag: s.rawValue, chosen: s == pet.look.species, #selector(pickSpecies)))
            }
        case 1:
            question.stringValue = "What color is your \(animal)?"
            for c in Look.colors {
                let image = NSImage(size: NSSize(width: 32, height: 32), flipped: false) { rect in
                    let dot = NSBezierPath(ovalIn: rect.insetBy(dx: 2, dy: 2))
                    Look.color(c.value).setFill()
                    dot.fill()
                    NSColor.gray.setStroke()
                    dot.stroke()
                    return true
                }
                choices.addArrangedSubview(choice(c.name, image, tag: c.value, chosen: c.value == pet.look.rgb, #selector(pickColor)))
            }
        default:
            question.stringValue = "What's your \(animal)'s name?"
            choices.addArrangedSubview(field)
            choices.addArrangedSubview(NSButton(title: "Surprise Me", target: self, action: #selector(suggestName)))
            window.makeFirstResponder(field)
        }
        back.isHidden = step == 0
        next.title = step < 2 ? "Next" : isNew ? "Adopt" : "Save"
        next.isEnabled = step < 2 || !typedName.isEmpty
        redraw()
    }

    private func choice(_ title: String, _ image: NSImage, tag: Int, chosen: Bool, _ action: Selector) -> NSButton {
        let b = NSButton(title: title, image: image, target: self, action: action)
        b.setButtonType(.pushOnPushOff)
        b.bezelStyle = .regularSquare
        b.imagePosition = .imageAbove
        b.tag = tag
        b.state = chosen ? .on : .off
        b.widthAnchor.constraint(equalToConstant: step == 0 ? 82 : 68).isActive = true
        b.heightAnchor.constraint(equalToConstant: 80).isActive = true
        return b
    }

    /// Shows the pet as chosen so far, with a little wag of the tail.
    private func redraw() {
        puppet?.layer.removeFromSuperlayer()
        let new = Puppet(look: pet.look, size: 190, scale: 2)
        new.layer.position = CGPoint(x: stage.bounds.midX, y: stage.bounds.minY + 98)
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
