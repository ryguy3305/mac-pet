import AppKit

// Draws the app icon and the installer's background from the pets themselves. Only needed when those change:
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

    static func main() throws {
        func save(_ rep: NSBitmapImageRep, _ path: String) throws {
            try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
        }
        func run(_ tool: String, _ arguments: [String]) throws {
            let p = try Process.run(URL(fileURLWithPath: tool), arguments: arguments)
            p.waitUntilExit()
            if p.terminationStatus != 0 { exit(1) }
        }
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
