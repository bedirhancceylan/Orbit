import SwiftUI

/// Local affine spaces for the work surface, lid and keyboard. World coordinates
/// stay in the 252 x 252 design box so rendering remains scale independent.
struct ForecastDesk: View {
    var external = true
    var clock:Date?
    var battery:Double?
    var staticSteam = true
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.workStill) private var still
    var body: some View {
        // The desk is laid once, from the back to the front.
        Arriving(ready:true) { run in
            DeskScene(clock:clock,battery:battery,staticSteam:staticSteam,run:run,plug:external ? 1:0)
                .animation(CardLook.travel(reduced:reduced || still),value:external)
        }
        .frame(width:252,height:252)
        .accessibilityElement(children:.ignore)
        .accessibilityLabel(orbitText("Ahşap masa, dizüstü bilgisayar, kahve ve aksesuarlar","Wood desk, laptop, coffee and accessories"))
    }
}

/// The drawing with the two things on it that move: how far the desk has arrived and the adapter on its way to the Mac.
/// At rest it is painted once.
private struct DeskScene: View, Animatable {
    let clock:Date?
    let battery:Double?
    let staticSteam:Bool
    var run:Double
    /// From 0 without the adapter to 1 with it.
    var plug:Double
    var animatableData: AnimatablePair<Double, Double> {
        get { .init(run,plug) }
        set { (run,plug) = (newValue.first,newValue.second) }
    }
    var body: some View {
        Canvas { context, _ in
            let desk = DeskDrawing(canvas:context)
            desk.part(0,run,from:8) { $0.table() }
            if plug > 0.001 { desk.part(1,run,slide:plug) { $0.adapter() } }
            // The screen of the laptop lights up last.
            desk.part(2,run) { $0.computer(clock:clock,battery:battery,light:CardArrival.share(run,4,of:5)) }
            desk.part(3,run) { $0.cup(steam:staticSteam) }
            desk.part(4,run) { $0.accessories() }
        }
    }
}

private struct DeskDrawing {
    let canvas:GraphicsContext
    /// Draws one of the five parts on the way to its place: from above, the table from below, the adapter from the side
    /// of its wall. In its place it is drawn as ever.
    func part(_ index:Int,_ run:Double,from height:Double = -10,slide:Double = 1,_ draw:(Self) -> Void) {
        let share = CardArrival.share(run,index,of:5)
        guard share < 1 || slide < 1 else { draw(self); return }
        var way = canvas
        way.opacity = min(1,max(0,share*slide))
        way.translateBy(x:-14*(1-slide),y:height*(1-share))
        way.drawLayer { layer in draw(Self(canvas:layer)) }
    }
    typealias P = CGPoint
    typealias C = Color
    private var shadow: C { .black.opacity(0.35) }
    func plane(_ x:Double,_ y:Double,_ a:Double,_ b:Double,_ c:Double,_ d:Double) -> Self {
        var ctx = canvas
        ctx.concatenate(.init(a:a,b:b,c:c,d:d,tx:x,ty:y))
        return Self(canvas:ctx)
    }

