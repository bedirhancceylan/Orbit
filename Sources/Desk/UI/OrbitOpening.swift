import SwiftUI
import QuartzCore

/// One finite, silent sequence. Only the overlay subscribes to frame updates.
struct OrbitOpening: View {
    let finish: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start: CFTimeInterval?
    var body: some View {
        Group {
            if reduceMotion {
                Color.clear.onAppear(perform: finish)
            } else {
                TimelineView(.animation(minimumInterval: 1/60)) { _ in
                    OrbitLaunchFrame(elapsed: start.map { CACurrentMediaTime() - $0 } ?? 0)
                }
                .task {
                    start = CACurrentMediaTime()
                    do { try await Task.sleep(for:.seconds(OrbitLaunchFrame.duration)) }
                    catch { return }
                    if !Task.isCancelled { finish() }
                }
            }
        }
        .accessibilityHidden(true)
        .contentShape(Rectangle())
        .onTapGesture(perform: finish)
    }
}

struct OrbitLaunchFrame: View {
    static let duration = 1.62
    let elapsed: Double

    private func ramp(_ from: Double, _ to: Double) -> Double {
        let f = min(1,max(0,(elapsed-from)/(to-from)))
        return f*f*(3-2*f)
    }
    var body: some View {
        let reveal = ramp(1.18,Self.duration)
        let sign = ramp(0.30,0.86)
        let appear = ramp(0,0.44)
        GeometryReader { proxy in
            let fit = min(1,proxy.size.width/510,proxy.size.height/465)
            ZStack {
                LaunchSky()
                VStack(spacing:-18) {
                    LaunchEmblem(progress:ramp(0.02,1.08), reveal:appear, settle:ramp(0.22,0.86))
                        .frame(width:340,height:278)
                    Text("Orbit")
                        .font(.system(size:53,weight:.semibold,design:.rounded))
                        .tracking(0.2 + 6*(1-sign))
                        .foregroundStyle(LinearGradient(colors:[.white,.rgb(0xd5e0ff)],startPoint:.top,endPoint:.bottom))
                        .opacity(sign).offset(y:14*(1-sign))
                }
                .scaleEffect(fit*(1+0.075*reveal))
                .offset(y:-17*fit)
            }.frame(width:proxy.size.width,height:proxy.size.height)
        }.clipped().opacity(1-reveal)
    }
}

private struct LaunchSky: View {
    var body: some View {
        Canvas(opaque:true) { ctx, size in
            let w=size.width, h=size.height
            let bounds=Path(CGRect(origin:.zero,size:size))
            ctx.fill(bounds,with:.linearGradient(.init(colors:[.rgb(0x090b20),.rgb(0x111638),.rgb(0x29295e)]),startPoint:.zero,endPoint:CGPoint(x:w*0.12,y:h)))
            func veil(_ rgb:Int,_ x:Double,_ y:Double,_ extent:Double,_ opacity:Double) {
                let hue=Color.rgb(rgb)
                ctx.fill(bounds,with:.radialGradient(.init(colors:[hue.opacity(opacity),hue.opacity(0)]),
                    center:CGPoint(x:w*x,y:h*y),startRadius:0,endRadius:max(w,h)*extent))
            }
            veil(0x6b4bea,0.22,0.62,0.55,0.21)
            veil(0x316fff,0.62,0.36,0.36,0.20)
            veil(0x53f7ed,0.95,0.80,0.49,0.13)
            for star in Self.stars {
                let radius=star.2
                let rect=CGRect(x:star.0*w,y:star.1*h,width:radius,height:radius)
                ctx.fill(Path(ellipseIn:rect),with:.color(.white.opacity(star.3)))
            }
            // A low illuminated horizon echoes the waves on the gallery cards.
            for i in 0...2 {
                let t=Double(i)
                var curve=Path()
                curve.move(to:CGPoint(x:-1,y:h*(0.78+0.075*t)))
                curve.addCurve(to:CGPoint(x:w+1,y:h*(0.70+0.10*t)),
                    control1:CGPoint(x:w*0.42,y:h*(1.07-0.04*t)),
                    control2:CGPoint(x:w*0.71,y:h*(0.64+0.15*t)))
                ctx.stroke(curve,with:.linearGradient(.init(colors:[.rgb(0xa886ff).opacity(0.42),.rgb(0x604acf).opacity(0.05),.rgb(0x73fce1).opacity(0.32)]),startPoint:.zero,endPoint:CGPoint(x:w,y:0)),lineWidth:0.8)
                curve.addLine(to:CGPoint(x:w+1,y:h+1));curve.addLine(to:CGPoint(x:-1,y:h+1))
                ctx.fill(curve,with:.linearGradient(.init(colors:[.rgb(0x7b56f5).opacity(0.38),.rgb(0x252461).opacity(0.05),.rgb(0x4c8ef9).opacity(0.35)]),startPoint:.zero,endPoint:CGPoint(x:w,y:0)))
            }
        }.accessibilityHidden(true)
    }
    // Deterministic points, no random-number work during animation frames.
    private static let stars: [(Double,Double,Double,Double)] = {
        var seed: UInt64 = 4837
        func sample() -> Double {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Double(seed >> 32)/4294967296
        }
        return (0..<154).map { _ in (sample(),sample()*0.87,0.65+1.5*sample(),0.18+0.65*sample()) }
    }()
}

