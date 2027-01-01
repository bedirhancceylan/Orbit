import SwiftUI

extension RiverBrush {
    enum Cat {
        case wolf, jackal, lions, lioness, jaguar, leopard, cheetah, panther, caracal, lynx
    }

    func cat(_ pose: RiverPose, _ visitor: Cat) {
        let dog = visitor == .wolf || visitor == .jackal
        let mane = visitor == .lions
        let spots = visitor == .leopard || visitor == .cheetah || visitor == .jaguar
        let pointed = dog || visitor == .lynx || visitor == .caracal
        let body: Color
        let dark: Color
        switch visitor {
        case .panther: body = deep; dark = black
        case .wolf: body = tone(0x467298, 0xa16c62, 0x809294); dark = deep
        case .jackal: body = tone(0x795057, 0xb65133, 0xad6d42); dark = shade
        case .caracal: body = tone(0xa65b49, 0xc8773e, 0xc98944); dark = deep
        case .jaguar: body = tone(0x8c664c, 0xcf6e3b, 0xe49952); dark = black
        case .lynx: body = tone(0x56708a, 0xd99479, 0xd89765); dark = deep
        default: body = hide; dark = shade
        }
        let lean = visitor == .cheetah || visitor == .jackal
        let height = lean ? 0.8 : (mane ? 1.16 : 1)
        let gait = at(0, -27, 1, 1, turn: pose.tail * 8)
        if dog {
            gait.shape("4 -12 m -12 -10 -11 8 -31 8 c -19 18 -5 14 1 -1 c h", body)
            gait.shape("-30 8 m -20 12 -16 2 -11 2 c -14 5 -9 6 -13 11 c -19 16 -27 12 -30 8 c h", dark)
        } else if visitor == .panther || visitor == .caracal {
            gait.shape("3 -12 m -23 -9 6 -43 -21 -48 c -26 -49 -29 -44 -26 -40 c", body, width: 3.6)
        } else if visitor == .lynx {
            gait.shape("6 -12 m -8 -8 -6 1 -10 0 c -8 8 -2 6 1 -3 c h", dark)
        } else {
            gait.shape("5 -12 m -12 -1 1 26 -22 18 c -27 15 -23 13 -26 13 c", body, width: 3)
            if mane { gait.shape("-20 19 m -25 12 -28 10 -31 14 c -34 19 -31 22 -20 19 c h", dark) }
            if spots {
                gait.shape("-8 1 m -5 1 l -9 6 m -6 6 l -10 11 m -8 12 l -12 16 m -11 18 l -17 17 m -17 19 l", dark, width: 1.4)
            }
        }
        let hind = "3 -35 m 3 -22 -8 -18 -4 -13 c -1 -9 -5 -2 -3 0 c 5 0 l 9 -1 4 -4 2 -4 c 3 -15 10 -14 15 -20 c 22 -26 21 -35 17 -40 c h"
        let front = "46 -33 m 48 -19 52 -12 50 -3 c 49 0 50 0 52 0 c 59 0 l 63 -1 59 -5 56 -5 c 56 -10 58 -23 60 -31 c h"
        let low = pose.crouch
        at(12,-1).leg(11, -36, pose, Self.beats.farHind, reach: 19).at(0, 0, 1, 1 - 0.15 * low).shape(hind, dark)
        at(-10,-1).leg(53, -33, pose, Self.beats.farFore, reach: 19).at(0, 0, 1, 1 - 0.42 * low).shape(front, dark)
        let nearHind = leg(11, -36, pose, Self.beats.hind, reach: 19).at(0, 0, 1, 1 - 0.07 * low), nearFront = leg(53, -33, pose, Self.beats.fore, reach: 19).at(0, 0, 1, 1 - 0.42 * low)
        nearHind.shape(hind, body)
        nearHind.shape("3 -25 m -4 -14 l 0 -13 l -2 -3 l 1 -3 l 8 -18 l h", dark.opacity(0.7))
        nearFront.shape(front, body)
        nearFront.shape("48 -26 m 51 -14 l 50 -3 l 53 -3 l 54 -18 l h", dark.opacity(0.7))
        let chest = at(10, -30, turn: 14 * low).at(-10, 30)
        let ribs = chest.at(0,-30,1,height+0.024*pose.breath)
        ribs.shape("0 -4 m 0 -16 13 -15 25 -12 c 38 -9 53 -20 66 -10 c 71 -5 65 3 60 8 c 53 14 41 9 29 6 c 13 2 5 14 0 -4 c h", body)
        ribs.shape("5 -10 m 16 -16 20 -9 35 -11 c 43 -13 55 -18 66 -10 c 55 -14 43 -10 36 -9 c 23 -7 14 -14 5 -10 c h", light)
        ribs.shape("10 1 m 22 -3 33 7 47 3 c 52 3 55 1 56 -3 c 53 16 30 5 25 5 c h", visitor == .panther ? dark : cream)
        if visitor == .jackal || visitor == .wolf {
            ribs.shape("0 -5 m 12 -18 33 -1 55 -12 c 49 -3 38 3 27 -2 c 20 2 l 23 -3 l h", dark)
        } else if spots || visitor == .lynx {
            for i in 0..<30 {
                let x = 6 + Double(i%10)*5.0 + 1.4*cos(Double(i))
                let y = -8 + Double(i/10)*4 + sin(Double(i)*1.21)
                ribs.oval(x, y, visitor == .jaguar ? 1.9 : 1.33, 1.1, dark, width: visitor == .leopard || visitor == .jaguar ? 0.88 : 0)
            }
        }
        let face: RiverBrush
        switch visitor {
        case .wolf:
            let throat = chest.at(50, -34, turn: 62 * low).at(-50, 34)
            throat.shape("45 -34 m 59 -40 52 -58 67 -62 c 72 -54 64 -34 54 -29 c h", body)
            throat.shape("46 -34 m 48 -47 56 -50 57 -57 c 56 -53 l 55 -42 l 53 -46 l h", dark)
            face = throat.at(64,-53,turn:-55 * (1 - low) + 4*pose.tail*(1 - low) - 32 * low)
        case .panther, .jackal:
            chest.shape("48 -42 m 70 -46 65 -30 78 -25 c 63 -19 50 -26 48 -42 c h", body)
            face = chest.at(72,-28,turn:22 + 9*pose.tail*(1 - low) - 6*low)
        case .lynx:
            face = chest.at(59 + 8*low,-42 + 16*low,1.06,1.06,turn:1+5*pose.tail*(1 - low) + 16*low)
        default:
            face = chest.at(62 + 8*low,-38 + 13*low,turn:6 + 8*pose.tail*(1 - low) + 14*low)
        }
        if mane {
            face.shape("-19 -5 m -18 -14 -12 -17 -5 -19 c -10 -23 l -1 -20 l 3 -23 l 9 -20 l 14 -21 l 18 -14 l 20 -4 l 18 9 l 15 7 l 14 17 l 10 14 l 7 24 l 3 21 l -2 27 l -4 20 l -9 22 l -11 16 l -17 19 l -16 11 l -23 10 l -19 4 l -25 6 l -20 -3 l -24 -1 l h", dark)
            face.shape("-20 -3 m -17 -17 -9 -19 -3 -19 c 4 -23 16 -22 19 -9 c 9 -20 -6 -14 -10 -7 c -10 -12 l h", fur)
            face.shape("-14 0 m -6 -2 -2 -13 8 -12 c 3 -8 -6 -3 -7 7 c -10 14 l -13 7 l -17 10 l h 2 5 m 8 9 l 14 7 l 8 17 l h", fur)
            face.shape("-15 -13 m -7 -19 -3 -18 2 -22 c 10 -24 18 -17 18 -11 c 12 -19 4 -20 -15 -13 c h", edge)
        }
        if pointed {
            face.shape("-7 1 m -12 -20 l -1 -13 l 7 -15 l 12 -19 l 13 -1 l h", body)
            face.shape("-6 -6 m -9 -15 l -2 -8 l h 7 -7 m 10 -14 l 11 -8 l h", dark)
            if visitor == .lynx || visitor == .caracal {
                face.shape("-9 -15 m -16 -24 l -10 -16 l -10 -26 l -7 -13 l h 9 -14 m 12 -26 l 13 -15 l h", dark)
            }
        } else {
            face.oval(-3, -9, 4.2, 4.7, body)
            face.oval(-3, -9, 2.7, 3, dark)
            face.oval(11, -9, 3.4, 4, body)
        }
        let snout = dog ? 28.0 : 21
        face.shape("-7 -5 m 0 -16 14 -13 16 -5 c 17 0 22 0 21 4 c 21 10 12 10 9 10 c 1 14 -7 7 -7 -5 c h", body)
        face.at(0, 0, snout / 21, 1).shape("17 -2 m 22 -1 l 19 6 13 8 9 8 c -2 12 -4 5 -7 0 c 4 9 8 -4 17 -2 c h", visitor == .panther ? dark : cream)
        face.at(snout-2,0).shape("-2 -2 m 3 -1 l 2 2 l 0 3 l h", black)
        face.shape("10 5 m 14 6 17 5 18 4 c", dark, width: 0.85)
        if visitor == .lynx {
            face.shape("-7 -5 m -13 4 l -9 2 l -12 9 l -5 6 l -5 11 l 1 9 l h", cream)
        }
        if visitor == .jaguar {
            face.shape("-5 -6 m 1 -14 9 -14 14 -9 c 8 -11 4 -9 0 -5 c h", dark)
            face.oval(-1,0,1.35,1.15,dark)
            face.oval(3,-3,1.3,1.1,dark)
        }
        face.eye(9,-4,pose,2)
        if visitor == .cheetah { face.shape("9 -4 m 10 1 11 2 14 3 c", dark, width: 1.4) }
    }

