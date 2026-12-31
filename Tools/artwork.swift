import AppKit

// Draws the app icon, the README's banner and the installer's background from the pets themselves. Only needed when those change:
//   swiftc Sources/{PetArt,Pet,Pose,Puppet,Options,Memory}.swift Tools/artwork.swift -parse-as-library -o build/artwork && build/artwork
@main enum Artwork {
    static func picture(_ size: CGSize, scale: CGFloat, _ draw: () -> Void) -> NSBitmapImageRep {
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
                                   bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        rep.size = size
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        draw()
        NSGraphicsContext.restoreGraphicsState()
        return rep
    }

    static func icon(_ side: CGFloat) -> NSBitmapImageRep {
        picture(CGSize(width: side, height: side), scale: 1) {
            let card = NSRect(x: 0, y: 0, width: side, height: side).insetBy(dx: side * 0.098, dy: side * 0.098)
            Look.color(0xF2A154).setFill()
            NSBezierPath(roundedRect: card, xRadius: side * 0.185, yRadius: side * 0.185).fill()
            let head = PetArt.icon(.sit, size: side * 0.62, species: .cat)
            NSImage(size: NSSize(width: side * 0.62, height: side * 0.62), flipped: false) { r in
                head.draw(in: r)
                NSColor.white.set()
                r.fill(using: .sourceAtop)
                return true
            }.draw(in: NSRect(x: side * 0.19, y: side * 0.19, width: side * 0.62, height: side * 0.62))
        }
    }

    static func background(scale: CGFloat) -> NSBitmapImageRep {
        let size = CGSize(width: 600, height: 380)
        return picture(size, scale: scale) {
            Look.paper.setFill()
            NSRect(origin: .zero, size: size).fill()
            func line(_ words: String, _ font: NSFont, y: CGFloat) {
                let text = NSAttributedString(string: words, attributes: [.font: font, .foregroundColor: Look.color(Look.black)])
                text.draw(at: NSPoint(x: (size.width - text.size().width) / 2, y: y))
            }
            line("Drag Mac Pet into Applications", NSFont(name: "Futura-Medium", size: 24)!, y: 312)
            line("Then open it and adopt your first pet", NSFont(name: "Futura-Medium", size: 15)!, y: 288)

            // One of each floats around the edges, clear of the icons and their names.
            let pets = [(Species.cat, 0x9A9CA8, 66.0, 304.0, 155.0), (.dog, Look.black, 54, 84, 28),
                        (.bunny, 0xBBA7E8, 534, 302, -68), (.fox, 0xF2A154, 553, 84, -160)]
            for (species, rgb, x, y, turn) in pets {
                NSGraphicsContext.saveGraphicsState()
                let place = NSAffineTransform()
                place.translateX(by: x, yBy: y)
                place.rotate(byDegrees: turn)
                place.concat()
                // Turned as a large picture, which keeps the edges smooth.
                let pet = picture(CGSize(width: 104, height: 104), scale: 4) {
                    PetArt.floating(Look(species: species, rgb: rgb), size: 104).draw(in: NSRect(x: 0, y: 0, width: 104, height: 104))
                }
                NSGraphicsContext.current?.imageInterpolation = .high
                pet.draw(in: NSRect(x: -52, y: -52, width: 104, height: 104), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: false, hints: nil)
                NSGraphicsContext.restoreGraphicsState()
            }

            let arrow = NSBezierPath()
            arrow.lineWidth = 6
            arrow.lineCapStyle = .round
            arrow.lineJoinStyle = .round
            arrow.move(to: NSPoint(x: 248, y: 158))
            arrow.line(to: NSPoint(x: 352, y: 158))
            arrow.move(to: NSPoint(x: 335, y: 175))
            arrow.line(to: NSPoint(x: 352, y: 158))
            arrow.line(to: NSPoint(x: 335, y: 141))
            Look.color(Look.black).setStroke()
            arrow.stroke()
        }
    }

    /// The top of the README, with round corners, or the 2:1 card shown when the repo is linked to.
    static func banner(_ size: CGSize, corner: CGFloat) -> NSBitmapImageRep {
        picture(size, scale: 1) {
            Look.paper.setFill()
            NSBezierPath(roundedRect: NSRect(origin: .zero, size: size), xRadius: corner, yRadius: corner).fill()
            let h = size.height, middle = size.width / 2
            func line(_ words: String, _ points: CGFloat, y: CGFloat, _ alpha: CGFloat = 1) {
                let text = NSAttributedString(string: words, attributes: [.font: NSFont.futura(points), .foregroundColor: Look.color(Look.black).withAlphaComponent(alpha)])
                text.draw(at: NSPoint(x: middle - text.size().width / 2, y: y))
            }
            let side = h * 0.5, crew = [(Species.cat, 0xF2A154), (.dog, Look.black), (.bunny, 0xBBA7E8), (.fox, 0x9A9CA8)]
            for (i, (species, rgb)) in crew.enumerated() {
                let x = middle + (CGFloat(i) - 1.5) * side * 0.98 - side / 2
                PetArt.portrait(Look(species: species, rgb: rgb), size: side).draw(in: NSRect(x: x + side * 0.02, y: h * 0.42, width: side, height: side))
            }
            line("Mac Pet", h * 0.17, y: h * 0.17)
            line("Tiny pets that close your distracting tabs", h * 0.062, y: h * 0.08, 0.65)
        }
    }

