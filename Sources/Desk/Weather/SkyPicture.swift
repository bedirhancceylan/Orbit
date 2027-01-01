import AppKit
import SwiftUI

/// The sky in a few solid shapes, and how each of them moves. The layers and the picture that stands still ask the same list.
struct SkyScene: Hashable {
    enum Kind { case clear, few, cloudy, fog, rain, snow, storm }
    static let size = CGSize(width: 60, height: 52)
    static let sun = 0xFFC857, moon = 0xFFE2A0, cloud = 0xE6E8EC, shade = 0x8F939B, rain = 0x8CCCFC
    let kind: Kind
    let night: Bool
    /// A white cloud would be lost on the light finish.
    var light = false

    /// The codes of the World Meteorological Organization, like in the words beside the picture.
    init(_ code: Int, night: Bool, light: Bool = false) {
        self.light = light
        switch code {
        case 0: kind = .clear
        case 1, 2: kind = .few
        case 45, 48: kind = .fog
        case 51...67, 80...82: kind = .rain
        case 71...77, 85, 86: kind = .snow
        case 95...99: kind = .storm
        default: kind = .cloudy
        }
        self.night = night
    }

    /// Times in seconds. `from` is the share of a round that has passed at the start, so no two parts go in step.
    enum Way: Equatable {
        case still
        case turn(every: Double)
        case drift(by: Double, every: Double, from: Double)
        case fall(CGSize, sway: Double, every: Double, from: Double)
        case glimmer(every: Double, from: Double)
        case flash(every: Double)

        var every: Double {
            switch self {
            case .still: 0
            case .turn(let every), .flash(let every): every
            case .drift(_, let every, _), .fall(_, _, let every, _), .glimmer(let every, _): every
            }
        }
        var from: Double {
            switch self {
            case .drift(_, _, let from), .fall(_, _, _, let from), .glimmer(_, let from): from
            default: 0
            }
        }
        /// Where a part is after a share of its round, and how bright.
        func state(_ share: Double) -> (shift: CGSize, angle: Double, light: Double) {
            let wave = sin(share * 2 * .pi)
            switch self {
            case .still: return (.zero, 0, 1)
            case .turn: return (.zero, share * 2 * .pi, 1)
            case .drift(let room, _, _): return (CGSize(width: room * wave, height: 0), 0, 1)
            // It comes out from behind the cloud and is gone before it would stop.
            case .fall(let way, let sway, _, _):
                let light = min(1, min(share / 0.15, (1 - share) / 0.3))
                return (CGSize(width: Double(way.width) * share + sway * wave, height: Double(way.height) * share), 0, light)
            case .glimmer: return (.zero, 0, 0.7 + 0.3 * wave)
            // Two short flickers, then a long rest.
            case .flash: return (.zero, 0, (0.84..<0.87).contains(share) || (0.9..<0.93).contains(share) ? 0.35 : 1)
            }
        }
        func state(at time: Double) -> (shift: CGSize, angle: Double, light: Double) {
            guard every > 0 else { return state(0) }
            let passed = time / every + from
            return state(passed - passed.rounded(.down))
        }
    }
    struct Part {
        let path: CGPath, tint: Int
        var way = Way.still
    }

