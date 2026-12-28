import SwiftUI

extension Color {
    static func rgb(_ rgb: Int) -> Color {
        .init(red: Double((rgb >> 16) & 255) / 255, green: Double((rgb >> 8) & 255) / 255, blue: Double(rgb & 255) / 255)
    }
    static let periwinkle = Color.rgb(0xb4a5ff)
}

struct Tide: View {
    var palette = 0
    private static let inks = [
        [0x0c1238,0x413582,0x372780,0x4c32ad,0x6541d1,0x8758ed,0x5665ed,0x393daa],
        [0x061836,0x1d5874,0x0b4868,0x156880,0x008fa1,0x1fb6ac,0x4e8ad3,0x255da4],
        [0x241347,0x763557,0x762462,0xaf3475,0xd15d80,0xee8874,0x9b518c,0x583779]
    ]
    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            let inks = Self.inks[palette].map(Color.rgb)
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(Gradient(colors: [inks[0], inks[1]]), startPoint: .zero, endPoint: CGPoint(x: w, y: h*0.8)))
            for i in 0..<6 {
                var path = Path()
                path.move(to: CGPoint(x: 0, y: h))
                for n in 0...160 {
                    let x = CGFloat(n)/160
                    let p = CGFloat(i)
                    let crest = cos(x * (5.35 + p*0.2) - 0.7 + p*0.72)
                    let ripple = sin(x * 9.4 + p*0.62) * 0.032
                    let y = (0.135 + 0.162 * p + 0.136 * crest - 0.14 * (x - 0.5) + ripple)
                    path.addLine(to: CGPoint(x: w*x, y: h*y))
                }
                path.addLine(to: CGPoint(x: w, y: h)); path.closeSubpath()
                let start = inks[2+i]
                let end = start.mix(with: i.isMultiple(of: 2) ? .white : .black, by: 0.11)
                context.fill(path, with: .linearGradient(Gradient(colors: [start, end]), startPoint: .zero, endPoint: CGPoint(x: w, y: h)))
                context.stroke(path, with: .color(.white.opacity(0.18)), lineWidth: 0.85)
            }
        }
    }
}

struct GlassFinish: View {
    let style: Finish
    let demo: Bool
    @Environment(\.accessibilityReduceTransparency) private var opaque
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 29, style: .continuous)
        switch style {
        case .pearl: Color(white: 0.965)
        case .dusk: Color.rgb(0x0c0e17)
        case .clear: Color.black.opacity(0.001)
        case .liquid, .glass, .frost:
            ZStack {
                if opaque { Color.rgb(0x29283c) }
                else if style == .liquid {
                    if #available(macOS 26, *) {
                        Color.black.opacity(0.09).glassEffect(.clear, in: shape)
                    } else { Frost().opacity(0.48) }
                } else if style == .frost {
                    if demo { Rectangle().fill(.ultraThinMaterial).opacity(0.71) }
                    else { Frost().opacity(0.89) }
                } else if !demo {
                    Frost().opacity(0.30)
                }
                LinearGradient(colors: [.white.opacity(0.14), .white.opacity(0.035), Color.rgb(0x131048).opacity(0.13)], startPoint: .topLeading, endPoint: .bottomTrailing)
                Color.rgb(0x0c1036).opacity(style == .glass ? 0.16 : 0.08)
                shape.strokeBorder(.white.opacity(0.15),lineWidth: 3).blur(radius: 4)
            }
        }
    }
}

struct GlassRim: View {
    let style: Finish
    var body: some View {
        if style != .clear {
            let rim = RoundedRectangle(cornerRadius: 29, style: .continuous)
            let colors = [Color.white.opacity(0.80), .white.opacity(0.19), .white.opacity(0.06), .white.opacity(0.38)]
            rim.strokeBorder(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.05)
                .opacity(style == .dusk ? 0.35 : 1)
            if [.glass, .liquid, .frost].contains(style) {
                rim.strokeBorder(LinearGradient(colors: [.white.opacity(0.56), .white.opacity(0.05), .clear, .white.opacity(0.22)], startPoint: .top, endPoint: .bottom),lineWidth: 1.35)
                    .blur(radius: 0.75)
            }
        }
    }
}

struct CoastMark: View {
    var body: some View {
        ZStack {
            Tide()
            Circle().trim(from: 0.02,to: 0.88).stroke(.white, style: StrokeStyle(lineWidth: 2.1, lineCap: .round)).rotationEffect(.degrees(-70)).padding(6)
            Image(systemName: "sun.max.fill").font(.system(size: 11)).foregroundStyle(.white)
        }.frame(width: 33,height: 33).clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.white.opacity(0.31)))
    }
}
