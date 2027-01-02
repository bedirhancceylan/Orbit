import AppKit
import SwiftUI

extension ForecastSession {
    /// What the rain card shows for a place: the coming hours, or why there are none and what helps.
    func rain(at place:ForecastPlace?,picked:Int,now:Date = .now)->InkState {
        guard let place else {return .empty(.rain,"",action:orbitText("Şehir seç","Choose city"))}
        let failed = !error.isEmpty
        // Hours that lie behind are not shown, also while they are asked for again. Without a failure a clock that was
        // set back does not make them old.
        let ahead=RainWindow.usable(failed ? updated:updated.map {min($0,now)},at:now)
        guard location==place.coordinates,ahead,case .weather(let reading)?=value,!reading.hourlyRain.isEmpty else {
            if failed {return .empty(.rain,error,action:orbitText("Tekrar dene","Retry"))}
            return .empty(.rain,loading ? orbitText("Yükleniyor…","Loading…"):orbitText("Yağış verisi yok","No rain data"),action:loading ? nil:orbitText("Yenile","Refresh"))
        }
        let rows=reading.hourlyRain
        // The line of a failed refresh takes the place of the calm hour.
        let calm = !failed && RainCalm.fresh(updated,at:now) ? reading.calmHour:nil
        return .rain(rows.map(\.hour),rows.map(\.mm),selected:min(picked,rows.count-1),calm:calm)
    }
}

/// The rain of the coming hours: the amount of one hour, one sentence, and a column for every hour on a scale that never changes.
/// The plate of the chosen hour and the falling drops lie below it.
struct RainFace:View {
    let hours:[String]
    let values:[Double?]
    let selected:Int
    let calm:Int?
    /// Nil in the catalog, which names no time and no source.
    let tile:Tile?
    let action:(InkAction)->Void
    @FocusState private var focused:Bool
    /// Somebody can see the card, and motion is wanted.
    @Environment(\.inkLiveTransitions) private var live

    private var time:String {ForecastLabels.clock(hours[selected])}
    var summary:String {RainWindow.summary(hours:hours,amounts:values,stale:age.caution(.now))}
    private var line:(text:String,spoken:String)? {
        calm.flatMap {values.indices.contains($0) ? RainCalm.line(hours[$0],values[$0]):nil}
    }
    private var age:WorkAge {tile?.forecasts.age(.weather) ?? WorkAge(example:true)}

    var body:some View {
        Arriving(ready:live) {run in
            ZStack(alignment:.topLeading) {
                words(settled:run>0)
                chart
                RainColumns(run:run,heights:HourHeights(list:values.map {Double(RainScale.blocks($0))}))
                    .animation(CardLook.travel(reduced:!live),value:values).accessibilityHidden(true).allowsHitTesting(false)
                control
                ForecastInfo(tile:tile).foregroundStyle(InkColor.hex(CardLook.quiet)).position(x:292,y:28)
                ForecastFoot(age:age,sources:tile == nil ? []:PlaceSource.links(.weather)).frame(width:280,height:16).position(x:160,y:144)
            }
        }.frame(width:WidgetSize.width,height:WidgetSize.wide.height).buttonStyle(CardPress())
    }

    private func words(settled:Bool)->some View {
        VStack(alignment:.leading,spacing:2) {
            HStack(alignment:.firstTextBaseline,spacing:4) {
                if let amount=values[selected] {
                    let figure=RainWindow.figure(amount)
                    RollingDigits(text:settled ? figure:String(figure.map {$0.isNumber ? "0":$0}),height:28,
                                  still:!live || NSApp?.currentEvent?.type == .keyDown).cardText(.figure,minimum:1)
                    Text(verbatim:"mm").font(.system(size:14,weight:.medium)).foregroundStyle(InkColor.hex(CardLook.quiet))
                } else {
                    Text(verbatim:"–").cardText(.figure,InkColor.hex(CardLook.faint))
                }
                Text(verbatim:time).cardText(.label).padding(.leading,6)
            }.fixedSize().frame(height:28).padding(.leading,-1).accessibilityElement(children:.ignore)
                .accessibilityLabel(time).accessibilityValue(RainWindow.amount(values[selected]))
            if let calm,let line {
                Button {action(.hour(calm))} label:{
                    Text(verbatim:line.text).cardText(.label,InkColor.hex(CardLook.text),minimum:0.9)
                        .padding(.vertical,4).contentShape(Rectangle()).padding(.vertical,-4)
                }.frame(height:16).help(orbitText("Bu saati seç","Select this hour")).accessibilityLabel(line.spoken).widgetInput()
            } else {
                Text(verbatim:summary).cardText(.label,minimum:0.9).frame(height:16)
            }
        }.frame(maxWidth:252,alignment:.leading).padding(.leading,CardLook.inset).padding(.top,16)
    }

