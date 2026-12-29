import SwiftUI

/// Orbit Ink 01 · Canvas artwork in local points. Supply elapsed animation seconds,
/// holding time at its last value during pause or Reduce Motion. No clock or state is owned here.
enum InkArtwork {
    private typealias Paint = GraphicsContext.Shading
    private static let tau = Double.pi * 2

    /// Centers an aspect-fit copy of the supplied graphics context in the destination.
    private static func fitted(_ original: GraphicsContext, _ rect: CGRect,
                               _ width: Double, _ height: Double) -> GraphicsContext? {
        guard !rect.isEmpty, !rect.isInfinite, rect.midX.isFinite, rect.midY.isFinite else { return nil }
        let scale = min(rect.width / width, rect.height / height)
        var copy = original
        copy.clip(to: Path(rect))
        copy.translateBy(x: rect.midX - width * scale / 2, y: rect.midY - height * scale / 2)
        copy.scaleBy(x: scale, y: scale)
        return copy
    }

    private static func unit(_ value: Double) -> Double {
        value.isFinite ? max(0, min(value, 1)) : 0
    }

    private static func smooth(_ value: Double) -> Double {
        let x = unit(value)
        return x * x * (3 - 2 * x)
    }

    private static func point(_ x: Double, _ y: Double) -> CGPoint {
        CGPoint(x: x, y: y)
    }

    private static func rgb(_ hex: UInt32, opacity: Double = 1) -> Color {
        Color(.sRGB, red: Double((hex >> 16) & 255) / 255,
              green: Double((hex >> 8) & 255) / 255,
              blue: Double(hex & 255) / 255, opacity: opacity)
    }

    private static func solid(_ hex: UInt32, _ opacity: Double = 1) -> Paint {
        .color(rgb(hex, opacity: opacity))
    }

    private static func palette(_ values: [UInt32]) -> Gradient {
        Gradient(colors: values.map { rgb($0) })
    }

    private static func linear(_ x: Double, _ y: Double, _ endX: Double, _ endY: Double,
                               _ values: [UInt32]) -> Paint {
        .linearGradient(palette(values), startPoint: point(x, y), endPoint: point(endX, endY))
    }

    private static func circle(_ x: Double, _ y: Double, _ radius: Double) -> Path {
        Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
    }

    private static func dot(_ c: GraphicsContext, _ x: Double, _ y: Double,
                            _ radius: Double, _ paint: Paint) {
        c.fill(circle(x, y, radius), with: paint)
    }

    private static func ring(_ c: GraphicsContext, _ radius: Double, _ paint: Paint, _ width: Double) {
        c.stroke(circle(0, 0, radius), with: paint, lineWidth: width)
    }

    private static func arc(_ c: GraphicsContext, center: CGPoint = .zero, radius: Double,
                            from: Double, to: Double, paint: Paint, width: Double) {
        var line = Path()
        line.addArc(center: center, radius: radius, startAngle: .radians(from),
                    endAngle: .radians(to), clockwise: false)
        c.stroke(line, with: paint, lineWidth: width)
    }

    private static func box(_ c: GraphicsContext, _ x: Double, _ y: Double, _ w: Double,
                            _ h: Double, _ radius: Double, _ paint: Paint) {
        let rect = CGRect(x: x, y: y, width: w, height: h)
        c.fill(Path(roundedRect: rect, cornerRadius: radius, style: .circular), with: paint)
    }

    // MARK: - Music Player · 136 × 136

