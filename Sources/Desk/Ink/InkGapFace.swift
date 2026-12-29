import SwiftUI

struct InkGapFace:View {
    typealias C=InkColor
    let plan:GapPlan
    let minutes:Int
    var interactive=false
    var conflict=false
    var adjust:(Int)->Void = {_ in}
    var start:()->Void = {}
    var configure:()->Void = {}
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var dragging=false

    static func sample(active:Bool)->Self {
        var calendar=Calendar(identifier:.gregorian)
        calendar.timeZone = .current
        let now=calendar.date(from:DateComponents(year:2026,month:12,day:28,hour:14)) ?? .distantPast
        let events=[CampusEvent(title:"",start:now+2400,end:now+4050),
                    CampusEvent(title:"",start:now+5400,end:now+6390)]
        return Self(plan:GapPlan(at:now,events:events),minutes:active ? 36:25)
    }
    private func time(_ date:Date)->String {
        CampusClock.format(date,"HH:mm",zone:.current)
    }
    private var title:String {
        switch plan.source {
        case .free:return orbitText("Serbest odak","Free focus")
        case .loading:return orbitText("Takvim okunuyor","Reading calendar")
        case .unavailable:return orbitText("Ajandayı kontrol et","Check calendar")
        case .agenda:
            guard let slot=plan.slot else{return orbitText("İki saat dolu","No room for 2h")}
            let length=Int(slot.duration/60)
            return orbitText("\(length) dk boş","\(length) min free")
        }
    }
    private var caption:String {
        guard let slot=plan.slot else{return ""}
        if plan.source == .free {return orbitText("Ajanda yok","No agenda")}
        return time(slot.start)+" – "+time(slot.end)
    }
    private var ready:Bool {plan.canStart(minutes) && !conflict}
    private func step(_ delta:Int)->some View {
        let enabled=(GapPlan.shortest...GapPlan.longest).contains(minutes+delta) && minutes+delta <= plan.capacity
        let name = delta<0 ? orbitText("Bir dakika azalt","One minute less"):orbitText("Bir dakika ekle","One minute more")
        return Button {adjust(minutes+delta)} label:{
            Image(systemName:delta<0 ? "minus":"plus").font(.system(size:14,weight:.bold))
                .frame(width:35,height:36).contentShape(Rectangle())
        }.help(name).accessibilityLabel(name).disabled(!enabled).opacity(enabled ? 1:0.34)
    }
    var body:some View {
        ZStack {
            C.black
            HStack(alignment:.center,spacing:4) {
                Text(title).font(.system(size:23,weight:.semibold)).tracking(-0.72)
                    .lineLimit(1).minimumScaleFactor(0.76).layoutPriority(1)
                Spacer(minLength:0)
                Text(caption).font(.system(size:13,weight:.medium)).monospacedDigit()
                    .foregroundStyle(C.gray).lineLimit(1).minimumScaleFactor(0.75)
                Button(action:configure) {
                    Image(systemName:"calendar").font(.system(size:16,weight:.medium)).foregroundStyle(C.mint)
                        .frame(width:31,height:32).contentShape(Rectangle())
                }.help(orbitText("Ajandayı düzenle","Edit agenda")).accessibilityLabel(orbitText("Ajandayı düzenle","Edit agenda"))
            }.frame(width:281).position(x:162,y:32)
            if plan.source == .loading || plan.source == .unavailable {
                Button(action:configure) {
                    Label(orbitText("Takvim ayarları","Calendar settings"),systemImage:"calendar.badge.clock")
                        .font(.system(size:16,weight:.semibold)).foregroundStyle(C.black)
                        .padding(.horizontal,18).frame(height:36).background(C.mint,in:Capsule())
                }.position(x:160,y:104)
            } else {
                ribbon
                if plan.slot != nil {
                    HStack(spacing:0) {
                        HStack(spacing:0) {
                            step(-1)
                            Text(orbitText("\(minutes) dk","\(minutes) min")).font(.system(size:16,weight:.semibold))
                                .monospacedDigit().contentTransition(.numericText(value:Double(minutes)))
                                .frame(width:64).lineLimit(1).minimumScaleFactor(0.84)
                            step(1)
                        }.frame(width:140,height:36).background(C.hex(0x222427),in:Capsule())
                        Spacer(minLength:6)
                        Button(action:start) {
                            HStack(spacing:6) {
                                if ready {Image(systemName:"play.fill").font(.system(size:12))}
                                Text(ready ? orbitText("Başlat","Start") : conflict ? orbitText("Odak etkin","In focus"):
                                        orbitText("Şimdi dolu","Busy now"))
                                    .font(.system(size:16,weight:.semibold))
                            }.lineLimit(1).minimumScaleFactor(0.75).frame(width:119,height:36)
                                .foregroundStyle(ready ? C.black:C.gray)
                                .background(ready ? C.mint:C.hex(0x222427),in:Capsule())
                        }.disabled(!ready)
                    }.frame(width:274).position(x:160,y:131)
                } else {
                    Text(orbitText("5 dakikalık boşluk bulunamadı.","No five-minute slot found."))
                        .font(.system(size:15,weight:.medium)).foregroundStyle(C.gray).position(x:160,y:131)
                }
            }
        }.buttonStyle(InkPress()).foregroundStyle(C.white)
        .frame(width:320,height:168).clipShape(RoundedRectangle(cornerRadius:36,style:.continuous))
        .animation(reduced || dragging ? nil:.snappy(duration:0.22),value:minutes)
    }
    private var ribbon:some View {
        let start=plan.slot.map{plan.fraction($0.start)} ?? 0
        let length=Double(minutes*60)/GapPlan.horizon
        return VStack(spacing:0) {
            GapRibbon(plan:plan,from:start,to:start+length,active:dragging)
                .frame(width:272,height:39)
            ZStack {
                ForEach(0..<5,id:\.self) {step in
                    Text(time(plan.now+Double(step)*1800))
                        .monospacedDigit().foregroundStyle(step==0 ? C.white:C.gray)
                        .font(.system(size:11,weight:.medium))
                        .position(x:max(16,min(260,2+Double(step)*68)),y:7)
                }
            }.frame(width:276,height:14)
        }.contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance:0).onChanged{point in
            guard plan.slot != nil else{return}
            dragging=true
            let fraction=point.location.x/276-start
            adjust(plan.minutes(Int((fraction*GapPlan.horizon/60).rounded())))
        }.onEnded{_ in dragging=false})
        .background {if interactive {Color.clear.widgetInput()}}
        .accessibilityElement()
        .accessibilityLabel(orbitText("Odak süresi","Focus duration"))
        .accessibilityValue(orbitText("\(minutes) dakika","\(minutes) minutes"))
        .accessibilityAdjustableAction {action in adjust(plan.minutes(minutes+(action == .increment ? 1:-1)))}
        .position(x:160,y:76)
    }
}

