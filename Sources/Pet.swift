import AppKit

/// The animals. They share one skeleton and set of movements; ears, head, tail and noises differ.
enum Species: Int, CaseIterable {
    case cat = 1, dog, bunny, fox

    var name: String {
        switch self {
        case .cat: "Cat"
        case .dog: "Dog"
        case .bunny: "Bunny"
        case .fox: "Fox"
        }
    }

    var noises: [String] {
        switch self {
        case .cat: ["meow", "mew", "mrrp?"]
        case .dog: ["woof", "arf!", "boof"]
        case .bunny: ["sniff", "squeak", "hm?"]
        case .fox: ["yip!", "yap", "aroo?"]
        }
    }

    /// Top of the ears when sitting, as a fraction of the canvas.
    var earTip: CGFloat {
        switch self {
        case .cat: 0.67
        case .dog: 0.6
        case .bunny: 0.77
        case .fox: 0.69
        }
    }

    /// Bounds of the head on its own canvas, for filling the menu bar icon.
    var head: CGRect {
        switch self {
        case .cat: CGRect(x: 19, y: 39, width: 62, height: 56)
        case .dog: CGRect(x: 13, y: 38, width: 74, height: 49)
        case .bunny: CGRect(x: 21, y: 39, width: 58, height: 80)
        case .fox: CGRect(x: 15, y: 35, width: 70, height: 64)
        }
    }
}

/// What a pet is drawn as.
struct Look: Equatable {
    static let black = 0x1C1C22
    static let colors: [(name: String, value: Int)] = [
        ("White", 0xFFFFFF), ("Black", black), ("Gray", 0x9A9CA8), ("Orange", 0xF2A154), ("Lavender", 0xBBA7E8),
    ]

    var species = Species.cat
    var rgb = 0xFFFFFF

    var color: NSColor { Self.color(rgb) }
    /// The off-white behind the adoption window and the installer.
    static let paper = color(0xFAF6EE)
    /// Pale behind black, dark behind the rest.
    var shadow: CGColor { rgb == Self.black ? .white : .black }

    /// White and black get a thin edge, or they would vanish on a page of the same color. The rest are left flat:
    /// a shadow shows through the eyes and gaps, which are holes, and muddies them.
    func addEdge(to layer: CALayer) {
        guard rgb == 0xFFFFFF || rgb == Self.black else { return }
        layer.shadowColor = shadow
        layer.shadowOpacity = 0.9
        layer.shadowRadius = 0.8
        layer.shadowOffset = .zero
    }

    static func color(_ v: Int) -> NSColor {
        NSColor(srgbRed: CGFloat(v >> 16 & 255) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1)
    }
}

/// An adopted pet.
struct Pet: Equatable {
    static let most = 8, longestName = 20
    var id = UUID().uuidString
    var name = ""
    var look = Look()

    /// Everyone who has been adopted, oldest first. Nil until the first adoption.
    static var saved: [Pet]? {
        get {
            UserDefaults.standard.array(forKey: "pets")?.compactMap { item in
                guard let d = item as? [String: Any], let id = d["id"] as? String, let name = d["name"] as? String else { return nil }
                func int(_ key: String) -> Int? { (d[key] as? NSNumber)?.intValue ?? (d[key] as? String).flatMap { Int($0) } }
                return Pet(id: id, name: name, look: Look(species: int("species").flatMap(Species.init) ?? .cat, rgb: int("color") ?? 0xFFFFFF))
            }
        }
        set {
            UserDefaults.standard.set(newValue?.map {
                ["id": $0.id, "name": $0.name, "species": $0.look.species.rawValue, "color": $0.look.rgb] as [String: Any]
            }, forKey: "pets")
        }
    }

    // Kept apart from the list above: the adoption window writes that one, and the app itself writes these.

    /// Whether this pet is on the screen.
    var hangsOut: Bool {
        get { !(UserDefaults.standard.stringArray(forKey: "resting") ?? []).contains(id) }
        nonmutating set {
            let others = (UserDefaults.standard.stringArray(forKey: "resting") ?? []).filter { $0 != id }
            UserDefaults.standard.set(newValue ? others : others + [id], forKey: "resting")
        }
    }

    /// The middle of this pet's spot on screen, if it has one.
    var spot: CGPoint? {
        get { (UserDefaults.standard.dictionary(forKey: "spots")?[id] as? String).map(NSPointFromString) }
        nonmutating set {
            var all = UserDefaults.standard.dictionary(forKey: "spots") ?? [:]
            all[id] = newValue.map(NSStringFromPoint)
            UserDefaults.standard.set(all, forKey: "spots")
        }
    }

    func release() {
        Pet.saved = (Pet.saved ?? []).filter { $0.id != id }
        spot = nil
        hangsOut = true // drops it from the resting list
    }

    /// Before adoption there was one unnamed pet with global settings. It keeps its look and spot, as Mochi.
    static func migrate() {
        let d = UserDefaults.standard
        guard saved == nil, ["pet", "catColor", "perched", "perchOrigin", "sites"].contains(where: { d.object(forKey: $0) != nil }) else { return }
        let rgb = d.integer(forKey: "catColor")
        let pet = Pet(name: "Mochi", look: Look(species: Species(rawValue: d.integer(forKey: "pet")) ?? .cat,
                                                rgb: Look.colors.contains { $0.value == rgb } ? rgb : 0xFFFFFF))
        saved = [pet]
        pet.hangsOut = d.bool(forKey: "perched")
        if let old = d.string(forKey: "perchOrigin").map(NSPointFromString) {
            let toMiddle = 6 + CGFloat(Option.size.value) / 2
            pet.spot = CGPoint(x: old.x + toMiddle, y: old.y + toMiddle)
        }
        for key in ["pet", "catColor", "perched", "perchOrigin"] { d.removeObject(forKey: key) }
    }
}

extension NSFont {
    static func futura(_ size: CGFloat) -> NSFont { NSFont(name: "Futura-Medium", size: size) ?? .systemFont(ofSize: size, weight: .medium) }
}
