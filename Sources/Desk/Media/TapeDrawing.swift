import SwiftUI

/// One continuous ribbon from the supply reel around two guide wheels
/// and back onto the take-up reel. The slider is drawn on the ribbon itself.
/// The deck lies on six sheets. While a tape runs only what turns or flows is painted for
/// every frame. The packs, their shadows and the metal wait until they look different.
struct TapeDrawing: View {
    let frame: TapeFrame
    var flowing=false
    var rush=0.0
    @Environment(\.colorScheme) private var scheme

    private struct Sheet: View, Equatable {
        /// Share of the tape and the look. Nothing else changes a sheet.
        let position: Double?
        let light: Bool
        let paint: (GraphicsContext)->Void
        static func == (a:Self,b:Self)->Bool {a.position==b.position && a.light==b.light}
        var body: some View { Canvas { c, _ in paint(c) } }
    }
    /// Place of the tape for the sheets that stand still. In a quarter of a second a pack
    /// grows by about a twentieth of a point.
    var settled: TapeFrame {
        guard flowing,let seconds=frame.seconds else {return frame}
        var calm=frame
        calm.seconds=(seconds*4).rounded()/4
        return calm
    }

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

    private func disk(_ r: Double) -> Path {
        Path(ellipseIn:CGRect(x:-r,y:-r,width:2*r,height:2*r))
    }

    /// A reel of a tape machine. The pack lies between two flanges with three
    /// windows, so its thickness and its turning are both visible.
    private func pack(_ g: TapeGeometry.Reel, in ctx: GraphicsContext) {
        var c=ctx
        c.translateBy(x:g.center.x,y:g.center.y)
        let light=scheme == .light
        let rim=TapeGeometry.rim,hub=TapeGeometry.hub
        var ground=c
        ground.addFilter(.shadow(color:.black.opacity(light ? 0.22:0.55),radius:3,y:1.5))
        ground.fill(disk(rim+0.6),with:.radialGradient(
            .init(colors:[.rgb(light ? 0xe9d3cb:0x3a2326),.rgb(light ? 0xd8b9b0:0x1c1318)]),
            center:.zero,startRadius:hub,endRadius:rim))
        if g.radius>hub {
            let pack=disk(g.radius)
            let colors:[Color]=light ? [.rgb(0x7a2225),.rgb(0xc3362e),.rgb(0xee5e4c)] :
                [.rgb(0x8c2527),.rgb(0xdf4a43),.rgb(0xff8c6d)]
            c.fill(pack,with:.radialGradient(.init(colors:colors),center:.zero,
                                             startRadius:hub-1,endRadius:rim))
            var rings=c
            rings.clip(to:pack)
            for r in stride(from:hub+1.6,through:rim,by:1.9) {
                rings.stroke(disk(r),with:.color(.rgb(0x4b0c16).opacity(0.38)),lineWidth:0.55)
            }
            // The sheen belongs to the lamp and stays where it is.
            let glint=Color.rgb(0xffe3d2).opacity(0.36)
            let shade=Color.rgb(0x5b141b).opacity(0.30)
            c.fill(pack,with:.conicGradient(.init(colors:[glint,.clear,shade,.clear,glint,.clear,shade,.clear,glint]),
                                              center:.zero,angle:.degrees(-127)))
            c.stroke(disk(g.radius),with:.color(.rgb(light ? 0xb83733:0xffa48f)),lineWidth:0.9)
        }
    }

    private func spokes(_ g: TapeGeometry.Reel, angle: Double, in ctx: GraphicsContext) {
        var c=ctx
        c.translateBy(x:g.center.x,y:g.center.y)
        let light=scheme == .light
        // Fast winding smears the spokes in the direction of the turn.
        let smear=min(1,max(0,(rush-0.18)/0.6))
        let copies=smear>0 ? 4:1
        for copy in 0..<copies {
            var flange=c
            flange.opacity=copies==1 ? 1:0.62/Double(copy+1)
            flange.rotate(by:.radians(angle+Double(copy)*0.13*smear))
            for _ in 0..<3 {
                spoke(hub:TapeGeometry.hub,rim:TapeGeometry.rim,light:light,in:flange)
                flange.rotate(by:.degrees(120))
            }
        }
    }

    private func metal(_ g: TapeGeometry.Reel, in ctx: GraphicsContext) {
        var c=ctx
        c.translateBy(x:g.center.x,y:g.center.y)
        let light=scheme == .light
        let rim=TapeGeometry.rim,hub=TapeGeometry.hub
        let metal=Gradient(colors:light ? [.rgb(0xfffaf7),.rgb(0xb79a93),.rgb(0xf6e6df),.rgb(0xa98780),.rgb(0xfffaf7)] :
            [.rgb(0xffeee6),.rgb(0x8f6d68),.rgb(0xe9cfc5),.rgb(0x7a5754),.rgb(0xffeee6)])
        c.stroke(disk(rim-0.4),with:.conicGradient(metal,center:.zero,angle:.degrees(-120)),lineWidth:2.2)
        c.stroke(disk(rim+0.8),with:.color(.black.opacity(light ? 0.16:0.5)),lineWidth:0.5)
        c.fill(disk(hub-1.5),with:.conicGradient(metal,center:.zero,angle:.degrees(-120)))
        c.stroke(disk(hub-1.5),with:.color(.black.opacity(0.35)),lineWidth:0.6)
    }

