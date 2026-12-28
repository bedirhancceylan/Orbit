import AppKit

// Finder positions are measured from the top left of a 640 × 460 pt window.
// The TIFF has both native resolutions so labels and the artwork stay aligned.
func rgb(_ hex: Int, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat((hex >> 8) & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: alpha)
}

func render(scale: Int) throws {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 640 * scale, pixelsHigh: 460 * scale,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let graphics = NSGraphicsContext(bitmapImageRep: bitmap)!
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    NSGraphicsContext.current = graphics
    let ctx = graphics.cgContext
    ctx.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
    // The title bar and the optional Finder status bar consume up to 60 pt.
    // Keep the last line within the safe area while painting to the bottom.
    ctx.translateBy(x: 0, y: 60)
    let frame = NSRect(x: 0, y: -60, width: 640, height: 460)
    NSGradient(colors: [rgb(0x131939), rgb(0x252764), rgb(0x583a9a)])!.draw(in: frame, angle: 245)
    func glow(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ hex: Int, _ opacity: CGFloat) {
        let center = NSPoint(x: x, y: y)
        NSGradient(starting: rgb(hex, opacity), ending: rgb(hex, 0))!
            .draw(fromCenter: center, radius: 0, toCenter: center, radius: r, options: [])
    }
    glow(645, 270, 270, 0x1db6ea, 0.33)
    glow(60, 275, 250, 0x8343ff, 0.32)
    for i in 1...108 {
        let x = CGFloat((i * i * 119 + 13) % 641)
        let y = CGFloat((i * 37 + i * i) % 397)
        let d = CGFloat(i % 3 + 1) * 0.55
        rgb(0xceeeff, 0.27).setFill()
        NSBezierPath(ovalIn: NSRect(x: x, y: y, width: d, height: d)).fill()
    }
    for i in 0...2 {
        let offset = CGFloat(32 * i)
        let wave = NSBezierPath()
        wave.move(to: NSPoint(x: -10, y: 154 - offset))
        wave.curve(to: NSPoint(x: 650, y: 124 - offset),
            controlPoint1: NSPoint(x: 210, y: 14 - offset),
            controlPoint2: NSPoint(x: 420, y: 240 - offset * 2))
        wave.line(to: NSPoint(x: 650, y: -65))
        wave.line(to: NSPoint(x: -10, y: -65))
        NSGradient(colors: [rgb(0xae61fc, 0.6), rgb(0x6756ee, 0.7), rgb(0x396be4, 0.62)])!
            .draw(in: wave, angle: 5)
        rgb(0xf3e7ff, 0.21).setStroke()
        wave.lineWidth = 0.8
        wave.stroke()
    }
    for x: CGFloat in [162, 478] {
        let plate = NSBezierPath(roundedRect: NSRect(x: x - 83, y: 104, width: 166, height: 172),
                                 xRadius: 35, yRadius: 35)
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -6), blur: 15, color: rgb(0x0c092a, 0.32).cgColor)
        rgb(0x91a2e1, 0.72).setFill()
        plate.fill()
        ctx.restoreGState()
        NSGradient(starting: rgb(0xe1f2ff, 0.35), ending: rgb(0xe2afff, 0.17))!.draw(in: plate, angle: -85)
        rgb(0xb5d5ff, 0.58).setStroke()
        plate.lineWidth = 1
        plate.stroke()
    }
    let arrow = NSBezierPath()
    arrow.move(to: NSPoint(x: 284, y: 208))
    arrow.line(to: NSPoint(x: 355, y: 208))
    arrow.move(to: NSPoint(x: 337, y: 226))
    arrow.line(to: NSPoint(x: 355, y: 208))
    arrow.line(to: NSPoint(x: 337, y: 190))
    arrow.lineWidth = 5.5
    arrow.lineCapStyle = .round
    arrow.lineJoinStyle = .round
    ctx.saveGState()
    ctx.setShadow(offset: .zero, blur: 15, color: rgb(0x8ef5f7, 0.6).cgColor)
    rgb(0xaffff0).setStroke()
    arrow.stroke()
    ctx.restoreGState()
    func line(_ text: String, _ y: CGFloat, _ size: CGFloat, _ weight: NSFont.Weight, _ color: NSColor) {
        let font = NSFont.systemFont(ofSize: size, weight: weight)
        let a: [NSAttributedString.Key: Any] = [
            .font: NSFont(descriptor: font.fontDescriptor.withDesign(.rounded) ?? font.fontDescriptor, size: size)!,
            .foregroundColor: color
        ]
        let s = text as NSString
        s.draw(at: NSPoint(x: round(320 - s.size(withAttributes: a).width / 2), y: y), withAttributes: a)
    }
    line("Orbit’i Uygulamalar’a sürükle", 332, 30, .bold, .white)
    line("Drag Orbit to Applications", 305, 16, .medium, rgb(0xdadfff))
    line("Kopyalama bitince diski çıkar ve Orbit’i Uygulamalar’dan aç.", 53, 15, .semibold, .white)
    line("Eject the disk, then open Orbit from Applications.", 31, 13, .medium, rgb(0xebeaff))
    bitmap.size = frame.size
    try bitmap.tiffRepresentation(using: .lzw, factor: 1)!.write(to:
        URL(fileURLWithPath: CommandLine.arguments[1] + "/background-\(scale).tiff"))
}
try render(scale: 1)
try render(scale: 2)