    func fill(_ path:Path, _ colors:[Int], from:P? = nil, to:P? = nil) {
        let rect = path.boundingRect
        let a = from ?? P(x:rect.minX,y:rect.minY)
        let b = to ?? P(x:rect.maxX,y:rect.maxY)
        if colors.count == 1, let c = colors.first { canvas.fill(path,with:.color(.rgb(c)));return }
        canvas.fill(path,with:.linearGradient(.init(colors:colors.map(C.rgb)),startPoint:a,endPoint:b))
    }
    func line(_ p1:P,_ p2:P,_ color:C,_ width:Double) {
        var l = Path()
        l.move(to:p1); l.addLine(to:p2)
        canvas.stroke(l,with:.color(color),style:.init(lineWidth:width,lineCap:.round))
    }
    func rounded(_ x:Double,_ y:Double,_ w:Double,_ h:Double,_ radius:Double) -> Path {
        Path(roundedRect:CGRect(x:x,y:y,width:w,height:h),cornerRadius:radius,style:.circular)
    }
    func disk(_ x:Double,_ y:Double,_ w:Double,_ h:Double) -> Path {
        Path(ellipseIn:CGRect(x:x-w/2,y:y-h/2,width:w,height:h))
    }
    func blur(_ path:Path, _ color:C, _ distance:Double) {
        var layer = canvas
        layer.addFilter(.blur(radius:distance))
        layer.fill(path,with:.color(color))
    }
    func table() {
        func layer(_ off:Double) -> Path {
            var p = Path()
            p.move(to:P(x:24,y:137+off))
            p.addCurve(to:P(x:31,y:124+off),control1:P(x:18,y:133+off),control2:P(x:23,y:128+off))
            p.addLine(to:P(x:109,y:83+off))
            p.addCurve(to:P(x:140,y:82+off),control1:P(x:119,y:77+off),control2:P(x:130,y:77+off))
            p.addLine(to:P(x:221,y:124+off))
            p.addCurve(to:P(x:219,y:146+off),control1:P(x:236,y:131+off),control2:P(x:234,y:139+off))
            p.addLine(to:P(x:139,y:193+off))
            p.addCurve(to:P(x:109,y:193+off),control1:P(x:128,y:199+off),control2:P(x:119,y:199+off))
            p.addLine(to:P(x:30,y:145+off))
            p.addCurve(to:P(x:24,y:137+off),control1:P(x:26,y:142+off),control2:P(x:24,y:140+off))
            p.closeSubpath()
            return p
        }
        blur(layer(29),.black.opacity(0.29),6)
        var edge = Path()
        edge.move(to:P(x:21.5,y:132))
        edge.addLine(to:P(x:21.5,y:153))
        edge.addQuadCurve(to:P(x:31,y:168),control:P(x:21,y:163))
        edge.addLine(to:P(x:109,y:216))
        edge.addCurve(to:P(x:139,y:216),control1:P(x:119,y:222),control2:P(x:128,y:222))
        edge.addLine(to:P(x:219,y:169))
        edge.addQuadCurve(to:P(x:231,y:156),control:P(x:231,y:163))
        edge.addLine(to:P(x:231,y:133))
        edge.closeSubpath()
        fill(edge,[0xB29C81,0x72604C,0x493D30,0x88725C,0x72614D],from:.init(x:20,y:136),to:.init(x:230,y:136))
        let face = layer(0)
        fill(face,[0xFFF4D8,0xF5DFBF,0xE7CBAB,0xCEAF89],from:.init(x:75,y:88),to:.init(x:178,y:179))
        var top = canvas
        top.clip(to:face)
        for i in 0..<95 {
            var grain = Path()
            let y = Double(i)*2.9
            grain.move(to:P(x:0,y:y))
            grain.addCurve(to:P(x:252,y:y-148),control1:P(x:61,y:y-34+sin(Double(i))),control2:P(x:146,y:y-83))
            top.stroke(grain,with:.color(i.isMultiple(of:4) ? .brown.opacity(0.12) : .white.opacity(0.15)),lineWidth:0.5)
        }
        canvas.stroke(face,with:.color(.white.opacity(0.4)),lineWidth:0.8)
    }
    func computer(clock:Date?,battery:Double?,light:Double = 1) {
        let deck = plane(53,120,0.88,-0.408,0.82,0.474)
        var panel = canvas
        panel.concatenate(DeskProjection.lid)
        let lid = Self(canvas:panel)
        deck.blur(rounded(-2,5,104,77,5),.black.opacity(0.54),3.4)
        let edge = plane(53,124,0.88,-0.408,0.82,0.474)
        edge.fill(rounded(0,0,100,74,4),[0xA3A9AD,0x7B7E83,0xDFDCDB,0x797976])
        deck.fill(rounded(0,0,100,74,4),[0xF8F9FB,0xC2C4CB,0xE5E5E5,0xA0A4A9])
        deck.fill(rounded(5,0,90,3,1),[0x302C33])
        deck.fill(rounded(5,6,90,39,2),[0x343539])
        for r in 0..<6 {
            let y = 6.6+Double(r)*6.4
            for k in 0..<13 {
                if r == 5 && (4...8).contains(k) { continue }
                let x = 5.65+Double(k)*6.84
                let w = r == 5 && k == 3 ? 40 : 6.1
                let key = rounded(x,y,w,5.7,0.8)
                deck.fill(key,[0x5B5D64,0x191B1B,0x2D2C2C])
                deck.line(P(x:x+1.8,y:y+2.7),P(x:x+3.1,y:y+2.7),.white.opacity(0.57),0.7)
            }
        }
        let track = rounded(29,48,42,23,1.7)
        deck.fill(track,[0x91959D,0xC4C4C4,0xB1B1AD])
        deck.canvas.stroke(track,with:.color(.black.opacity(0.25)),lineWidth:0.4)
        deck.line(P(x:42,y:74),P(x:58,y:74),.black.opacity(0.34),1.8)
        line(P(x:106,y:154),P(x:109,y:156),.black.opacity(0.8),1)
        line(P(x:100,y:151),P(x:103,y:153),.black.opacity(0.8),1)
        lid.fill(rounded(-1,-1,102,72,4.2),[0xECECEC,0x9999A2,0x6F7079,0xF0EFF4])
        lid.fill(rounded(0,0,100,70,4),[0x353442,0x171922,0x2B2E34])
        let display = Path(roundedRect:DeskProjection.screen,cornerRadius:2)
        lid.fill(display,[0x181830,0x382E80])
        var wallpaper = lid.canvas
        wallpaper.clip(to:display)
        for i in 0..<5 {
            let y = 15 + Double(i)*10.8
            var path = Path()
            path.move(to:P(x:0,y:y))
            path.addCurve(to:P(x:100,y:y+13),control1:P(x:41,y:y-12),control2:P(x:54,y:y+33))
            path.addLine(to:P(x:100,y:69)); path.addLine(to:P(x:0,y:69)); path.closeSubpath()
            wallpaper.fill(path,with:.color(.rgb([0x342181,0x4C31A8,0x7451D7,0x845BF7,0x5768F1][i])))
        }
        lid.canvas.fill(rounded(6,7,15,14,3),with:.color(.white.opacity(0.18)))
        lid.canvas.stroke(disk(13.5,14,10,10),with:.color(.white.opacity(0.61)),lineWidth:0.7)
        if let clock {
            let c=Calendar.current.dateComponents([.hour,.minute],from:clock)
            let m=Double(c.minute ?? 0)
            for (ratio,length) in [(m/60,4.0),((Double(c.hour ?? 0)+m/60)/12,2.8)]{
                let a=ratio*2*Double.pi
                lid.line(P(x:13.5,y:14),P(x:13.5+sin(a)*length,y:14-cos(a)*length),.white,0.72)
            }
            if let battery {
                lid.canvas.fill(rounded(67,8,22,5,1),with:.color(.white.opacity(0.3)))
                lid.canvas.fill(rounded(67,8,22*min(1,max(0,battery)),5,1),with:.color(battery < 0.2 ? Metrics.amber:Metrics.green))
            }
        } else {
            lid.line(P(x:13.5,y:14),P(x:13.5,y:10),.white.opacity(0.9),0.65)
            lid.line(P(x:13.5,y:14),P(x:16,y:15),.white.opacity(0.9),0.65)
        }
        lid.canvas.fill(rounded(23,7,15,14,3),with:.color(.white.opacity(0.16)))
        for j in 0..<4 { lid.line(P(x:25,y:10+Double(j)*2.2),P(x:35,y:10+Double(j)*2.2),.white.opacity(0.5),0.5) }
        lid.canvas.fill(rounded(16,57.2,68,6.5,3),with:.color(.white.opacity(0.34)))
        for i in 0..<15 {
            let colors:[Int] = [0x72C3F0,0xEED359,0x53E9A8,0x91AEFF,0xF5F3F5,0xF38989,0x843FE9]
            lid.fill(rounded(18 + Double(i)*4.35,58.6,3.55,3.55,1),[colors[i%colors.count]])
        }
        if light < 1 { lid.canvas.fill(display,with:.color(.black.opacity(0.88*(1-light)))) }
    }