    private func spindle(_ g: TapeGeometry.Reel, angle: Double, in ctx: GraphicsContext) {
        var c=ctx
        c.translateBy(x:g.center.x,y:g.center.y)
        c.rotate(by:.radians(angle))
        c.fill(disk(6.2),with:.color(.rgb(0x20161a)))
        for _ in 0..<3 {
            // Three lugs lock the reel on its spindle.
            c.fill(Path(roundedRect:CGRect(x:-1.5,y:-9.6,width:3,height:5.6),cornerRadius:1.4),with:.color(.rgb(0x20161a)))
            c.rotate(by:.degrees(120))
        }
        c.fill(disk(2.3),with:.color(.rgb(0xffd9c9)))
    }

    private func spoke(hub: Double, rim: Double, light: Bool, in c: GraphicsContext) {
        var arm=Path()
        arm.move(to:CGPoint(x:-7.4,y:-hub+2.5))
        arm.addQuadCurve(to:CGPoint(x:-6.2,y:-rim+0.6),control:CGPoint(x:-2.6,y:-(hub+rim)/2))
        arm.addLine(to:CGPoint(x:6.2,y:-rim+0.6))
        arm.addQuadCurve(to:CGPoint(x:7.4,y:-hub+2.5),control:CGPoint(x:2.6,y:-(hub+rim)/2))
        arm.closeSubpath()
        c.fill(arm,with:.linearGradient(.init(colors:light ? [.rgb(0xf9ece7),.rgb(0xc4a59d)] : [.rgb(0xf4dcd2),.rgb(0x9a7670)]),
                                         startPoint:CGPoint(x:-6,y:0),endPoint:CGPoint(x:6,y:0)))
        c.stroke(arm,with:.color(.black.opacity(light ? 0.14:0.32)),lineWidth:0.5)
    }

    /// The tape bends around a roller that turns with it.
    private func roller(_ center: CGPoint, in ctx: GraphicsContext) {
        var c=ctx
        c.translateBy(x:center.x,y:center.y)
        let r=TapeGeometry.wheel-1.3
        c.fill(disk(r),with:.radialGradient(.init(colors:[.rgb(0xffeee6),.rgb(0x8f6d68)]),center:CGPoint(x:-1,y:-1),startRadius:0,endRadius:r+1))
        c.stroke(disk(r),with:.color(.black.opacity(0.4)),lineWidth:0.5)
    }
    private func notch(_ center: CGPoint, in ctx: GraphicsContext) {
        var c=ctx
        c.translateBy(x:center.x,y:center.y)
        let r=TapeGeometry.wheel-1.3
        // Three turns per stretch of tape wrap cleanly in the catalog.
        c.rotate(by:.radians(-frame.travel/106*6 * .pi))
        c.fill(Path(ellipseIn:CGRect(x:-0.8,y:-r+0.7,width:1.6,height:1.6)),with:.color(.rgb(0x2a1a1c)))
    }

    var body: some View {
        let light=scheme == .light
        let coral=Color.rgb(light ? 0xb72f29:0xff8477)
        let calm=settled,still=calm.geometry,geometry=frame.geometry
        ZStack {
            Sheet(position:calm.position,light:light) { c in
                let path=route(still)
                c.stroke(path,with:.color(.black.opacity(light ? 0.15:0.50)),lineWidth:3.8)
                c.stroke(path,with:.color(coral.opacity(light ? 0.72:0.69)),lineWidth:2.35)
            }.equatable()
            Canvas { c, _ in rail(c,light:light,coral:coral) }
            Sheet(position:calm.position,light:light) { c in
                for reel in [still.left,still.right] {roller(reel.guide,in:c)}
                for reel in [still.left,still.right] {pack(reel,in:c)}
            }.equatable()
            Canvas { c, _ in
                spokes(geometry.left,angle:frame.leftAngle,in:c)
                spokes(geometry.right,angle:frame.rightAngle,in:c)
            }
            Sheet(position:nil,light:light) { c in
                for reel in [still.left,still.right] {metal(reel,in:c)}
            }.equatable()
            Canvas { c, _ in
                for reel in [geometry.left,geometry.right] {notch(reel.guide,in:c)}
                spindle(geometry.left,angle:frame.leftAngle,in:c)
                spindle(geometry.right,angle:frame.rightAngle,in:c)
            }
        }
        .frame(width:324,height:148)
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    /// The played part of the rail, the light that flows along it and the cursor.
    private func rail(_ c: GraphicsContext, light: Bool, coral: Color) {
        let start=TapeGeometry.start, end=TapeGeometry.end, y=TapeGeometry.rail
        guard let fraction=frame.position else {return}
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
}

struct TapeReadout: View {
    let track: PersonalMusicTrack
    let frame: TapeFrame
    let rejected: Bool
    let cover: CGImage?
    let example: Bool
    var note: String? = nil
    var request: (()->Void)? = nil
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let name=track.title.isEmpty ? orbitText("Parça yok","No track"):track.title
        let artist=track.artist.isEmpty ? track.identity.source.rawValue:track.artist
        let ink=Color.rgb(scheme == .light ? 0x922b2b:0xffa69a)
        let total=frame.duration ?? track.duration ?? frame.seconds
        let width=TapeLabelLayout.textWidth
        let center=162+(TapeLabelLayout.gap+TapeLabelLayout.side)/2
        if !track.title.isEmpty {
            TapeSleeve(cover:cover,example:example,request:request)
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
        Text(rejected ? PersonalMusicIssue.seekRejected.title:note ?? artist)
            .foregroundStyle(rejected ? ink:note == nil ? Color.primary.opacity(0.80):Color.rgb(scheme == .light ? 0x8a4b00:0xffc872))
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