    /// The printed label rotates once every 3.6 s. Playing controls the tonearm position.
    static func vinyl(_ context: inout GraphicsContext, in rect: CGRect, time: Double,
                      progress: Double, playing: Bool, arm:Bool=true) {
        guard let base = fitted(context, rect, 136, 136) else { return }
        var disc = base
        disc.translateBy(x: 64, y: 69)
        dot(disc, 0, 0, 62.8, linear(-36, -57, 44, 56, [0xa2a6ae, 0x222529, 0x484b53, 0x1c1f25]))
        dot(disc, 0, 0, 61.8, solid(0x111216))
        let reflection = palette([
            0x191a20, 0x2b2d32, 0x56565c, 0x313339, 0x1c1d22, 0x13141a, 0x23242a, 0x17181c,
            0x191a20, 0x303137, 0x66676d, 0x38393f, 0x222329, 0x131419, 0x2a2a30, 0x15161b,
            0x191a20
        ])
        dot(disc, 0, 0, 60.5, .conicGradient(reflection, center: .zero, angle: .radians(0.26)))
        for i in 0..<39 {
            let radius = 31 + 0.735 * Double(i)
            let track = i.isMultiple(of: 11)
            let paint = track ? solid(0x050506, 0.72) : solid(0x020204, 0.4)
            ring(disc, radius, paint, track ? 0.68 : 0.34)
            if i.isMultiple(of: 3) { ring(disc, radius + 0.38, solid(0xfff2ef, 0.224), 0.34) }
        }
        ring(disc, 29.4, solid(0x101113), 2.8)
        ring(disc, 28.3, solid(0xe2dee1, 0.33), 0.6)
        var printLayer = disc
        let phase = (time.isFinite ? time.truncatingRemainder(dividingBy: 3.6) : 0) * tau / 3.6
        printLayer.rotate(by: .radians(phase))
        for (radius, start) in [(59.8, 0.8), (47.0, 2.9), (40.0, 5.2), (30.2, 3.8)] {
            arc(printLayer, radius: radius, from: start, to: start + 0.85,
                paint: solid(0xede7e4, 0.34), width: 0.46)
        }
        let label = circle(0, 0, 27.4)
        printLayer.fill(label, with: solid(0xff6752))
        printLayer.clip(to: label)
        printLayer.fill(Path { p in
            p.move(to: point(-29, 4))
            p.addCurve(to: point(7, -31), control1: point(-7, -9), control2: point(-14, -23))
            p.addLine(to: point(28, -21))
            p.addCurve(to: point(-29, 18), control1: point(-15, -14), control2: point(9, 14))
            p.closeSubpath()
        }, with: solid(0xffbb8a))
        printLayer.fill(Path { p in
            p.move(to: point(-30, 9))
            p.addCurve(to: point(21, -25), control1: point(-8, 0), control2: point(-9, -24))
            p.addCurve(to: point(-30, 24), control1: point(-8, -14), control2: point(2, 11))
            p.closeSubpath()
        }, with: solid(0xe03426))
        printLayer.fill(Path { p in
            p.move(to: point(-22, 29))
            p.addCurve(to: point(30, -11), control1: point(10, 19), control2: point(-4, 0))
            p.addLine(to: point(30, 1))
            p.addCurve(to: point(-13, 32), control1: point(8, 6), control2: point(17, 30))
            p.closeSubpath()
        }, with: solid(0x84231c))
        for j in 0..<4 {
            arc(printLayer, center: point(28, 24), radius: 18 + Double(j) * 2.2,
                from: 3.1, to: 5, paint: solid(0xffb28b), width: 0.84)
        }
        dot(printLayer, -15, -11, 4.1, solid(0xfff0cd))
        ring(disc, 26.5, solid(0xfff9da, 0.27), 0.62)
        ring(disc, 7.7, solid(0x651914, 0.45), 0.5)
        dot(disc, 0, 0, 4.1, solid(0x1b1414))
        dot(disc, 0, 0, 2.4, linear(-2, -1, 1, 2, [0xffffff, 0xa09e9a, 0x353539]))
        guard arm else{return}
        tonearm(base, angle: playing ? -0.08 + unit(progress) * 0.336 : -0.13)
    }

    static func tonearm(_ base: GraphicsContext, angle: Double) {
        var arm = base
        arm.translateBy(x: 124, y: 15)
        dot(arm, 0, 1, 11.2, solid(0x030406))
        dot(arm, 0, 0, 10.2, linear(-7, -7, 8, 8, [0xb9babe, 0x383a40, 0x17181b]))
        dot(arm, 0, 0, 8.6, solid(0x121318))
        arm.rotate(by: .radians(angle))
        let rod = Path { p in
            p.move(to: point(0, 1))
            p.addLine(to: point(0, 49))
            p.addQuadCurve(to: point(-5, 64), control: point(0, 57))
            p.addLine(to: point(-10, 71))
        }
        let strokes: [(Double, Paint, Double, Double)] = [
            (5.6, solid(0x000000, 0.6), 1.8, 2.4), (5, solid(0x303135), 0, 0),
            (3.8, solid(0xb6b6b0), 0, 0), (1.4, solid(0xfbfaf7), -0.85, 0),
            (1, solid(0x797a7f), 1.36, 0)
        ]
        for (width, color, x, y) in strokes {
            var layer = arm
            layer.translateBy(x: x, y: y)
            layer.stroke(rod, with: color, style: StrokeStyle(lineWidth: width, lineCap: .round))
        }
        box(arm, -3.4, 6, 6.8, 9, 1.3, linear(-3, 0, 3, 0, [0x696b6b, 0xdedfdc, 0x56575b, 0x17191c]))
        dot(arm, 0, 0, 6.3, linear(-4, -4, 5, 5, [0xf6f5eb, 0x85878c, 0x3c3d40]))
        dot(arm, 0, 0, 3.6, solid(0x2c2d31))
        dot(arm, -0.66, -0.62, 1.15, solid(0xb3b6ba))
        arm.translateBy(x: -9.5, y: 70.8)
        arm.rotate(by: .radians(0.6))
        box(arm, -5.2, -1.8, 10.4, 17.6, 2.5, solid(0x000000, 0.6))
        let metal = linear(-4.5, 0, 4.5, 0, [0xfaf5e9, 0x999b9b, 0xbcbebe, 0x484a4f])
        box(arm, -4.6, -4.5, 9.2, 16.2, 1.8, metal)
        box(arm, -3.9, 6.5, 7.8, 6.8, 1.1, solid(0xfd6249))
        dot(arm, -0.4, -0.42, 1.33, solid(0x36373b))
    }

