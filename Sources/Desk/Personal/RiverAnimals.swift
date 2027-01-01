import SwiftUI

/// A shared posture clock keeps reflections, feet and surface contact in sync.
/// The head rotates independently of the shoulder and settles for each sip.
/// Every motion goes round a whole number of times in one visit, so a visit can repeat.
struct RiverPose {
    let time: Double
    /// 1 at the water and 0 on the way. Nobody drinks while walking.
    var calm = 1.0
    var gait = 0.0
    var stride = 0.0

    private func round(_ times: Double) -> Double { time * times * 2 * .pi / RiverVisit.round }
    /// Where a leg stands within its step, and how far the foot is off the ground.
    func swing(_ phase: Double) -> Double { gait * sin(stride - phase) }
    func lift(_ phase: Double) -> Double { gait * max(0, cos(stride - phase)) }
    var breath: Double { sin(round(35)) }
    var tail: Double { sin(round(27)) + 0.21 * sin(round(59)) }
    var blink: Double { Self.blink(round(21) + 1.8) }
    /// An eye is closed at a whole turn, and open again 0.195 after it.
    static func blink(_ turn: Double) -> Double { RiverLight.smooth((cos(turn) - 0.982) / 0.018) }
    var sip: Double { calm * RiverLight.smooth((cos(round(12)) + 0.64) / 1.07) }
    var neck: Double { -43 + 85 * sip + (1 - sip) * breath * 2 + gait * 3 * sin(stride * 2) }
    var head: Double { 11 + 41 * sip + (1 - sip) * sin(round(23)) * 3 }
    /// An owl looks to one side, waits, and looks to the other.
    var gaze: Double {
        let turn = sin(round(6))
        return (turn < 0 ? -1 : 1) * RiverLight.smooth((abs(turn) - 0.25) / 0.45)
    }
    var sway: Double { sin(round(11)) }
    var glance: Double { sin(round(14)) }
    /// A wading bird searches the shallows now and then.
    var dip: Double { RiverLight.smooth((sin(round(4) - 0.9) - 0.42) / 0.4) * (0.94 + 0.06 * sin(round(72))) }
    /// A hunter crouches to drink less often than a grazer bows.
    var crouch: Double { calm * RiverLight.smooth((sin(round(4) - 1.1) - 0.3) / 0.45) }
    var joint: CGPoint {
        CGPoint(x: 121 + 41 * cos(neck * .pi/180), y: 122 + 41 * sin(neck * .pi/180))
    }
    var nose: CGPoint {
        CGPoint(x: joint.x + 21 * cos(head * .pi/180), y: joint.y + 21 * sin(head * .pi/180))
    }
}

extension RiverBrush {
    var fur: RiverTint { tone(0x184065, 0x903843, 0xad5626) }
    var hide: RiverTint { tone(0x24557a, 0xd5633c, 0xdd8b37) }
    var shade: RiverTint { tone(0x0d1b3c, 0x502137, 0x582e2a) }
    var cream: RiverTint { tone(0x8dc9df, 0xffbc75, 0xffebb2) }
    var black: RiverTint { tone(0x05091c, 0x29182d, 0x20222c) }

    /// Moments of a visit at which its pose is asked for. That is often enough for a step.
    private static let moments = 1800

