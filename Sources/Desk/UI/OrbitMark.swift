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
            c.rotate(by: 0.69)
            c.setFillColor(CGColor(gray: 0, alpha: 1))
            c.saveGState()
            c.addRect(CGRect(x: -490, y: -490, width: 980, height: 980))
            c.addPath(oval(305, 0, 141, 141))
            c.clip(using: .evenOdd)
            c.addPath(oval(0, 0, 363, 254))
            c.addPath(oval(6, 0, 229, 126))
            c.fillPath(using: .evenOdd)
            c.restoreGState()
            c.addPath(oval(305, 0, 82, 82))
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
        blend([color(0x24283d), color(0x0b0d19), color(0x181634)], 478, 930, 570, 132)
        spot([color(0x3635ed, 0.33), color(0x111122, 0)], 320, 238, 425)
        spot([color(0x3efcdf, 0.14), color(0x111122, 0)], 774, 771, 330)
        c.saveGState()
        c.addPath(plate)
        c.setLineWidth(small ? 17 : 9)
        c.replacePathWithStrokedPath()
        c.clip()
        blend([color(0xffffff, 0.46), color(0xffffff, 0.08), color(0xadc6ff, 0.28)], 512, 905, 512, 100)
        c.restoreGState()
        c.translateBy(x: 512, y: 512)
        let scale: CGFloat = small ? 1.08 : 1
        c.scaleBy(x: scale, y: scale)
        c.rotate(by: 0.69)
        // The dot and open ring remain separate when rendered at 16 px.
        let ring = CGMutablePath()
        ring.addPath(oval(0, 0, 363, 254))
        ring.addPath(oval(small ? 0 : 14, 0, small ? 201 : 219, small ? 97 : 123))
        c.saveGState()
        c.addRect(CGRect(x: -512, y: -512, width: 1024, height: 1024))
        c.addPath(oval(305, 0, small ? 143 : 127, small ? 143 : 127))
        c.clip(using: .evenOdd)
        mask(ring) {
            blend([color(0xb15cff), color(0x525aff), color(0x1faaff), color(0x6bffdb)], -235, -232, 145, 249)
            spot([color(0x1c1c87, 0.65), color(0x5542dc, 0)], -256, 51, 278)
            if !small {
                let fold = CGMutablePath()
                fold.move(to: CGPoint(x: -363, y: 0))
                fold.addCurve(
                    to: CGPoint(x: -55, y: 113), control1: CGPoint(x: -333, y: 111),
                    control2: CGPoint(x: -206, y: 144))
                fold.addLine(to: CGPoint(x: 246, y: 0))
                fold.addLine(to: CGPoint(x: 452, y: -20))
                fold.addLine(to: CGPoint(x: 452, y: 304))
                fold.addLine(to: CGPoint(x: -420, y: 310))
                fold.closeSubpath()
                mask(fold) { blend([color(0xd4fff9), color(0x3ae3da), color(0x5594ff)], 160, 196, -340, 46) }
            }

        }
        c.restoreGState()
        mask(oval(305, 0, small ? 92 : 80, small ? 92 : 80)) {
            spot([color(0xf5ffb8), color(0xc5ff55), color(0x89f45e)], 293, 40, 121)
        }
    }
}
