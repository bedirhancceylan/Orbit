import SwiftUI

/// One continuous ribbon from the supply reel around two guide wheels
/// and back onto the take-up reel. The slider is drawn on the ribbon itself.
struct TapeDrawing: View {
    let frame: TapeFrame
    var flowing=false
    @Environment(\.colorScheme) private var scheme

    private func route(_ geometry: TapeGeometry) -> Path {
        let l=geometry.left, r=geometry.right
        var path=Path()
        path.move(to:l.contact)
        path.addLine(to:l.bend)
        path.addArc(center:l.guide,radius:TapeGeometry.wheel,
                    startAngle:.radians(l.angle < 0 ? l.angle+2 * .pi:l.angle),
                    endAngle:.degrees(90),clockwise:true)
        path.addLine(to:CGPoint(x:TapeGeometry.end,y:TapeGeometry.rail))
        path.addArc(center:r.guide,radius:TapeGeometry.wheel,startAngle:.degrees(90),
                    endAngle:.radians(r.angle),clockwise:true)
        path.addLine(to:r.contact)
        return path
    }

    private func reel(_ g: TapeGeometry.Reel, angle: Double, in ctx: GraphicsContext) {
        var c=ctx
        c.translateBy(x:g.center.x,y:g.center.y)
        func disk(_ r: Double) -> Path {
            Path(ellipseIn:CGRect(x:-r,y:-r,width:2*r,height:2*r))
        }
        let light=scheme == .light
        let rim=TapeGeometry.rim,hub=TapeGeometry.hub
        // A fine stationary flange makes a nearly empty pack legible on
        // both glass and opaque backgrounds. It never rotates with the hub.
        c.fill(disk(rim+1.2),with:.radialGradient(
            .init(colors:[.rgb(0x602c2b).opacity(0.42),.rgb(0xbb5245).opacity(light ? 0.12:0.14)]),
            center:.zero,startRadius:hub,endRadius:rim))
        c.stroke(disk(rim+0.85),with:.color(.rgb(light ? 0x872a2d:0xff9786).opacity(0.26)),lineWidth:0.65)
        if g.radius>hub {
            let pack=disk(g.radius)
            let colors:[Color]=light ? [.rgb(0x7a2225),.rgb(0xc3362e),.rgb(0xee5e4c)] :
                [.rgb(0x922829),.rgb(0xe84f47),.rgb(0xff9273)]
            c.fill(pack,with:.radialGradient(.init(colors:colors),center:.zero,
                                             startRadius:hub-1,endRadius:rim))
            var rings=c
            rings.clip(to:pack)
            for r in stride(from:hub+2.0,through:rim,by:2.45) {
                rings.stroke(disk(r),with:.color(.rgb(0x4b0c16).opacity(0.45)),lineWidth:0.76)
                rings.stroke(disk(r+0.63),with:.color(.rgb(0xffccac).opacity(0.35)),lineWidth:0.48)
            }
            let glint=Color.rgb(0xffdbc6).opacity(0.30)
            let shade=Color.rgb(0x6b1a20).opacity(0.27)
            c.fill(pack,with:.conicGradient(.init(colors:[glint,.clear,shade,.clear,glint,.clear,shade,.clear,glint]),
                                              center:.zero,angle:.degrees(-127)))
            c.stroke(disk(g.radius),with:.color(.rgb(light ? 0xb83733:0xff9986)),lineWidth:1.1)
        }
        c.fill(disk(hub),with:.color(.rgb(0x181217)))
        c.stroke(disk(hub-0.4),with:.color(.rgb(0xff9b88).opacity(0.68)),lineWidth:0.9)
        c.fill(disk(6.6),with:.radialGradient(.init(colors:[.rgb(0x4c3635),.rgb(0x261a20)]),
                                             center:CGPoint(x:-1,y:-1),startRadius:0,endRadius:7))
        c.fill(disk(3),with:.color(.rgb(0x090a0b)))
        c.stroke(disk(3.3),with:.color(.rgb(0xac7264)),lineWidth:0.7)
        c.rotate(by:.radians(angle))
        for _ in 0..<8 {
            let mark=Path(roundedRect:CGRect(x:-1.42,y:-12.35,width:2.84,height:4.9),cornerRadius:1.38)
            c.fill(mark,with:.color(.rgb(0xffede2)))
            c.rotate(by:.degrees(45))
        }
    }