    func fox(_ pose: RiverPose) {
        let red = tone(0xc55432, 0xe34f2f, 0xe96324)
        let amber = tone(0xfa8a42, 0xff8e36, 0xfcb327)
        let body = at(113, 164, 1, 1 + 0.012*pose.breath)
        body.shape("-26 -1 m -32 -25 -16 -19 -14 -41 c -12 -55 15 -50 13 -37 c 13 -29 8 -18 10 -4 c h", red)
        body.shape("-16 -40 m 4 -28 13 -50 17 -38 c 12 -33 11 -24 10 -17 c 3 -27 -13 -29 -16 -40 c h",cream)
        body.shape("5 -24 m 11 -22 l 11 -4 l 16 1 l 3 1 l h",deep)
        let tail = body.at(-18, -3, turn:2.1 * pose.tail)
        tail.shape("-4 -17 m -42 -5 24 17 52 -6 c 35 0 8 -28 -4 -17 c h", amber)
        tail.shape("19 2 m 20 -3 34 -8 29 -11 c 36 -9 46 -5 52 -6 c 39 2 26 3 19 2 c h", cream)
        let head = body.at(3,-48,turn:-4 + pose.tail*6)
        head.shape("-18 -29 m -3 -11 l 7 -10 l 15 -27 l 16 -3 l 25 7 l 9 13 l -3 12 l -16 4 l -13 1 l h",amber)
        head.shape("-14 -21 m -8 -11 l -13 -7 l h 10 -10 m 14 -19 l 14 -8 l h",deep)
        head.shape("-15 2 m -1 -4 4 4 13 4 c 19 7 22 5 24 7 c 10 17 -3 13 -15 2 c h",cream)
        head.eye(9,-2,pose,2.2)
        head.oval(24,6,2.4,1.8,black)
    }

