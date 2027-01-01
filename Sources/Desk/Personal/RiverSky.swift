import SwiftUI

/// Everything that moves around the visitor. Each part repeats with its own
/// period, so the scene as a whole does not.
extension RiverBrush {
    private func wrap(_ value: Double, _ length: Double) -> Double {
        let rest = value.truncatingRemainder(dividingBy: length)
        return rest < 0 ? rest + length : rest
    }

    /// A swing of `pace` radians in a second.
    private func swing(_ pace: Double, _ name: String, steps: Int = 24, _ draw: (RiverBrush) -> Void) {
        loop(2 * .pi / pace, steps: steps, name: name, draw)
    }

    /// Goes straight on for `length` points and begins again. `place` is 0 when it does.
    private func travel(_ pace: Double, _ length: Double, start: Double, _ name: String, _ draw: (RiverBrush, _ place: Double) -> Void) {
        loop(length / pace, from: -start / pace, steps: 1, name: name) { draw($0, wrap(start + $0.time * pace, length)) }
    }

    /// Between the sky and the mountains.
    func drift() {
        if sky.daylight < 1 {
            for i in 0..<11 {
                let x = Double((i * 97) % 300) - 24, y = 8 + Double((i * 41) % 58), pace = 0.7 + 0.13 * Double(i % 5)
                swing(pace, "star \(i)") { star in
                    let shine = 0.5 + 0.5 * sin(star.time * pace + Double(i) * 1.9)
                    star.at(x, y, opacity: 0.25 + 0.75 * shine).oval(0, 0, 0.5 + shine * 0.5, 0.5 + shine * 0.5, .white.opacity(1 - sky.daylight))
                }
            }
            meteor()
        }
        let cloud = light.opacity(0.31)
        for i in 0..<4 {
            travel(0.9 + 0.22 * Double(i), 460, start: Double(i) * 101 + 56, "cloud \(i)") { way, x in
                way.at(x - 100, Double([59, 76, 50, 65][i])).swing(0.05, "wind \(i)") { wind in
                    let air = wind.at(0, sin(wind.time * 0.05 + Double(i)) * 1.5, 0.76, 0.72)
                    air.shape("-35 0 m -19 0 -12 -5 3 -4 c 11 -13 21 -9 26 -8 c 35 -12 41 -3 48 -3 c 68 0 l h", cloud)
                    air.oval(1, 3, 18, 0.65, cloud)
                    air.oval(29, 3, 4, 0.65, cloud)
                }
            }
        }
        if sky.daylight > 0.35 { flock() }
    }

    private func meteor() {
        guard sky.daylight < 0.1 else { return }
        loop(53, from: -31, steps: 53 * 30, name: "meteor") { night in
            let p = min(1, wrap(night.time + 31, 53) / 0.9)
            night.at(196 - 74 * p, 38 + 24 * p, opacity: sin(.pi * p)).streak(CGPoint(x: 30, y: -11), .white.opacity(0.95), 1.2)
        }
    }

    private func flock() {
        let ink = deep.opacity(0.78 * RiverLight.smooth((sky.daylight - 0.35) / 0.3))
        for i in 0..<7 {
            let side = i % 2 == 0 ? 1.0 : -1, rank = Double((i + 1) / 2)
            loop(47, from: -7, steps: 47 * 4, name: "bird \(i)") { way in
                let p = min(1, wrap(way.time + 7, 47) / 18)
                way.at(-26 + 330 * p - rank * 9, 64 - 12 * sin(p * 2.4) + side * rank * 4.2, opacity: p < 1 ? 1 : 0).swing(0.9, "air \(i)") { air in
                    air.at(0, sin(air.time * 0.9 + Double(i))).film("wings", every: 2 * .pi / 8.2, from: -Double(i) * 1.1 / 8.2) { bird, share in
                        let lift = sin(2 * .pi * share) * 2.6
                        var wings = Path()
                        wings.move(to: CGPoint(x: -4.6, y: -lift))
                        wings.addQuadCurve(to: .zero, control: CGPoint(x: -2.2, y: -1.8 - lift * 0.4))
                        wings.addQuadCurve(to: CGPoint(x: 4.6, y: -lift), control: CGPoint(x: 2.2, y: -1.8 - lift * 0.4))
                        bird.paint(wings, ink, 1.05)
                    }
                }
            }
        }
    }

    /// On the far shore, in front of the mountains and behind the visitor.
    func distance() {
        if sky.daylight > 0.45 { herd() }
        if sky.mist > 0.01 {
            for i in 0..<5 {
                let n = Double(i)
                travel(1.6 + 0.5 * n, 420, start: n * 83, "mist \(i)") { way, x in
                    way.at(x - 84, 106 + n * 7, 1, 0.16 + 0.03 * n).halo(0, 0, 78, tone(0x9fc6dc, 0xffe6cf, 0xffffff).opacity(0.42 * sky.mist))
                }
            }
        }
    }