private struct LaunchEmblem: View {
    let progress:Double
    let reveal:Double
    let settle:Double
    var body: some View {
        Canvas { ctx,size in
            ctx.translateBy(x:size.width/2,y:size.height/2)
            let center=CGPoint.zero
            func halo(_ point:CGPoint, _ radius:Double, _ hue:Color, _ alpha:Double) {
                let rect=CGRect(x:point.x-radius,y:point.y-radius,width:radius*2,height:radius*2)
                ctx.fill(Path(ellipseIn:rect),with:.radialGradient(.init(colors:[hue.opacity(alpha),hue.opacity(0)]),center:point,startRadius:0,endRadius:radius))
            }
            halo(center,136,.rgb(0x6758ff),0.48*reveal)
            var core=ctx
            core.opacity=reveal
            core.rotate(by:.degrees(-32*(1-settle)))
            let scale=0.35+0.65*reveal+0.08*sin(.pi*settle)
            core.scaleBy(x:scale,y:scale)
            let box=CGRect(x:-45,y:-45,width:90,height:90)
            let glass=Path(roundedRect:box,cornerRadius:23,style:.continuous)
            let a=CGPoint(x:-39,y:-44), b=CGPoint(x:30,y:52)
            core.fill(glass,with:.linearGradient(.init(colors:[.rgb(0xb1fff6),.rgb(0x60bcff),.rgb(0x696ef7),.rgb(0xbf98ff)]),startPoint:a,endPoint:b))
            var inner=core
            inner.clip(to:glass)
            inner.fill(Path(ellipseIn:CGRect(x:-63-20*(1-settle),y:-4,width:124,height:67)),with:.color(.rgb(0x3926bb).opacity(0.28)))
            inner.fill(Path(ellipseIn:CGRect(x:-55,y:-70,width:121,height:74)),with:.color(.white.opacity(0.15)))
            core.stroke(glass,with:.linearGradient(.init(colors:[.white.opacity(0.98),.white.opacity(0.25),.white.opacity(0.70)]),startPoint:a,endPoint:b),lineWidth:1.4)
            ctx.rotate(by:.radians(-0.56))
            let rx=114.0, ry=68.0
            let theta = -0.598
            let angle=theta + (progress-1)*2*Double.pi
            let from=CGPoint(x:-rx,y:28),to=CGPoint(x:rx,y:-28)
            let ellipse=Path(ellipseIn:CGRect(x:-rx,y:-ry,width:2*rx,height:2*ry))
            ctx.stroke(ellipse,with:.color(.white.opacity(0.10)),lineWidth:1)
            func arc(_ lo:Double,_ hi:Double) -> Path {
                var path=Path()
                path.addArc(center:.zero,radius:1,startAngle:.radians(lo),endAngle:.radians(hi),clockwise:false)
                return path.applying(.init(scaleX:rx,y:ry))
            }
            let path = progress>0.999 ? ellipse:arc(theta-2 * .pi,angle)
            let ink=Gradient(colors:[.rgb(0xc895ff),.rgb(0x6a94ff),.rgb(0x80ffe1)])
            ctx.stroke(path,with:.linearGradient(ink,startPoint:from,endPoint:to),
                       style:.init(lineWidth:5.5,lineCap:.round))
            let trail=arc(angle-0.76,angle)
            ctx.stroke(trail,with:.color(.white.opacity(0.36*(1-progress))),style:.init(lineWidth:4,lineCap:.round))
            let satellite=CGPoint(x:rx*cos(angle),y:ry*sin(angle))
            halo(satellite,42,.rgb(0x41ffec),0.6)
            halo(satellite,23,.rgb(0x67ffdb),0.76)
            let dot=CGRect(x:satellite.x-11,y:satellite.y-11,width:22,height:22)
            ctx.fill(Path(ellipseIn:dot),with:.linearGradient(.init(colors:[.white,.rgb(0x77ffe0)]),startPoint:dot.origin,endPoint:CGPoint(x:dot.maxX,y:dot.maxY)))
        }
    }
}
