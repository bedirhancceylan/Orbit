import SwiftUI

/// The ring represents the output level, never a microphone sample or a
/// playback measurement. A disconnected output has no bright marks.
struct OutputGauge: View {
    enum Device: Hashable {
        case buds, speakers, headphones, display, airplay, unavailable

        init(name: String, transport: String) {
            let name = PanelID.normalized(name)
            if transport == "HDMI" { self = .display }
            else if transport == "AirPlay" { self = .airplay }
            else if name.contains("airpods") && !name.contains("max") { self = .buds }
            else if ["headphone", "headset", "kulaklik", "beats", "airpods max"].contains(where: name.contains) {
                self = .headphones
            } else { self = .speakers }
        }

        var symbol: String {
            switch self {
            case .headphones: return "headphones"
            case .display: return "display"
            case .airplay: return "airplayaudio"
            case .unavailable: return "speaker.slash.fill"
            default: return "hifispeaker.fill"
            }
        }
    }

    let device: Device
    var percent: Double
    /// Where the arrival of the card stands. The marks light up one after the other.
    var run = 1.0
    /// Nothing is heard, whatever the level. The marks still show the level that comes back.
    var muted = false
    @Environment(\.accessibilityReduceMotion) private var reduced

    nonisolated static let marks = 45
    /// How many marks are lit.
    nonisolated static func lit(_ percent: Double, run: Double = 1) -> Int {
        guard percent.isFinite else { return 0 }
        return Int((min(100, max(0, percent)) * Double(marks) / 100 * CardArrival.share(run)).rounded())
    }
    nonisolated static func symbol(_ percent: Double, muted: Bool) -> String {
        muted || percent <= 0 ? "speaker.slash.fill" : percent < 40 ? "speaker.wave.1.fill" : "speaker.wave.2.fill"
    }