private struct GapRibbon:View,Animatable {
    typealias C=InkColor
    var plan:GapPlan
    var from:Double
    var to:Double
    var active:Bool
    var animatableData:AnimatablePair<Double,Double> {
        get{.init(from,to)}
        set{from=newValue.first;to=newValue.second}
    }
    var body:some View {
        Canvas {ctx,size in
            let w=size.width, y=size.height/2
            let d=InkDrawing(ctx:ctx,time:0)
            let a=from*w,b=to*w
            // The dotted guide shows spare time. Busy stripes keep their
            // meaning even without colour and remain tied to the real clock.
            for step in 0...60 {
                let x=w*Double(step)/60
                if step%15==0 {d.line(x,5,x,size.height-5,C.hex(0x54585f),1)}
                else {d.dot(x,y,1.25,C.hex(0x50565b))}
            }
            for busy in plan.busy {
                let l=w*plan.fraction(busy.start), r=w*plan.fraction(busy.end)
                guard r>l else{continue}
                let shape=Path(roundedRect:CGRect(x:l,y:y-10,width:max(1,r-l),height:20),cornerRadius:min(7,(r-l)/2))
                d.ctx.fill(shape,with:.color(C.hex(0x422633)))
                var mask=d.ctx
                mask.clip(to:shape)
                for x in stride(from:l-10,through:r+10,by:5) {
                    var path=Path()
                    path.move(to:CGPoint(x:x,y:y+10))
                    path.addLine(to:CGPoint(x:x+9,y:y-10))
                    mask.stroke(path,with:.color(C.hex(0xff8c8b).opacity(0.8)),lineWidth:2.8)
                }
            }
            guard b>a else{return}
            var glow=d.ctx
            glow.addFilter(.blur(radius:5))
            glow.fill(Path(roundedRect:CGRect(x:a,y:y-9,width:b-a,height:18),cornerRadius:8),with:.color(C.mint.opacity(0.32)))
            let tint=Gradient(colors:[C.hex(0x55cce5),C.mint,C.hex(0xc2ffd3)])
            let fill=GraphicsContext.Shading.linearGradient(tint,startPoint:CGPoint(x:a,y:0),endPoint:CGPoint(x:b,y:0))
            for x in stride(from:a+1.5,to:b,by:4.5) {
                let f=(x-a)/(b-a)
                let half=8+7*sin(f * .pi)
                d.fill(.init(x:x-1.6,y:y-half,width:3.2,height:2*half),1.6,fill)
            }
            d.line(b,y-15,b,y+15,C.white,2)
            d.dot(b,y,active ? 6.5:5,C.white)
            d.dot(b,y,2,C.hex(0x178573))
        }
    }
}
