import SwiftUI

/// Everything that moves around the visitor. Each part repeats with its own
/// period, so the scene as a whole does not.
extension RiverBrush {
    private func wrap(_ value: Double, _ length: Double) -> Double {
        let rest = value.truncatingRemainder(dividingBy: length)
        return rest < 0 ? rest + length : rest
    }

    /// Between the sky and the mountains.
    func drift(_ time: Double) {
        if sky.daylight < 1 {
            for i in 0..<11 {
                let x = Double((i * 97) % 300) - 24, y = 8 + Double((i * 41) % 58)
                let shine = 0.5 + 0.5 * sin(time * (0.7 + 0.13 * Double(i % 5)) + Double(i) * 1.9)
                oval(x, y, 0.5 + shine * 0.5, 0.5 + shine * 0.5, .white.opacity((1 - sky.daylight) * (0.25 + 0.75 * shine)))
            }
            meteor(time)
        }
        let cloud = light.opacity(0.31)
        for i in 0..<4 {
            let x = wrap(Double(i) * 101 + 56 + time * (0.9 + 0.22 * Double(i)), 460) - 100
            let air = at(x, Double([59, 76, 50, 65][i]) + sin(time * 0.05 + Double(i)) * 1.5, 0.76, 0.72)
            air.shape("-35 0 m -19 0 -12 -5 3 -4 c 11 -13 21 -9 26 -8 c 35 -12 41 -3 48 -3 c 68 0 l h", cloud)
            air.oval(1, 3, 18, 0.65, cloud)
            air.oval(29, 3, 4, 0.65, cloud)
        }
        if sky.daylight > 0.35 { flock(time) }
    }

    private func meteor(_ time: Double) {
        let p = wrap(time + 31, 53) / 0.9
        guard p < 1, sky.daylight < 0.1 else { return }
        let x = 196 - 74 * p, y = 38 + 24 * p
        var line = Path()
        line.move(to: CGPoint(x: x, y: y))
        line.addLine(to: CGPoint(x: x + 30, y: y - 11))
        g.stroke(line, with: .linearGradient(Gradient(colors: [.white.opacity(0.95 * sin(.pi * p)), .white.opacity(0)]),
                                             startPoint: CGPoint(x: x, y: y), endPoint: CGPoint(x: x + 30, y: y - 11)),
                 style: StrokeStyle(lineWidth: 1.2, lineCap: .round))
    }

