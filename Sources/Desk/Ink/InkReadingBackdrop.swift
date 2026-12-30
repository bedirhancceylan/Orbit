import SwiftUI
import QuartzCore

extension EnvironmentValues {
    @Entry var inkLiveTransitions = false
}

/// Freeze the existing animation rather than building a second, unrotated
/// illustration when the player pauses. The stylus has a separate transform.
enum InkRecordTransport {
    static func setPlaying(_ playing:Bool,on disc:CALayer,now:CFTimeInterval = CACurrentMediaTime()) {
        guard (disc.speed != 0) != playing else{return}
        if playing {
            let position=disc.timeOffset
            disc.speed=1
            disc.timeOffset=0
            disc.beginTime=0
            disc.beginTime=disc.convertTime(now,from:nil)-position
        } else {
            let position=disc.convertTime(now,from:nil)
            disc.speed=0
            disc.timeOffset=position
        }
    }
}

/// Values are sampled by the existing data sources. Labels and hit targets
/// use the latest reading immediately. Only its graphical mark interpolates.
struct InkReadingBackdrop:View {
    let state:InkState
    let time:Double
    let live:Bool

    @ViewBuilder private var content:some View {
        switch state {
        case let .rain(_,values,selected) where live && values.indices.contains(selected):
            let step=286.0/Double(values.count)
            RoundedRectangle(cornerRadius:7,style:.continuous)
                .fill(InkColor.hex(0x12283f))
                .frame(width:max(1,step-2),height:68)
                .position(x:17+step*(Double(selected)+0.5),y:92)
                .animation(.easeOut(duration:0.16),value:selected)
        case let .shuttle(route,_,progress,scheduled):
            Vehicle(progress:progress,time:time)
                .animation(live && scheduled ? .easeInOut(duration:0.2):nil,value:progress)
                .id(route)
        case let .limits(quotas):
            ForEach(Array(quotas.prefix(2).enumerated()),id:\.offset) { index,quota in
                let amount=quota.readableFraction
                QuotaWater(level:amount ?? 0,time:time,x:quotas.count==1 ? 160:85+150*Double(index),right:index==1,live:live && amount != nil)
                    .animation(live && amount != nil ? .easeOut(duration:0.2):nil,value:amount)
                    // A first reading after a gap is not a rise from zero.
                    .id(Identity(window:quota.window ?? index,known:amount != nil))
            }
        default:EmptyView()
        }
    }
    var body:some View {
        content.allowsHitTesting(false).accessibilityHidden(true)
    }

    private struct Identity:Hashable {let window:Int;let known:Bool}
    private struct Vehicle:View,Animatable {
        var progress:Double
        let time:Double
        var animatableData:Double {get{progress} set{progress=newValue}}
        var body:some View {
            Canvas {ctx,_ in InkDrawing(ctx:ctx,time:time).shuttle(progress:progress)}
        }
    }
}

extension InkQuota {
    var readableFraction:Double? {
        guard !refreshing,let remaining,remaining.isFinite,(0...100).contains(remaining) else{return nil}
        return remaining/100
    }
}

// Keep the display clock local to the fluid. Text, menu actions and account
// sampling never run per frame. The measured height has its own interpolation.
struct QuotaWater:View,Animatable {
    var level:Double
    let time:Double
    let x:Double
    let right:Bool
    let live:Bool
    var animatableData:Double {get{level} set{level=newValue}}
    static func flows(_ level:Double,live:Bool)->Bool {live && level>0 && level<1}
    var body:some View {
        let flows=Self.flows(level,live:live)
        TimelineView(.animation(minimumInterval:1.0/60,paused:!flows)) { tick in
            let phase=flows ? tick.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy:45.6):time
            Canvas {ctx,_ in InkDrawing(ctx:ctx,time:phase).quota(x:x,level:level,right:right)}
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}