    func riverLife() {
        let bank = mirror(true), visitor = sky.visitor, way = visitor.way
        distance()
        glitter()
        bank.window(CGRect(x: -50, y: 166, width: 352, height: 56), opacity: 0.39) { water in
            water.loop(RiverVisit.round, steps: Self.moments, name: "sway") { $0.at(0.7 * RiverPose(time: $0.time).tail, 166 + 166 * 0.57, 1, -0.57).animal() }
        }
        // The light moves the shadow as a whole. Its way with the visitor stays the same.
        bank.at(101 - sky.shadow * 0.6, 164).loop(RiverVisit.round, from: way.seam, steps: way == .stay ? 0 : Self.moments, name: "shadow") { ground in
            let visit = RiverVisit(ground.time, way)
            ground.at(visit.offset, 0, opacity: visit.away ? 0 : 1 - visit.depth).oval(0, 0, 42 + abs(sky.shadow) * 0.36, 2.5, black.opacity(0.55))
        }
        bank.animal()
        if visitor == .lions { bank.oval(184, 162, 18, 0.8, edge.opacity(0.46)) }
        // Both swings of a wave meet again after five turns.
        bank.loop(10 * .pi, steps: 120, name: "waves") { wave in
            for i in 0..<12 {
                let j = Double(i)
                wave.oval(74 + Double(i*19%112) + sin(j + wave.time)*2, 168 + Double(i*13%19),
                          6 + cos(wave.time*1.2 + j)*3, 0.48, light.opacity(0.3))
            }
        }
        if visitor.drinks { bank.ripples() }
        if way == .swim || way == .sink { bank.wake() }
        foreground()
    }

    /// Sunlight or moonlight on the water. It gets wider twice while it goes once to and fro.
    private func glitter() {
        let x = 252 - sky.lightX, pace = 0.83
        mirror(true).at(x, 0).loop(2 * .pi / pace, steps: 32, name: "glitter") { wave in
            for i in 0..<85 {
                let n = Double(i)
                let y = 111 + (n*19.17).truncatingRemainder(dividingBy: 86)
                let amplitude = (y-110)/86
                let focus = i < 40
                let dx = focus ? (sin(n*1.79) * (11 + amplitude*17)) : (n*57.31).truncatingRemainder(dividingBy: 336) - 200
                // Layers stand on a square card. What never comes into it needs none.
                let far = tape != nil && abs(x + dx - 126) > 126 + 12
                let dry = far || (y < 128 && x + dx > 200) || (y < 167 && x + dx < 151)
                let tint = focus ? light.opacity((0.55 - amplitude*0.28) * sky.lightStrength) : deep.opacity(0.22)
                let offset = sin(wave.time * pace + n * 1.9) * (0.6 + amplitude * 3)
                let width = (1 + Double(i%7)) * (1 + 0.54 * cos(n + wave.time * 2 * pace))
                wave.oval(dx + offset, y, width, 0.4 + 0.37*amplitude, tint.opacity(dry ? 0 : 1))
            }
        }
    }

    /// Where a drinking visitor touches the water, and how clearly.
    private func sip(_ pose: RiverPose) -> (x: Double, strength: Double) {
        func depth(_ y: Double) -> Double { min(1, max(0, (y - 161) / 4)) }
        switch sky.visitor {
        case .stag, .gazelle, .elk, .zebra, .wildebeest: return (pose.nose.x, depth(pose.nose.y))
        case .crocodile: return (189, depth(164))
        case .caiman: return (177, depth(164))
        case .hippo: return (162, 1)
        case .flamingo, .crane: return (129, 1)
        case .elephant:
            let angle = pose.tail * 4 * Double.pi / 180
            return (131 + 35*cos(angle) - 44*sin(angle), depth(120 + 35*sin(angle) + 44*cos(angle)))
        case .lions: return (134, pose.crouch > 0.9 ? 1 : 0)
        default: return (150, pose.crouch > 0.9 ? 1 : 0)
        }
    }

    private func ripples() {
        let way = sky.visitor.way, pace = 0.55
        loop(RiverVisit.round, from: way.seam, steps: Self.moments, name: "ripples") { lake in
            let visit = RiverVisit(lake.time, way), touch = sip(RiverPose(time: lake.time, visit))
            // Three rings, each a third of the way ahead of the next. After such a third all look the same again.
            lake.at(touch.x, 166, opacity: touch.strength * visit.calm).film("rings", every: 1 / (3 * pace), grain: 0.7) { wave, share in
                for i in 0..<3 {
                    let phase = (Double(i) + share) / 3
                    wave.oval(0, 0, 3+phase*21, 0.9+phase*4.2, light.opacity(0.78 * sin(.pi * phase)), width: 0.86)
                }
            }
        }
    }