    // MARK: - Study Focus · 146 × 150

    // Immutable unit geometry shared by all 84 petals.
    private static let petal = Path { path in
        path.move(to: .zero)
        path.addCurve(to: point(55, -17), control1: point(18, -6), control2: point(30, -19))
        path.addCurve(to: point(100, -5), control1: point(75, -16), control2: point(88, -8))
        path.addCurve(to: point(62, 13), control1: point(93, 1), control2: point(86, 12))
        path.addCurve(to: .zero, control1: point(42, 13), control2: point(19, 2))
        path.closeSubpath()
    }
    private static let petalFold = Path { path in
        path.move(to: .zero)
        path.addCurve(to: point(100, -5), control1: point(30, -5), control2: point(65, 7))
        path.addCurve(to: point(62, 13), control1: point(93, 1), control2: point(86, 12))
        path.addCurve(to: .zero, control1: point(42, 13), control2: point(19, 2))
        path.closeSubpath()
    }
    private static let petalHighlights = Path { path in
        path.move(to: point(33, -13))
        path.addQuadCurve(to: point(86, -10), control: point(55, -24))
        path.addLine(to: point(100, -5))
        path.addQuadCurve(to: point(71, -12), control: point(79, -11))
        path.addCurve(to: point(33, -13), control1: point(58, -15), control2: point(45, -16))
        path.move(to: point(23, -1))
        path.addQuadCurve(to: point(100, -5), control: point(76, 1))
        path.addQuadCurve(to: point(23, -1), control: point(83, 2))
    }
    private static let petalVeins = Path { path in
        path.move(to: point(18, -5))
        path.addCurve(to: point(100, -5), control1: point(48, -15), control2: point(68, -8))
        path.addCurve(to: point(18, -5), control1: point(71, -7), control2: point(54, -12))
        path.move(to: point(35, 6))
        path.addQuadCurve(to: point(100, -5), control: point(75, 12))
        path.addQuadCurve(to: point(35, 6), control: point(82, 14))
    }
    private static let layers: [(count: Int, radius: Double, light: Double, colors: [UInt32])] = [
        (18, 68, 0.65, [0x1b421e, 0x1b421e, 0x65a844, 0xb4ed77, 0xe3ffb1]),
        (16, 59, 0.86, [0x1a411b, 0x1a411b, 0x74ae39, 0xb7ed66, 0xd6ff94]),
        (14, 49, 0.94, [0x1a4319, 0x1a4319, 0x78b03e, 0xc4f77b, 0xedffae]),
        (12, 39, 0.81, [0x2b541d, 0x2b541d, 0x84bc43, 0xbff168, 0xdeff89]),
        (10, 29, 0.94, [0x2f5c19, 0x2f5c19, 0x7dae2b, 0xcaef5e, 0xf5ff9a]),
        ( 8, 20, 0.98, [0x284620, 0x284620, 0x649820, 0xb6e337, 0xf3ff8b]),
        ( 6, 13, 0.90, [0x183f18, 0x183f18, 0x5b8114, 0xaccc34, 0xecff7c])
    ]

