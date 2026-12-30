import AppKit

// Icon.swift and OrbitHub both draw into a 1024-unit, y-up canvas.
// No bitmap background, external resource, or shadow outside the plate.
enum OrbitMark {
    static var template: NSImage {
        let image = NSImage(size: NSSize(width: 20, height: 18), flipped: false) { _ in
            guard let c = NSGraphicsContext.current?.cgContext else { return false }
            c.saveGState()
            defer { c.restoreGState() }
            c.translateBy(x: 10, y: 9)
            c.scaleBy(x: 0.0245, y: 0.0245)
            c.rotate(by: 0.54)
            c.setFillColor(CGColor(gray: 0, alpha: 1))
            let shapes = silhouette(small: true)
            c.addPath(shapes.band)
            c.fillPath(using: .evenOdd)
            c.addPath(shapes.sun)
            c.fillPath()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Orbit"
        return image
    }

    private static func oval(_ x: CGFloat, _ y: CGFloat, _ a: CGFloat, _ b: CGFloat) -> CGPath {
        CGPath(ellipseIn: CGRect(x: x - a, y: y - b, width: a * 2, height: b * 2), transform: nil)
    }

    // One continuous loop interrupted by the sun. The counter is offset to
    // leave more weight on the leading edge, even in the menu bar template.
    private static func silhouette(small: Bool) -> (band: CGPath, sun: CGPath) {
        let band = CGMutablePath()
        band.move(to: CGPoint(x: 267, y: 128))
        band.addCurve(to: CGPoint(x: -342, y: -18),
                      control1: CGPoint(x: 80, y: 399), control2: CGPoint(x: -342, y: 284))
        band.addCurve(to: CGPoint(x: 278, y: -121),
                      control1: CGPoint(x: -342, y: -339), control2: CGPoint(x: 99, y: -387))
        band.addCurve(to: CGPoint(x: 108, y: -38),
                      control1: CGPoint(x: 211, y: -116), control2: CGPoint(x: 156, y: -88))
        band.addCurve(to: CGPoint(x: -185, y: -20),
                      control1: CGPoint(x: 13, y: -179), control2: CGPoint(x: -185, y: -151))
        band.addCurve(to: CGPoint(x: 105, y: 47),
                      control1: CGPoint(x: -185, y: 121), control2: CGPoint(x: 1, y: 162))
        band.addCurve(to: CGPoint(x: 267, y: 128),
                      control1: CGPoint(x: 147, y: 92), control2: CGPoint(x: 202, y: 126))
        band.closeSubpath()
        let radius: CGFloat = small ? 100 : 94
        return (band, oval(261, 5, radius, radius))
    }

    static func draw(_ c: CGContext, small: Bool = false) {
        c.saveGState()
        defer { c.restoreGState() }
        // Stop the plate at the alpha boundary. All highlights are inset.
        c.setShouldAntialias(true)
        func color(_ n: Int, _ a: CGFloat = 1) -> CGColor {
            CGColor(
                srgbRed: CGFloat(n >> 16) / 255, green: CGFloat((n >> 8) & 255) / 255,
                blue: CGFloat(n & 255) / 255, alpha: a)
        }
        func blend(_ colors: [CGColor], _ x: CGFloat, _ y: CGFloat, _ u: CGFloat, _ v: CGFloat) {
            let g = CGGradient(
                colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors as CFArray, locations: nil)!
            c.drawLinearGradient(
                g, start: CGPoint(x: x, y: y), end: CGPoint(x: u, y: v),
                options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
        func spot(_ colors: [CGColor], _ x: CGFloat, _ y: CGFloat, _ r: CGFloat) {
            let g = CGGradient(
                colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors as CFArray, locations: nil)!
            let z = CGPoint(x: x, y: y)
            c.drawRadialGradient(
                g, startCenter: z, startRadius: 0, endCenter: z, endRadius: r, options: .drawsAfterEndLocation)
        }
        func mask(_ path: CGPath, _ paint: () -> Void) {
            c.saveGState()
            c.addPath(path)
            c.clip(using: .evenOdd)
            paint()
            c.restoreGState()
        }

        let edge: CGFloat = small ? 66 : 100
        let s = 1024 - 2 * edge
        var t = CGAffineTransform(translationX: edge, y: edge).scaledBy(x: s / 824, y: s / 824)
        let plate = CGMutablePath()
        plate.move(to: CGPoint(x: 512, y: edge))
        for _ in 0..<4 {
            plate.addLine(to: CGPoint(x: 571, y: 0), transform: t)
            plate.addCurve(
                to: CGPoint(x: 824, y: 253), control1: CGPoint(x: 767, y: 0), control2: CGPoint(x: 824, y: 57),
                transform: t)
            t = t.translatedBy(x: 824, y: 0).rotated(by: .pi / 2)
        }
        plate.closeSubpath()
        c.addPath(plate)
        c.clip()
        blend([color(0x292431), color(0x14131B), color(0x211721)], 485, 960, 510, 80)
        spot([color(0xff5500, 0.18), color(0xff5300, 0)], 306, 275, 415)
        spot([color(0xffb432, 0.15), color(0xffb432, 0)], 754, 720, 285)
        c.saveGState()
        c.addPath(plate)
        c.setLineWidth(small ? 16 : 8)
        c.replacePathWithStrokedPath()
        c.clip()
        blend([color(0xffffff, 0.42), color(0xffdbb9, 0.04), color(0xffad80, 0.23)], 512, 905, 512, 100)
        c.restoreGState()

        c.translateBy(x: 512, y: 512)
        let scale: CGFloat = small ? 1.06 : 1
        c.scaleBy(x: scale, y: scale)
        c.rotate(by: 0.54)
        let shapes = silhouette(small: small)
        mask(shapes.band) {
            blend([color(0xff4900), color(0xff8b0b), color(0xffdc31), color(0xffef86)], -130, -252, 100, 247)
            spot([color(0xc12c00, 0.83), color(0xef3800, 0)], -206, -1, 232)
            let fold = CGMutablePath()
            fold.move(to: CGPoint(x: -342, y: -18))
            fold.addCurve(to: CGPoint(x: -55, y: 118),
                          control1: CGPoint(x: -322, y: 110), control2: CGPoint(x: -127, y: 132))
            fold.addLine(to: CGPoint(x: 111, y: 0))
            fold.addLine(to: CGPoint(x: 369, y: 0))
            fold.addLine(to: CGPoint(x: 369, y: 340))
            fold.addLine(to: CGPoint(x: -370, y: 340))
            fold.closeSubpath()
            mask(fold) {
                blend([color(0xff6908), color(0xffbc0a), color(0xffeb52)], -328, 18, 118, 243)
            }
        }
        mask(shapes.sun) {
            spot([color(0xffffac), color(0xffdf24), color(0xff9d08)], 251, 56, 136)
        }
    }
}