    var body: some View {
        let light=scheme == .light
        let coral=Color.rgb(light ? 0xb72f29:0xff8477)
        let geometry=frame.geometry
        Canvas { c, _ in
            let path=route(geometry)
            let start=TapeGeometry.start, end=TapeGeometry.end, y=TapeGeometry.rail
            c.stroke(path,with:.color(.black.opacity(light ? 0.15:0.50)),lineWidth:3.8)
            c.stroke(path,with:.color(coral.opacity(light ? 0.72:0.69)),lineWidth:2.35)
            if let fraction=frame.position {
                let x=start+(end-start)*fraction
                let line=Path(roundedRect:CGRect(x:start-0.4,y:y-1.6,width:(end-start)*fraction+0.8,height:3.2),cornerRadius:1.6)
                c.fill(line,with:.linearGradient(.init(colors:[coral,.rgb(light ? 0x982026:0xffac8e)]),
                                                  startPoint:.init(x:start,y:y),endPoint:.init(x:end,y:y)))
                if flowing {
                    let distance=frame.travel.truncatingRemainder(dividingBy:106)
                    let glint=Color.rgb(light ? 0xffdeca:0xffe5cf).opacity(0.82)
                    for index in -2...4 {
                        let mid=start+distance+Double(index)*106
                        let left=max(start,mid-9),right=min(end,mid+9)
                        guard right>left else {continue}
                        let edge=Path(roundedRect:CGRect(x:left,y:y-1.2,width:right-left,height:2.4),cornerRadius:1.2)
                        c.fill(edge,with:.linearGradient(.init(colors:[.clear,glint,.clear]),
                                                         startPoint:.init(x:mid-9,y:y),endPoint:.init(x:mid+9,y:y)))
                    }
                }
                let r=frame.holding ? 6.15:4.55
                func cursor(_ radius:Double) -> Path {
                    Path(ellipseIn:CGRect(x:x-radius,y:y-radius,width:radius*2,height:radius*2))
                }
                if frame.holding {c.fill(cursor(9.5),with:.color(coral.opacity(0.25)))}
                c.fill(cursor(r+1.1),with:.color(.black.opacity(0.55)))
                c.fill(cursor(r),with:.color(.white))
            }
            reel(geometry.left,angle:frame.leftAngle,in:c)
            reel(geometry.right,angle:frame.rightAngle,in:c)
        }
        .frame(width:324,height:148)
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct TapeReadout: View {
    let track: PersonalMusicTrack
    let frame: TapeFrame
    let rejected: Bool
    let cover: CGImage?
    let example: Bool
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let name=track.title.isEmpty ? orbitText("Parça yok","No track"):track.title
        let artist=track.artist.isEmpty ? track.identity.source.rawValue:track.artist
        let ink=Color.rgb(scheme == .light ? 0x922b2b:0xffa69a)
        let total=frame.duration ?? track.duration ?? frame.seconds
        let width=TapeLabelLayout.textWidth
        let center=162+(TapeLabelLayout.gap+TapeLabelLayout.side)/2
        if !track.title.isEmpty {
            TapeSleeve(cover:cover,example:example)
                .position(x:162-(width+TapeLabelLayout.gap)/2,y:40)
        }
        let x=track.title.isEmpty ? 162:center
        Text(name).font(.system(size:15,weight:.semibold)).foregroundStyle(ink)
            .lineLimit(1).truncationMode(.tail).minimumScaleFactor(0.86).help(name)
            .frame(width:width,height:19).position(x:x,y:18)
        Text(frame.seconds.map(PlaybackPosition.clock) ?? "–:––")
            .font(.system(size:TapeLabelLayout.pointSize(for:total),weight:.semibold,design:.rounded))
            .monospacedDigit().lineLimit(1).minimumScaleFactor(0.80)
            .frame(width:width,height:35).position(x:x,y:43)
        Text(rejected ? PersonalMusicIssue.seekRejected.title:artist)
            .foregroundStyle(rejected ? ink:Color.primary.opacity(0.80))
            .font(.system(size:rejected ? 12:12.5,weight:.medium))
            .lineLimit(1).truncationMode(.tail).minimumScaleFactor(0.84)
            .help(rejected ? PersonalMusicIssue.seekRejected.title:artist)
            .frame(width:rejected ? TapeLabelLayout.width:width,height:16)
            .position(x:rejected ? 162:x,y:70)
        if let duration=frame.duration {
            Text(PlaybackPosition.clock(duration))
                .font(.system(size:12,weight:.semibold,design:.rounded)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.74).foregroundStyle(.primary.opacity(0.79))
                .frame(width:69,height:28).position(x:282,y:121)
                .accessibilityLabel(orbitText("Toplam süre","Duration"))
                .accessibilityValue(PlaybackPosition.clock(duration))
        }
    }
}
