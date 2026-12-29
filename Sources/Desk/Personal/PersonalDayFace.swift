import SwiftUI

/// A single quantity drives both the arc and the number. A saved location
/// never changes the elapsed fraction of the selected calendar day.
struct PersonalDayFace: View {
    let date: PersonalDateModel
    let reduced: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(date.weekDay).font(.system(size: 16, weight: .semibold))
                Spacer()
                Text(date.shortDate).font(.system(size: 14, weight: .medium)).opacity(0.86)
            }.lineLimit(1).minimumScaleFactor(0.78).padding(.horizontal, 16).frame(height: 42)
            DayHorizon(position: date.progress)
                .frame(width: 252, height: 130)
                .mask(LinearGradient(stops: [
                    .init(color: .clear, location: 0), .init(color: .black, location: 0.18),
                    .init(color: .black, location: 0.86), .init(color: .clear, location: 1)
                ], startPoint: .top, endPoint: .bottom))
                .animation(reduced ? nil : .easeInOut(duration: 0.17), value: date.progress)
                .id(date.midnight.start)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    if !date.english {
                        Text("Günün").padding(.trailing, 6)
                    }
                    Text(date.percentage)
                        .font(.system(size: 42, weight: .bold, design: .rounded)).monospacedDigit()
                    Text(date.daySuffix).padding(.leading, date.english ? 6 : 0)
                }
                .font(.system(size: 13, weight: .semibold))
                .minimumScaleFactor(0.8)
                .frame(width: 220, alignment: .leading)
                Text(date.remainingText).monospacedDigit()
                    .font(.system(size: 15, weight: .medium)).opacity(0.86)
            }
            .padding(.bottom, 10).frame(height: 80)
        }
        .frame(width: 252, height: 252)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(date.fullDate)
        .accessibilityValue("\(date.elapsedDay), \(date.remainingText)")
    }
}

private struct DayHorizon: View, Animatable {
    var position: Double
    var animatableData: Double {
        get { position }
        set { position = newValue }
    }
    private let horizon: CGFloat = 89

