import SwiftUI

/// The ring represents the output level, never a microphone sample or a
/// playback measurement. A disconnected output has no colored ticks.
struct OutputGauge: View, Animatable {
    enum Device: Equatable {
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
    var animatableData: Double {
        get { percent }
        set { percent = newValue }
    }

    var body: some View {
        ZStack {
            Canvas { context, _ in
                let center = CGPoint(x: 44, y: 44)
                let glow = Gradient(colors: [.rgb(0xa75bca).opacity(0.34), .rgb(0x8a4aa0).opacity(0)])
                context.fill(Path(ellipseIn: .init(x: 0, y: 0, width: 88, height: 88)),
                             with: .radialGradient(glow, center: center, startRadius: 3, endRadius: 44))
                let scale = Gradient(colors: [.rgb(0x8a93ff), .rgb(0xef8bff), .rgb(0xff8ca4), .rgb(0xffdf91)])
                let paint = GraphicsContext.Shading.linearGradient(scale, startPoint: .init(x: 0, y: 44),
                                                                  endPoint: .init(x: 88, y: 44))
                let segments = 45
                let filled = Int((min(100, max(0, percent)) * Double(segments) / 100).rounded())
                for tick in 0..<segments {
                    let angle = Double.pi * (124 + 292 * Double(tick) / Double(segments - 1)) / 180
                    let x = cos(angle), y = sin(angle)
                    let radius: Double = tick.isMultiple(of: 4) ? 35.5 : 38
                    var ray = Path()
                    ray.move(to: .init(x: 44 + radius * x, y: 44 + radius * y))
                    ray.addLine(to: .init(x: 44 + 42 * x, y: 44 + 42 * y))
                    context.stroke(ray, with: tick < filled ? paint : .color(.white.opacity(0.23)),
                                   style: StrokeStyle(lineWidth: 2.3, lineCap: .round))
                }
                if device == .buds {
                    Self.bud(context, mirror: false)
                    Self.bud(context, mirror: true)
                } else if device == .speakers {
                    Self.speaker(context)
                }
            }
            if device != .buds && device != .speakers {
                Image(systemName: device.symbol)
                    .font(.system(size: 36, weight: .medium))
                    .foregroundStyle(LinearGradient(colors: [.white, .rgb(0xbcb6f5)], startPoint: .top, endPoint: .bottom))
            }
            Image(systemName: percent <= 0 ? "speaker.slash.fill" : percent < 40 ? "speaker.wave.1.fill" : "speaker.wave.2.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.rgb(0xf9c2e4)).offset(y: 34)
                .opacity(device == .unavailable ? 0 : 1)
        }
        .frame(width: 88, height: 88)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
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