    func reptile(_ pose: RiverPose, shortSnout: Bool) {
        let skin = tone(0x246670, 0x767641, 0x4c7a51)
        let back = tone(0x123348, 0x452738, 0x193f36)
        let scales = tone(0x5bc4b7, 0xf0ab61, 0xb2c265)
        let body = at(0, 164, 1, 1 + pose.breath * 0.026)
        body.at(80, -11, turn: 1.8*pose.tail).shape("9 -9 m -34 -3 -30 -19 -66 -3 c -50 -6 -42 1 -21 4 c 12 9 l h", skin)
        body.shape("36 -4 m 40 -29 83 -29 101 -26 c 124 -23 127 -18 144 -18 c 165 -18 157 -4 140 0 c 110 3 95 -5 83 -3 c 70 0 49 -6 36 -4 c h", skin)
        for i in 0..<20 {
            let x = Double(i*5+29)
            let y = -13 - 15*sin(Double(i)*0.148)
            let plate = body.at(x,y)
            plate.shape("-3 2 m 0 -4 l 5 1 l 5 6 l h", back)
            plate.shape("-3 2 m 0 -4 l 5 1 l 0 -1 l h", scales)
            plate.at(0,6).shape("0 0 m 3 2 l 0 4 l -3 1 l h 2 6 m 6 7 l 3 9 l h", back.opacity(0.78))
        }
        for x in [69.0, 121] {
            let leg = body.at(x,-11)
            leg.shape("1 -4 m -16 -9 -17 3 -22 5 c -18 11 0 5 3 12 c -4 14 l -16 11 l -30 9 l -23 6 l -16 -7 l h", back)
            leg.shape("4 -4 m -8 -8 -14 0 -17 5 c -13 3 -6 -2 0 1 c h", scales.opacity(0.55))
        }
        let jaw = body.at(136, -12, shortSnout ? 0.77 : 1, shortSnout ? 1.36 : 1)
        jaw.shape("-6 2 m 45 6 l 56 3 l 53 12 8 13 -7 9 c h", back)
        let upper = jaw.at(0,0,turn:-3 + 3*pose.breath)
        upper.shape("-9 -4 m -3 -11 3 -15 9 -14 c 17 -19 21 -6 24 -5 c 36 -4 45 0 51 -6 c 58 -7 61 1 56 4 c 40 7 30 1 20 4 c 13 5 2 3 -7 0 c h", skin)
        upper.shape("6 -13 m 12 -17 17 -15 21 -8 c 15 -14 11 -11 6 -10 c h 21 -5 m 36 -4 44 0 51 -6 c 49 -1 45 0 32 -2 c h", scales)
        upper.oval(53,-3,2.1,1.45,black)
        upper.oval(12,-8,5,3.4,black)
        upper.eye(12,-8,pose,3.4)
        for i in 0..<9 {
            upper.at(18+Double(i)*4.4,3).shape("0 0 m 1.5 3.7 l 3 0 l h",cream)
        }
        oval(157,166,52,1.3,light.opacity(0.7))
    }

