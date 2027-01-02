import SwiftUI

/// One continuous ribbon from the supply reel around two guide wheels
/// and back onto the take-up reel. The slider is drawn on the ribbon itself.
/// The packs, their shadows and the metal wait until they look different.
/// Each reel turns independently over its pack.
struct TapeDrawing: View {
    let frame: TapeFrame
    var flowing=false
    var rush=0.0
    /// The motor pulls. Without it the tape gives a little between the reels and the rollers.
    var taut=false
    /// How much of the played part is drawn. It grows once, when the first song comes.
    var reach=1.0
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduced

    private struct Sheet: View, Equatable {
        /// Only the pack size or the amount of motion blur, and the finish, change the ink.
        let detail: Double?
        let light: Bool
        let paint: (GraphicsContext)->Void
        static func == (a:Self,b:Self)->Bool {a.detail==b.detail && a.light==b.light}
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

    /// The whole tape, in the shade. Only the played part of it is lit.
    private struct Ribbon: View, Equatable {
        let position: Double?
        let light, taut, reduced: Bool
        static func == (a:Self,b:Self)->Bool {
            a.position==b.position && a.light==b.light && a.taut==b.taut && a.reduced==b.reduced
        }
        var body: some View {
            let way=TapeRoute(geometry:TapeGeometry(position ?? 0.5),slack:taut ? 0:TapeRoute.rest)
            ZStack {
                way.stroke(.black.opacity(light ? 0.15:0.50),lineWidth:3.8)
                way.stroke(Color.rgb(light ? 0xb72f29:0xff8477).opacity(0.34),lineWidth:2.35)
            }.animation(CardLook.travel(reduced:reduced),value:taut)
        }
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