    /// Seven rings open in sequence. The six-second wave is independent of the growth value.
    static func bloom(_ context: inout GraphicsContext, in rect: CGRect, time: Double, progress: Double, ring:Int?=nil) {
        guard var center = fitted(context, rect, 146, 150) else { return }
        center.translateBy(x: 73, y: 75)
        let p = unit(progress)
        let phase = (time.isFinite ? time : 0) * tau / 6
        let bud = 0.33 + 0.645 * smooth(p / 0.69) + 0.025 * p
        let lift = smooth(p / 0.45)
        let foldColors = Gradient(colors: [
            rgb(0x112b11, opacity: 0.45), rgb(0x113409, opacity: 0.208),
            rgb(0x153511, opacity: 0.012), rgb(0xf4ffe2, opacity: 0.5)
        ])
        let fold = Paint.linearGradient(foldColors, startPoint: .zero, endPoint: point(0, 14))
        let highlights = solid(0xf2ffbe, 0.533)
        let veins = solid(0xf4ffe1, 0.267)
        for (index, layer) in layers.enumerated() where ring == nil || index == ring {
            let j = Double(index)
            let face = linear(18, 0, 100, 0, layer.colors)
            let width = (17 / Double(layer.count)) * (1.1 + 0.3 * (1 - lift))
            let open = smooth((p - (5 - j) * 0.069) / 0.324)
            let size = layer.radius * (0.70 + 0.30 * open) * bud
            let step = tau / Double(layer.count)
            for n in 0..<layer.count {
                let i = Double(n)
                let a = step * i + 2.39996 * j + sin(8 * i + 2.3 * j) * 0.038
                let wave = sin(phase - 2 * a + 0.43 * j)
                let length = size * (0.97 + 0.044 * sin(8.34 * i + j) + 0.035 * wave)
                let spin = a - 0.04 * j + 0.037 * wave + 0.073 * cos(phase) + (1 - open) * 0.71
                var leaf = center
                leaf.rotate(by: .radians(spin))
                leaf.scaleBy(x: length / 100, y: length * width * (1 + 0.13 * wave) / 100)
                leaf.fill(petal, with: face)
                leaf.fill(petalFold, with: fold)
                let shadow = 0.954 - layer.light + 0.102 * (1 + cos(a - 0.72)) + 0.064 * sin(6.42 * i + j)
                if shadow > 0.01 { leaf.fill(petal, with: solid(0x092b19, shadow)) }
                leaf.fill(petalHighlights, with: highlights)
                leaf.fill(petalVeins, with: veins)
            }
        }
        guard ring == nil || ring == 7 else{return}
        let core = 2.5 + bud * (4.5 + smooth((p - 0.7) / 0.3) * 3) + 0.4 * cos(phase)
        dot(center, 0, 0, core, solid(0x4f741a))
        for i in 0..<34 {
            let angle = Double(i) * 2.39996 + phase * 0.14
            let radius = sqrt(Double(i) / 35) * core
            let color: UInt32 = i < 11 ? 0xc4e538 : (i.isMultiple(of: 3) ? 0xa1cd32 : 0xefff76)
            dot(center, radius * cos(angle), radius * sin(angle), core * 0.155, solid(color))
        }
    }

    // MARK: - Campus Shuttle · 124 × 68

    private static let body = Path { p in
        p.move(to: point(3, 51))
        p.addLine(to: point(3, 15))
        p.addQuadCurve(to: point(12, 7), control: point(3, 7))
        p.addLine(to: point(99, 7))
        p.addQuadCurve(to: point(112, 14), control: point(109, 7))
        p.addLine(to: point(119, 34))
        p.addLine(to: point(119, 50))
        p.addQuadCurve(to: point(114, 56), control: point(119, 56))
        p.addLine(to: point(108, 56))
        p.addCurve(to: point(84, 56), control1: point(108, 39), control2: point(84, 39))
        p.addLine(to: point(38, 56))
        p.addCurve(to: point(14, 56), control1: point(38, 39), control2: point(14, 39))
        p.addLine(to: point(8, 56))
        p.addQuadCurve(to: point(3, 51), control: point(3, 56))
        p.closeSubpath()
    }
    private static let cabin = Path { p in
        p.move(to: point(6, 34))
        p.addLine(to: point(6, 19))
        p.addQuadCurve(to: point(11, 14), control: point(6, 14))
        p.addLine(to: point(103, 14))
        p.addQuadCurve(to: point(109.5, 18), control: point(108, 14))
        p.addLine(to: point(115, 33))
        p.addQuadCurve(to: point(112, 37), control: point(116, 37))
        p.addLine(to: point(9, 37))
        p.addQuadCurve(to: point(6, 34), control: point(6, 37))
        p.closeSubpath()
    }
    private static let reflection = Path { p in
        p.addLines([.zero, point(9, 0), point(-3, 23), point(-12, 23)])
        p.closeSubpath()
        p.addLines([point(12, 0), point(15, 0), point(3, 23), point(0, 23)])
        p.closeSubpath()
    }
    private static let livery = Path { p in
        p.addLines([point(31, 39), point(40, 39), point(52, 47),
                    point(71.5, 47), point(71.5, 50), point(50, 50)])
        p.closeSubpath()
        p.addLines([point(45, 39), point(49, 39), point(59, 45), point(55, 45)])
        p.closeSubpath()
    }

