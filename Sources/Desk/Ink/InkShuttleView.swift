import SwiftUI

/// The words of the shuttle card in the sizes in which they are drawn.
enum InkShuttleWords {
    struct Part:Equatable {
        let text:String
        let number:Bool
    }
    /// "1 h 53 min" has two numbers with a small unit each, "Leave soon" has none and stays one piece.
    static func parts(_ remaining:String)->[Part] {
        let list=remaining.split(separator:" ").map {Part(text:String($0),number:$0.allSatisfy(\.isNumber))}
        return list.contains(where:\.number) ? list:[Part(text:remaining,number:false)]
    }
    /// The first sentence says what is wrong, the others say why.
    static func pause(_ message:String)->(title:String,note:String) {
        guard let end=message.range(of:". ") else {return (message,"")}
        let note=message[end.upperBound...]
        return (String(message[..<end.lowerBound]),String(note.hasSuffix(".") ? note.dropLast():note))
    }
}

/// Which bus stands on the road. The time that is left only runs down, so a place further back belongs to the next
/// departure. Another language or the change of the date never send a bus away.
final class InkShuttleTurn {
    private var last:Double?
    private var count=0
    func bus(at place:Double)->Int {
        if let last,place<last {count += 1}
        last=place
        return count
    }
}

extension InkState {
    /// The shuttle card keeps its road when nothing runs.
    var hasRoad:Bool {
        switch self {
        case .shuttle:return true
        case let .empty(design,_,_):return design == .shuttle
        default:return false
        }
    }
    /// How far the time to leave has come, from 0 to 1. Nil without a departure.
    var busPlace:Double? {
        guard case let .shuttle(_,_,progress,_,_)=self else {return nil}
        return progress
    }
}

/// The evening road. The scenery is drawn once and only the bus moves on it. When one has left, the next one comes.
/// Without a departure the road is empty and the light is low.
struct InkShuttleRoad:View {
    let progress:Double?
    /// Somebody can see the card, and motion is wanted.
    let live:Bool
    @State private var there=false
    @State private var turn=InkShuttleTurn()
    @Environment(\.cardIsLive) private var desk
    @Environment(\.accessibilityReduceMotion) private var reduced
    /// From the left edge of the card to the bus.
    nonisolated static func place(_ progress:Double)->CGFloat {9+191*CGFloat(min(1,max(0,progress)))}

    var body:some View {
        let bus=progress.map {turn.bus(at:$0)},waits=desk && !reduced && !there
        ZStack(alignment:.topLeading) {
            InkShuttleScene().equatable().opacity(progress == nil ? 0.35:1)
            if let progress {
                InkShuttleBus().equatable().offset(x:waits ? -140:Self.place(progress)-4,y:74)
                    .animation(CardLook.travel(reduced:!live),value:progress).id(bus)
                    .transition(.asymmetric(insertion:.offset(x:-340),removal:.offset(x:340)))
            }
        }
        .frame(width:WidgetSize.width,height:WidgetSize.wide.height,alignment:.topLeading)
        .animation(live ? .timingCurve(0.77,0,0.175,1,duration:0.7):nil,value:bus)
        .onChange(of:live,initial:true) {_,live in
            // The first one drives in once, when somebody looks.
            guard live,!there else {return}
            withAnimation(.timingCurve(0.23,1,0.32,1,duration:0.6)) {there=true}
        }
    }
}

private struct InkShuttleScene:View,Equatable {
    var body:some View {
        Canvas {ctx,_ in
            let d=InkDrawing(ctx:ctx,time:0)
            d.shuttle(progress:0,vehicle:false)
            for x in stride(from:-16.4,to:322,by:40) {d.line(x,151,x+20,151,InkColor.hex(0xb2aa95),2)}
        }.frame(width:WidgetSize.width,height:WidgetSize.wide.height)
    }
}

private struct InkShuttleBus:View,Equatable {
    var body:some View {
        Canvas {ctx,_ in
            var bus=ctx
            InkArtwork.shuttle(&bus,in:CGRect(x:4,y:4,width:115.32,height:63.24),time:0,progress:1)
        }.frame(width:124,height:72)
    }
}