    private func herd() {
        let ink = tone(0x0a1b3d, 0x4c1f3c, 0x1b4a59, 0.86 * RiverLight.smooth((sky.daylight - 0.45) / 0.3))
        let tall = sky.visitor.rawValue % 3 == 0
        // All of them keep their distance, so the herd moves as one. The first is the last to come.
        let places: [Double] = (0..<6).map { i -> Double in
            let n = Double(i), drift: Double = sin(n * 2.2) * 5
            return 150 + n * 19 + drift
        }
        let first: Double = places.max() ?? 0
        travel(1.7, 470, start: first, "herd") { way, x in
            let herd = places.indices.map { i -> (n: Double, RiverBrush) in
                let wave: Double = sin(Double(i) * 1.7), scale: Double = i == 4 ? 0.62 : 0.86 + 0.1 * wave
                return (Double(i), way.at(x - 110 + places[i] - first, 113.5, scale, scale))
            }
            for (n, one) in herd {
                one.film("legs", every: 2 * .pi / 2.4, from: -n * 1.3 / 2.4, frames: Cadence.sky) { legs, share in
                    for (j, foot) in [-3.6, -2.4, 2.4, 3.6].enumerated() {
                        // Turned and stretched, so that the foot stays on the ground.
                        let phase: Double = 2 * .pi * share + Double(j) * 1.6, lean: Double = asin(1.1 / 4 * sin(phase))
                        var limb = Path()
                        limb.move(to: .zero)
                        limb.addLine(to: CGPoint(x: 0, y: 4))
                        legs.at(foot, -4, 1, 1 / cos(lean), turn: -lean * 180 / .pi).paint(limb, ink, 0.9)
                    }
                }
            }
            for (_, one) in herd {
                one.oval(0, -5.6, 5, 2.3, ink)
                one.paint(Path(CGRect(x: 3.4, y: tall ? -14.5 : -9.5, width: 1.7, height: tall ? 9 : 4.5)), ink)
            }
            for (n, one) in herd {
                one.swing(0.5, "nod \(n)") { $0.oval(6, (tall ? -14 : -9.4) + sin($0.time * 0.5 + n) * 0.8, 2.1, 1.15, ink) }
            }
        }
    }

    /// Above the visitor. Light and small life close to the viewer.
    func foreground() {
        fish()
        guard sky.daylight < 0.4 else { return }
        let night = 1 - RiverLight.smooth(sky.daylight / 0.4)
        swing(0.31, "flies") { side in
            for i in 0..<15 {
                let n = Double(i), pace = 0.8 + 0.09 * Double(i % 4)
                let x = i < 9 ? 172 + (n * 23).truncatingRemainder(dividingBy: 74) : (n * 13).truncatingRemainder(dividingBy: 46)
                let y = (i < 9 ? 122 : 178) + (n * 17).truncatingRemainder(dividingBy: 30)
                side.at(x + 6 * sin(side.time * 0.31 + n), y).swing(0.43, "rise \(i)") { rise in
                    rise.at(0, 4 * cos(rise.time * 0.43 + n * 1.7)).swing(pace, "glow \(i)", steps: 36) { fly in
                        let glow = pow(max(0, sin(fly.time * pace + n * 2.1)), 3)
                        let one = fly.at(0, 0, opacity: glow)
                        one.halo(0, 0, 5.5, RiverTint(red: 0.88, green: 1, blue: 0.55).opacity(0.5 * night))
                        one.oval(0, 0, 0.9, 0.9, RiverTint(red: 0.96, green: 1, blue: 0.78).opacity(night))
                    }
                }
            }
        }
    }

    private func fish() {
        // Every jump begins at another place. The fish moves there while nobody sees it.
        loop(41 * 40, from: -11, steps: 40 * 10, name: "fish") { lake in
            lake.at(34 + wrap(floor((lake.time + 11) / 41) * 23, 40), 182).loop(41, from: -11, steps: 41 * 20, name: "jump") { jump in
                let p = min(1, wrap(jump.time + 11, 41) / 0.95)
                let body = jump.at(20 * p, -60 * p * (1 - p), turn: atan2(-60 * (1 - 2 * p), 20) * 180 / .pi, opacity: p < 1 ? 1 : 0)
                body.shape("-5 0 m -2 -3 3 -2.6 5.5 0 c 3 2.6 -2 3 -5 0 c h -4 0 m -8 -2.6 l -7 0 l -8 2.6 l h", tone(0x4e8fb0, 0xffc98f, 0x9fd6da))
                body.oval(0.6, -0.7, 3, 0.7, light.opacity(0.8))
                jump.film("splash", every: 41, from: -11, span: 3.15, frames: Cadence.sky, grain: 0.7) { water, share in
                    for (center, begin) in [(0.0, 0.0), (20, 0.95)] {
                        let age = min(1, max(0, 41 * share - begin) / 2.2)
                        for ring in 0..<2 {
                            let r = age * (13 - 5 * Double(ring))
                            water.at(center, 0, opacity: age > 0 ? 1 - age : 0).oval(0, 0, 1 + r, 0.4 + r * 0.24, light.opacity(0.6), width: 0.8)
                        }
                    }
                }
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
