import SwiftUI

// Ink 01 coordinates are points in a 320 × 168 design space. The view owns
// controls and accessibility. This layer has no clock, sensors or side effects.
enum InkColor {
    static func hex(_ value: Int) -> Color {
        Color(red:Double(value >> 16)/255,green:Double((value >> 8) & 255)/255,blue:Double(value & 255)/255)
    }
    static let black=hex(0x08090b), white=hex(0xf8f9fa), gray=hex(0xaeb3bb)
    static let orange=hex(0xff923d), lime=hex(0xc3fa7b), green=hex(0x65f79d), red=hex(0xff715d)
    static let blue=hex(0x7fc7ff), violet=hex(0xc3a1ff), gold=hex(0xffd352)
    static let mint=hex(0x60f0d1), sky=hex(0x59b9ff), cyan=hex(0x55e3ff), purple=hex(0xb398ff)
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
        var p=Path()
        for (i,a) in pts.enumerated() {
            let point=CGPoint(x:a.0,y:a.1)
            if i==0 {p.move(to:point)} else {p.addLine(to:point)}
        }
        p.closeSubpath();ctx.fill(p,with:shade)
    }
    func random(_ i:Double)->Double {let v=sin(i*43.871+52.31)*8274.23; return v-floor(v)}
    func dial(left: Double, fraction: Double,needle:Bool=true) {
        for i in 0..<60 {
            let a=Double(i)*tau/60-Double.pi/2, r=i%5==0 ? 50.0:56.0
            let x=cos(a),y=sin(a)
            line(232+r*x,84+r*y,232+67*x,84+67*y,Double(i)<fraction*60 ? C.orange:C.hex(0x434345),i%5==0 ? 3.5:2.7)
            dot(232+44*x,84+44*y,0.8,C.hex(0x565657))
        }
        dot(232,84,35.5,C.hex(0x26272a));dot(232,84,34.5,C.hex(0x121316))
        guard needle else{return}
        let a = -Double.pi/2-left.truncatingRemainder(dividingBy:60)*tau/60,x=cos(a),y=sin(a)
        line(232-11*x,84-11*y,232+49*x,84+49*y,C.white,2.6)
        line(232+43*x,84+43*y,232+55*x,84+55*y,C.orange,2.6)
        dot(232,84,6,C.orange);dot(232,84,2,C.black)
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
    func rain(_ values:[Double],selected:Int,drops:Bool=true) {
        guard !values.isEmpty else{return}
        let step=286/Double(values.count), high=max(0.1,values.max() ?? 0)
        for (i,value) in values.enumerated() {
            let x=17+step*(Double(i)+0.5), count=Int((9*value/high).rounded())
            if selected==i {fill(.init(x:x-step/2+1,y:57,width:step-2,height:79),7,.color(C.hex(0x12283f)))}
            for j in 0..<count {
                let y=126-Double(j)*7.3
                let z=(time*0.77+Double(i)*0.18+Double(j)*0.106).truncatingRemainder(dividingBy:1)
                let box=CGRect(x:x-8.7,y:y,width:17.4,height:4.7)
                fill(box,2.35,.color(i==selected ? C.hex(0xa1dbff):C.hex(0x3399f9)))
                fill(box,2.35,.color(.white.opacity(0.12+0.48*pow(z,5))))
            }
            if count==0 {fill(.init(x:x-7,y:127,width:14,height:2.5),1,.color(C.hex(0x465567)))}
            if drops && value>0 && count<8 {
                let phase=(time*1.25+random(Double(i))).truncatingRemainder(dividingBy:1)
                let y=55+phase*(67-Double(count)*7.3)
                line(x+1,y,x,y+3,C.blue.opacity(0.9*sin(.pi*phase)),2)
            }
        }
    }
    func waveform(_ fraction:Double?) {
        for i in 0..<36 {
            let x=161+Double(i)*3.84, played=Double(i)/36 < (fraction ?? 0)
            let h=(3+random(Double(i))*16)*(played ? 1+0.22*sin(time*5+Double(i)):1)
            line(x,89-h/2,x,89+h/2,played ? C.red:C.hex(0x505055),2.6)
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
    func shuttle(progress:Double,vehicle:Bool=true) {
        let sun=Path(ellipseIn:CGRect(x:218,y:57,width:70,height:70))
        ctx.fill(Path(CGRect(x:120,y:0,width:200,height:150)),with:.radialGradient(Gradient(colors:[C.orange.opacity(0.32),.clear]),center:.init(x:253,y:92),startRadius:5,endRadius:100))
        ctx.fill(sun,with:gradient(57,127,[C.hex(0xffed98),C.hex(0xffac3d),C.hex(0xff6241)]))
        for y in stride(from:80.0,to:131,by:7){line(217,y,289,y,C.hex(0x411e14).opacity(0.7),1+(y-80)*0.045)}
        for k in [0.0,1.0] {
            var pts=[(Double,Double)]()
            for x in stride(from:0.0,through:324,by:3) {
                let wave=7*sin(x/34+k*3)+6*cos(x/21-k*4)
                pts.append((x,99+13*k+wave+random(x)*3))
            }
            polygon(pts+[(324,141),(0,141)],.color(C.hex(k==0 ? 0x68442b:0x382519)))
        }
        for j in 0..<54 {
            let x=Double(j)*6.2,h=11+random(x)*18+9*cos(x*0.03)
            polygon([(x-8,136),(x,136-h),(x+8,136)],.color(C.hex(0x171715)))
        }
        fill(.init(x:0,y:135,width:320,height:33),0,.color(C.hex(0x1d1e20)))
        line(0,135,320,135,C.hex(0x989185),2)
        guard vehicle else{return}
        let dx=(time*0.63).truncatingRemainder(dividingBy:1)*40
        for x in stride(from:-dx,to:322,by:40){line(x,151,x+20,151,C.hex(0xb2aa95),2)}
        var g=ctx
        InkArtwork.shuttle(&g,in:CGRect(x:9+191*progress,y:78,width:115.32,height:63.24),time:time,progress:progress)
    }
    func quota(x:Double,level:Double?,right:Bool) {
        let tint=right ? C.sky:C.mint
        dot(x,72,56,tint.opacity(0.46));dot(x,72,54,C.black);dot(x,72,52,C.hex(right ? 0x11273c:0x112c2d))
        guard let level, level>0 else{return}
        let y=124-104*min(level,1)
        var g=ctx
        let circle=Path(ellipseIn:.init(x:x-52,y:20,width:104,height:104))
        g.clip(to:circle)
        for i in 0..<3 {
            var wave=Path()
            let band=Double(i)
            for j in stride(from:-54.0,through:54.0,by:2) {
                let z=j*0.057+time*2.08*(i==1 ? -1:1)+band*2.7
                let pt=CGPoint(x:x+j,y:y+sin(z)*5+cos(0.7*z)*2+band*3-3)
                if j == -54 {wave.move(to:pt)} else {wave.addLine(to:pt)}
            }
            g.opacity=i==2 ? 1:0.42
            g.stroke(wave,with:.color(tint),lineWidth:1)
            wave.addLine(to:.init(x:x+55,y:127));wave.addLine(to:.init(x:x-55,y:127))
            g.fill(wave,with:gradient(y-2,124,[tint,C.hex(right ? 0x1f70d6:0x14a999),C.hex(right ? 0x103684:0x006566)]))
        }
        g.fill(circle,with:gradient(40,104,[.clear,C.black.opacity(0.53),.clear]))
    }
    func network(down:Double,up:Double) {
        for (direction,rate) in [down,up].enumerated() {
            let ink=direction==0 ? C.cyan:C.purple, sign=direction==0 ? 1.0 : -1.0
            let t=time*sign*min(3,sqrt(rate)*0.24)
            let amp=rate>0 ? 23.0 : 0
            for i in 0..<13 {
                var path=Path()
                let phase=Double(i)/12
                for x in stride(from:0.0,through:320,by:4) {
                    let a=x*0.021+phase*1.8+t
                    let b=x*0.035-phase+t*0.4
                    let y=105+sign*amp*(sin(a)+0.34*cos(b))+(phase-0.5)*19
                    let pt=CGPoint(x:x,y:y)
                    if x==0 {path.move(to:pt)} else {path.addLine(to:pt)}
                }
                ctx.stroke(path,with:.color(ink.opacity(i==6 ? 0.98:0.3)),lineWidth:i==6 ? 1.9:0.55)
                if rate>0 {
                    for n in 0..<3 {
                        let u=random(Double(i*23+n))+t*0.22
                        let x=(u-floor(u))*320
                        let a=x*0.021+phase*1.8+t, b=x*0.035-phase+t*0.4
                        dot(x,105+sign*amp*(sin(a)+0.34*cos(b))+(phase-0.5)*19,1.1,ink.opacity(0.78))
                    }
                }
            }
        }
    }
}