    /// The caller positions the vehicle on its route. Progress 1 parks the shuttle.
    static func shuttle(_ context: inout GraphicsContext, in rect: CGRect, time: Double, progress: Double) {
        guard let base = fitted(context, rect, 124, 68) else { return }
        let t = time.isFinite && unit(progress) < 1 ? time : 0
        var bus = base
        bus.translateBy(x: 0, y: 0.53 * sin(t * 8.6) + 0.15 * sin(t * 18))
        let black = solid(0x14171b)
        let yellow = linear(0, 8, 0, 56, [0xffec84, 0xffd352, 0xffce39, 0xffd346, 0xee9b0c])
        let glass = linear(0, 15, 0, 37, [0x10151d, 0x202d3a, 0x35465a])
        box(bus, 22, 4, 47, 7, 3.2, solid(0xd69a39))
        box(bus, 24, 3, 44, 3, 1.5, solid(0xffe186))
        box(bus, 10, 51, 103, 6.8, 3, black)
        bus.fill(body, with: yellow)
        box(bus, 11, 7.8, 89, 1.4, 0.7, solid(0xfff7bc))

        var windows = bus
        windows.clip(to: cabin)
        windows.fill(cabin, with: glass)
        for x in [19.0, 47, 64, 101] {
            var glint = windows
            glint.translateBy(x: x, y: 14)
            glint.fill(reflection, with: solid(0xe1f5ff, 0.141))
        }
        for x in [19.0, 36, 53, 71, 89] { box(windows, x, 13, 2.9, 25, 0.4, solid(0x121419)) }
        box(windows, 5, 18, 102, 1.3, 0.5, solid(0x12161d))
        box(windows, 6, 34, 100, 3, 0.3, solid(0x111419))
        bus.stroke(cabin, with: solid(0x12151a), lineWidth: 1.2)
        box(bus, 71.5, 13, 19, 42, 2, black)
        for x in [73.6, 81.8] {
            let pane = linear(x, 15, x + 3, 50, [0x25303d, 0x485765, 0x1b232e])
            box(bus, x, 15, 6.5, 35.3, 1.4, pane)
            box(bus, x + 0.8, 31, 0.9, 15, 0.45, solid(0xd39b3d))
        }
        box(bus, 73.6, 51.4, 14.6, 1.2, 0.6, solid(0xffe788))
        bus.fill(livery, with: solid(0xfff5c6))
        for x in [10.0, 65, 111] { box(bus, x, 51.8, 4, 1.8, 0.8, solid(0xa25912)) }
        for j in 0..<3 { box(bus, 6, 40 + 2.3 * Double(j), 9, 1, 0.5, solid(0x774514)) }
        box(bus, 2.2, 38.5, 2.8, 9, 1.1, solid(0xed4730))
        box(bus, 1.2, 51, 10, 4.2, 1.6, solid(0x404040))
        box(bus, 110, 50, 10.5, 4.8, 1.8, black)
        box(bus, 110.7, 42, 8.7, 4.9, 1.8, solid(0xbe7310))
        box(bus, 112, 42.7, 7.7, 3.2, 1.4, solid(0xfffdd5))
        box(bus, 107, 14, 14.5, 2.5, 1.1, black)
        box(bus, 117, 15.3, 5, 8, 1.7, solid(0x4d4438))
        box(bus, 118, 15.8, 4.1, 5.9, 1.4, solid(0xffd352))
        for x in [26.0, 96] { wheel(base, x: x, time: t) }
    }

    private static func wheel(_ base: GraphicsContext, x: Double, time: Double) {
        var hub = base
        hub.translateBy(x: x, y: 54.7)
        dot(hub, 0, 0, 10.3, solid(0x0b0b0e))
        ring(hub, 9.45, solid(0x343439), 1.3)
        dot(hub, 0, 0, 6.55, linear(0, -7, 0, 7, [0xf4f4e8, 0x8e8984, 0xe3e5d9]))
        dot(hub, 0, 0, 5.5, solid(0x353638))
        hub.rotate(by: .radians(time * 5.8))
        for _ in 0..<5 {
            box(hub, -0.8, -5.8, 1.6, 4, 0.6, solid(0x9ea1a0))
            hub.rotate(by: .radians(tau / 5))
        }
        dot(hub, 0, 0, 3, solid(0xf8c440))
        dot(hub, 0, 0, 1.9, solid(0x72521d))
    }
}