    /// The lines between the parts of the scale with their names, the hours, and a frame around the calmest one.
    private var chart:some View {
        let strength=RainScale.strength(values[selected]),faint=InkColor.hex(CardLook.faint),text=InkColor.hex(CardLook.text)
        return ZStack(alignment:.topLeading) {
            ForEach([RainScale.border(.light),RainScale.border(.moderate),RainScale.base],id:\.self) {y in
                Rectangle().fill(.white.opacity(y == RainScale.base ? 0.14:0.08)).frame(width:RainScale.width,height:1)
                    .position(x:RainScale.left+RainScale.width/2,y:y)
            }
            if let calm,line != nil {
                let place=RainScale.place(calm,of:values.count)
                // It has the shape of the plate, since it is one to take.
                RoundedRectangle(cornerRadius:7,style:.continuous).strokeBorder(InkColor.hex(CardLook.quiet).opacity(0.6),lineWidth:1)
                    .frame(width:place.width,height:place.height).position(x:place.midX,y:place.midY)
            }
            ForEach(RainScale.Strength.allCases,id:\.self) {part in
                Text(verbatim:part.name).cardText(.note,part == strength ? text:faint).frame(width:50,alignment:.trailing)
                    .position(x:RainScale.names+25,y:RainScale.middle(part))
            }
            ForEach(values.indices,id:\.self) {hour in
                let x=RainScale.center(hour,of:values.count)
                if values[hour] == nil {Text(verbatim:"–").cardText(.note).position(x:x,y:RainScale.base-7)}
                if hour%2 == 0 {
                    Text(verbatim:RainWindow.tick(hours[hour])).cardText(.note,hour == selected ? text:faint).fixedSize().position(x:x,y:RainScale.base+10)
                }
            }
        }.accessibilityHidden(true).allowsHitTesting(false)
    }

    private var control:some View {
        let step=RainScale.step(values.count)
        return Color.clear.frame(width:RainScale.width,height:66).contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance:0).onChanged {pick(Int($0.location.x/step))})
            .focusable().focused($focused).onKeyPress(keys:[.leftArrow,.rightArrow,.home,.end]) {press in
                pick(press.key == .home ? 0:press.key == .end ? values.count-1:selected+(press.key == .leftArrow ? -1:1))
                return .handled
            }.accessibilityElement().accessibilityLabel(orbitText("Saatlik yağış","Hourly precipitation"))
            .accessibilityValue([time,RainWindow.amount(values[selected]),RainScale.strength(values[selected])?.name].compactMap {$0}.joined(separator:" · "))
            .accessibilityHint(line?.spoken ?? summary)
            .accessibilityAdjustableAction {way in pick(selected+(way == .increment ? 1:-1))}
            .widgetInput().takesKeys($focused).position(x:RainScale.left+RainScale.width/2,y:97)
    }
    private func pick(_ hour:Int) {action(.hour(min(values.count-1,max(0,hour))))}
}

/// All columns in one drawing. They rise as a wave when the card arrives, and go on to their new heights with another forecast.
private struct RainColumns:View,Animatable {
    /// Where the arrival of the card stands.
    var run:Double
    /// Blocks of the scale for each hour.
    var heights:HourHeights
    var animatableData:AnimatablePair<Double,HourHeights> {
        get {AnimatablePair(run,heights)}
        set {run=newValue.first;heights=newValue.second}
    }
    var body:some View {
        Canvas {context,_ in
            let count=heights.list.count
            for hour in 0..<count {
                let tall=heights.list[hour]*CardArrival.share(run,hour,of:count)
                for index in 0..<RainScale.most {
                    let part=min(1,max(0,tall-Double(index)))
                    guard part>0 else {break}
                    let block=RainScale.block(index,column:hour,of:count),high=block.height*CGFloat(part)
                    let box=CGRect(x:block.minX,y:block.maxY-high,width:block.width,height:high)
                    context.fill(Path(roundedRect:box,cornerRadius:1),with:.color(InkColor.hex(SkyScene.rain)))
                }
            }
        }
    }
}