    var body: some View {
        ZStack {
            OutputRing(percent: percent, run: run, lit: muted ? CardLook.faint : 0xC9CCD2)
            // Another device takes the place of the one before. The marks only travel to its level.
            picture.id(device).transition(.scale(scale: 0.96).combined(with: .opacity))
            Image(systemName: Self.symbol(percent, muted: muted))
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(InkColor.hex(CardLook.quiet)).offset(y: 34)
                .opacity(device == .unavailable ? 0 : 1)
        }
        .animation(CardLook.motion(.arrive, reduced: reduced), value: device)
        .frame(width: 88, height: 88)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    @ViewBuilder private var picture: some View {
        switch device {
        case .buds, .speakers:
            let pair = device == .buds
            Canvas { context, _ in
                if pair {
                    Self.bud(context, mirror: false)
                    Self.bud(context, mirror: true)
                } else { Self.speaker(context) }
            }
        default:
            Image(systemName: device.symbol).font(.system(size: 36, weight: .medium))
                .foregroundStyle(InkColor.hex(device == .unavailable ? CardLook.faint : CardLook.text))
        }
    }

    private static func bud(_ source: GraphicsContext, mirror: Bool) {
        var context = source
        if mirror {
            context.translateBy(x: 88, y: 0)
            context.scaleBy(x: -1, y: 1)
        }
        context.translateBy(x: 28.5, y: 27.5)
        context.rotate(by: .degrees(-9))
        func oval(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> Path {
            Path(ellipseIn: .init(x: x, y: y, width: w, height: h))
        }
        let stem = Path(roundedRect: CGRect(x: -4, y: 7, width: 9.5, height: 33), cornerRadius: 4.5)
        let chrome = Gradient(colors: [.rgb(0x8f85b9), .rgb(0xe5e1ff), .white, .rgb(0xd5daf6), .rgb(0x796d9b)])
        context.fill(stem, with: .linearGradient(chrome, startPoint: .init(x: -4, y: 0), endPoint: .init(x: 5.5, y: 0)))
        context.fill(oval(-3, 36, 7.5, 3.7), with: .color(.rgb(0xada6c0)))
        context.fill(oval(-1, 37, 3.5, 1.8), with: .color(.rgb(0x332b43)))
        let sleeve = Gradient(colors: [.white, .rgb(0xb8c1e8), .rgb(0x6c6690)])
        context.fill(oval(-12.3, 9, 10, 13), with: .linearGradient(sleeve, startPoint: .init(x: -10, y: 9),
                                                                      endPoint: .init(x: -4, y: 21)))
        context.fill(oval(-11.1, 12.5, 3, 6.8), with: .color(.rgb(0x464369)))
        let bowl = oval(-8.5, -2, 20.5, 22.5)
        let shell = Gradient(colors: [.white, .rgb(0xf7f5ff), .rgb(0xd3d7f4), .rgb(0x8277a3)])
        context.fill(bowl, with: .radialGradient(shell, center: .init(x: 3, y: 3), startRadius: 1, endRadius: 17))
        context.stroke(bowl, with: .color(.white.opacity(0.5)), lineWidth: 0.65)
        context.fill(oval(4.6, 3.8, 5.6, 9.6), with: .color(.rgb(0x17172a)))
        context.fill(oval(5, 4.9, 3.5, 6.1), with: .color(.rgb(0x424153)))
        context.fill(oval(-1.3, 13.4, 2.5, 3), with: .color(.rgb(0x50506e)))
        context.fill(oval(-4.4, 1.3, 7.2, 3.7), with: .color(.white.opacity(0.74)))
    }

    private static func speaker(_ context: GraphicsContext) {
        let cabinet = Path(roundedRect: CGRect(x: 26.5, y: 19, width: 35, height: 50), cornerRadius: 8)
        let gloss = Gradient(colors: [.rgb(0x99a2d7), .rgb(0x3a385b), .rgb(0x1e1d37)])
        context.fill(cabinet, with: .linearGradient(gloss, startPoint: .init(x: 27, y: 19), endPoint: .init(x: 53, y: 66)))
        context.stroke(cabinet, with: .color(.white.opacity(0.4)), lineWidth: 0.8)
        for (y, r) in [(CGFloat(29), CGFloat(6.3)), (CGFloat(51.5), CGFloat(13.5))] {
            let center = CGPoint(x: 44, y: y)
            let driver = Path(ellipseIn: CGRect(x: 44 - r, y: y - r, width: r * 2, height: r * 2))
            let cone = Gradient(colors: [.rgb(0x7b709e), .rgb(0x18152f), .rgb(0x4e4871), .rgb(0x17162b)])
            context.fill(driver, with: .radialGradient(cone, center: center, startRadius: 1, endRadius: r))
            context.stroke(driver, with: .color(.rgb(0xd2c8ff).opacity(0.65)), lineWidth: 0.8)
            let dome = Path(ellipseIn: CGRect(x: 44 - r * 0.39, y: y - r * 0.39, width: r * 0.78, height: r * 0.78))
            let sheen = Gradient(colors: [.rgb(0xffd7ec), .rgb(0xff83b6), .rgb(0x812981)])
            context.fill(dome, with: .radialGradient(sheen, center: .init(x: 44 - r * 0.14, y: y - r * 0.16),
                                                     startRadius: 0, endRadius: r * 0.55))
        }
    }
}

/// Marks around the device, open at the foot.
private struct OutputRing: View, Animatable {
    var percent: Double
    var run: Double
    /// The colour of a lit mark.
    let lit: Int
    var animatableData: AnimatablePair<Double, Double> {
        get { .init(percent, run) }
        set { (percent, run) = (newValue.first, newValue.second) }
    }
    var body: some View {
        let end = OutputGauge.lit(percent, run: run)
        Canvas { context, _ in
            let count = OutputGauge.marks
            for mark in 0..<count {
                let angle = Double.pi * (124 + 292 * Double(mark) / Double(count - 1)) / 180
                let x = cos(angle), y = sin(angle)
                let radius: Double = mark.isMultiple(of: 4) ? 35.5 : 38
                var ray = Path()
                ray.move(to: .init(x: 44 + radius * x, y: 44 + radius * y))
                ray.addLine(to: .init(x: 44 + 42 * x, y: 44 + 42 * y))
                context.stroke(ray, with: .color(InkColor.hex(mark < end ? lit : CardLook.active)),
                               style: StrokeStyle(lineWidth: 2.3, lineCap: .round))
            }
        }
    }
}