    func cup(steam: Bool) {
        blur(disk(199,148,45,20),.black.opacity(0.51),3)
        fill(disk(196,143,43,23),[0xBDC5C9,0x545D6A,0x24313E])
        fill(disk(196,142,41,20),[0x98A6B0,0x515E70,0x6E7981])
        blur(disk(196,141,29,16),.black.opacity(0.44),1.8)
        let handle = disk(211,132,10,9)
        canvas.stroke(handle,with:.color(.rgb(0x9DA3A9)),lineWidth:3.3)
        var body = Path()
        body.move(to:P(x:181,y:125))
        body.addCurve(to:P(x:190,y:143),control1:P(x:181,y:134),control2:P(x:183,y:140))
        body.addQuadCurve(to:P(x:203,y:143),control:P(x:196,y:145))
        body.addQuadCurve(to:P(x:210,y:125),control:P(x:210,y:139))
        body.closeSubpath()
        fill(body,[0xC7D9E9,0x788EA0,0x354353,0x516172],from:.init(x:181,y:131),to:.init(x:210,y:131))
        fill(disk(195.5,125,29,15),[0xF1F5F5,0xB7C4C4])
        fill(disk(195.5,125.4,25.8,12),[0x5B3720,0x926841,0x472918])
        guard steam else { return }
        for i in 0..<3 {
            var mist = Path()
            let x = Double(193+i*3)
            mist.move(to:P(x:x,y:119))
            mist.addCurve(to:P(x:x+5,y:65+Double(i*9)),control1:P(x:x+11,y:95),control2:P(x:x-6,y:100))
            var steam = canvas
            steam.addFilter(.blur(radius:1+Double(i)*0.8))
            steam.stroke(mist,with:.linearGradient(.init(colors:[.white.opacity(0.42),.white.opacity(0)]),
                                                  startPoint:.init(x:x,y:116),endPoint:.init(x:x,y:66)),lineWidth:Double(i)+1.4)
        }
    }
    func adapter() {
        var cable = Path()
        cable.move(to:P(x:49,y:138))
        cable.addCurve(to:P(x:70,y:134),control1:P(x:63,y:150),control2:P(x:73,y:144))
        canvas.stroke(cable,with:.color(.white.opacity(0.82)),lineWidth:1.3)
        blur(disk(45,137,25,13),shadow,2.5)
        let brick = plane(26,129,1,-0.5,0.82,0.5)
        let top = plane(26,120,1,-0.5,0.82,0.5)
        brick.fill(rounded(0,0,18,20,3),[0xB8BBBF,0xB3B5B3,0xA5A9AA])
        top.fill(rounded(0,0,18,20,3),[0xFFFAF4,0xF1EEEB])
        fill(rounded(27,120,6,11,2),[0xEFEDEA,0xCBC9C6])
        var side = Path()
        side.move(to:P(x:28,y:120)); side.addLine(to:P(x:42,y:128)); side.addLine(to:P(x:42,y:138))
        side.addLine(to:P(x:28,y:130)); side.closeSubpath()
        fill(side,[0xEEEEE8,0xC5C4C1])
    }
    func accessories() {
        let mouse = plane(148,158,0.89,-0.49,0.89,0.51)
        mouse.blur(rounded(1,2,18,27,9),.black.opacity(0.43),2.2)
        mouse.fill(rounded(-1,-1,18,27,9),[0xD0CCCA,0x999D99])
        mouse.fill(rounded(0,-4,17,28,8),[0xC9D1DA,0xFFFFFF,0xF4F0E9])
        blur(disk(132,176,25,14),shadow,2.4)
        fill(rounded(121,168,20,11,4),[0xE9EDF4,0xADB3B5])
        fill(disk(131,167,21,10),[0xFDFDFA,0xC4CAD3])
        fill(rounded(118,158,21,13,5),[0xF1F7FD,0xA6AEB5])
        fill(rounded(120,160,17,9,4),[0x868F9D,0xDBDDE1])
        for x:Double in [126,134] {
            fill(rounded(x,167,3,8,1.5),[0xFEFEFE,0xB7C1C4])
            fill(disk(x,166,7,6),[0xFFFFFF,0xDADDE3])
            fill(disk(x+1,166,3,2),[0x6C7682])
        }
    }
}