    var body: some View {
        Canvas { graphics, size in
            let bounds = CGRect(origin: .zero, size: size)
            let night = position < 0.2 || position > 0.82
            let light = night ? Color.rgb(0xade1ff) : Color.rgb(0xffd487)
            let sky = night ? [0x141736,0x304181,0x546289] : [0x162348,0x715ea2,0xeb837f,0xffba78]
            let bottom = CGPoint(x: 0, y: horizon)
            graphics.fill(Path(bounds), with: .linearGradient(Gradient(colors: sky.map(Color.rgb)),
                                                               startPoint: .zero, endPoint: bottom))

            func point(_ fraction: Double) -> CGPoint {
                CGPoint(x: 18 + 216*fraction, y: 78 - 49*sin(.pi*fraction))
            }
            let center = point(position)
            let halo = Gradient(colors: [light.opacity(0.92),light.opacity(0.24),light.opacity(0)])
            graphics.fill(Path(bounds), with: .radialGradient(halo, center: center, startRadius: 1, endRadius: 67))
            for i in 0..<29 {
                let x = Double((i*83+17)%248), y = Double((i*37+9)%58)
                let r = i.isMultiple(of: 5) ? 1.65 : 0.85
                let star = Path(ellipseIn: CGRect(x: x, y: y, width: r, height: r))
                graphics.fill(star, with: .color(.white.opacity(night ? 0.82 : 0.47)))
            }
            func trail(_ start: Double, _ end: Double) -> Path {
                var path = Path()
                path.move(to: point(start))
                for i in 1...72 { path.addLine(to: point(start + (end-start)*Double(i)/72)) }
                return path
            }
            graphics.stroke(trail(0,position), with: .color(light),
                            style: StrokeStyle(lineWidth: 2, lineCap: .round))
            graphics.stroke(trail(position,1), with: .color(.white.opacity(0.77)),
                            style: StrokeStyle(lineWidth: 1.4, lineCap: .round, dash: [1.35,4.5]))
            let water = Path(CGRect(x: 0, y: horizon, width: size.width, height: size.height-horizon))
            let waterColors = Gradient(colors: [.rgb(0x7667b1),.rgb(0x253372),.rgb(0x11244b)])
            graphics.fill(water, with: .linearGradient(waterColors, startPoint: bottom,
                                                        endPoint: CGPoint(x: 0, y: size.height)))
            for i in 0..<14 {
                let index = Double(i)
                let dx = 4*sin(position * 12 + index*3.7) + 4*cos(index*4.7)
                let width = (31 - 1.35*index) * (0.75 + 0.22*cos(index*4.5 + position*9))
                let ripple = CGRect(x: center.x+dx-width/2, y: horizon+1+index*2.35, width: width, height: 1.15)
                graphics.fill(Path(roundedRect: ripple, cornerRadius: 0.57), with: .color(light.opacity(0.85-index*0.06)))
            }
            func ridge(_ points: [CGPoint], top: Int, base: Int) {
                var path = Path()
                path.addLines(points)
                path.closeSubpath()
                let gradient = Gradient(colors: [.rgb(top), .rgb(base)])
                graphics.fill(path, with: .linearGradient(gradient,
                    startPoint: CGPoint(x: 0,y: path.boundingRect.minY), endPoint: CGPoint(x: 0,y: path.boundingRect.maxY)))
            }
            ridge([.init(x:0,y:54),.init(x:18,y:61),.init(x:35,y:58),.init(x:65,y:71),.init(x:80,y:69),
                   .init(x:118,y:82),.init(x:130,y:80),.init(x:146,y:74),.init(x:163,y:76),.init(x:177,y:70),
                   .init(x:191,y:72),.init(x:226,y:56),.init(x:240,y:59),.init(x:252,y:51),
                   .init(x:252,y:89),.init(x:0,y:89)], top: 0x7e6bae, base: 0x534d91)
            ridge([.init(x:0,y:66),.init(x:25,y:71),.init(x:47,y:81),.init(x:66,y:80),.init(x:101,y:90),
                   .init(x:0,y:94)], top: 0x354e88, base: 0x1e3166)
            ridge([.init(x:252,y:60),.init(x:224,y:74),.init(x:197,y:74),.init(x:180,y:82),.init(x:156,y:85),
                   .init(x:141,y:90),.init(x:252,y:94)], top: 0x454184, base: 0x1b2b61)
            ridge([.init(x:0,y:79),.init(x:19,y:84),.init(x:45,y:94),.init(x:76,y:97),.init(x:39,y:103),
                   .init(x:0,y:119)], top: 0x1f2855, base: 0x0f193e)
            ridge([.init(x:252,y:81),.init(x:239,y:86),.init(x:222,y:93),.init(x:181,y:99),
                   .init(x:228,y:113),.init(x:252,y:118)], top: 0x14294a, base: 0x0d142c)
            for i in 0..<26 {
                let t = CGFloat(i % 13)
                let x = i < 13 ? t*4 : 252-t*4
                let h = 6 + (13-t)*0.75 + abs(7*sin(CGFloat(i)*3.86))
                let y = 81+t*1.24
                var pine = Path()
                for j in 0..<3 {
                    let spread = 1.7+CGFloat(j)
                    let tip = y-h+CGFloat(j)*h/4
                    pine.move(to: CGPoint(x:x,y:tip))
                    pine.addLine(to: CGPoint(x:x-spread,y:tip+h*0.62))
                    pine.addLine(to: CGPoint(x:x+spread,y:tip+h*0.62))
                    pine.closeSubpath()
                }
                graphics.fill(pine, with: .color(.rgb(0x182449)))
            }
            // Draw the marker last so it remains visible at the two ends of the arc.
            let disc = CGRect(x: center.x-11.5, y: center.y-11.5, width: 23, height: 23)
            graphics.fill(Path(ellipseIn: disc), with: .linearGradient(
                Gradient(colors: [.white,light]), startPoint: CGPoint(x: center.x, y: disc.minY),
                endPoint: CGPoint(x: center.x, y: disc.maxY)))
            graphics.stroke(Path(ellipseIn: disc.insetBy(dx: -3.5, dy: -3.5)),
                            with: .color(light.opacity(0.66)), lineWidth: 0.8)
        }
    }
}
