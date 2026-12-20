import AppKit

// Icône « Ce jour-là » : trois photos en éventail sur un ciel de coucher de soleil,
// avec une flèche qui remonte le temps.
let S = 1024
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: S, pixelsHigh: S, bitsPerSample: 8,
                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
let gctx = NSGraphicsContext(bitmapImageRep: rep)!
NSGraphicsContext.current = gctx
let ctx = gctx.cgContext

func c(_ hex: UInt32, _ a: CGFloat = 1) -> NSColor {
    NSColor(red: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: a)
}

// Fond : carré arrondi (grille d'icône macOS : 824 pt centrés)
let fond = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 24, color: NSColor.black.withAlphaComponent(0.35).cgColor)
c(0x2a1a5e).setFill(); fond.fill()
ctx.restoreGState()
ctx.saveGState()
fond.addClip()
NSGradient(colors: [c(0x24175a), c(0x7b2d8e), c(0xf0645a), c(0xffb457)],
           atLocations: [0, 0.38, 0.72, 1], colorSpace: .deviceRGB)!.draw(in: NSRect(x: 100, y: 100, width: 824, height: 824), angle: 62)
// reflet doux en haut
NSGradient(colors: [NSColor.white.withAlphaComponent(0.18), NSColor.white.withAlphaComponent(0)])!
    .draw(in: NSRect(x: 100, y: 560, width: 824, height: 364), angle: -90)

func polaroid(_ cx: CGFloat, _ cy: CGFloat, _ angle: CGFloat, _ haut: UInt32, _ bas: UInt32, scene: Bool) {
    ctx.saveGState()
    ctx.translateBy(x: cx, y: cy)
    ctx.rotate(by: angle * .pi / 180)
    let w: CGFloat = 380, h: CGFloat = 460
    let cadre = NSBezierPath(roundedRect: NSRect(x: -w / 2, y: -h / 2, width: w, height: h), xRadius: 20, yRadius: 20)
    ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 28, color: NSColor.black.withAlphaComponent(0.38).cgColor)
    c(0xfffaf2).setFill(); cadre.fill()
    ctx.setShadow(offset: .zero, blur: 0, color: nil)
    let zone = NSRect(x: -w / 2 + 26, y: -h / 2 + 96, width: w - 52, height: h - 96 - 26)
    ctx.saveGState()
    NSBezierPath(roundedRect: zone, xRadius: 10, yRadius: 10).addClip()
    NSGradient(colors: [c(bas), c(haut)])!.draw(in: zone, angle: 90)
    if scene {
        // soleil
        c(0xfff3b0).setFill()
        NSBezierPath(ovalIn: NSRect(x: zone.midX - 10, y: zone.midY + 20, width: 92, height: 92)).fill()
        // montagnes
        let m1 = NSBezierPath()
        m1.move(to: NSPoint(x: zone.minX - 10, y: zone.minY))
        m1.line(to: NSPoint(x: zone.minX + 110, y: zone.minY + 150))
        m1.line(to: NSPoint(x: zone.minX + 210, y: zone.minY))
        m1.close(); c(0x3b2a6b).setFill(); m1.fill()
        let m2 = NSBezierPath()
        m2.move(to: NSPoint(x: zone.minX + 120, y: zone.minY))
        m2.line(to: NSPoint(x: zone.minX + 230, y: zone.minY + 110))
        m2.line(to: NSPoint(x: zone.maxX + 10, y: zone.minY))
        m2.close(); c(0x562f7c).setFill(); m2.fill()
    }
    ctx.restoreGState()
    ctx.restoreGState()
}

polaroid(420, 590, -17, 0x8fd3d8, 0x4aa0b8, scene: false)
polaroid(600, 575, 13, 0xffd29a, 0xf49a6b, scene: false)
polaroid(512, 480, -2, 0xffc08a, 0x7aa6e0, scene: true)

// Badge « remonter le temps » : disque blanc + flèche qui tourne à l'envers
let bx: CGFloat = 742, by: CGFloat = 262, br: CGFloat = 118
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 22, color: NSColor.black.withAlphaComponent(0.4).cgColor)
c(0xfffaf2).setFill()
NSBezierPath(ovalIn: NSRect(x: bx - br, y: by - br, width: br * 2, height: br * 2)).fill()
ctx.restoreGState()
let r: CGFloat = 62
let arc = NSBezierPath()
// de 100° à 400° dans le sens horaire = flèche antihoraire qui se termine en haut à gauche
arc.appendArc(withCenter: NSPoint(x: bx, y: by), radius: r, startAngle: 95, endAngle: 335, clockwise: false)
arc.lineWidth = 22; arc.lineCapStyle = .round
c(0x5b2d8e).setStroke(); arc.stroke()
// pointe de flèche à 330° (extrémité de l'arc), orientée dans le sens du trajet (antihoraire)
let a = 335 * CGFloat.pi / 180
let px = bx + r * cos(a), py = by + r * sin(a)
let t = a + .pi / 2   // tangente antihoraire
let tete = NSBezierPath()
let L: CGFloat = 56
tete.move(to: NSPoint(x: px + cos(t) * L, y: py + sin(t) * L))
tete.line(to: NSPoint(x: px + cos(a) * 40 - cos(t) * 4, y: py + sin(a) * 40 - sin(t) * 4))
tete.line(to: NSPoint(x: px - cos(a) * 40 - cos(t) * 4, y: py - sin(a) * 40 - sin(t) * 4))
tete.close(); c(0x5b2d8e).setFill(); tete.fill()

ctx.restoreGState()
NSGraphicsContext.current = nil
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "icone-1024.png"))
print("OK")
