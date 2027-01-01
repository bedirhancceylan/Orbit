import SwiftUI

extension RiverBrush {
    func hare(_ pose: RiverPose) {
        let body = at(113, 163, 1, 1 + pose.breath*0.017)
        body.oval(-35,-13,7,7,cream)
        body.shape("-33 -5 m -39 -19 -25 -32 -12 -30 c 4 -29 0 -41 15 -37 c 24 -26 17 -18 13 -14 c 10 -6 22 -4 18 1 c 2 2 l -4 -4 l h", fur)
        body.oval(-18,-11,13,11,hide)
        body.oval(-8,-1,10,2.7,cream)
        body.shape("15 -27 m 15 -13 8 -9 16 -3 c 3 -6 2 -21 15 -27 c h",cream)
        let head = body.at(14,-35,turn:2+6*pose.tail)
        for i in 0..<2 {
            let ear = head.at(-4+Double(i)*5, -5, turn: -42 + 31 * Double(i) + pose.tail*9)
            ear.shape("-1 2 m -7 -15 -6 -27 0 -35 c 8 -30 4 -7 2 0 c h", i == 0 ? shade : hide)
            ear.oval(0,-17,1.7,12,cream.opacity(0.6))
        }
        head.shape("-9 2 m -11 -17 10 -13 15 -2 c 22 7 11 10 5 10 c 0 10 -8 8 -9 2 c h", hide)
        head.oval(10,5,6,4,cream)
        head.oval(16,3,1.6,1.3,black)
        head.eye(6,-2,pose,2.6)
    }

    func wader(_ pose: RiverPose, pink: Bool) {
        let plumage = pink ? tone(0xb585ae, 0xff7871, 0xff6b7e) : cream
        let foot = at(126,165)
        foot.shape("0 0 m -1 -38 l 0 -47 l -3 -44 l -3 -26 l -16 -13 l -7 -6 l", edge, width:2.1)
        foot.shape("-4 1 m 6 1 l", deep, width:1.6)
        let body = foot.at(0,-45,turn:2*pose.breath)
        body.shape("-45 5 m -24 -11 -3 -16 9 -7 c 28 5 -1 14 -14 8 c -23 4 -35 4 -45 5 c h",plumage)
        body.shape("-40 5 m -17 -7 -10 -5 1 -1 c -9 9 -32 11 -40 5 c h",pink ? fur : deep)
        body.shape("-32 4 m -17 -8 -11 -10 6 -5 c -2 1 -17 3 -32 4 c h",plumage)
        let neck = body.at(11,-4,turn:7*pose.sway*(1-pose.dip) + 120*pose.dip)
        neck.shape("-5 6 m 18 2 30 -15 14 -21 c -3 -28 11 -45 22 -43 c",plumage,width:5.4)
        let head = neck.at(23,-43,turn:6 + pose.sway*5*(1-pose.dip) - 36*pose.dip)
        head.oval(0,0,7.3,5.7,plumage)
        if pink {
            head.shape("4 -3 m 11 -3 18 7 12 13 c 10 6 6 6 3 3 c h",black)
        } else {
            head.shape("4 -1 m 32 1 l 5 2 l h",edge)
            head.oval(-2,-4,4,2,hide)
        }
        head.eye(1,0,pose,1.2)
    }