    func owl(_ pose: RiverPose, horned: Bool) {
        shape("15 164 m 44 143 39 135 78 136 c 106 138 136 131 175 134 c 151 138 100 140 83 143 c 56 145 61 157 46 165 c h", deep)
        shape("53 144 m 77 129 118 142 154 133 c", edge, width: 1.8)
        let perch = at(117,134)
        perch.shape("-10 -18 m -5 1 l -20 24 l -28 20 l -37 21 l h", deep)
        let breast = perch.at(0,0,1,1+pose.breath*0.014)
        breast.shape("-23 -33 m -31 -3 -14 3 6 0 c 22 -4 25 -22 17 -33 c h", fur)
        breast.oval(3,-17,14,17,cream)
        for i in 0..<11 {
            let mark = breast.at(Double(i%4)*5-5,Double(i/4)*4-16)
            mark.shape("-2 0 m 0 2 l 2 0 l 0 4 l h", shade)
        }
        breast.shape("-12 -35 m -28 -29 -20 -12 -31 7 c -16 4 -7 -3 -10 -21 c h", shade)
        breast.shape("-14 -19 m -13 -7 -23 0 -26 1 c -21 -4 -20 -15 -14 -19 c h", hide)
        for x in [-7.0,10] {
            for i in 0..<3 { perch.oval(x+Double(i)*2.6,-0.2,1.1,2.5,edge) }
        }
        let look = pose.gaze
        let head = breast.at(2.4*look,-37,turn: 5*look + 2*sin(pose.time*0.78))
        if horned {
            head.shape("-19 0 m -26 -28 l -3 -14 l 8 -10 l 27 -28 l 19 0 l h", shade)
            head.shape("-19 -12 m -23 -22 l -11 -14 l h 15 -11 m 23 -22 l 19 -9 l h", edge)
        }
        head.oval(0,-1,23,20,shade)
        head.oval(0,-3,22,17,fur)
        for side in [-1.0,1] {
            // The far half of the face gets narrower as the head turns.
            let disc = head.at(6.2*look,0,side*(1 - 0.24*side*look),1)
            disc.shape("0 -3 m 9 -22 27 -7 17 5 c 13 11 5 13 0 16 c h", cream)
            disc.oval(9,0,8.3,8.4,black)
            let eye = disc.at(9,0,1,max(0.04,1-pose.blink))
            eye.oval(0,0,6.3,6.4,Color(red:1,green:0.68,blue:0.12))
            eye.oval(sin(pose.time)*side,0,3.9,4.6,black)
            eye.oval(-1.7*side,-2.7,1.55,1.55,.white)
            if horned { disc.shape("1 -1 m 0 -7 4 -11 18 -11 c 14 -8 9 -8 1 -1 c h", edge) }
        }
        head.at(7.6*look,0).shape("-3 5 m 0 2 l 3 5 l 0 12 l h", edge)
    }
}
