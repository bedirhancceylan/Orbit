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

/// Explicit phase allows the two catalog layouts to render a deliberate still. A card
/// that was seen once on the desktop shows layers. Core Animation plays them, and their
/// pictures are painted on a queue of their own, so Orbit never waits for the river.
struct RiverScene: View {
    let light: RiverLight
    let still: Bool
    let phase: Double?
    /// Reduce Motion. The layers show one moment.
    let frozen: Bool
    /// The card is covered or the Mac is locked or asleep. The layers stay and stop.
    let paused: Bool
    /// The parts whose layers show their first picture. Until then something painted is under them.
    @State private var ready: Set<RiverLayers.Part> = []
    /// A card that nobody has seen yet paints the whole scene, and it stays until the layers are
    /// there. In a card in use the next visitor begins with the plain sky and water.
    @State private var whole: Bool

    init(light: RiverLight, still: Bool, phase: Double? = nil, frozen: Bool = false, paused: Bool = false) {
        (self.light, self.still, self.phase, self.frozen, self.paused) = (light, still, phase, frozen, paused)
        _whole = State(initialValue: still || phase != nil)
    }

    var body: some View {
        let live = !still && phase == nil
        let look = RiverLayers.Look(light: light, part: .sky, saving: Cadence.saving, frozen: frozen, paused: paused)
        ZStack {
            if !live || ready.count < 2 {
                RiverPainting(light: light, phase: phase ?? 0, whole: whole || !live, leaves: live).equatable()
            }
            if live {
                RiverLayers(look: look) { ready.insert(.sky) }
                RiverLayers(look: look.showing(.life)) { ready.insert(.life) }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The painted scene. It takes its time, so it is never painted again when the layers are on
/// their way to replace it.
private struct RiverPainting: View, Equatable {
    let light: RiverLight
    let phase: Double
    let whole: Bool, leaves: Bool

    static func == (a: Self, b: Self) -> Bool { b.leaves || a.light == b.light && a.phase == b.phase && a.whole == b.whole }

    var body: some View {
        Canvas { context, size in
            let brush = RiverBrush(context, size, light, at: phase)
            if whole { brush.play(.sky); brush.play(.life) } else { brush.ground() }
        }
    }
}

/// One colour of the scene. While a motion is recorded a brush mixes very many of them.
struct RiverTint: Equatable {
    let red: Double, green: Double, blue: Double
    var alpha = 1.0
    static let white = RiverTint(red: 1, green: 1, blue: 1)

    func opacity(_ share: Double) -> RiverTint { RiverTint(red: red, green: green, blue: blue, alpha: alpha * share) }
    var color: Color { Color(red: red, green: green, blue: blue, opacity: alpha) }
}

/// Paints the scene, or writes on a tape what it would paint. Both use the same drawing,
/// so the picture that Core Animation moves can not differ from the painted one.
struct RiverBrush {
    private(set) var g: GraphicsContext?
    let sky: RiverLight
    /// Seconds on the clock of the scene.
    private(set) var time = 0.0
    private(set) var tape: RiverTape?
    private var shelf: RiverShelf?
    private var place = RiverTape.Place()
    private var zoom = 1.0

    init(_ context: GraphicsContext, _ size: CGSize, _ sky: RiverLight, at time: Double = 0) {
        self.sky = sky
        self.time = time
        g = context
        fit(size)
    }

    init(_ shelf: RiverShelf, _ size: CGSize, _ sky: RiverLight) {
        self.sky = sky
        self.shelf = shelf
        zoom = shelf.density
        fit(size)
    }

    // Square desktop at any backing scale. On a landscape catalog tile,
    // extend the banks into the margins without stretching the anatomy.
    private mutating func fit(_ size: CGSize) {
        let scale = min(size.width / 252, size.height / 218)
        self = at((size.width - 252 * scale) / 2, (size.height - 252 * scale) / 2, scale, scale)
    }

    func play(_ part: RiverLayers.Part) {
        switch part {
        case .sky: heavens(); drift()
        case .life: landscape(); riverLife()
        }
    }

    func at(_ x: Double, _ y: Double, _ scaleX: Double = 1, _ scaleY: Double = 1,
            turn: Double = 0, opacity: Double = 1) -> Self {
        var copy = self
        if shelf != nil {
            copy.place.matrix = place.matrix.translatedBy(x: x, y: y).scaledBy(x: scaleX, y: scaleY)
            if turn != 0 { copy.place.matrix = copy.place.matrix.rotated(by: turn * .pi / 180) }
            copy.place.opacity *= opacity
            return copy
        }
        copy.g?.translateBy(x: x, y: y)
        copy.g?.scaleBy(x: scaleX, y: scaleY)
        copy.g?.rotate(by: .degrees(turn))
        copy.g?.opacity *= opacity
        return copy
    }

    /// A motion that closes after `period` seconds. Inside it only `time` may move a mark,
    /// fade it or stretch it. `from` is a moment at which a jump can not be seen. Between
    /// two of the `steps` it moves evenly. A `name` marks a long motion that the light
    /// does not change, and lets a reflection share it.
    func loop(_ period: Double, from: Double = 0, steps: Int = 24, name: String? = nil, _ draw: (RiverBrush) -> Void) {
        guard let shelf, !shelf.frozen else { draw(self); return }
        guard let tape else { assertionFailure("Only a reel can hold a loop"); return }
        guard tape.writing else { tape.note(place); return }
        tape.note(place, .reel(shelf.reel(name) { old in
            RiverReel(page(), period: period, from: from, steps: steps, like: old, draw)
        }))
    }

    /// A short loop whose shapes change. Everything in it follows from `share`, which goes from 0
    /// to 1 in a round. `span` is the part of a round in which it does. `grain` saves pixels
    /// where nothing is fine, and `frames` is how many pictures a second has.
    func film(_ name: String, every period: Double, from: Double = 0, span: Double? = nil, frames: Double = Cadence.scene, grain: Double = 1,
              _ draw: (RiverBrush, _ share: Double) -> Void) {
        let passed = (time - from) / period, share = passed - floor(passed)
        guard let shelf, !shelf.frozen else { draw(self, share); return }
        guard let tape else { assertionFailure("Only a reel can hold a film"); return }
        guard tape.writing else { tape.note(place); return }
        var page = page()
        // Whole pixels for a point, so that nearly equal sizes share one strip.
        page.zoom = max(1, (page.zoom * grain).rounded(.up))
        tape.note(place, .film(shelf.film(name, page.zoom) { old in
            RiverFilm(page, period: period, span: span ?? period, cells: max(1, Int(((span ?? period) * frames).rounded())), like: old, draw)
        }, from: from))
    }

    /// Nothing outside of `rect` is seen. What lies over each other inside fades as one.
    func window(_ rect: CGRect, opacity: Double = 1, _ draw: (RiverBrush) -> Void) {
        guard let shelf else {
            var copy = self
            copy.g?.clip(to: Path(rect))
            guard opacity < 1 else { draw(copy); return }
            copy.g?.opacity = opacity
            copy.g?.drawLayer { layer in
                var inner = self
                inner.g = layer
                draw(inner)
            }
            return
        }
        var frame = place
        frame.opacity *= opacity
        frame.height = rect.height
        guard let tape else { assertionFailure("Only a reel can hold a window"); return }
        tape.note(frame, tape.writing ? .window(rect, shelf.reel(nil) { _ in RiverReel(page(), draw) }) : nil)
    }

    /// Pixels for one point of this sheet, and the moment that its layers show first.
    var density: Double { zoom }
    var now: Double { shelf?.now ?? 0 }

    func onto(_ tape: RiverTape, at time: Double) -> Self {
        var copy = self
        copy.tape = tape
        copy.time = time
        return copy
    }

    /// Everything that `part` paints, as one still reel full of loops.
    func record(_ part: RiverLayers.Part, in room: CGSize) -> RiverReel {
        // The water hides what the sky paints below the horizon.
        let end = part == .sky ? min(room.height, CGPoint(x: 0, y: 112).applying(place.matrix).y) : room.height
        return RiverReel(self, room: CGRect(x: 0, y: 0, width: room.width, height: end)) { $0.play(part) }
    }

    /// The sheet of a loop has its own origin. Its layer carries the place of the sheet.
    private func page() -> Self {
        var copy = self
        copy.zoom = zoom * max(hypot(place.matrix.a, place.matrix.b), hypot(place.matrix.c, place.matrix.d))
        copy.place = .init()
        return copy
    }

    func mirror(_ flip: Bool) -> Self { flip ? at(252, 0, -1, 1) : self }

    func tone(_ moon: Int, _ dawn: Int, _ day: Int, _ alpha: Double = 1) -> RiverTint {
        func component(_ shift: Int) -> Double {
            let a = Double(moon >> shift & 255), b = Double(dawn >> shift & 255), c = Double(day >> shift & 255)
            return (a + (b - a + (c - b) * sky.highSun) * sky.daylight) / 255
        }
        return RiverTint(red: component(16), green: component(8), blue: component(0), alpha: alpha)
    }

    // SwiftUI's native vector notation: m move, l line, q quadratic, c cubic, h close.
    func shape(_ outline: String, _ color: RiverTint, width: Double = 0) {
        // Only the first moment of a loop needs the outline, the others ask where it lies.
        if let tape, !tape.writing { tape.note(place); return }
        guard let path = Path(outline) else { assertionFailure("Invalid river path"); return }
        paint(path, color, width)
    }

    func paint(_ path: Path, _ color: RiverTint, _ width: Double = 0) { paint(path, .plain(color), width) }

    private func paint(_ path: Path, _ ink: RiverInk, _ width: Double = 0) {
        if let tape { tape.note(place, tape.writing ? .shape(path, ink, width) : nil); return }
        if width > 0 {
            g?.stroke(path, with: ink.shading, style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
        } else {
            g?.fill(path, with: ink.shading)
        }
    }

    private static let disc = Path(ellipseIn: CGRect(x: -1, y: -1, width: 2, height: 2))

    func oval(_ x: Double, _ y: Double, _ rx: Double, _ ry: Double, _ color: RiverTint, width: Double = 0) {
        // On a tape a filled oval is a stretched circle, so a loop can change its size.
        if tape != nil, width == 0 { at(x, y, rx, ry).paint(Self.disc, color); return }
        paint(Path(ellipseIn: CGRect(x: x-rx, y: y-ry, width: 2*rx, height: 2*ry)), color, width)
    }

    private func band(_ top: Double, _ bottom: Double, _ colors: [RiverTint]) {
        paint(Path(CGRect(x: -120, y: top, width: 492, height: bottom-top)), .band(colors, top, bottom))
    }

    func halo(_ x: Double, _ y: Double, _ r: Double, _ color: RiverTint) {
        at(x, y).paint(Path(ellipseIn: CGRect(x: -r, y: -r, width: 2*r, height: 2*r)), .glow(color, r))
    }

    /// A line from here to `end` that loses its light on the way.
    func streak(_ end: CGPoint, _ color: RiverTint, _ width: Double) {
        var line = Path()
        line.move(to: .zero)
        line.addLine(to: end)
        paint(line, .streak(color, end), width)
    }

    var light: RiverTint { tone(0xabedff, 0xffdf8c, 0xfff2bc) }
    var deep: RiverTint { tone(0x050e28, 0x241934, 0x072637) }
    var edge: RiverTint { tone(0x4d9fc6, 0xff9950, 0xe8b56c) }

    /// Only sky and water, for the moment before the pictures of a new visitor are ready.
    func ground() {
        air()
        water()
    }
    private func air() {
        let dawn = sky.afterNoon ? 0xfe7052 : 0xffac72
        let blue = sky.afterNoon ? 0x2b90b6 : 0x268bac
        band(0, 112, [tone(0x070929, 0x271e51, 0x133c68), tone(0x132150, sky.afterNoon ? 0xaa3558 : 0xb96f8f, blue),
                      tone(0x235d86, dawn, 0x73c8d0), tone(0x47b3b9, 0xffcf82, 0xffecbb)])
    }
    private func water() {
        band(110, 253, [tone(0x54bed2, 0xffca7a, 0xffecb2), tone(0x22688a, 0xc45f66, 0x3c939b),
                        tone(0x12375f, 0x663350, 0x145372), tone(0x061027, 0x211630, 0x0e2845)])
    }

    func heavens() {
        let x = sky.lightX, y = sky.lightY
        air()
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
        water()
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

    private func acacia(_ bark: RiverTint, _ rim: RiverTint) {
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