    private static let onLight = [sun: 0xF2A71B, moon: 0xD9A531, cloud: 0xAEB8C6, shade: 0x8792A3, rain: 0x3F8FD2, 0xFFFFFF: 0x8FA2BA]
    /// From the back to the front.
    var parts: [Part] {
        light ? shapes.map { Part(path: $0.path, tint: Self.onLight[$0.tint] ?? $0.tint, way: $0.way) } : shapes
    }
    private var shapes: [Part] {
        switch kind {
        case .clear where night:
            return [.init(path: Self.crescent(CGPoint(x: 30, y: 27), 16), tint: Self.moon),
                    .init(path: Self.disc(47, 12, 1.8), tint: 0xFFFFFF, way: .glimmer(every: 5, from: 0)),
                    .init(path: Self.disc(53, 23, 1.3), tint: 0xFFFFFF, way: .glimmer(every: 7, from: 0.4)),
                    .init(path: Self.disc(11, 12, 1.3), tint: 0xFFFFFF, way: .glimmer(every: 6, from: 0.7))]
        case .clear:
            return [.init(path: Self.disc(30, 26, 11.5), tint: Self.sun), .init(path: Self.rays(CGPoint(x: 30, y: 26), 16.5, 21), tint: Self.sun, way: .turn(every: 80))]
        case .few:
            let light: [Part] = night ? [.init(path: Self.crescent(CGPoint(x: 22, y: 18), 11), tint: Self.moon)]
                : [.init(path: Self.disc(21, 18, 9), tint: Self.sun), .init(path: Self.rays(CGPoint(x: 21, y: 18), 12.8, 16.5), tint: Self.sun, way: .turn(every: 80))]
            return light + [.init(path: Self.puff(0, 1), tint: Self.cloud, way: .drift(by: 1.6, every: 16, from: 0))]
        case .cloudy:
            return [.init(path: Self.puff(13, -3, 0.8), tint: Self.shade, way: .drift(by: 2.4, every: 21, from: 0.5)),
                    .init(path: Self.puff(-4, 3, 0.95), tint: Self.cloud, way: .drift(by: 1.6, every: 16, from: 0))]
        case .fog:
            return [.init(path: Self.puff(2, -7, 0.9), tint: Self.cloud, way: .drift(by: 1.2, every: 18, from: 0)),
                    .init(path: Self.bar(12, 42, 34), tint: Self.shade, way: .drift(by: 3, every: 13, from: 0.2)),
                    .init(path: Self.bar(20, 48, 32), tint: Self.shade, way: .drift(by: 3, every: 17, from: 0.7))]
        case .rain:
            let drops = [(20.0, 0.12), (30, 0.6), (40, 0.36), (49, 0.84)].map { Self.drop($0.0, from: $0.1) }
            return drops + [.init(path: Self.puff(0, -9), tint: Self.cloud, way: .drift(by: 1.2, every: 18, from: 0))]
        case .snow:
            let flakes = [(18.0, 0.15), (28, 0.62), (38, 0.38), (48, 0.8)].map { place, from in
                Part(path: Self.disc(place, 33, 2.1), tint: 0xFFFFFF, way: .fall(CGSize(width: 0, height: 17), sway: 1.6, every: 5.2, from: from))
            }
            return flakes + [.init(path: Self.puff(0, -9), tint: Self.cloud, way: .drift(by: 1.2, every: 18, from: 0))]
        case .storm:
            let drops = [(19.0, 0.2), (48, 0.65)].map { Self.drop($0.0, from: $0.1) }
            return drops + [.init(path: Self.puff(0, -9), tint: Self.shade, way: .drift(by: 1.2, every: 18, from: 0)),
                            .init(path: Self.bolt, tint: Self.sun, way: .flash(every: 7))]
        }
    }

    private static func disc(_ x: Double, _ y: Double, _ radius: Double) -> CGPath {
        CGPath(ellipseIn: CGRect(x: x - radius, y: y - radius, width: 2 * radius, height: 2 * radius), transform: nil)
    }
    private static func bar(_ x: Double, _ y: Double, _ width: Double) -> CGPath {
        CGPath(roundedRect: CGRect(x: x, y: y, width: width, height: 2.6), cornerWidth: 1.3, cornerHeight: 1.3, transform: nil)
    }
    private static func puff(_ x: Double, _ y: Double, _ scale: Double = 1) -> CGPath {
        let path = CGMutablePath(), place = CGAffineTransform(a: scale, b: 0, c: 0, d: scale, tx: x, ty: y)
        path.addRoundedRect(in: CGRect(x: 12, y: 27, width: 44, height: 19), cornerWidth: 9.5, cornerHeight: 9.5, transform: place)
        path.addEllipse(in: CGRect(x: 21, y: 11, width: 26, height: 26), transform: place)
        path.addEllipse(in: CGRect(x: 13, y: 22, width: 17, height: 17), transform: place)
        return path
    }
    /// Short strokes around the sun. Eight of them look the same from every side, so their middle is that of the sun.
    private static func rays(_ middle: CGPoint, _ inner: Double, _ outer: Double) -> CGPath {
        let path = CGMutablePath()
        for index in 0..<8 {
            let angle = Double(index) * .pi / 4 + 0.2, x = cos(angle), y = sin(angle)
            path.move(to: CGPoint(x: Double(middle.x) + inner * x, y: Double(middle.y) + inner * y))
            path.addLine(to: CGPoint(x: Double(middle.x) + outer * x, y: Double(middle.y) + outer * y))
        }
        return stroked(path)
    }
    private static func drop(_ x: Double, from: Double) -> Part {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: x + 2.2, y: 30))
        path.addLine(to: CGPoint(x: x, y: 36.5))
        return Part(path: stroked(path), tint: rain, way: .fall(CGSize(width: -5, height: 15), sway: 0, every: 1.3, from: from))
    }
    private static func stroked(_ path: CGPath) -> CGPath {
        path.copy(strokingWithWidth: 2.6, lineCap: .round, lineJoin: .round, miterLimit: 1)
    }
    private static func crescent(_ middle: CGPoint, _ radius: Double) -> CGPath {
        disc(Double(middle.x), Double(middle.y), radius).subtracting(disc(Double(middle.x) + radius * 0.62, Double(middle.y) - radius * 0.3, radius * 0.84))
    }
    private static let bolt: CGPath = {
        let path = CGMutablePath()
        path.addLines(between: [CGPoint(x: 35, y: 31), CGPoint(x: 27, y: 42), CGPoint(x: 33, y: 42), CGPoint(x: 31, y: 51), CGPoint(x: 40, y: 39), CGPoint(x: 34, y: 39), CGPoint(x: 37, y: 31)])
        path.closeSubpath()
        return path
    }()
}