/// The route with the time to leave, how long it still takes, and the departure. All of it stays left of the sun.
struct InkShuttleFace:View {
    let route:String
    let remaining:String
    let note:String
    let action:(InkAction)->Void
    @State private var over=false
    @Environment(\.inkLiveTransitions) private var live
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body:some View {
        Arriving(ready:live) {run in
            ZStack(alignment:.topLeading) {
                words(there:run>0).offset(x:20,y:17)
                change.offset(x:269,y:4)
            }.frame(width:WidgetSize.width,height:WidgetSize.wide.height,alignment:.topLeading)
        }
    }
    private func words(there:Bool)->some View {
        VStack(alignment:.leading,spacing:1) {
            Text(verbatim:route).cardText(.title).frame(width:236,height:18,alignment:.leading).workWave(there,1,of:3)
            HStack(alignment:.lastTextBaseline,spacing:10) {
                time.workWave(there,0,of:3)
                Text(verbatim:note).font(CardLook.Role.label.font).monospacedDigit().foregroundStyle(InkColor.hex(CardLook.quiet))
                    .lineLimit(2).minimumScaleFactor(0.85).workWave(there,2,of:3)
            }.frame(width:208,height:44,alignment:.leading)
        }.accessibilityElement(children:.ignore).accessibilityLabel([route,remaining,note].joined(separator:", "))
    }
    private var time:some View {
        let parts=InkShuttleWords.parts(remaining),counts=parts.contains(where:\.number)
        let role:CardLook.Role=counts && parts.count<3 ? .hero:.figure
        return HStack(alignment:.firstTextBaseline,spacing:3) {
            ForEach(Array(parts.enumerated()),id:\.offset) {_,part in
                if part.number {
                    RollingDigits(text:part.text,height:role == .hero ? 44:28,still:!live).cardText(role,minimum:1)
                } else if counts {
                    Text(verbatim:part.text).font(.system(size:role == .hero ? 17:14,weight:.medium)).foregroundStyle(InkColor.hex(CardLook.quiet))
                } else {
                    Text(verbatim:part.text).cardText(.figure,InkColor.hex(due ? CardLook.accent:CardLook.caution))
                }
            }
        }.fixedSize(horizontal:counts,vertical:false)
    }
    /// "Leave now" is the moment itself. Later the buffer is used up.
    private var due:Bool {remaining == CampusPlan.Window(state:.go).headline}

    private var change:some View {
        let title=orbitText("Hat seç","Choose route"),plate=RoundedRectangle(cornerRadius:12,style:.continuous)
        return Button {action(.route)} label:{
            Image(systemName:"arrow.left.arrow.right").font(.system(size:15,weight:.medium))
                .foregroundStyle(InkColor.hex(over ? CardLook.text:CardLook.quiet)).frame(width:36,height:36)
                .background(InkColor.hex(CardLook.active).opacity(over ? 1:0),in:plate)
                .frame(width:44,height:44).contentShape(Rectangle())
                .animation(CardLook.motion(.press,reduced:reduced),value:over)
        }.buttonStyle(CardPress()).onHover {over=$0}.accessibilityLabel(title).help(title)
    }
}

/// The road without a bus: what is wrong, why, and the way on.
struct InkShuttlePause:View {
    let message:String
    let option:String?
    let action:(InkAction)->Void
    @Environment(\.inkLiveTransitions) private var live

    var body:some View {
        let words=InkShuttleWords.pause(message)
        Arriving(ready:live) {run in
            VStack(alignment:.leading,spacing:0) {
                Text(InkDesign.shuttle.name).cardText(.label).frame(height:18)
                Text(verbatim:words.title).cardText(.figure,minimum:0.75).frame(height:34).workWave(run>0,0,of:3)
                if !words.note.isEmpty {Text(verbatim:words.note).cardText(.label).workWave(run>0,1,of:3)}
                Spacer(minLength:0)
                if let option {
                    Button(option) {action(.configure)}.buttonStyle(PlateButton(main:true,height:36)).workWave(run>0,2,of:3)
                }
            }.cardInset().frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading)
        }
    }
}