    /// A body moving through the water pushes a wave ahead of it.
    private func wake() {
        let way = sky.visitor.way, nose = way == .sink ? 131.0 : 150
        loop(RiverVisit.round, from: way.seam, steps: Self.moments, name: "wake") { lake in
            let visit = RiverVisit(lake.time, way), moves = visit.depth > 0 && (visit.depth < 1 || visit.gait > 0)
            let front = lake.at(nose + visit.offset, 166, opacity: moves ? 1 : 0)
            front.loop(2 * .pi / 3, name: "swell") { wave in
                for i in 0..<3 {
                    let n = Double(i)
                    let swell = 1 + 0.2 * sin(wave.time * 3 + n)
                    wave.at(-n * 26, n * 1.4, swell, 1).oval(0, 0, 30 + n * 9, 1.6 + n * 0.5, light.opacity(0.5 - 0.13 * n), width: 0.9)
                }
            }
        }
    }

    /// Puts a visitor on its way. It turns around its own middle.
    private func on(_ visit: RiverVisit, _ middle: Double = 95, hop: Double = 0) -> Self {
        let bob = visit.gait * (abs(sin(visit.stride)) * 1.1 + hop * abs(sin(visit.stride / 2)))
        return at(middle + visit.offset, -bob, visit.facing, 1, opacity: visit.away ? 0 : 1).at(-middle, 0)
    }

    /// A leg swings from its joint and leaves the ground on the way forward.
    func leg(_ x: Double, _ y: Double, _ pose: RiverPose, _ phase: Double, reach: Double = 15) -> Self {
        at(x, y, 1, 1 - 0.08 * pose.lift(phase), turn: -reach * pose.swing(phase)).at(-x, -y)
    }

    /// Four beats: hind, fore, other hind, other fore.
    static let beats = (hind: 0.0, fore: Double.pi / 2, farHind: Double.pi, farFore: Double.pi * 1.5)

    /// Somebody who stays, or who walks `delay` seconds behind. The way moves the whole
    /// body, and inside of it the pose moves every part that is not stiff.
    private func walker(_ name: String, middle: Double = 95, hop: Double = 0, delay: Double = 0, _ draw: (RiverBrush, RiverPose) -> Void) {
        let from = RiverVisit.Way.walk.seam + delay
        loop(RiverVisit.round, from: from, steps: Self.moments, name: name + " way") { land in
            land.on(RiverVisit(land.time - delay, .walk), middle, hop: hop).loop(RiverVisit.round, from: from, steps: Self.moments, name: name) { body in
                draw(body, RiverPose(time: body.time + delay, RiverVisit(body.time - delay, .walk)))
            }
        }
    }

    /// The lake hides everything below its surface.
    private func swimmer(_ way: RiverVisit.Way, by depth: Double) {
        loop(RiverVisit.round, from: way.seam, steps: Self.moments, name: "surface") { lake in
            let hides = RiverVisit(lake.time, way).depth > 0
            lake.window(CGRect(x: -160, y: 0, width: 620, height: hides ? 166 : 300)) { water in
                water.loop(RiverVisit.round, from: way.seam, steps: Self.moments, name: "swim") { swim in
                    let visit = RiverVisit(swim.time, way)
                    let body = visit.depth > 0 ? swim.at(visit.offset, depth * visit.depth, opacity: visit.away ? 0 : 1) : swim.on(visit)
                    body.loop(RiverVisit.round, from: way.seam, steps: Self.moments, name: "visitor") {
                        $0.portrait(RiverPose(time: $0.time, RiverVisit($0.time, way)))
                    }
                }
            }
        }
    }

