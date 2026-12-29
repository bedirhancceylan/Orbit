import SwiftUI
import QuartzCore

// The controls, labels and live measurements remain SwiftUI views. Only the
// moving illustration lives in this layer tree. No enclosing card bitmap.
struct InkLayers:NSViewRepresentable {
    let state:InkState
    let sampled:Date
    func makeNSView(context:Context)->InkLayerHost {InkLayerHost(frame:.zero)}
    func updateNSView(_ view:InkLayerHost,context:Context){view.configure(state,sampled)}
    static func dismantleNSView(_ view:InkLayerHost,coordinator:()){view.clear()}
}

@MainActor final class InkLayerHost:NSView {
    private let scene=CALayer()
    private var link:CADisplayLink?
    private var timer:(end:Date,total:Double,study:Bool)?
    private var signature=""
    private var moving=[CALayer]()
    private var streams=[CALayer]()
    private var arm:CALayer?
    private static let cache:NSCache<NSString,CGImage> = {
        let cache=NSCache<NSString,CGImage>()
        cache.totalCostLimit=32*1024*1024
        return cache
    }()
    override var isFlipped:Bool {true}
    override var isOpaque:Bool {false}
    override func hitTest(_ point:NSPoint)->NSView? {nil}
    override init(frame:NSRect) {
        super.init(frame:frame)
        wantsLayer=true
        layer?.isOpaque=false
        scene.bounds=CGRect(x:0,y:0,width:320,height:168)
        scene.anchorPoint = .zero
        scene.masksToBounds=true
        layer?.addSublayer(scene)
    }
    required init?(coder:NSCoder){fatalError()}
    override func layout(){
        super.layout()
        CATransaction.begin();CATransaction.setDisableActions(true)
        scene.position = .zero
        scene.setAffineTransform(CGAffineTransform(scaleX:bounds.width/320,y:bounds.height/168))
        CATransaction.commit()
    }
    override func viewDidMoveToWindow(){
        super.viewDidMoveToWindow()
        stopLink()
        if window != nil {startLink()}
    }
    private func stopLink(){
        link?.invalidate()
        link=nil
    }
    func clear(){
        stopLink()
        timer=nil
        signature=""
        moving.removeAll()
        arm=nil
        streams.removeAll()
        scene.sublayers=nil
    }
    private func startLink(){
        guard timer != nil,link==nil,window != nil else{return}
        let display=displayLink(target:self,selector:#selector(frameTick))
        let hz=Float(window?.screen?.maximumFramesPerSecond ?? 60)
        display.preferredFrameRateRange=CAFrameRateRange(minimum:min(30,hz),maximum:max(30,hz),preferred:max(30,hz))
        link=display
        display.add(to:.main,forMode:.common)
    }
    // Source data changes may update the deadline. Never restart a running
    // ornament or rebuild its shape because a text label changed.
    func configure(_ state:InkState,_ date:Date) {
        let key:String
        switch state {
        case .timer(_,_,_,_,let study,_,_):key=study ? "flower":"dial"
        case .battery(let level,_,_):key="power\(Int(level*200))"
        case .rain(_,let values,_):key="rain\(values)"
        case .music:key="record"
        case .shuttle(_,_,let progress,_):key="bus\(Int(191*progress))"
        case .limits(let readings):key="limits\(readings.map{$0.remaining})"
        case .network(let down,let up):key="wave\(down>0)\(up>0)"
        default:clear();return
        }
        if key==signature {
            switch state {
            case .timer(let left,let total,_,_,let study,_,_):
                timer=(date+left,total,study)
            case .network(let down,let up):
                for (layer,value) in zip(streams,[down,up]) where value>0 {
                    let next=Self.flowSpeed(value)
                    guard abs(layer.speed-next)>0.001 else{continue}
                    // Map the original local time to the new rate to preserve phase.
                    let now=CACurrentMediaTime(),local=layer.convertTime(now,from:nil)
                    CATransaction.begin();CATransaction.setDisableActions(true)
                    layer.speed=next
                    layer.timeOffset=local-(now-layer.beginTime)*Double(next)
                    CATransaction.commit()
                }
            case .music(_,_,_,let position,_):
                CATransaction.begin();CATransaction.setDisableActions(true)
                arm?.setAffineTransform(.init(rotationAngle:-0.08+(position ?? 0)*0.336))
                CATransaction.commit()
            default:break
            }
            return
        }
        CATransaction.begin();CATransaction.setDisableActions(true)
        defer{CATransaction.commit()}
        clear()
        signature=key
        switch state {
        case let .timer(left,total,_,_,study,_,_):
            timer=(date+left,total,study)
            if study {
                for ring in 0...7 {
                    let image=Self.image("flower-\(ring)",size:CGSize(width:160,height:160)) { g in
                        InkArtwork.bloom(&g,in:CGRect(x:7,y:5,width:146,height:150),time:0,progress:1,ring:ring)
                    }
                    moving.append(sprite(image,center:CGPoint(x:230,y:84),size:CGSize(width:160,height:160)))
                }
            } else {
                let hand=CALayer()
                hand.position=CGPoint(x:232,y:84)
                for (x,w,color) in [(-11.0,60.0,0xf8f9fa),(43,12,0xff923d)] {
                    hand.addSublayer(bar(CGRect(x:x,y:-1.3,width:w,height:2.6),color,1.3))
                }
                hand.addSublayer(bar(CGRect(x:-6,y:-6,width:12,height:12),0xff923d,6))
                hand.addSublayer(bar(CGRect(x:-2,y:-2,width:4,height:4),0x08090b,2))
                scene.addSublayer(hand)
                moving=[hand]
            }
            frameTick()
            startLink()
        case let .music(_,_,_,position,_):
            let image=Self.image("vinyl",size:CGSize(width:130,height:130)) { g in
                InkArtwork.vinyl(&g,in:CGRect(x:1,y:-4,width:136,height:136),time:0,progress:0,playing:true,arm:false)
            }
            let disc=sprite(image,center:CGPoint(x:74,y:85),size:CGSize(width:130,height:130))
            loop(disc,"transform.rotation",0,2 * .pi,3.6)
            let arm=Self.image("tonearm",size:CGSize(width:50,height:100)){g in
                g.translateBy(x:-99,y:0)
                InkArtwork.tonearm(g,angle:0)
            }
            let stylus=sprite(arm,center:CGPoint(x:134,y:66),size:CGSize(width:50,height:100))
            self.arm=stylus
            stylus.anchorPoint=CGPoint(x:0.5,y:0.15)
            stylus.position=CGPoint(x:134,y:31)
            stylus.setAffineTransform(.init(rotationAngle:-0.08+(position ?? 0)*0.336))
        case .network(let down,let up):network(down,up)
        case .rain(_,let values,_):rain(values)
        case .battery(let level,_,_):power(level)
        case .shuttle(_,_,let progress,_):bus(progress)
        case .limits(let readings):
            for (i,q) in readings.prefix(2).enumerated() {
                if let value=q.remaining,value>0 {liquid(readings.count==1 ? 160:85+Double(i)*150,value/100,i==1)}
            }
        default:break
        }
    }

    private static func image(_ key:String,size:CGSize,draw:@escaping(inout GraphicsContext)->Void)->CGImage? {
        if let existing=cache.object(forKey:key as NSString){return existing}
        // Cache small artwork only, at the maximum 2x display × 2x widget
        // scale. Text, controls and the surrounding card are never rasterized.
        let renderer=ImageRenderer(content:Canvas{ctx,_ in draw(&ctx)}.frame(width:size.width,height:size.height))
        renderer.scale=4
        guard let result=renderer.cgImage else{return nil}
        cache.setObject(result,forKey:key as NSString,cost:result.bytesPerRow*result.height)
        return result
    }
    private func sprite(_ image:CGImage?,center:CGPoint,size:CGSize)->CALayer{
        let layer=CALayer()
        layer.bounds=CGRect(origin:.zero,size:size)
        layer.position=center
        layer.contents=image
        layer.contentsScale=4
        layer.minificationFilter = .trilinear
        scene.addSublayer(layer)
        return layer
    }
    private func color(_ hex:Int)->CGColor {
        NSColor(srgbRed:Double(hex>>16)/255,green:Double((hex>>8)&255)/255,blue:Double(hex&255)/255,alpha:1).cgColor
    }
    private func bar(_ rect:CGRect,_ hex:Int,_ radius:Double)->CALayer {
        let layer=CALayer()
        layer.frame=rect;layer.backgroundColor=color(hex);layer.cornerRadius=radius
        return layer
    }
    private func loop(_ layer:CALayer,_ key:String,_ from:Double,_ to:Double,_ duration:Double,delay:Double=0) {
        let motion=CABasicAnimation(keyPath:key)
        motion.fromValue=from;motion.toValue=to
        motion.duration=duration;motion.repeatCount = .infinity
        motion.beginTime=layer.convertTime(CACurrentMediaTime(),from:nil)-delay
        motion.timingFunction=CAMediaTimingFunction(name:.linear)
        layer.add(motion,forKey:key)
    }
    @objc private func frameTick() {
        guard let timer else{return}
        let left=max(0,timer.end.timeIntervalSinceNow)
        let elapsed=max(0,timer.total-left)
        CATransaction.begin();CATransaction.setDisableActions(true)
        if timer.study {
            func smooth(_ x:Double)->Double {let t=min(1,max(0,x));return t*t*(3-2*t)}
            let p=min(1,elapsed/max(1,timer.total)),wave=elapsed * .pi/3
            let outer=0.70+0.30*smooth((p-0.345)/0.324)
            for (i,ring) in moving.enumerated() {
                let j=Double(i),open=smooth((p-(5-j)*0.069)/0.324)
                let scale=(0.78+0.22*p)*(0.70+0.30*open)/outer
                let angle=(1-open)*0.71+0.092*cos(wave+j*0.37)-0.073
                let pulse=0.038*sin(wave-j*0.47)
                ring.setAffineTransform(CGAffineTransform(rotationAngle:angle).scaledBy(x:scale*(1+pulse),y:scale*(1-pulse)))
            }
        } else {
            moving.first?.setAffineTransform(.init(rotationAngle: -.pi/2-left.truncatingRemainder(dividingBy:60) * .pi/30))
        }
        CATransaction.commit()
        #if ORBIT_INK_QA
        InkSurface.painted?(left,elapsed)
        #endif
        if left<=0 {stopLink()}
    }
}

private extension InkLayerHost {
    static func flowSpeed(_ rate:Double)->Float {
        Float(4/min(10,max(3,12/sqrt(max(0.01,rate)))))
    }
    func network(_ down:Double,_ up:Double) {
        // A group of periodic Bezier waves moves exactly one wavelength per
        // cycle. No path is recomputed as the compositor advances the scene.
        for (index,rate) in [down,up].enumerated() {
            let sign=index==0 ? 1.0 : -1.0
            let ink=index==0 ? 0x60f0d1:0xb398ff
            let group=CALayer()
            group.frame=CGRect(x:0,y:0,width:320,height:168)
            let period=index==0 ? 254.0:286.0, amplitude=rate>0 ? 22.0:0.0
            for n in 0...10 {
                let stroke=CAShapeLayer(),path=CGMutablePath()
                let phase=Double(n)/10
                for k in stride(from:-320.0,through:650,by:2.5) {
                    let a=k * .pi*2/period+phase*1.55+Double(index)*0.3
                    let y=107+sign*amplitude*(sin(a)+0.32*cos(2*a-2.7*phase))+(phase-0.5)*18
                    if k == -320 {path.move(to:CGPoint(x:k,y:y))}
                    else {path.addLine(to:CGPoint(x:k,y:y))}
                }
                stroke.path=path
                stroke.strokeColor=color(ink);stroke.fillColor=nil
                stroke.opacity=n==5 ? 0.98:0.38
                stroke.lineWidth=n==5 ? 1.8:0.63
                stroke.contentsScale=3
                group.addSublayer(stroke)
            }
            scene.addSublayer(group)
            streams.append(group)
            if rate>0 {
                group.speed=Self.flowSpeed(rate)
                loop(group,"transform.translation.x",0,-sign*period,4)
            }
        }
    }
    func rain(_ values:[Double]) {
        let high=max(0.1,values.max() ?? 0)
        for (i,v) in values.enumerated() where v>0 {
            let n=Int((9*v/high).rounded())
            guard n<8 else{continue}
            let x=17+286*(Double(i)+0.5)/Double(values.count)
            let h=67-Double(n)*7.3
            let box=CALayer()
            box.frame=CGRect(x:x-3,y:54,width:6,height:h)
            box.masksToBounds=true
            let drop=bar(CGRect(x:2,y:0,width:2,height:6),0x87ccff,1)
            box.addSublayer(drop);scene.addSublayer(box)
            loop(drop,"transform.translation.y",-6,h,0.82+Double(i%3)*0.17,delay:Double(i)*0.43)
        }
    }
    func power(_ level:Double) {
        let path=CGMutablePath()
        for i in 0..<20 {
            let width=10.7*max(0,min(1,level*20-Double(i)))
            if width>0 {path.addRoundedRect(in:CGRect(x:21+Double(i)*14.08,y:74,width:width,height:74),cornerWidth:3.6,cornerHeight:3.6)}
        }
        let wrapper=CALayer(),mask=CAShapeLayer()
        wrapper.frame=scene.bounds;mask.frame=scene.bounds;mask.path=path
        wrapper.mask=mask
        let glint=CAGradientLayer()
        glint.frame=CGRect(x:0,y:74,width:68,height:74)
        glint.startPoint=CGPoint(x:0,y:0.5);glint.endPoint=CGPoint(x:1,y:0.5)
        glint.colors=[0.0,0.6,0.0].map{CGColor(gray:1,alpha:$0)}
        wrapper.addSublayer(glint);scene.addSublayer(wrapper)
        loop(glint,"transform.translation.x",-68,320,1.9)
    }
    func liquid(_ x:Double,_ value:Double,_ blue:Bool) {
        let circle=bar(CGRect(x:x-52,y:20,width:104,height:104),blue ? 0x11273c:0x112c2d,52)
        circle.masksToBounds=true;scene.addSublayer(circle)
        let y=104*(1-min(1,value))
        for band in 0..<3 {
            let wave=CAShapeLayer(),path=CGMutablePath()
            for j in stride(from:-112.0,through:220,by:2) {
                let z=j*2 * .pi/110+Double(band)*2.7
                let point=CGPoint(x:j,y:y+5*sin(z)+1.8*cos(z*2)+Double(band)*3-3)
                if j == -112 {path.move(to:point)} else {path.addLine(to:point)}
            }
            path.addLine(to:CGPoint(x:220,y:110));path.addLine(to:CGPoint(x:-112,y:110));path.closeSubpath()
            wave.path=path;wave.frame=circle.bounds
            let fill=CAGradientLayer()
            fill.frame=circle.bounds
            fill.colors=(blue ? [0x59b9ff,0x1f70d6,0x103684]:[0x60f0d1,0x14a999,0x006566]).map(color)
            fill.startPoint=CGPoint(x:0.5,y:y/104)
            fill.opacity=band==2 ? 1:0.45
            fill.mask=wave;circle.addSublayer(fill)
            loop(wave,"transform.translation.x",0,band==1 ? -110:110,2.8+0.3*Double(band))
        }
    }
    func bus(_ progress:Double) {
        let image=Self.image("bus",size:CGSize(width:124,height:68)) {g in
            InkArtwork.shuttle(&g,in:CGRect(x:0,y:0,width:124,height:68),time:0,progress:0.5)
        }
        let bus=sprite(image,center:CGPoint(x:66.66+191*progress,y:109.62),size:CGSize(width:115.32,height:63.24))
        let ride=CABasicAnimation(keyPath:"transform.translation.y")
        ride.fromValue = -0.65;ride.toValue=0.65;ride.duration=0.42
        ride.autoreverses=true;ride.repeatCount = .infinity
        ride.timingFunction=CAMediaTimingFunction(name:.easeInEaseOut)
        bus.add(ride,forKey:"ride")
        let road=CALayer()
        for k in 0...9 {road.addSublayer(bar(CGRect(x:40*k,y:150,width:20,height:2),0xb2aa95,1))}
        scene.addSublayer(road)
        loop(road,"transform.translation.x",0,-40,1.25)
    }
}