/// The one colourful thing on the weather card. It is alive while somebody can see it.
struct SkyPicture: View {
    let scene: SkyScene
    /// Covered. The layers stay where they are and nothing is drawn.
    var paused = false
    /// An example and a card with Reduce Motion show one moment.
    var still = false
    @Environment(\.cardIsLive) private var live
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        let moves = live && !reduced && !still
        ZStack {
            Group {
                if moves { SkyLayers(scene: scene, paused: paused) } else { SkyStill(scene: scene) }
            }.id(scene).transition(.opacity)
        }
        .frame(width: SkyScene.size.width, height: SkyScene.size.height)
        .animation(CardLook.motion(.change, reduced: !moves), value: scene)
        .accessibilityHidden(true).allowsHitTesting(false)
    }
}

/// One moment of the picture.
struct SkyStill: View {
    let scene: SkyScene
    var time = 0.0

    var body: some View {
        Canvas { context, _ in
            for part in scene.parts {
                let state = part.way.state(at: time), box = part.path.boundingBoxOfPath
                var place = context
                place.opacity = state.light
                place.translateBy(x: box.midX + state.shift.width, y: box.midY + state.shift.height)
                place.rotate(by: .radians(state.angle))
                place.translateBy(x: -box.midX, y: -box.midY)
                place.fill(Path(part.path), with: .color(.rgb(part.tint)))
            }
        }
    }
}

struct SkyLayers: NSViewRepresentable {
    let scene: SkyScene
    let paused: Bool

    func makeNSView(context: Context) -> SkyStage { SkyStage(frame: .zero) }
    func updateNSView(_ view: SkyStage, context: Context) { view.show(scene, paused: paused) }
}

/// Every shape is a small picture that is painted once. Core Animation moves it, clouds and snow with few frames.
@MainActor final class SkyStage: LayerStage {
    private let sheet = CALayer()
    private var scene: SkyScene?
    private var drawn: CGFloat = 0

    func show(_ next: SkyScene, paused: Bool) {
        if next != scene {
            scene = next
            rebuild()
        }
        rest(paused)
    }
    /// The person may show the card larger than it was painted for.
    override func layout() {
        super.layout()
        if scene != nil, drawn != fineness { rebuild() }
    }

    /// Uncovered, everything is where it would have been anyway.
    private func rest(_ paused: Bool) {
        guard (sheet.speed == 0) != paused else { return }
        let now = paused ? sheet.convertTime(EndlessMotion.moment.media, from: nil) : 0
        sheet.speed = paused ? 0 : 1
        sheet.timeOffset = now
    }

    override func compose() {
        guard let layer, let scene else { return }
        drawn = fineness
        if sheet.superlayer == nil {
            sheet.anchorPoint = .zero
            layer.addSublayer(sheet)
        }
        sheet.sublayers = nil
        for part in scene.parts {
            // Room for the soft edge of a shape.
            let box = part.path.boundingBoxOfPath.insetBy(dx: -1, dy: -1), plate = CALayer()
            plate.bounds = CGRect(origin: .zero, size: box.size)
            plate.position = CGPoint(x: box.midX, y: box.midY)
            plate.contents = Self.picture(box.size, drawn) { context in
                context.translateBy(x: -box.minX, y: -box.minY)
                context.addPath(part.path)
                context.setFillColor(Self.color(part.tint))
                context.fillPath()
            }
            play(part.way, on: plate)
            sheet.addSublayer(plate)
        }
    }
    private static func color(_ hex: Int) -> CGColor {
        CGColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
    }

    private func play(_ way: SkyScene.Way, on plate: CALayer) {
        let every = way.every, began = -way.from * way.every, home = plate.position
        switch way {
        case .still: return
        case .turn:
            EndlessMotion.play(plate, "transform.rotation.z", every: every, began: began, frames: Cadence.sky, steps: 1) { way.state($0).angle }
        case .drift:
            EndlessMotion.play(plate, "position.x", every: every, began: began, frames: Cadence.sky, steps: 24) { home.x + way.state($0).shift.width }
        case .fall(let distance, _, _, _):
            let frames = Cadence.pace(Double(distance.height) / every * Double(zoom))
            EndlessMotion.play(plate, "position", every: every, began: began, frames: frames, steps: 24) {
                let shift = way.state($0).shift
                return NSValue(point: CGPoint(x: home.x + shift.width, y: home.y + shift.height))
            }
            EndlessMotion.play(plate, "opacity", every: every, began: began, frames: frames, steps: 24) { Float(way.state($0).light) }
        case .glimmer:
            EndlessMotion.play(plate, "opacity", every: every, began: began, frames: Cadence.sky, steps: 24) { Float(way.state($0).light) }
        case .flash:
            EndlessMotion.play(plate, "opacity", every: every, began: began, frames: Cadence.scene, steps: 100) { Float(way.state($0).light) }
        }
    }
}