    private func animal() {
        if sky.visitor.young {
            // The young one walks a few steps behind and copies its parent.
            walker("young", middle: 34, delay: 1.7) { land, pose in
                let small = land.at(34, 164, 0.5, 0.5).at(-95, -164)
                if sky.visitor == .elephant { small.giant(pose, tusks: true, young: true) } else { small.grazer(pose, young: true) }
            }
        }
        switch sky.visitor.way {
        case .walk where sky.visitor == .lions:
            shape("122 163 m 146 155 191 152 221 159 c 197 164 166 162 151 166 c h", deep)
            loop(RiverVisit.round, steps: Self.moments, name: "lioness") {
                $0.at(215, 158, -0.77, 0.68).cat(RiverPose(time: $0.time + 2), .lioness)
            }
            walker("visitor", middle: 74) { $0.at(41, 165, 1.03, 1.03).cat($1, .lions) }
            walker("young", middle: 154, delay: 1.5) { $0.at(166, 167, -0.39, 0.44).cat($1, .lioness) }
        case .walk: walker("visitor", hop: sky.visitor == .hare ? 11 : 0) { $0.portrait($1) }
        case .swim: swimmer(.swim, by: 11)
        case .sink: swimmer(.sink, by: 66)
        case .stay: loop(RiverVisit.round, steps: Self.moments, name: "visitor") { $0.portrait(RiverPose(time: $0.time)) }
        }
    }

    private func portrait(_ pose: RiverPose) {
        switch sky.visitor {
        case .stag, .gazelle, .elk, .zebra, .wildebeest, .giraffe: grazer(pose)
        case .lions: break
        case .hippo: hippo(pose)
        case .caracal: at(64,165,1.05,1.12).cat(pose, .caracal)
        case .jaguar: at(57,165,1.18,1.02).cat(pose, .jaguar)
        case .fox: fox(pose)
        case .panther: at(56,165,1.18,0.85).cat(pose,.panther)
        case .lynx: at(60,165,0.93,1.24).cat(pose,.lynx)
        case .jackal: at(53,165,1.06,1.01).cat(pose,.jackal)
        case .cheetah: at(50,165,1.19,1.29).cat(pose,.cheetah)
        case .wolf, .leopard: at(58,165,1.15,1.15).cat(pose,sky.visitor == .wolf ? .wolf : .leopard)
        case .owl, .eagleOwl: owl(pose, horned: sky.visitor == .eagleOwl)
        case .crocodile, .caiman: reptile(pose, shortSnout: sky.visitor == .caiman)
        case .crane, .flamingo: wader(pose, pink: sky.visitor == .flamingo)
        case .elephant, .rhino: giant(pose, tusks: sky.visitor == .elephant)
        case .hare: hare(pose)
        }
    }

    func eye(_ x: Double, _ y: Double, _ pose: RiverPose, _ size: Double = 1.7) {
        // The strip begins when the eye does, and shows the open eye until the next time.
        let turn = 2 * Double.pi, lid = 0.195, every = RiverVisit.round / 21, begin = (turn - 1.8 - lid) / turn * every
        at(x, y).film("eye \(size)", every: every, from: time - pose.time + begin, span: 2 * lid / turn * every) { eye, share in
            let open = 1 - RiverPose.blink(share * turn - lid) * 0.96
            eye.oval(0, 0, size*1.2, size*open, black)
            eye.oval(size*0.15, 0, size*0.6, size*0.74*open, light)
            eye.oval(size*0.3, 0, size*0.26, size*0.61*open, black)
            eye.oval(-size*0.26, -size*0.24, size*0.21, size*0.23*open, .white)
        }
    }