    func hippo(_ pose: RiverPose) {
        let skin = tone(0x315173,0x803c4b,0x74546c)
        let lit = tone(0x507fad,0xb66a67,0xb2848c)
        let body = at(96,164,1,1+pose.breath*0.023)
        body.shape("-48 0 m -52 -27 -31 -37 -7 -38 c 14 -39 47 -35 49 -6 c 39 3 7 -1 -23 2 c h",skin)
        body.shape("-47 -12 m -44 -43 7 -45 28 -31 c 1 -36 -34 -32 -47 -12 c h",lit)
        body.shape("-42 -2 m -15 -12 7 -7 22 -21 c 32 -24 38 -19 44 -6 c 35 -1 1 2 -42 -2 c h",deep.opacity(0.42))
        let head = body.at(45,-19,turn:2.6*pose.tail)
        for (x,side) in [(-16.0,-1.0),(12,1)] {
            let ear = head.at(x,-15,side,1,turn:8*pose.tail)
            ear.shape("-2 2 m -5 -8 -2 -13 5 -12 c 10 -7 1 -5 2 0 c h",skin)
            ear.oval(2,-8,2.6,2.3,lit)
        }
        head.shape("-26 13 m -25 -20 -15 -21 0 -16 c 16 -23 21 -11 24 1 c 37 0 38 12 29 18 c -4 21 -21 20 -26 13 c h",skin)
        for x in [-8.0,13] {
            head.oval(x,-12,5.4,5.8,lit)
            head.eye(x+1,-12,pose,2.15)
        }
        head.oval(12,10,23,11,lit)
        head.oval(4,7,3.4,2.5,shade)
        head.oval(25,6,3.2,2.4,shade)
        head.shape("-6 14 m 1 18 25 19 30 13 c",shade,width:1)
        oval(131,166,60,1.3,light.opacity(0.65))
    }

    func giant(_ pose: RiverPose, tusks: Bool, young: Bool = false) {
        let stone = tone(0x3e5480,0x7f445a,0x566478)
        let ear = tone(0x637db3,0xaf6170,0x8196a1)
        let calf = at(88,164,1,tusks ? 1 : 0.83)
        let back = calf.at(0,-26,1,1+pose.breath*0.018)
        back.at(-31,-19,turn:8*pose.tail).shape("1 -8 m -15 -3 -6 13 -12 24 c", deep, width:2)
        for x in [-24.0,25] {
            let hind = x < 0
            calf.leg(x+8, -34, pose, hind ? Self.beats.farHind : Self.beats.farFore, reach: 11).at(x+8,-1)
                .shape("-6 -35 m 10 -36 l 8 -2 l 11 0 l -4 0 l h",deep)
            let near = calf.leg(x, -34, pose, hind ? Self.beats.hind : Self.beats.fore, reach: 11)
            near.at(x,0).shape("-13 -38 m 8 -36 l 4 -8 l 8 0 l -10 0 l h",stone)
            for i in 0..<3 { near.oval(x+Double(i)*3,-1,1.2,1.9,ear) }
        }
        back.shape("-37 4 m -43 -32 -15 -45 24 -35 c 46 -28 47 -3 34 3 c 16 14 -4 11 -22 3 c h",stone)
        back.shape("-36 -17 m -31 -38 -5 -45 27 -33 c -4 -40 -28 -35 -36 -17 c h",light)
        back.shape("-16 2 m -2 4 12 5 21 -1 c 16 10 1 13 -16 2 c h",deep.opacity(0.56))
        let head = calf.at(43,-44,turn:4*pose.tail)
        if tusks {
            head.shape("-14 -9 m 0 -43 29 -21 23 -5 c 20 4 24 40 35 44 c 38 55 18 43 15 17 c 0 8 0 19 -15 11 c h", stone)
            head.shape("-7 -14 m -34 -23 -33 1 -14 10 c -11 4 -12 -6 -7 -14 c h",deep)
            let flap = head.at(2,-11,turn:6*pose.breath)
            flap.shape("3 0 m -6 -16 -26 -19 -30 -12 c -43 -11 -29 4 -27 14 c -11 41 3 24 0 13 c h",ear)
            flap.shape("-24 -11 m -9 -14 -7 -8 -4 -3 c -11 0 -8 14 -16 19 c -16 4 -23 9 -24 -11 c h", stone)
            if !young { head.shape("9 9 m 12 16 27 24 38 10 c 36 20 18 28 7 15 c h",cream) }
        } else {
            head.shape("-16 -1 m 2 -15 12 -9 16 3 c 22 15 41 15 38 29 c 31 39 10 33 3 25 c h", stone)
            head.shape("21 15 m 32 5 37 5 39 -4 c 43 11 38 14 34 21 c h 13 6 m 19 5 22 -1 23 -4 c 25 1 24 7 22 13 c h",cream)
            head.shape("-1 -6 m -12 -23 -2 -22 4 -12 c h",deep)
            head.oval(32,24,2,1.5,deep)
        }
        head.eye(12,2,pose,1.92)
    }
}
