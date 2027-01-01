import SwiftUI

/// Civil time selects a visitor, solar time lights its habitat. Neither
/// quantity is the fraction of the civil day (which may be 23 or 25 hours).
struct RiverLight: Equatable {
    let visitor: Visitor
    let elevation: Double
    let angle: Double
    let night: Bool

    enum Visitor: Int, CaseIterable {
        case crocodile, lynx, wolf, owl, fox, hare, crane, gazelle, zebra, stag, giraffe, lions
        case hippo, elephant, rhino, wildebeest, flamingo, cheetah, elk, leopard, eagleOwl, panther, caiman, jackal
        case caracal, jaguar
    }

    init(hour: Int, minute: Int, solarElevation: Double? = nil, hourAngle: Double? = nil, night: Bool? = nil) {
        let dark = night ?? !(6..<18).contains(hour)
        self.night = dark
        visitor = Self.visit(hour: hour, dark: dark)
        let local = (Double(hour) + Double(minute) / 60 - 12) * .pi / 12
        angle = hourAngle ?? local
        elevation = solarElevation ?? 46 * cos(local)
    }

    static func visit(hour: Int, dark: Bool) -> Visitor {
        let regular = (0..<24).contains(hour) ? Visitor(rawValue: hour) ?? .crocodile : .crocodile
        guard dark else { return regular }
        switch hour {
        case 5: return .caracal
        case 6, 15: return .crocodile
        case 7, 16: return .owl
        case 8: return .wolf
        case 10: return .lynx
        case 12: return .caiman
        case 13: return .eagleOwl
        case 14: return .panther
        case 18: return .jaguar
        default: return regular
        }
    }

    /// Use the same event minute that the daylight sheet presents. If local
    /// midnight falls between sunrise and sunset, the pair is reversed.
    static func night(at date: Date, rise: Date?, set: Date?, elevation: Double) -> Bool {
        switch (rise.map(ClockSolarDisplay.rounded), set.map(ClockSolarDisplay.rounded)) {
        case let (rise?, set?) where rise < set: return date < rise || date >= set
        case let (rise?, set?) where set < rise: return date >= set && date < rise
        case let (rise?, nil): return date < rise
        case let (nil, set?): return date >= set
        default: return elevation < -0.833
        }
    }

    var daylight: Double { Self.smooth((elevation + 12) / 18) }
    var highSun: Double { Self.smooth((elevation - 2) / 45) }
    var afterNoon: Bool { sin(angle) >= 0 }
    var lightStrength: Double { Self.smooth(abs(elevation + 6) / 6) }
    var lightX: Double { 126 + 82 * sin(angle) * (elevation >= -6 ? 1 : -1) }
    var lightY: Double { 101 - 50 * sqrt(min(1, abs(elevation) / 48)) }
    var shadow: Double { (126 - lightX) * lightStrength * (0.18 + 0.44 * (1 - highSun)) }

    static func smooth(_ value: Double) -> Double {
        let x = min(1, max(0, value))
        return x * x * (3 - 2 * x)
    }
}

/// Explicit phase allows the two catalog layouts and Reduce Motion to render
/// a deliberate still. Only the visible desktop mounts a frame schedule.
struct RiverScene: View {
    let light: RiverLight
    let still: Bool
    var phase: Double? = nil

    /// Clouds need fewer frames than legs. Low Power Mode halves both.
    nonisolated static func frames(_ rate: Double, saving: Bool = ProcessInfo.processInfo.isLowPowerModeEnabled) -> Double {
        saving ? rate / 2 : rate
    }

    nonisolated static func animates(visible: Bool, preview: Bool, reduced: Bool) -> Bool {
        visible && !preview && !reduced
    }

