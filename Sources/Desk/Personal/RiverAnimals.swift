import SwiftUI

/// A shared posture clock keeps reflections, feet and surface contact in sync.
/// The head rotates independently of the shoulder and settles for each sip.
struct RiverPose {
    let time: Double
    var breath: Double { sin(time * 2.45) }
    var tail: Double { sin(time * 1.86) + 0.21 * sin(time * 4.12) }
    var blink: Double { RiverLight.smooth((cos(time * 1.49 + 1.8) - 0.982) / 0.018) }
    var sip: Double { RiverLight.smooth((cos(time * 0.87) + 0.64) / 1.07) }
    var neck: Double { -43 + 85 * sip + (1 - sip) * breath * 2 }
    var head: Double { 11 + 41 * sip + (1 - sip) * sin(1.58 * time) * 3 }
    var joint: CGPoint {
        CGPoint(x: 121 + 41 * cos(neck * .pi/180), y: 122 + 41 * sin(neck * .pi/180))
    }
    var nose: CGPoint {
        CGPoint(x: joint.x + 21 * cos(head * .pi/180), y: joint.y + 21 * sin(head * .pi/180))
    }
}

extension RiverBrush {
    var fur: Color { tone(0x184065, 0x903843, 0xad5626) }
    var hide: Color { tone(0x24557a, 0xd5633c, 0xdd8b37) }
    var shade: Color { tone(0x0d1b3c, 0x502137, 0x582e2a) }
    var cream: Color { tone(0x8dc9df, 0xffbc75, 0xffebb2) }
    var black: Color { tone(0x05091c, 0x29182d, 0x20222c) }

    func riverLife(_ time: Double) {
        let pose = RiverPose(time: time)
        let bank = mirror(true)
        let x = 252 - sky.lightX
        for i in 0..<85 {
            let n = Double(i)
            let y = 111 + (n*19.17).truncatingRemainder(dividingBy: 86)
            let amplitude = (y-110)/86
            let focus = i < 40
            let dx = focus ? (sin(n*1.79) * (11 + amplitude*17)) : (n*57.31).truncatingRemainder(dividingBy: 336) - 200
            let offset = sin(time * 0.83 + n * 1.9) * (0.6 + amplitude * 3)
            let width = (1 + Double(i%7)) * (1 + 0.54 * cos(n + time*1.72))
            let tint = focus ? light.opacity((0.55 - amplitude*0.28) * sky.lightStrength) : deep.opacity(0.22)
            if (y < 128 && x + dx > 200) || (y < 167 && x + dx < 151) { continue }
            bank.oval(x + dx + offset, y, width, 0.4 + 0.37*amplitude, tint)
        }
        var reflection = bank
        reflection.g.clip(to: Path(CGRect(x: -50, y: 166, width: 352, height: 56)))
        reflection.g.opacity = 0.39
        reflection.g.drawLayer { layer in
            var reflected = bank
            reflected.g = layer
            reflected.at(0.7 * pose.tail, 166 + 166 * 0.57, 1, -0.57).animal(pose)
        }
        bank.oval(101 - sky.shadow * 0.6, 164, 42 + abs(sky.shadow)*0.36, 2.5, black.opacity(0.55))
        bank.animal(pose)
        if sky.visitor == .lions {
            bank.oval(184, 162, 18, 0.8, edge.opacity(0.46))
        }
        for i in 0..<12 {
            let j = Double(i)
            bank.oval(74 + Double(i*19%112) + sin(j + time)*2, 168 + Double(i*13%19),
                      6 + cos(time*1.2 + j)*3, 0.48, light.opacity(0.3))
        }
        let target: CGPoint?
        switch sky.visitor {
        case .stag, .gazelle, .elk, .zebra, .wildebeest:
            target = pose.nose.y > 161 ? pose.nose : nil
        case .crocodile, .caiman: target = CGPoint(x: sky.visitor == .caiman ? 177 : 189, y: 164)
        case .hippo: target = CGPoint(x: 162, y: 165)
        case .flamingo, .crane: target = CGPoint(x: 129, y: 165)
        case .elephant:
            let angle = pose.tail * 4 * Double.pi / 180
            target = CGPoint(x: 131 + 35*cos(angle) - 44*sin(angle), y: 120 + 35*sin(angle) + 44*cos(angle))
        default: target = nil
        }
        if let target {
            for i in 0..<3 {
                let t = time * 0.55 + Double(i)/3
                let phase = t - floor(t)
                let strength = min(1, max(0, (target.y - 161) / 4))
                let fade = sin(.pi * phase) * 0.78 * strength
                bank.oval(target.x, 166, 3+phase*21, 0.9+phase*4.2, light.opacity(fade), width: 0.86)
            }
        }
    }

    private func animal(_ pose: RiverPose) {
        switch sky.visitor {
        case .stag, .gazelle, .elk, .zebra, .wildebeest, .giraffe: grazer(pose)
        case .lions:
            shape("122 163 m 146 155 191 152 221 159 c 197 164 166 162 151 166 c h", deep)
            at(215,158,-0.77,0.68).cat(RiverPose(time: pose.time+2), .lioness)
            at(41,165,1.03,1.03).cat(pose, .lions)
            at(166,167,-0.39,0.44).cat(RiverPose(time: pose.time+3), .lioness)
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
        let open = 1 - pose.blink * 0.96
        oval(x, y, size*1.2, size*open, black)
        oval(x+size*0.15, y, size*0.6, size*0.74*open, light)
        oval(x+size*0.3, y, size*0.26, size*0.61*open, black)
        oval(x-size*0.26, y-size*0.24, size*0.21, size*0.23*open, .white)
    }

    private func grazer(_ pose: RiverPose) {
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
        at(13, -1).shape(hind, shadow)
        at(-9, -2).shape(fore, shadow)
        shape(hind, coat)
        shape(fore, coat)
        shape("61 126 m 70 135 l 59 146 l 57 163 l 55 163 l 56 145 l h", shadow.opacity(0.7))
        for (x,y) in [(55.0,163.0),(68,162),(101,161),(110,163)] {
            at(x,y).shape("0 -2 m 4 -1 l 7 2 l -1 2 l h", black)
        }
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
        head.horns(species)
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
