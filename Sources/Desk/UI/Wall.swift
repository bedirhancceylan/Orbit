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

/// The content, the host clip and the shadow share one silhouette. Glass
/// retains a little of the wallpaper but never washes out white labels.
struct GlassFinish: View {
    let style: Finish
    let demo: Bool
    @Environment(\.accessibilityReduceTransparency) private var opaque
    var body: some View {
        switch style {
        case .pearl: Color(white: 0.965)
        case .clear: opaque ? Color.rgb(0x090B10) : Color.black.opacity(0.001)
        case .dusk: Color.rgb(0x090B10)
        case .liquid, .glass, .frost:
            ZStack {
                if opaque {
                    Color.rgb(0x090B10)
                } else {
                    if !demo { Frost().opacity(style == .frost ? 0.94 : 0.48) }
                    DesktopTint(frosted: style == .frost)
                }
            }
        }
    }
}

/// Keep the lightest glass stop dark enough above a plain white desktop.
/// A single fill avoids accumulating hardware-dependent backdrop highlights.
struct DesktopTint: View {
    var frosted = false
    var body: some View {
        LinearGradient(colors: [Color.rgb(0x131923).opacity(frosted ? 0.91 : 0.84),
                                Color.rgb(0x080B10).opacity(frosted ? 0.95 : 0.90)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

struct GlassRim: View {
    let style: Finish
    @Environment(\.displayScale) private var density
    @Environment(\.accessibilityReduceTransparency) private var opaque
    var body: some View {
        if !opaque && style != .dusk && style != .clear {
            RoundedRectangle(cornerRadius: 36, style: .continuous)
                .strokeBorder(style == .pearl ? Color.black.opacity(0.10) : Color.white.opacity(0.16),
                              lineWidth: 1 / max(1, density))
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