    private func flock(_ time: Double) {
        let p = wrap(time + 7, 47) / 18
        guard p < 1 else { return }
        let ink = deep.opacity(0.78 * RiverLight.smooth((sky.daylight - 0.35) / 0.3))
        for i in 0..<7 {
            let side = i % 2 == 0 ? 1.0 : -1, rank = Double((i + 1) / 2)
            let x = -26 + 330 * p - rank * 9, y = 64 - 12 * sin(p * 2.4) + side * rank * 4.2 + sin(time * 0.9 + Double(i))
            let lift = sin(time * 8.2 + Double(i) * 1.1) * 2.6
            var wings = Path()
            wings.move(to: CGPoint(x: x - 4.6, y: y - lift))
            wings.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: x - 2.2, y: y - 1.8 - lift * 0.4))
            wings.addQuadCurve(to: CGPoint(x: x + 4.6, y: y - lift), control: CGPoint(x: x + 2.2, y: y - 1.8 - lift * 0.4))
            paint(wings, ink, 1.05)
        }
    }

    /// On the far shore, in front of the mountains and behind the visitor.
    func distance(_ time: Double) {
        if sky.daylight > 0.45 { herd(time) }
        if sky.mist > 0.01 {
            for i in 0..<5 {
                let n = Double(i)
                let x = wrap(n * 83 + time * (1.6 + 0.5 * n), 420) - 84, y = 106 + n * 7
                at(x, y, 1, 0.16 + 0.03 * n).halo(0, 0, 78, tone(0x9fc6dc, 0xffe6cf, 0xffffff).opacity(0.42 * sky.mist))
            }
        }
    }

    private func herd(_ time: Double) {
        let ink = tone(0x0a1b3d, 0x4c1f3c, 0x1b4a59, 0.86 * RiverLight.smooth((sky.daylight - 0.45) / 0.3))
        let tall = sky.visitor.rawValue % 3 == 0
        for i in 0..<6 {
            let n = Double(i)
            let x = wrap(time * 1.7 + n * 19 + sin(n * 2.2) * 5 + 150, 470) - 110
            let scale = i == 4 ? 0.62 : 0.86 + 0.1 * sin(n * 1.7), step = time * 2.4 + n * 1.3
            let one = at(x, 113.5, scale, scale)
            for (j, foot) in [-3.6, -2.4, 2.4, 3.6].enumerated() {
                var limb = Path()
                limb.move(to: CGPoint(x: foot, y: -4))
                limb.addLine(to: CGPoint(x: foot + 1.1 * sin(step + Double(j) * 1.6), y: 0))
                one.paint(limb, ink, 0.9)
            }
            one.oval(0, -5.6, 5, 2.3, ink)
            let nod = sin(time * 0.5 + n) * 0.8
            one.paint(Path(CGRect(x: 3.4, y: tall ? -14.5 : -9.5, width: 1.7, height: tall ? 9 : 4.5)), ink)
            one.oval(6, (tall ? -14 : -9.4) + nod, 2.1, 1.15, ink)
        }
    }

    /// Above the visitor. Light and small life close to the viewer.
    func foreground(_ time: Double) {
        fish(time)
        guard sky.daylight < 0.4 else { return }
        let night = 1 - RiverLight.smooth(sky.daylight / 0.4)
        for i in 0..<15 {
            let n = Double(i)
            let glow = pow(max(0, sin(time * (0.8 + 0.09 * Double(i % 4)) + n * 2.1)), 3) * night
            guard glow > 0.02 else { continue }
            let x = (i < 9 ? 172 + (n * 23).truncatingRemainder(dividingBy: 74) : (n * 13).truncatingRemainder(dividingBy: 46)) + 6 * sin(time * 0.31 + n)
            let y = (i < 9 ? 122 : 178) + (n * 17).truncatingRemainder(dividingBy: 30) + 4 * cos(time * 0.43 + n * 1.7)
            halo(x, y, 5.5, Color(red: 0.88, green: 1, blue: 0.55).opacity(0.5 * glow))
            oval(x, y, 0.9, 0.9, Color(red: 0.96, green: 1, blue: 0.78).opacity(glow))
        }
    }

    private func fish(_ time: Double) {
        let round = floor((time + 11) / 41), t = wrap(time + 11, 41)
        guard t < 3.2 else { return }
        let start = 34 + wrap(round * 23, 40), p = t / 0.95
        let x = start + 20 * p, y = 182 - 60 * p * (1 - p)
        if p < 1 {
            let body = at(x, y, turn: atan2(-60 * (1 - 2 * p), 20) * 180 / .pi)
            body.shape("-5 0 m -2 -3 3 -2.6 5.5 0 c 3 2.6 -2 3 -5 0 c h -4 0 m -8 -2.6 l -7 0 l -8 2.6 l h", tone(0x4e8fb0, 0xffc98f, 0x9fd6da))
            body.oval(0.6, -0.7, 3, 0.7, light.opacity(0.8))
        }
        for (center, begin) in [(start, 0.0), (start + 20, 0.95)] where t > begin {
            let age = (t - begin) / 2.2
            guard age < 1 else { continue }
            for ring in 0..<2 {
                let r = age * (13 - 5 * Double(ring))
                oval(center, 182, 1 + r, 0.4 + r * 0.24, light.opacity(0.6 * (1 - age)), width: 0.8)
            }
        }
    }
}

extension RiverLight {
    /// The ground is coldest before sunrise. The sun takes the mist away.
    var mist: Double {
        guard !afterNoon else { return 0 }
        return Self.smooth((elevation + 36) / 12) * (1 - Self.smooth((elevation - 2) / 9))
    }
}