    var body: some View {
        ZStack {
            Canvas { context, size in RiverBrush(context, size, light).heavens() }
            moving(15) { time in
                Canvas { context, size in RiverBrush(context, size, light).drift(time) }
            }
            Canvas { context, size in RiverBrush(context, size, light).landscape() }
            moving(30) { time in
                Canvas { context, size in RiverBrush(context, size, light).riverLife(time) }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// The land between both moving layers is only drawn when the light changes.
    @ViewBuilder private func moving<Layer: View>(_ rate: Double, @ViewBuilder _ layer: @escaping (Double) -> Layer) -> some View {
        if let phase {
            layer(phase)
        } else if still {
            layer(0)
        } else {
            TimelineView(.animation(minimumInterval: 1 / Self.frames(rate))) { time in
                layer(RiverVisit.clock(time.date))
            }
        }
    }
}

struct RiverBrush {
    var g: GraphicsContext
    let sky: RiverLight

    init(_ context: GraphicsContext, _ size: CGSize, _ sky: RiverLight) {
        self.sky = sky
        g = context
        // Square desktop at any backing scale. On a landscape catalog tile,
        // extend the banks into the margins without stretching the anatomy.
        let scale = min(size.width / 252, size.height / 218)
        g.translateBy(x: (size.width - 252 * scale) / 2, y: (size.height - 252 * scale) / 2)
        g.scaleBy(x: scale, y: scale)
    }

    func at(_ x: Double, _ y: Double, _ scaleX: Double = 1, _ scaleY: Double = 1,
            turn: Double = 0, opacity: Double = 1) -> Self {
        var copy = self
        copy.g.translateBy(x: x, y: y)
        copy.g.scaleBy(x: scaleX, y: scaleY)
        copy.g.rotate(by: .degrees(turn))
        copy.g.opacity *= opacity
        return copy
    }

    func mirror(_ flip: Bool) -> Self { flip ? at(252, 0, -1, 1) : self }

    func tone(_ moon: Int, _ dawn: Int, _ day: Int, _ alpha: Double = 1) -> Color {
        func component(_ shift: Int) -> Double {
            let a = Double(moon >> shift & 255), b = Double(dawn >> shift & 255), c = Double(day >> shift & 255)
            return (a + (b - a + (c - b) * sky.highSun) * sky.daylight) / 255
        }
        return Color(red: component(16), green: component(8), blue: component(0), opacity: alpha)
    }

    // SwiftUI's native vector notation: m move, l line, q quadratic, c cubic, h close.
    func shape(_ outline: String, _ color: Color, width: Double = 0) {
        guard let path = Path(outline) else { assertionFailure("Invalid river path"); return }
        paint(path, color, width)
    }

    func paint(_ path: Path, _ color: Color, _ width: Double = 0) {
        if width > 0 {
            g.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
        } else {
            g.fill(path, with: .color(color))
        }
    }

    func oval(_ x: Double, _ y: Double, _ rx: Double, _ ry: Double, _ color: Color, width: Double = 0) {
        paint(Path(ellipseIn: CGRect(x: x-rx, y: y-ry, width: 2*rx, height: 2*ry)), color, width)
    }

    func band(_ top: Double, _ bottom: Double, _ colors: [Color], path: Path? = nil) {
        let range = CGRect(x: -120, y: top, width: 492, height: bottom-top)
        g.fill(path ?? Path(range), with: .linearGradient(Gradient(colors: colors),
            startPoint: CGPoint(x: 0, y: top), endPoint: CGPoint(x: 0, y: bottom)))
    }

    func halo(_ x: Double, _ y: Double, _ r: Double, _ color: Color) {
        let bounds = CGRect(x: x-r, y: y-r, width: r*2, height: r*2)
        g.fill(Path(ellipseIn: bounds), with: .radialGradient(
            Gradient(colors: [color, color.opacity(0.42), color.opacity(0)]),
            center: CGPoint(x: x, y: y), startRadius: 0, endRadius: r))
    }

    var light: Color { tone(0xabedff, 0xffdf8c, 0xfff2bc) }
    var deep: Color { tone(0x050e28, 0x241934, 0x072637) }
    var edge: Color { tone(0x4d9fc6, 0xff9950, 0xe8b56c) }

    func heavens() {
        let x = sky.lightX, y = sky.lightY
        let dawn = sky.afterNoon ? 0xfe7052 : 0xffac72
        let blue = sky.afterNoon ? 0x2b90b6 : 0x268bac
        band(0, 112, [tone(0x070929, 0x271e51, 0x133c68), tone(0x132150, sky.afterNoon ? 0xaa3558 : 0xb96f8f, blue),
                      tone(0x235d86, dawn, 0x73c8d0), tone(0x47b3b9, 0xffcf82, 0xffecbb)])
        halo(x, y, 97, light.opacity(0.48 * sky.lightStrength))
        if sky.daylight < 1 {
            for i in 0..<64 {
                let r = i % 7 == 0 ? 0.75 : 0.4
                let starX = Double((i * i * 7 + i * 43) % 391) - 63
                let starY = Double((i * 37 + i * i * 2) % 71) + 4
                oval(starX, starY, r, r, .white.opacity((1 - sky.daylight) * 0.78))
            }
        }
        let strength = sky.lightStrength
        halo(x, y, 36, light.opacity(0.84 * strength))
        oval(x, y, 12, 12, .white.opacity(0.94 * strength))
        if sky.elevation < -6 {
            oval(x-4, y-3, 10.5, 10.5, tone(0x416989, 0x775679, 0x416989, strength))
        }
    }

    func landscape() {
        let x = sky.lightX, strength = sky.lightStrength
        shape("-115 65 m -55 48 -21 81 14 76 c 24 77 36 84 45 82 c 66 73 68 83 85 84 c 105 87 119 94 128 90 c 142 82 147 87 159 80 c 175 70 177 79 191 74 c 216 66 229 80 245 67 c 275 51 301 72 356 59 c 356 115 l -115 115 l h",
              tone(0x25517b, 0xbe5463, 0x689ca7, 0.65))
        shape("-115 80 m -56 71 -10 75 26 86 c 38 90 55 85 67 94 c 103 92 117 105 148 97 c 173 91 186 86 207 86 c 255 74 293 81 356 75 c 356 116 l -115 116 l h",
              tone(0x1c3965, 0x91385a, 0x42788a, 0.88))
        let far = tone(0x0c274e, 0x65304e, 0x23586b)
        shape("-115 90 m 23 87 63 116 121 106 c 179 102 222 87 356 76 c 356 118 l -115 118 l h", far)
        for i in 0..<37 {
            let x = Double(i*12 - 90), y = 108 - 0.094 * abs(x - 116)
            let h = Double(i*7%13) + 2
            oval(x, y+3, 13, h/2, far)
            if i % 3 == 0 { at(x, y, h/70, h/70).acacia(far, far) }
        }
        band(110, 253, [tone(0x54bed2, 0xffca7a, 0xffecb2), tone(0x22688a, 0xc45f66, 0x3c939b),
                        tone(0x12375f, 0x663350, 0x145372), tone(0x061027, 0x211630, 0x0e2845)])
        at(x, 110, 0.32 + 0.30 * sky.daylight, 1.85).halo(0, 20, 44, light.opacity(0.55 * strength))
        for i in 0..<2 {
            let bank = mirror(i == 1)
            let back = tone(0x0a1b3d, 0x532142, 0x16495a)
            bank.shape("-120 95 m -16 92 20 110 82 112 c 61 114 24 113 15 115 c 47 117 59 120 69 122 c 24 126 -39 130 -120 129 c h", back)
            bank.at(0, 231, 1, -1, opacity: 0.32).shape("-112 98 m 0 98 20 110 82 112 c -112 116 l h", back)
            bank.at(29, 113, 0.31, 0.32).acacia(back, back)
            bank.at(-37, 115, 0.7, 0.66).acacia(back, back)
            bank.at(52, 112, 0.21, 0.22).acacia(back, back)
        }
        let shore = mirror(true)
        shore.at(12, 151, 0.98, 1.21).acacia(deep, edge.opacity(0.8))
        shore.shape("-120 127 m 14 125 40 154 91 155 c 135 157 141 159 154 165 c 128 169 34 164 -3 170 c -52 178 -70 171 -120 172 c h", deep)
        shore.shape("-120 123 m -22 122 3 131 28 140 c 48 147 48 152 92 156 c 46 159 22 148 -1 152 c -49 148 -77 158 -120 163 c h",
                    tone(0x14385a, 0x95424a, 0x34625c))
        shore.shape("17 137 m 51 149 48 154 111 157 c 130 158 144 162 154 165 c 115 156 80 160 37 151 c h", edge)
        shore.at(14, 153).reeds(1)
        shore.at(36, 155, 0.64, 0.68).reeds(2)
        shore.mirror(true).at(5, 205, 1.55, 1.45).reeds(3)
        shore.mirror(true).shape("-110 196 m 0 193 21 206 48 215 c 13 226 -26 226 -110 235 c h", deep)
        // Low sunlight washes the mountains and grass with a warmer edge.
        halo(x, 88, 64, light.opacity((1 - sky.highSun) * sky.daylight * strength * 0.31))
        for i in 0..<15 {
            let x = Double(i*13%117)-11
            shore.oval(x, 163+sin(x)*2, 2 + Double(i%5), 0.8 + Double(i%3), deep)
            let blade = shore.at(32 + Double(i*17%78), 157 + sin(x)*2, 0.5, 0.5 + 0.26*sin(x))
            blade.shape("-2 2 m -4 -6 l 0 0 l 2 -10 l 2 0 l 6 -5 l 4 2 l h", deep)
        }
    }

    private func acacia(_ bark: Color, _ rim: Color) {
        shape("-5 1 m -1 -8 -3 -18 0 -28 c -13 -45 -25 -39 -41 -59 c -24 -44 -11 -47 2 -34 c 3 -43 -9 -48 -8 -61 c -5 -52 4 -48 6 -41 c 14 -45 15 -55 29 -58 c 20 -51 17 -40 4 -35 c 3 -30 l 14 -35 24 -33 35 -45 c 29 -35 23 -33 47 -42 c 33 -31 15 -33 5 -24 c 1 -15 2 -9 5 1 c h", bark)
        shape("4 0 m 1 -11 0 -20 5 -26 c 11 -30 16 -31 23 -33 c 13 -31 7 -28 6 -24 c 1 -14 6 -5 6 0 c h", rim)
        for i in 0..<31 {
            let x = Double((i*17)%96) - 46
            let y = -63 + abs(x)*0.16 + Double(i*7%10)
            let ox = i % 3 == 0 ? 21.0 : -6
            let oy = i % 3 == 0 ? 12.0 : 0
            let w = 6 + Double(i%11), h = 2.5 + Double(i%4)
            oval(x+ox, y+oy-0.75, w, h, rim)
            oval(x+ox, y+oy, w+0.5, h, bark)
        }
    }

    private func reeds(_ seed: Int) {
        for i in 0..<23 {
            let x = Double(i*31%37)-23
            let h = Double((i*53+seed*11)%29)+7
            let dx = 10*sin(x)
            var leaf = Path()
            leaf.move(to: CGPoint(x: x-1.2, y: 1))
            leaf.addQuadCurve(to: CGPoint(x: x+dx, y: -h), control: CGPoint(x: x-1, y: -h*0.7))
            leaf.addQuadCurve(to: CGPoint(x: x+1.7, y: 1), control: CGPoint(x: x+2, y: -h*0.5))
            paint(leaf, i%4 == 0 ? edge.opacity(0.8) : deep)
        }
    }
}
