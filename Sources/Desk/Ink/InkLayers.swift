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

@MainActor final class InkLayerHost:LayerStage {
    private let scene=CALayer()
    /// The run that the hand or the flower shows. `lead` is the distance of the two clocks.
    private var timer:(end:Date,lead:Double,progress:Double,frames:Double)?
    private var signature=""
    private var moving=[CALayer]()
    private var arm:CALayer?
    private var record:CALayer?
    private static let cache:NSCache<NSString,CGImage> = {
        let cache=NSCache<NSString,CGImage>()
        cache.totalCostLimit=32*1024*1024
        return cache
    }()
    override var isOpaque:Bool {false}
    override init(frame:NSRect) {
        super.init(frame:frame)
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
    /// The next second of the counter starts its motion in the new pace. What goes round without a
    /// counter, like the record, keeps its place and takes the new frames at once.
    override func changePace() {
        guard timer==nil else {timer=nil;return}
        func repace(_ layer:CALayer) {
            for key in layer.animationKeys() ?? [] {
                guard let motion=layer.animation(forKey:key)?.copy() as? CAAnimation else{continue}
                motion.preferredFrameRateRange=Self.range
                layer.add(motion,forKey:key)
            }
            layer.sublayers?.forEach(repace)
        }
        repace(scene)
    }
    private static var range:CAFrameRateRange {
        let pace=Float(1/Cadence.interval(Cadence.scene))
        return CAFrameRateRange(minimum:min(15,pace),maximum:pace,preferred:pace)
    }
    func clear(){
        timer=nil
        signature=""
        moving.removeAll()
        arm=nil
        record=nil
        scene.sublayers=nil
    }
    // Source data changes may update the deadline. Never restart a running
    // ornament or rebuild its shape because a text label changed.
    func configure(_ state:InkState,_ date:Date) {
        let key:String
        switch state {
        case .timer(_,_,_,_,let study,_,_):key=study ? "flower":"dial"
        case .battery(let level,_,_):key="power\(Int(level*200))"
        case .rain(_,let values,_,_):key="rain\(values)"
        case .music:key="record"
        default:clear();return
        }
        if key==signature {
            switch state {
            case .timer(let left,let total,_,_,let study,_,_):
                CATransaction.begin();CATransaction.setDisableActions(true)
                run(until:date+left,total,study)
                CATransaction.commit()
            case .music(_,_,let playing,let position,_):
                CATransaction.begin();CATransaction.setDisableActions(true)
                if let record {InkRecordTransport.setPlaying(playing,on:record)}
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
            if study {
                for ring in 0...7 {
                    let image=Self.image("flower-\(ring)",size:CGSize(width:160,height:160)) { g in
                        InkArtwork.bloom(&g,in:CGRect(x:7,y:5,width:146,height:150),time:0,progress:1,ring:ring)
                    }
                    moving.append(sprite(image,center:InkDrawing.dial,size:CGSize(width:160*InkDrawing.bloom,height:160*InkDrawing.bloom)))
                }
            } else {
                let hand=CALayer()
                hand.position=InkDrawing.dial
                // A line with round ends, as long as the painted one.
                hand.addSublayer(bar(CGRect(x:-11.2,y:-1.2,width:58.4,height:2.4),CardLook.text,1.2))
                hand.addSublayer(bar(CGRect(x:-5,y:-5,width:10,height:10),CardLook.text,5))
                hand.addSublayer(bar(CGRect(x:-2,y:-2,width:4,height:4),CardLook.ground,2))
                scene.addSublayer(hand)
                moving=[hand]
            }
            run(until:date+left,total,study)
        case let .music(_,_,playing,position,_):
            let image=Self.image("vinyl",size:CGSize(width:130,height:130)) { g in
                InkArtwork.vinyl(&g,in:CGRect(x:1,y:-4,width:136,height:136),time:0,progress:0,playing:true,arm:false)
            }
            let place=InkDrawing.platter.origin
            let disc=sprite(image,center:CGPoint(x:place.x+64,y:place.y+69),size:CGSize(width:130,height:130))
            record=disc
            loop(disc,"transform.rotation",0,2 * .pi,3.6)
            InkRecordTransport.setPlaying(playing,on:disc)
            let arm=Self.image("tonearm",size:CGSize(width:50,height:100)){g in
                g.translateBy(x:-99,y:0)
                InkArtwork.tonearm(g,angle:0)
            }
            let stylus=sprite(arm,center:CGPoint(x:place.x+124,y:place.y+50),size:CGSize(width:50,height:100))
            self.arm=stylus
            stylus.anchorPoint=CGPoint(x:0.5,y:0.15)
            stylus.position=CGPoint(x:place.x+124,y:place.y+15)
            stylus.setAffineTransform(.init(rotationAngle:-0.08+(position ?? 0)*0.336))
        case .rain(_,let values,_,_):rain(values)
        case .battery(let level,_,_):power(level)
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
        motion.preferredFrameRateRange=Self.range
        // Without this, macOS takes the motion away whenever the card stands in no window for a moment.
        motion.isRemovedOnCompletion=false
        layer.add(motion,forKey:key)
    }
    /// Called with every second of the counter. The hand goes round once in a minute and the
    /// petals breathe in six seconds, both by themselves. They start again only when the
    /// deadline moved, the Mac slept or the flower opened a little further.
    private func run(until end:Date,_ total:Double,_ study:Bool) {
        let moment=EndlessMotion.moment
        let left=max(0,end.timeIntervalSinceReferenceDate-moment.date),elapsed=max(0,total-left)
        let lead=moment.media-moment.date,progress=min(1,elapsed/max(1,total))
        let size=bounds.width>0 ? Double(bounds.width/320*zoom):1,frames=Cadence.pace((study ? Self.sway:Self.sweep)*size)
        if let timer,abs(timer.end.timeIntervalSince(end))<0.05,abs(timer.lead-lead)<0.05,timer.frames==frames,
           !study || abs(timer.progress-progress)<0.002 {return}
        timer=(end,lead,progress,frames)
        if study {
            for (i,ring) in moving.enumerated() {
                EndlessMotion.play(ring,"transform",every:Self.breath,began:moment.media-elapsed,frames:frames,steps:24) {
                    NSValue(caTransform3D:CATransform3DMakeAffineTransform(Self.petal(i,progress:progress,wave:$0*2 * .pi)))
                }
            }
        } else if let hand=moving.first {
            // It counts down and points up whenever whole minutes are left.
            EndlessMotion.play(hand,"transform.rotation.z",every:60,began:moment.media+left.truncatingRemainder(dividingBy:60)-60,
                               frames:frames,steps:1) { ($0*2-0.5) * .pi }
        }
    }
    static let breath=6.0
    /// Points in a second, at most, for the end of the hand and for the edge of the open flower.
    static let sweep=2 * Double.pi*47/60,sway=7.4
    /// Place of one ring of petals. The flower opens with the progress of the session.
    static func petal(_ ring:Int,progress p:Double,wave:Double)->CGAffineTransform {
        func smooth(_ x:Double)->Double {let t=min(1,max(0,x));return t*t*(3-2*t)}
        let outer=0.70+0.30*smooth((p-0.345)/0.324),j=Double(ring),open=smooth((p-(5-j)*0.069)/0.324)
        let scale=(0.78+0.22*p)*(0.70+0.30*open)/outer
        let angle=(1-open)*0.71+0.092*cos(wave+j*0.37)-0.073
        let pulse=0.038*sin(wave-j*0.47)
        return CGAffineTransform(rotationAngle:angle).scaledBy(x:scale*(1+pulse),y:scale*(1-pulse))
    }
}

private extension InkLayerHost {
    func rain(_ values:[Double?]) {
        for (i,value) in values.enumerated() {
            let n=RainScale.blocks(value)
            guard (1..<8).contains(n) else{continue}
            let x=RainScale.center(i,of:values.count)
            let h=54-Double(n)*6.6
            let box=CALayer()
            box.frame=CGRect(x:x-3,y:58,width:6,height:h)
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
}