    private func grazer(_ pose: RiverPose, young: Bool = false) {
        let species = sky.visitor
        let zebra = species == .zebra
        let giraffe = species == .giraffe
        let body = zebra ? cream : (species == .wildebeest ? shade : hide)
        let shadow = zebra ? black : shade
        let coat = zebra ? black : fur
        let tail = at(66, 120, turn: 10 * pose.tail)
        if zebra || giraffe || species == .wildebeest {
            tail.shape("0 0 m -15 3 -4 16 -17 21 c -8 21 -7 15 -6 10 c -6 5 0 3 0 3 c h", shadow)
        } else {
            tail.shape("2 -2 m -9 -1 -10 6 -10 13 c -6 8 -1 10 3 1 c h", cream)
            tail.shape("2 -2 m -5 -3 -9 3 -10 8 c -6 4 0 7 3 1 c h", coat)
        }
        let hind = "64 125 m 65 134 60 141 56 145 c 57 149 57 156 55 163 c 60 164 l 59 151 62 147 67 145 c 73 142 81 135 84 127 c h"
        let fore = "106 128 m 108 136 110 140 109 145 c 110 152 112 154 110 163 c 115 163 l 114 157 114 148 115 145 c 116 139 119 137 119 128 c h"
        let hoof = "0 -2 m 4 -1 l 7 2 l -1 2 l h"
        let farHind = at(13, -1).leg(74, 126, pose, Self.beats.farHind), farFore = at(-9, -2).leg(114, 129, pose, Self.beats.farFore)
        farHind.shape(hind, shadow)
        farHind.at(55, 163).shape(hoof, black)
        farFore.shape(fore, shadow)
        farFore.at(110, 163).shape(hoof, black)
        let nearHind = leg(74, 126, pose, Self.beats.hind), nearFore = leg(114, 129, pose, Self.beats.fore)
        nearHind.shape(hind, coat)
        nearHind.shape("61 126 m 70 135 l 59 146 l 57 163 l 55 163 l 56 145 l h", shadow.opacity(0.7))
        nearHind.at(55, 163).shape(hoof, black)
        nearFore.shape(fore, coat)
        nearFore.at(110, 163).shape(hoof, black)
        let chest = at(89, 133, 1, 1+pose.breath*0.035)
        chest.shape("-28 -10 m -26 -24 -12 -21 -3 -19 c 12 -17 20 -22 32 -19 c 43 -18 42 -4 33 2 c 19 9 7 4 -7 2 c -20 0 -28 7 -28 -10 c h", body)
        chest.shape("-24 -5 m -11 -6 -14 -11 -8 -8 c 3 -4 20 -1 26 -6 c 31 7 19 8 5 4 c -9 0 -23 6 -24 -5 c h", coat)
        chest.shape("-18 -1 m -10 -4 6 4 22 1 c 13 9 -9 0 -18 -1 c h", cream)
        chest.shape("-27 -11 m -24 -23 -14 -21 1 -19 c 21 -17 21 -23 33 -19 c 15 -21 8 -13 -11 -18 c -18 -19 -24 -17 -27 -11 c h", light)
        if zebra {
            for i in 0..<8 {
                chest.at(-23 + 6.5*Double(i), -18, turn: Double(i)*2-7)
                    .shape("0 0 m 1 4 -3 8 2 16 c 0 10 6 4 4 0 c h", black)
            }
        } else if species == .stag || giraffe {
            for i in 0..<14 {
                let x = Double(i%7)*6.8 - 21 + Double(i/7)*2, y = Double(i/7)*6 - 15 + sin(Double(i)*3)
                if giraffe {
                    chest.at(x, y).shape("-3 0 m -1 -3 l 3 -2 l 3 2 l -2 3 l h", shade)
                } else {
                    chest.oval(x, y, 1.27, 0.78, cream.opacity(0.87))
                }
            }
        }
        let tilt = giraffe ? -67 + pose.breath*3 : pose.neck
        let length = giraffe ? 61.0 : 41
        let neck = at(121, 122, turn: tilt)
        if zebra || giraffe || species == .wildebeest {
            neck.at(0,0,length/41,1).shape("-2 -6 m 0 -14 14 -14 19 -12 c 23 -12 l 22 -11 l 39 -8 l 40 -3 l h", shadow)
        }
        let stem = neck.at(0,0,length/41,1)
        stem.shape("-8 -4 m 6 -7 21 -10 41 -5 c 43 4 l 31 4 27 5 19 7 c 9 9 5 11 -6 8 c h", body)
        stem.shape("0 8 m 15 8 24 1 42 2 c 42 5 l 31 5 17 9 10 12 c h", coat)
        stem.shape("0 -8 m 11 -8 27 -10 42 -5 c 27 -8 13 -6 0 -8 c h", light)
        if zebra || giraffe {
            for i in 0..<5 { stem.at(6+Double(i)*6,-7).shape("0 0 m 5 0 l 4 4 2 7 0 10 c h", coat) }
        }
        let joint = giraffe ? CGPoint(x: 121+length*cos(tilt * .pi/180), y: 122+length*sin(tilt * .pi/180)) : pose.joint
        let head = at(joint.x, joint.y, turn: giraffe ? 12 + pose.tail*4 : pose.head)
        head.at(0, -3, turn: 7 * pose.tail).shape("-1 2 m -7 2 -10 -5 -11 -10 c -4 -9 -1 -6 1 -1 c h", body)
        head.shape("-6 0 m -5 -9 3 -9 10 -5 c 15 -3 18 -3 21 -2 c 22 5 l 15 5 13 3 8 5 c -3 10 -4 6 -6 0 c h", body)
        head.shape("-2 4 m 6 5 10 -1 20 1 c 20 5 l 11 3 3 11 -2 4 c h", cream)
        head.shape("17 -2 m 20 -3 23 -1 22 2 c 21 6 19 4 18 3 c h", black)
        head.shape("-2 -7 m 5 -8 8 -6 13 -4 c 5 -6 l h", light)
        head.eye(6, -1, pose)
        if !young { head.horns(species) }
    }

