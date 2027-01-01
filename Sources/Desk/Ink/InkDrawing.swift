import SwiftUI

// Ink 01 coordinates are points in a 320 × 168 design space. The view owns
// controls and accessibility. This layer has no clock, sensors or side effects.
enum InkColor {
    static func hex(_ value: Int) -> Color {
        Color(red:Double(value >> 16)/255,green:Double((value >> 8) & 255)/255,blue:Double(value & 255)/255)
    }
    static let black=hex(CardLook.ground), white=hex(CardLook.text), gray=hex(CardLook.quiet)
    static let orange=hex(0xff923d), lime=hex(0xc3fa7b), green=hex(0x65f79d), red=hex(0xff715d)
    static let blue=hex(0x7fc7ff), violet=hex(0xc3a1ff), gold=hex(0xffd352)
    static let mint=hex(CardLook.accent), sky=hex(0x59b9ff), cyan=hex(0x55e3ff), purple=hex(0xb398ff)
}

struct InkDrawing {
    typealias C = InkColor
    typealias Fill = GraphicsContext.Shading
    var ctx: GraphicsContext
    var time: Double
    let tau = Double.pi * 2

    func fill(_ rect:CGRect,_ radius:Double,_ shade:Fill) {
        ctx.fill(Path(roundedRect:rect,cornerRadius:radius),with:shade)
    }
    func dot(_ x:Double,_ y:Double,_ r:Double,_ color:Color) {
        ctx.fill(Path(ellipseIn:CGRect(x:x-r,y:y-r,width:2*r,height:2*r)),with:.color(color))
    }
    func line(_ x:Double,_ y:Double,_ u:Double,_ v:Double,_ color:Color,_ width:Double) {
        var p=Path()
        p.move(to:CGPoint(x:x,y:y));p.addLine(to:CGPoint(x:u,y:v))
        ctx.stroke(p,with:.color(color),style:StrokeStyle(lineWidth:width,lineCap:.round))
    }
    func gradient(_ a:Double,_ b:Double,_ colors:[Color]) -> Fill {
        .linearGradient(Gradient(colors:colors),startPoint:.init(x:0,y:a),endPoint:.init(x:0,y:b))
    }
    func polygon(_ pts:[(Double,Double)],_ shade:Fill) {
        ctx.fill(Self.outline(pts),with:shade)
    }
    private static func outline(_ pts:[(Double,Double)])->Path {
        var p=Path()
        for (i,a) in pts.enumerated() {
            let point=CGPoint(x:a.0,y:a.1)
            if i==0 {p.move(to:point)} else {p.addLine(to:point)}
        }
        p.closeSubpath();return p
    }
    func random(_ i:Double)->Double {Self.noise(i)}
    private static func noise(_ i:Double)->Double {let v=sin(i*43.871+52.31)*8274.23; return v-floor(v)}
    /// The dial and the open flower end at the inset of the card on the right, above and below. The record does on the left.
    static let dial=CGPoint(x:236,y:84)
    static let platter=CGRect(x:19,y:14,width:136,height:136)
    /// The flower against its artwork, whose petals are 136 points wide.
    static let bloom=128.0/136
    /// What is left of the time is lit. It has the accent only while it runs.
    func dial(left: Double, fraction: Double,running:Bool,needle:Bool=true) {
        let u=Self.dial.x,v=Self.dial.y
        for i in 0..<60 {
            let a=Double(i)*tau/60-Double.pi/2, r=i%5==0 ? 47.0:53.0
            let x=cos(a),y=sin(a)
            line(u+r*x,v+r*y,u+62.5*x,v+62.5*y,Double(i)<fraction*60 ? running ? C.mint:C.hex(LimitGauge.plain):C.hex(CardLook.active),i%5==0 ? 3.2:2.5)
        }
        dot(u,v,33,C.hex(CardLook.raised))
        guard needle else{return}
        let a = -Double.pi/2-left.truncatingRemainder(dividingBy:60)*tau/60,x=cos(a),y=sin(a)
        line(u-10*x,v-10*y,u+46*x,v+46*y,C.white,2.4)
        dot(u,v,5,C.white);dot(u,v,2,C.black)
    }
    func battery(level:Double,charging:Bool) {
        for i in 0..<20 {
            let k=Double(i),x=21+k*14.08,portion=min(1,max(0,level*20-k))
            let cell=Path(roundedRect:CGRect(x:x,y:74,width:10.7,height:74),cornerRadius:3.6)
            ctx.fill(cell,with:.color(C.hex(0x262a2b)))
            guard portion>0 else{continue}
            var g=ctx;g.clip(to:cell)
            let area=Path(CGRect(x:x,y:148-74*portion,width:11,height:74*portion))
            g.fill(area,with:gradient(74,148,[C.hex(0xbcffce),C.hex(0x6cf896),C.hex(0x30cb76)]))
            g.fill(area,with:.color(C.hex(0x004023).opacity(0.31*(1-k/19))))
            if charging {
                let d=k-((time/1.8+0.56).truncatingRemainder(dividingBy:1)*27-4)
                g.fill(area,with:.color(.white.opacity(0.7*exp(-d*d/6))))
            }
        }
    }
    /// Falling drops belong to the layers that move. Standing still they would look like values.
    func rain(_ values:[Double?],selected:Int,calm:Int?=nil,highlight:Bool=true) {
        guard !values.isEmpty else{return}
        for part in [RainScale.Strength.light,.moderate] {
            var guide=Path()
            guide.move(to:CGPoint(x:RainScale.left+1,y:RainScale.border(part)))
            guide.addLine(to:CGPoint(x:RainScale.left+RainScale.width-1,y:RainScale.border(part)))
            ctx.stroke(guide,with:.color(.white.opacity(0.26)),style:StrokeStyle(lineWidth:1,lineCap:.round,dash:[1,4]))
        }
        for (i,value) in values.enumerated() {
            if highlight && selected==i {fill(RainScale.place(i,of:values.count),7,.color(C.hex(0x12283f)))}
            // The outline has the shape of a selection, since it is one to take.
            if calm==i {
                ctx.stroke(Path(roundedRect:RainScale.place(i,of:values.count).insetBy(dx:0.5,dy:0.5),cornerRadius:6.5),
                           with:.color(C.blue.opacity(0.5)),lineWidth:1)
            }
            for j in 0..<RainScale.blocks(value) {
                fill(RainScale.block(j,column:i,of:values.count),2.35,.color(i==selected ? C.hex(0xa1dbff):C.hex(0x3fa0fa)))
            }
        }
    }
    /// The bars grow from their middle as a wave when the card arrives.
    func waveform(_ fraction:Double?,run:Double=1) {
        for i in 0..<36 {
            let x=169.3+Double(i)*3.7, played=Double(i)/36 < (fraction ?? 0)
            let h=(3+random(Double(i))*16)*(played ? 1+0.22*sin(time*5+Double(i)):1)*CardArrival.share(run,i,of:36)
            line(x,80-h/2,x,80+h/2,played ? C.red:C.hex(0x505055),2.6)
        }
    }
    func cpu(cores:[Double],memory:Double?) {
        let cols=max(1,Int(ceil(sqrt(Double(cores.count)*1.33))))
        let rows=max(1,(cores.count+cols-1)/cols)
        let unit=min(27,165/Double(cols+rows))
        let x0=225-Double(cols-rows)*unit/2
        let w=unit*0.85,d=unit*0.34
        for (i,load) in cores.enumerated() {
            let x=x0+Double(i%cols-i/cols)*unit,y=72+Double(i%cols+i/cols)*unit*0.39
            let h=6+min(1,max(0,load))*54
            polygon([(x-w,y-h),(x,y-h+d),(x,y+d),(x-w,y)],gradient(y-h,y+7,[C.hex(0xaa80ff),C.hex(0x6743d1),C.hex(0x221748)]))
            polygon([(x,y-h+d),(x+w,y-h),(x+w,y),(x,y+d)],gradient(y-h,y,[C.hex(0x7141cc),C.hex(0x462585),C.hex(0x1c1039)]))
            polygon([(x-w,y-h),(x,y-h-d),(x+w,y-h),(x,y-h+d)],gradient(y-h-d,y-h+d,[C.hex(0xeadbff),C.hex(0xc9acff),C.hex(0xac7aff)]))
            for j in stride(from:6.0,to:h,by:6) {
                let v=y-h+j
                line(x-w,v,x,v+d,C.black.opacity(0.43),1)
                line(x,v+d,x+w,v,C.black.opacity(0.43),1)
            }
        }
        guard let memory else{return}
        for i in 0..<37 {
            fill(.init(x:22+7.53*Double(i),y:142,width:5.3,height:9),1.5,.color(Double(i)<(37*memory).rounded() ? C.violet:C.hex(0x30283c)))
        }
    }
    // Immutable vector paths in the design's local coordinates. Keep each
    // tree as a separate fill so overlapping edges antialias as before.
    private static let scenery:[(Path,Int)] = {
        var paths=[(Path,Int)]()
        for k in [0.0,1.0] {
            var pts=[(Double,Double)]()
            for x in stride(from:0.0,through:324,by:3) {
                let wave=7*sin(x/34+k*3)+6*cos(x/21-k*4)
                pts.append((x,99+13*k+wave+noise(x)*3))
            }
            paths.append((outline(pts+[(324,141),(0,141)]),k==0 ? 0x68442b:0x382519))
        }
        for j in 0..<54 {
            let x=Double(j)*6.2,h=11+noise(x)*18+9*cos(x*0.03)
            paths.append((outline([(x-8,136),(x,136-h),(x+8,136)]),0x171715))
        }
        return paths
    }()
    func shuttle(progress:Double,vehicle:Bool=true) {
        let sun=Path(ellipseIn:CGRect(x:218,y:57,width:70,height:70))
        ctx.fill(Path(CGRect(x:120,y:0,width:200,height:150)),with:.radialGradient(Gradient(colors:[C.orange.opacity(0.32),.clear]),center:.init(x:253,y:92),startRadius:5,endRadius:100))
        ctx.fill(sun,with:gradient(57,127,[C.hex(0xffed98),C.hex(0xffac3d),C.hex(0xff6241)]))
        for y in stride(from:80.0,to:131,by:7){line(217,y,289,y,C.hex(0x411e14).opacity(0.7),1+(y-80)*0.045)}
        for (path,hex) in Self.scenery {ctx.fill(path,with:.color(C.hex(hex)))}
        fill(.init(x:0,y:135,width:320,height:33),0,.color(C.hex(0x1d1e20)))
        line(0,135,320,135,C.hex(0x989185),2)
        guard vehicle else{return}
        let dx=(time*0.63).truncatingRemainder(dividingBy:1)*40
        for x in stride(from:-dx,to:322,by:40){line(x,151,x+20,151,C.hex(0xb2aa95),2)}
        var g=ctx
        InkArtwork.shuttle(&g,in:CGRect(x:9+191*progress,y:78,width:115.32,height:63.24),time:time,progress:progress)
    }
}