    /// During playback only the angle changes. Turn a small sheet around its
    /// centre without rebuilding six gradient paths for every frame.
    private func spokes(_ g: TapeGeometry.Reel, angle: Double) -> some View {
        let light=scheme == .light
        let radius=TapeGeometry.rim+1
        // Fast winding smears the spokes in the direction of the turn.
        let smear=min(1,max(0,(rush-0.18)/0.6))
        return Sheet(detail:smear,light:light) { c in
            let copies=smear>0 ? 4:1
            for copy in 0..<copies {
                var flange=c
                flange.translateBy(x:radius,y:radius)
                flange.opacity=copies==1 ? 1:0.62/Double(copy+1)
                flange.rotate(by:.radians(Double(copy)*0.13*smear))
                for _ in 0..<3 {
                    spoke(hub:TapeGeometry.hub,rim:TapeGeometry.rim,light:light,in:flange)
                    flange.rotate(by:.degrees(120))
                }
            }
        }.equatable()
            .frame(width:2*radius,height:2*radius)
            .rotationEffect(.radians(angle))
            .position(g.center)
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
            Ribbon(position:calm.position,light:light,taut:taut,reduced:reduced).equatable()
            TapeRail(frame:frame,flowing:flowing,light:light,coral:coral,grip:frame.holding ? 1:0,reach:reach)
                .animation(CardLook.motion(.press,reduced:reduced),value:frame.holding)
                .animation(CardLook.motion(.arrive,reduced:reduced)?.delay(0.06),value:reach)
            Sheet(detail:calm.position,light:light) { c in
                for reel in [still.left,still.right] {roller(reel.guide,in:c)}
                for reel in [still.left,still.right] {pack(reel,in:c)}
            }.equatable()
            spokes(geometry.left,angle:frame.leftAngle)
            spokes(geometry.right,angle:frame.rightAngle)
            Sheet(detail:nil,light:light) { c in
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
}

/// The way of the tape. Between a reel and its roller it can hang in a shallow bow.
struct TapeRoute: Shape {
    /// Points that it gives while nothing pulls.
    static let rest=1.6
    let geometry: TapeGeometry
    var slack: Double
    var animatableData: Double { get {slack} set {slack=newValue} }

    /// The middle of the free tape, off its straight line towards the reel.
    static func bow(_ reel: TapeGeometry.Reel, _ slack: Double) -> CGPoint {
        // A curve passes halfway between its line and its control point.
        CGPoint(x:(reel.contact.x+reel.bend.x)/2-reel.normal.x*slack*2,
                y:(reel.contact.y+reel.bend.y)/2-reel.normal.y*slack*2)
    }
    func path(in _: CGRect) -> Path {
        let l=geometry.left, r=geometry.right
        var path=Path()
        path.move(to:l.contact)
        path.addQuadCurve(to:l.bend,control:Self.bow(l,slack))
        path.addArc(center:l.guide,radius:TapeGeometry.wheel,
                    startAngle:.radians(l.angle < 0 ? l.angle+2 * .pi:l.angle),
                    endAngle:.degrees(90),clockwise:true)
        path.addLine(to:CGPoint(x:TapeGeometry.end,y:TapeGeometry.rail))
        path.addArc(center:r.guide,radius:TapeGeometry.wheel,startAngle:.degrees(90),
                    endAngle:.radians(r.angle),clockwise:true)
        path.addQuadCurve(to:r.contact,control:Self.bow(r,slack))
        return path
    }
}

/// The played part of the rail, the light that flows along it and the mark of now.
struct TapeRail: View, Animatable {
    let frame: TapeFrame
    let flowing, light: Bool
    let coral: Color
    /// 1 while a hand holds the mark.
    var grip: Double
    var reach: Double
    var animatableData: AnimatablePair<Double,Double> {
        get {.init(grip,reach)}
        set {grip=newValue.first;reach=newValue.second}
    }
    var body: some View { Canvas { c, _ in draw(c) } }

    private func draw(_ c: GraphicsContext) {
        let start=TapeGeometry.start, end=TapeGeometry.end, y=TapeGeometry.rail
        guard let fraction=frame.position else {return}
        let x=start+(end-start)*fraction*reach
        c.fill(Path(roundedRect:CGRect(x:start-0.4,y:y-1.6,width:x-start+0.8,height:3.2),cornerRadius:1.6),with:.color(coral))
        if flowing {
            let distance=frame.travel.truncatingRemainder(dividingBy:106)
            let glint=Color.rgb(light ? 0xffdeca:0xffe5cf).opacity(0.6)
            for index in -2...4 {
                let mid=start+distance+Double(index)*106
                let left=max(start,mid-9),right=min(end,mid+9)
                guard right>left else {continue}
                let edge=Path(roundedRect:CGRect(x:left,y:y-1.2,width:right-left,height:2.4),cornerRadius:1.2)
                c.fill(edge,with:.linearGradient(.init(colors:[.clear,glint,.clear]),
                                                 startPoint:.init(x:mid-9,y:y),endPoint:.init(x:mid+9,y:y)))
            }
        }
        // Under a finger it is thicker and longer, so the hand does not hide where it stands.
        let wide=2.15+1.6*grip, high=17.2+4*grip
        func mark(_ rim:Double) -> Path {
            Path(roundedRect:CGRect(x:x-wide/2-rim,y:y-high/2-rim,width:wide+2*rim,height:high+2*rim),cornerRadius:wide/2+rim)
        }
        c.fill(mark(1.6),with:.color(light ? .rgb(0xfcfdfd):.rgb(CardLook.ground)))
        c.fill(mark(0),with:.color(light ? .rgb(0x151920):.rgb(CardLook.text)))
    }
}

/// The song beside its cover, between the two reels. A new song turns the cover over, and its name follows
/// the same way. It comes from the other side after a step back.
struct TapeLabel: View {
    /// The names of the song. The same song from the start is no new one.
    let song: [String]
    let title, artist: String
    let cover: CGImage?
    let example: Bool
    /// The player has been told to go on and has not named the next song yet.
    var waits=false
    var back=false
    var request: (()->Void)? = nil
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        let side=back ? -1.0:1.0
        HStack(spacing:TapeLabelLayout.gap) {
            ZStack {
                TapeSleeve(cover:cover,example:example,waits:waits,request:request).id(song)
                    .transition(reduced ? .opacity:.asymmetric(insertion:.cover(180*side),removal:.cover(-180*side)))
            }
            ZStack(alignment:.leading) {
                VStack(alignment:.leading,spacing:2) {
                    Text(title).lineLimit(TapeLabelLayout.lines(title)).cardText(.title,scheme == .light ? Color.black:nil).help(title)
                    if !artist.isEmpty {
                        Text(artist).cardText(.label,TapeLabelLayout.quiet(scheme)).help(artist)
                    }
                }.truncationMode(.tail).id(song)
                    .transition(reduced ? .opacity:.asymmetric(insertion:.offset(x:8*side).combined(with:.opacity),
                                                               removal:.offset(x:-8*side).combined(with:.opacity)))
            }.frame(width:TapeLabelLayout.textWidth,alignment:.leading)
        }
        .animation(reduced ? .brief(0.14):CardLook.travel(reduced:false),value:song)
        .frame(width:TapeLabelLayout.width,height:2*TapeLabelLayout.middle)
    }
}

/// One side of a cover that turns over. Each of the two is seen for its half of the turn.
private struct CoverSide: ViewModifier, Animatable {
    var angle: Double
    var animatableData: Double { get {angle} set {angle=newValue} }
    func body(content: Content) -> some View {
        content.opacity(abs(angle)<90 ? 1:0).rotation3DEffect(.degrees(angle),axis:(x:0,y:1,z:0),perspective:0.4)
    }
}
private extension AnyTransition {
    static func cover(_ angle: Double) -> AnyTransition {
        .modifier(active:CoverSide(angle:angle),identity:CoverSide(angle:0))
    }
}

/// Play and pause in one shape. The triangle parts into two bars and closes again, also half way.
struct PlayMark: Shape {
    /// 0 is the triangle, 1 are the bars.
    var bars: Double
    var animatableData: Double { get {bars} set {bars=newValue} }
    /// The halves of the triangle and the bar that each of them becomes, in shares of the mark.
    static let halves: [[(play: CGPoint,pause: CGPoint)]] = [
        [(.init(x:0,y:0),.init(x:0.08,y:0)),(.init(x:0.52,y:0.26),.init(x:0.36,y:0)),
         (.init(x:0.52,y:0.74),.init(x:0.36,y:1)),(.init(x:0,y:1),.init(x:0.08,y:1))],
        [(.init(x:0.5,y:0.25),.init(x:0.64,y:0)),(.init(x:1,y:0.5),.init(x:0.92,y:0)),
         (.init(x:1,y:0.5),.init(x:0.92,y:1)),(.init(x:0.5,y:0.75),.init(x:0.64,y:1))]
    ]
    func path(in rect: CGRect) -> Path {
        var path=Path()
        for half in Self.halves {
            path.addLines(half.map { point in
                CGPoint(x:rect.minX+rect.width*(point.play.x+(point.pause.x-point.play.x)*bars),
                        y:rect.minY+rect.height*(point.play.y+(point.pause.y-point.play.y)*bars))
            })
            path.closeSubpath()
        }
        return path
    }
}