    private func horns(_ species: RiverLight.Visitor) {
        switch species {
        case .stag, .elk:
            let wide = species == .elk
            for side in [false, true] {
                let antler = at(side ? 4 : 1, -6, side ? 0.73 : 1, side ? 0.87 : 1, turn: side ? 25 : 0)
                let color = side ? cream : shade
                antler.shape("1 1 m -1 -12 -19 -10 -20 -27 c -21 -11 -5 -14 -2 2 c h", color)
                antler.shape("-14 -14 m -18 -22 -23 -16 -27 -24 c -25 -17 -21 -18 -17 -14 c h", color)
                antler.shape("-10 -10 m -18 -19 -10 -22 -12 -27 c -10 -21 -14 -19 -7 -10 c h", color)
                antler.shape("-2 -5 m -6 -12 -1 -16 -3 -22 c 0 -15 -4 -14 0 -3 c h", color)
                if wide { antler.shape("-15 -11 m -30 -13 -24 -24 -34 -27 c -24 -24 -19 -14 -18 -29 c -13 -16 -8 -21 -6 -12 c h", color) }
            }
        case .gazelle:
            shape("-2 -6 m -6 -17 -17 -20 -11 -35 c -13 -22 -3 -20 1 -6 c h 3 -6 m 2 -25 -7 -22 -1 -38 c -4 -24 5 -21 5 -6 c h", shade)
        case .wildebeest:
            shape("4 -4 m -2 -16 -19 -3 -16 -19 c -14 -9 -3 -19 4 -9 c 11 -19 13 -8 17 -18 c 17 -5 8 -14 6 -5 c h -1 5 m 2 17 l 7 6 l h", black)
        case .giraffe:
            for x in [0.0, 5] {
                oval(x, -9, 1.1, 4, shade)
                oval(x, -13, 1.9, 1.8, black)
            }
        case .zebra: shape("1 -6 m 0 -13 2 -15 5 -15 c 7 -12 5 -7 3 -5 c h", shade)
        default: break
        }
    }
}