    /// Everyone adrift in space, with a name in the middle. For posts.
    static func space(_ words: String, over photo: NSImage, credit: String) -> NSBitmapImageRep {
        let size = CGSize(width: 1600, height: 900)
        return picture(size, scale: 2) {
            NSGraphicsContext.current?.imageInterpolation = .high
            let fill = max(size.width / photo.size.width, size.height / photo.size.height), w = photo.size.width * fill, h = photo.size.height * fill
            photo.draw(in: NSRect(x: (size.width - w) / 2, y: (size.height - h) / 2, width: w, height: h))
            let crew: [(Species, Int, CGFloat, CGFloat, CGFloat, CGFloat, CGFloat)] = [
                (.cat, 0xF2A154, 270, 690, 24, 290, 0.4), (.bunny, 0xBBA7E8, 1335, 260, -28, 300, -0.5), (.fox, 0xFFFFFF, 745, 770, 170, 215, 0.2),
                (.dog, 0xFFFFFF, 235, 235, -140, 270, -0.3), (.fox, 0xF2A154, 1370, 700, 150, 280, 0.6), (.cat, Look.black, 905, 150, -18, 245, -0.6),
                (.dog, 0xBBA7E8, 545, 140, 62, 195, 0.5), (.bunny, 0x9A9CA8, 1050, 765, 78, 195, 0)]
            for (species, rgb, x, y, turn, side, wave) in crew {
                NSGraphicsContext.saveGraphicsState()
                let place = NSAffineTransform()
                place.translateX(by: x, yBy: y)
                place.rotate(byDegrees: turn)
                place.concat()
                let pet = picture(CGSize(width: side, height: side), scale: 4) {
                    PetArt.floating(Look(species: species, rgb: rgb), size: side, wave: wave).draw(in: NSRect(x: 0, y: 0, width: side, height: side))
                }
                let glow = NSShadow()
                glow.shadowColor = NSColor(cgColor: Look(rgb: rgb).shadow)?.withAlphaComponent(0.6)
                glow.shadowBlurRadius = 24
                glow.set()
                NSGraphicsContext.current?.imageInterpolation = .high
                pet.draw(in: NSRect(x: -side / 2, y: -side / 2, width: side, height: side), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: false, hints: nil)
                NSGraphicsContext.restoreGraphicsState()
            }
            let small = NSAttributedString(string: credit, attributes: [.font: NSFont.futura(17), .foregroundColor: NSColor.white.withAlphaComponent(0.75)])
            small.draw(at: NSPoint(x: size.width - small.size().width - 20, y: 14))
            let dark = NSShadow()
            dark.shadowColor = NSColor.black.withAlphaComponent(0.75)
            dark.shadowBlurRadius = 40
            let text = NSAttributedString(string: words, attributes: [.font: NSFont.futura(190), .foregroundColor: NSColor.white, .shadow: dark])
            text.draw(at: NSPoint(x: 800 - text.size().width / 2, y: 450 - text.size().height / 2))
        }
    }

    static func main() throws {
        func save(_ rep: NSBitmapImageRep, _ path: String) throws {
            try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
        }
        func run(_ tool: String, _ arguments: [String]) throws {
            let p = try Process.run(URL(fileURLWithPath: tool), arguments: arguments)
            p.waitUntilExit()
            if p.terminationStatus != 0 { exit(1) }
        }
        // artwork <photo> <credit> only draws the pets over that photo.
        if CommandLine.arguments.count > 2, let photo = NSImage(contentsOfFile: CommandLine.arguments[1]) {
            for name in ["Mac Pet", "Mac Pets"] { try save(space(name, over: photo, credit: CommandLine.arguments[2]), "build/\(name) in Space.png") }
            return
        }
        try save(banner(CGSize(width: 1600, height: 640), corner: 40), "assets/banner.png")
        try save(banner(CGSize(width: 1280, height: 640), corner: 0), "assets/social.png")
        let set = "build/AppIcon.iconset"
        try FileManager.default.createDirectory(atPath: set, withIntermediateDirectories: true)
        for side in [16, 32, 128, 256] {
            try save(icon(CGFloat(side)), "\(set)/icon_\(side)x\(side).png")
            try save(icon(CGFloat(side * 2)), "\(set)/icon_\(side)x\(side)@2x.png")
        }
        try run("/usr/bin/iconutil", ["-c", "icns", set, "-o", "assets/AppIcon.icns"])
        try save(background(scale: 1), "build/background.png")
        try save(background(scale: 2), "build/background@2x.png")
        try run("/usr/bin/tiffutil", ["-cathidpicheck", "build/background.png", "build/background@2x.png", "-out", "assets/installer.tiff"])
        try? FileManager.default.removeItem(atPath: set)
        for f in ["build/background.png", "build/background@2x.png"] { try? FileManager.default.removeItem(atPath: f) }
    }
}
