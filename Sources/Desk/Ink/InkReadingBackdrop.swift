import SwiftUI
import QuartzCore

extension EnvironmentValues {
    @Entry var inkLiveTransitions = false
    /// An order is on its way, so its buttons have nothing to do.
    @Entry var inkResting = false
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
        case let .rain(_,values,selected,_) where values.indices.contains(selected):
            let place=RainScale.place(selected,of:values.count)
            RoundedRectangle(cornerRadius:7,style:.continuous)
                .fill(InkColor.hex(CardLook.active))
                .frame(width:place.width,height:place.height).position(x:place.midX,y:place.midY)
                // It slides to a clicked hour. A key moves it at once.
                .animation(live && NSApp?.currentEvent?.type != .keyDown ? CardLook.motion(.change,reduced:false):nil,value:selected)
        case let .shuttle(route,_,progress,scheduled,_):
            Vehicle(progress:progress,time:time)
                .animation(live && scheduled ? .easeInOut(duration:0.2):nil,value:progress)
                .id(route)
        case let .limits(quotas):
            let rings = quotas.prefix(2).enumerated().map { QuotaRing($0.element, index: $0.offset) }
            QuotaWater(rings: rings, y: QuotaFace.middle, time: time, live: live, zoom: QuotaFace.side / 112).equatable()
        default:EmptyView()
        }
    }
    var body:some View {
        content.allowsHitTesting(false).accessibilityHidden(true)
    }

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
