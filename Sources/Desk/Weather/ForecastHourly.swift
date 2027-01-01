import AppKit
import SwiftUI

/// What the chart of the hourly card shows. The choice stays with the card.
enum ForecastPage:String,CaseIterable {
    case hours,week,sun
    static let key="forecastPage"
    var name:String {
        switch self {
        case .hours:return orbitText("Saatler","Hours")
        case .week:return orbitText("7 gün","7 days")
        case .sun:return orbitText("Güneş","Sun")
        }
    }
}

extension Tile {
    var forecastPage:ForecastPage {
        get {options[ForecastPage.key].flatMap(ForecastPage.init(rawValue:)) ?? .hours}
        set {options[ForecastPage.key]=newValue == .hours ? nil:newValue.rawValue}
    }
}

/// The place above, the age of the data below. What stands between them belongs to the card.
struct ForecastFrame<Content:View>:View {
    static var room:CGFloat {WidgetSize.square.content.height-WidgetSize.buttonHeight-20}
    let place:String
    let age:WorkAge
    var credit:(title:String,url:URL)?
    var busy=false
    var open:()->Void={}
    var refresh:()->Void={}
    @ViewBuilder let content:()->Content
    var body:some View {
        VStack(spacing:0) {
            WorkHeader(place,role:.label,symbol:"location.fill",tint:WorkInk.ice,
                       hint:place+" · "+orbitText("Konum ve kaynak","Location and source"),open:open) {
                WorkButton(orbitText("Yenile","Refresh"),symbol:"arrow.clockwise",iconOnly:true,size:.regular,busy:busy,action:refresh)
            }
            content().frame(width:WidgetSize.square.content.width,height:Self.room,alignment:.top)
            WorkFooter(age:age,credit:credit)
        }.frame(width:WidgetSize.square.content.width,height:WidgetSize.square.content.height)
            .padding(WidgetSize.inset)
    }
}

/// The hourly weather card from edge to edge. The letters and shapes at its edge stand 20 points from it, so the lines of
/// text begin a little earlier.
struct ForecastSheet<Content:View>:View {
    let place:String
    let age:WorkAge
    /// Who made the forecast and what may be done with it. An example names nobody.
    var sources:[PlaceSource.Page]=[]
    var busy=false
    var open:()->Void={}
    var refresh:()->Void={}
    @ViewBuilder let content:()->Content
    var body:some View {
        VStack(spacing:0) {
            ForecastHead(place:place,busy:busy,open:open,refresh:refresh).frame(height:16)
            content().frame(width:ForecastTrack.width,height:242,alignment:.top).padding(.top,5)
            ForecastFoot(age:age,sources:sources).frame(height:16).padding(.top,7)
        }.padding(.top,17).frame(width:ForecastTrack.width)
            .frame(width:WidgetSize.width,height:WidgetSize.square.height,alignment:.top)
    }
}

/// The place, which opens its settings, and the arrow that reads again.
private struct ForecastHead:View {
    let place:String
    let busy:Bool
    let open:()->Void
    let refresh:()->Void
    @State private var turns=0.0
    @State private var over=false
    @Environment(\.accessibilityReduceMotion) private var reduced
    var body:some View {
        let hint=place+" · "+orbitText("Konum ve kaynak","Location and source")
        HStack(spacing:12) {
            Button(action:open) {
                HStack(spacing:4) {
                    Text(verbatim:place).cardText(.label,InkColor.hex(over ? CardLook.text:CardLook.quiet),minimum:0.9).truncationMode(.tail)
                    Image(systemName:"chevron.down").font(.system(size:9,weight:.semibold)).foregroundStyle(InkColor.hex(CardLook.quiet)).opacity(over ? 1:0)
                }.frame(height:28).contentShape(Rectangle())
            }.buttonStyle(CardPress()).onHover {over=$0}.help(hint).accessibilityLabel(hint)
                .animation(CardLook.motion(.press,reduced:reduced),value:over)
                .frame(maxWidth:.infinity,alignment:.leading)
            Button {
                guard !busy else {return}
                // Once around for one press. A refresh that comes by itself moves nothing.
                withTransaction(PagePassage.change(still:reduced,after:NSApp?.currentEvent?.type)) {turns+=1}
                refresh()
            } label:{
                Image(systemName:"arrow.clockwise").font(.system(size:13,weight:.medium)).foregroundStyle(InkColor.hex(CardLook.quiet))
                    // While it reads the arrow is fainter. Its turn keeps its own pace.
                    .opacity(busy ? 0.45:1).animation(CardLook.motion(.change,reduced:reduced),value:busy)
                    .rotationEffect(.degrees(360*turns)).frame(width:28,height:28).contentShape(Rectangle())
            }.buttonStyle(CardPress()).keyboardRest(busy,dim:1)
                .help(orbitText("Yenile","Refresh")).accessibilityLabel(orbitText("Yenile","Refresh"))
                .accessibilityValue(busy ? orbitText("Yenileniyor","Refreshing"):"")
                // The arrow ends at the edge of the text and begins at its height.
                .padding(.trailing,-7).offset(y:2)
        }
    }
}

/// When the values came and whose they are. Old ones say so in amber.
struct ForecastFoot:View {
    let age:WorkAge
    let sources:[PlaceSource.Page]
    var body:some View {
        TimelineView(.everyMinute) {line in
            let old=age.caution(line.date),words=age.text(line.date,short:true)
            let plain=age.example ? nil:age.date.map {WorkWhen.short($0,now:line.date)}
            HStack(spacing:5) {
                if old {
                    Image(systemName:"exclamationmark.triangle.fill").font(.system(size:11)).foregroundStyle(InkColor.hex(CardLook.caution)).accessibilityHidden(true)
                }
                Text(verbatim:old ? words:plain ?? words).cardText(.note,old ? InkColor.hex(CardLook.caution):nil,minimum:0.9).layoutPriority(1)
                    .accessibilityLabel(words)
                Spacer(minLength:6)
                HStack(spacing:0) {
                    ForEach(sources.indices,id:\.self) {index in
                        if index>0 {Text(verbatim:" · ").cardText(.note).accessibilityHidden(true)}
                        ForecastLink(page:sources[index])
                    }
                }.fixedSize()
            }.help(age.help(line.date))
        }
    }
}

private struct ForecastLink:View {
    let page:PlaceSource.Page
    @State private var over=false
    var body:some View {
        Link(destination:page.url) {
            Text(verbatim:page.name).cardText(.note,over ? InkColor.hex(CardLook.text):nil).underline(over)
                .padding(.vertical,4).contentShape(Rectangle()).padding(.vertical,-4)
        }.buttonStyle(.plain).widgetInput().onHover {over=$0}
    }
}

/// Now, one sentence about the rain, and one chart. The switch right above the chart says
/// what it shows: the next hours, the next days or the way of the sun.
struct ForecastWeather:View {
    let model:WeatherReading
    /// An example shows everything and answers nothing.
    let live:Bool
    var stale=false
    /// Somebody can see the card. Otherwise its picture rests, and its first values wait to arrive.
    var seen=true
    /// The person stopped the motion of this card. Values still change as usual.
    var paused=false
    @Binding var page:ForecastPage
    @State var selection=0
    @State private var way=PageWay()
    @Environment(\.accessibilityReduceMotion) private var reduced
    private var still:Bool {reduced || !live}
    private var index:Int {model.hours.indices.contains(selection) ? selection:0}
    private var active:ForecastHour {model.hours[index]}
    private var perceived:String? {
        if live {return active.feels.map {orbitText("Hissedilen ","Feels like ")+Self.degrees($0)}}
        return orbitText("Hissedilen ","Feels like ")+Self.degrees(model.feels)
    }
    /// The first rain ahead. A picked hour speaks of its own rain instead.
    private var rain:String {
        if index>0 {return RainWindow.hour(model.rain(at:index))}
        let window=model.hourlyRain.prefix(model.hours.count)
        return RainWindow.summary(hours:window.map(\.hour),amounts:window.map(\.mm),stale:stale)
    }
    /// With the minus of a number and not with a hyphen.
    static func signed(_ value:Int)->String {value<0 ? "−"+String(-value):String(value)}
    static func degrees(_ value:Int)->String {signed(value)+"°"}

    private func turn(to next:Int) {
        let pages=ForecastPage.allCases,before=pages.firstIndex(of:page) ?? 0
        guard pages.indices.contains(next),next != before else {return}
        way.side=next<before ? -1:1
        page=pages[next]
    }

    var body:some View {
        Arriving(ready:seen) {run in parts(settled:run>0)}
            .allowsHitTesting(live)
            .onChange(of:model.hours.map {($0.cityTime?.day ?? "")+$0.name}) {_,_ in selection=0}
            .onChange(of:page) {_,_ in selection=0}
    }
    /// Until the card has arrived the digits stand at zero and the line has not left the mark of now.
    private func parts(settled:Bool)->some View {
        VStack(alignment:.leading,spacing:0) {
            now(settled).frame(height:56)
            Text(rain).cardText(.label).contentTransition(still ? .identity:.number).animation(CardLook.motion(.change,reduced:still),value:rain)
                .frame(height:16).padding(.top,12)
            CardSwitch(names:ForecastPage.allCases.map(\.name),
                       chosen:Binding(get:{ForecastPage.allCases.firstIndex(of:page) ?? 0},set:{turn(to:$0)}),height:28)
                .padding(.top,12)
            ZStack {
                switch page {
                case .hours:ForecastTrack(model:model,stale:stale,live:live,settled:settled,selection:$selection).transition(PagePassage(way:way))
                case .week:ForecastWeek(days:model.days).transition(PagePassage(way:way))
                case .sun:ForecastSun(model:model).transition(PagePassage(way:way))
                }
            }.frame(width:ForecastTrack.width,height:ForecastTrack.height).padding(.top,6)
        }
    }

    private func now(_ settled:Bool)->some View {
        let title=index == 0 ? ForecastLabels.condition(model.condition):model.hourLabel(at:index),range=model.range(at:index)
        return HStack(spacing:0) {
            ForecastHero(degrees:active.degrees,settled:settled,still:still).padding(.leading,-3).frame(width:102,alignment:.leading)
            SkyPicture(scene:SkyScene(active.icon,night:active.night),paused:!seen || paused)
            VStack(alignment:.leading,spacing:0) {
                Text(title).cardText(.title,minimum:0.7).frame(height:20)
                if let perceived {Text(perceived).cardText(.label).frame(height:17)}
                if let range {Text(verbatim:Self.signed(range.lowerBound)+" – "+Self.degrees(range.upperBound)).cardText(.label).frame(height:17)}
            }.padding(.leading,12).frame(maxWidth:.infinity,alignment:.leading)
        }.accessibilityElement(children:.ignore).accessibilityLabel(title)
            .accessibilityValue([Self.degrees(active.degrees),perceived,range.map(Self.spoken)].compactMap {$0}.joined(separator:", "))
    }
    private static func spoken(_ range:ClosedRange<Int>)->String {
        orbitText("en düşük \(range.lowerBound), en yüksek \(range.upperBound) derece","low \(range.lowerBound), high \(range.upperBound) degrees")
    }
}

/// The temperature is read from across the room, so it is larger than the number of other cards. Three signs take the shared size.
private struct ForecastHero:View {
    let degrees:Int
    /// Until then the digits stand at zero. They roll to their places once.
    let settled:Bool
    let still:Bool
    var body:some View {
        let digits=ForecastWeather.signed(degrees),large=digits.count<3
        HStack(spacing:0) {
            RollingDigits(text:settled ? digits:String(digits.map {$0.isNumber ? "0":$0}),height:large ? 56:44,still:still)
            Text(verbatim:"°")
        }.font(large ? Font.system(size:56,weight:.medium):CardLook.Role.hero.font).tracking(large ? -1.2:CardLook.Role.hero.tracking)
            .monospacedDigit().foregroundStyle(InkColor.hex(CardLook.text)).fixedSize()
    }
}

/// The hours ahead on one line: degrees above it, the sky below every second hour and the rain of an hour as a column.
/// A click or the arrow keys pick an hour. A drag still moves the card.
struct ForecastTrack:View {
    static let width:CGFloat=280,height:CGFloat=112
    static let rain:CGFloat=20
    private static let margin:CGFloat=10
    let model:WeatherReading
    let stale:Bool
    let live:Bool
    /// Until then nothing but the mark of now is there. The line draws itself from it to the right, once.
    var settled=true
    @Binding var selection:Int
    /// Only the keyboard brings the ring. A panel gives its first control the focus by itself.
    @State private var ring=false
    @State private var over:Int?
    @FocusState private var focused:Bool
    @Environment(\.accessibilityReduceMotion) private var reduced

    /// Without rain the line has the place of the columns too.
    static func plot(_ degrees:[Int],wet:Bool)->HourPlot {
        HourPlot(degrees.map(Double.init),left:margin,step:(width-2*margin)/CGFloat(max(1,degrees.count-1)),top:28,bottom:wet ? 50:62,floor:wet ? 58:72,span:4)
    }
    /// The same amount has the same height on every day. Unknown rain has none, which is not zero.
    static func column(_ mm:Double?)->CGFloat? {
        mm.map {CGFloat(RainScale.blocks($0))/CGFloat(RainScale.most)*rain}
    }
    private var wet:Bool {model.hours.indices.contains {(model.rain(at:$0) ?? 0)>0}}
    private var plot:HourPlot {Self.plot(model.hours.map(\.degrees),wet:wet)}
    private var picked:Int? {selection>0 && model.hours.indices.contains(selection) ? selection:nil}
    private var resting:Bool {reduced || !live}

    var body:some View {
        if live {control} else {drawing}
    }
    private var control:some View {
        drawing.contentShape(Rectangle())
            .gesture(SpatialTapGesture().onEnded {tap in
                let hour=plot.nearest(tap.location.x) ?? 0
                choose(selection == hour ? 0:hour)
            })
            .onContinuousHover {phase in
                if case .active(let point)=phase {over=plot.nearest(point.x)} else {over=nil}
            }
            .focusable(true,interactions:.edit).focusEffectDisabled().focused($focused).takesKeys($focused)
            .keyboardMark($ring,focused:focused)
            .onKeyPress(keys:[.leftArrow,.rightArrow,.home,.end]) {press in
                switch press.key {
                case .home:pick(0)
                case .end:pick(model.hours.count-1)
                case .leftArrow:pick(selection-1)
                default:pick(selection+1)
                }
                return .handled
            }
            .onKeyPress(.escape) {
                guard picked != nil else {return .ignored}
                choose(0)
                return .handled
            }
            .overlay {
                RoundedRectangle(cornerRadius:8,style:.continuous).strokeBorder(InkColor.hex(CardLook.accent),lineWidth:2).padding(-4)
                    .opacity(ring ? 1:0).allowsHitTesting(false)
            }
            .accessibilityElement()
            .accessibilityLabel(orbitText("Önümüzdeki saatler","Next hours"))
            .accessibilityValue(spoken(picked ?? 0))
            .accessibilityAdjustableAction {way in pick(selection+(way == .increment ? 1:-1))}
            .help(orbitText("Ayrıntısı için bir saate tıkla. Mavi sütunlar yağışı gösterir.","Click an hour for its details. The blue columns show rain."))
    }
    private func pick(_ hour:Int) {
        choose(min(model.hours.count-1,max(0,hour)))
        ring=focused
    }
    private func choose(_ hour:Int) {
        withTransaction(PagePassage.change(still:resting,after:NSApp?.currentEvent?.type)) {selection=hour}
    }

    private var drawing:some View {
        let plot=self.plot,wet=self.wet
        return ZStack(alignment:.topLeading) {
            if let over,over != picked ?? 0 {
                RoundedRectangle(cornerRadius:8,style:.continuous).fill(.white.opacity(0.06)).frame(width:plot.step,height:Self.height)
                    .position(x:plot.x(over),y:Self.height/2)
            }
            HourLine(plot).trim(from:0,to:settled ? 1:0)
                .stroke(InkColor.hex(CardLook.quiet),style:.init(lineWidth:2,lineCap:.round,lineJoin:.round))
                .animation(CardLook.motion(.arrive,reduced:resting),value:settled)
            marks(plot)
            ForEach(model.hours.indices,id:\.self) {hour in column(hour,plot,wet)}
            ForEach(Array(stride(from:0,to:model.hours.count,by:2)),id:\.self) {hour in
                words(hour,plot,wet).opacity(settled ? dim(hour,plot):0)
                    .animation(CardLook.motion(.change,reduced:resting)?.delay(CardLook.wave(hour,of:model.hours.count)),value:settled)
            }
            if let picked,picked%2>0 {words(picked,plot,wet,strong:true)}
        }.frame(width:Self.width,height:Self.height)
            // A new reading bends the line and takes everything on it along.
            .animation(CardLook.travel(reduced:resting),value:plot)
    }
    /// Beside a picked hour there is only room for its own words. The others step back.
    private func dim(_ hour:Int,_ plot:HourPlot)->Double {
        guard let picked,picked != hour else {return 1}
        return abs(plot.x(picked)-plot.x(hour))<plot.step*1.5 ? 0:0.4
    }
    /// The mark of now, and that of a picked hour, which goes there from where it was.
    @ViewBuilder private func marks(_ plot:HourPlot)->some View {
        if let first=plot.points.first ?? nil {
            // After a failed refresh the first hour is no longer now.
            NowMark(value:0,color:InkColor.hex(stale ? CardLook.quiet:CardLook.accent)).frame(height:plot.floor-first.y)
                .position(x:first.x,y:(first.y+plot.floor)/2)
        }
        if let point=plot.points.indices.contains(picked ?? 0) ? plot.points[picked ?? 0]:nil {
            NowMark(value:0,color:InkColor.hex(CardLook.text)).frame(height:plot.floor-point.y)
                .position(x:point.x,y:(point.y+plot.floor)/2).opacity(picked == nil ? 0:1)
        }
    }
    /// A dry hour leaves its place empty. Only between wet ones it matters that nobody knows one.
    @ViewBuilder private func column(_ hour:Int,_ plot:HourPlot,_ wet:Bool)->some View {
        let high=Self.column(model.rain(at:hour))
        RoundedRectangle(cornerRadius:2,style:.continuous).fill(InkColor.hex(SkyScene.rain))
            .frame(width:10,height:settled ? high ?? 0:0).frame(width:10,height:Self.rain,alignment:.bottom)
            .position(x:plot.x(hour),y:86).opacity(picked == nil || picked == hour ? 1:0.45)
            .animation(CardLook.motion(.arrive,reduced:resting)?.delay(CardLook.wave(hour,of:model.hours.count)),value:settled)
            .animation(CardLook.travel(reduced:resting),value:high)
        if wet,high == nil {Text(verbatim:"–").cardText(.note).position(x:plot.x(hour),y:88)}
    }
    /// The degrees above the line, the sky below it and the hour. The first and the last one end with the chart.
    @ViewBuilder private func words(_ hour:Int,_ plot:HourPlot,_ wet:Bool,strong:Bool=false)->some View {
        let x=plot.x(hour),y=plot.points[hour]?.y ?? 40,item=model.hours[hour],lit=strong || hour == 0 || hour == picked
        edge(Text(verbatim:ForecastWeather.degrees(item.degrees)).cardText(.label,InkColor.hex(CardLook.text)),hour,x,y-15)
        edge(ForecastGlyph(code:item.icon,night:item.night),hour,x,wet ? 66:84)
        edge(Text(verbatim:name(hour)).cardText(.note,lit ? InkColor.hex(CardLook.text):nil),hour,x,104)
    }
    @ViewBuilder private func edge<Word:View>(_ word:Word,_ hour:Int,_ x:CGFloat,_ y:CGFloat)->some View {
        let first=hour == 0,last=hour == model.hours.count-1
        word.fixedSize().frame(width:80,alignment:first ? .leading:last ? .trailing:.center)
            .position(x:first ? 40:last ? Self.width-40:x,y:y)
    }
    private func name(_ hour:Int)->String {
        if hour == 0,stale,let time=model.measured {
            return RainWindow.tick(OrbitFormat.current.time(time.instant,zone:time.zone,twelveHour:false))
        }
        return RainWindow.tick(model.hours[hour].name)
    }
    private func spoken(_ hour:Int)->String {
        guard model.hours.indices.contains(hour) else {return ""}
        return [model.hourLabel(at:hour,stale:stale),"\(model.hours[hour].degrees)°",RainWindow.hour(model.rain(at:hour))].joined(separator:", ")
    }
}

/// Seven days on one scale. A higher bar is a warmer day, a longer one a wider range.
struct ForecastWeek:View {
    let days:[ForecastDay]
    private static let top:CGFloat=52,height:CGFloat=38,thin:CGFloat=7
    @Environment(\.accessibilityReduceMotion) private var reduced
    /// From the top of the plot. Equal degrees still leave a dot.
    static func bar(_ day:ForecastDay,_ low:Int,_ high:Int)->(top:CGFloat,height:CGFloat) {
        let share=ForecastRange.bounds(low:day.low,high:day.high,min:low,max:high)
        let length=max(thin,height*CGFloat(share.upperBound-share.lowerBound))
        return (min(height-length,height*CGFloat(1-share.upperBound)),length)
    }
    var body:some View {
        let low=days.map(\.low).min() ?? 0,high=days.map(\.high).max() ?? 1
        HStack(spacing:0) {
            ForEach(days.indices,id:\.self) {index in
                let day=days[index],bar=Self.bar(day,low,high)
                ZStack {
                    Text(verbatim:ForecastLabels.weekday(day.name)).cardText(.note).position(x:20,y:8)
                    ForecastGlyph(code:day.icon).position(x:20,y:25)
                    Capsule().fill(InkColor.hex(0xC9CCD2)).frame(width:Self.thin,height:bar.height).position(x:20,y:Self.top+bar.top+bar.height/2)
                    Text(verbatim:ForecastWeather.degrees(day.high)).cardText(.label,InkColor.hex(CardLook.text)).fixedSize().position(x:20,y:Self.top+bar.top-9)
                    Text(verbatim:ForecastWeather.degrees(day.low)).cardText(.note).fixedSize().position(x:20,y:Self.top+bar.top+bar.height+10)
                }.frame(width:40,height:ForecastTrack.height)
                    .accessibilityElement(children:.ignore).accessibilityLabel(ForecastLabels.weekday(day.name))
                    .accessibilityValue(orbitText("en düşük \(day.low), en yüksek \(day.high) derece","low \(day.low), high \(day.high) degrees"))
            }
        }.frame(width:ForecastTrack.width).animation(CardLook.travel(reduced:reduced),value:days.map {[$0.low,$0.high]})
    }
}

enum ForecastRange {
    /// Where a day lies between the coldest and the warmest degree of the week.
    static func bounds(low:Int, high:Int, min:Int, max:Int) -> ClosedRange<Double> {
        let span = Double(max-min)
        guard span > 0 else { return 0...1 }
        let start = Swift.min(1,Swift.max(0,Double(low-min)/span))
        return start...Swift.max(start,Swift.min(1,Double(high-min)/span))
    }
}

/// The way of the sun over the day, and where it is now. At night only its times are there.
private struct ForecastSun:View {
    let model:WeatherReading
    private static let ground:CGFloat=82
    private static func place(_ share:Double)->CGPoint {CGPoint(x:14+share*252,y:82-sin(share * .pi)*64)}
    private static func arc(_ end:Double)->Path {
        Path {path in
            path.move(to:place(0))
            for step in 1...72 {path.addLine(to:place(end*Double(step)/72))}
        }
    }
    var body:some View {
        ZStack(alignment:.topLeading) {
            Rectangle().fill(.white.opacity(0.14)).frame(width:ForecastTrack.width,height:1).offset(y:Self.ground-0.5)
            Self.arc(1).stroke(InkColor.hex(CardLook.active),style:.init(lineWidth:2,lineCap:.round))
            if let now=model.sun {
                let sun=Self.place(now)
                Self.arc(now).stroke(InkColor.hex(CardLook.quiet),style:.init(lineWidth:2,lineCap:.round))
                NowMark().frame(height:max(0,Self.ground-sun.y)).position(x:sun.x,y:(sun.y+Self.ground)/2)
                Circle().fill(InkColor.hex(SkyScene.sun)).frame(width:14,height:14).position(sun)
            }
            HStack(spacing:0) {
                time("sunrise",orbitText("Gün doğumu","Sunrise"),model.rise)
                Spacer()
                time("sunset",orbitText("Gün batımı","Sunset"),model.set)
            }.offset(y:91)
        }.frame(width:ForecastTrack.width,height:ForecastTrack.height,alignment:.topLeading)
    }
    private func time(_ symbol:String,_ name:String,_ hour:String)->some View {
        HStack(spacing:5) {
            Image(systemName:symbol).font(.system(size:13)).foregroundStyle(InkColor.hex(CardLook.quiet))
            Text(verbatim:ForecastLabels.clock(hour)).cardText(.label,InkColor.hex(CardLook.text))
        }.accessibilityElement(children:.ignore).accessibilityLabel(name).accessibilityValue(ForecastLabels.clock(hour)).help(name)
    }
}

/// The sky of an hour or a day in one quiet line. The colours belong to the picture of now.
private struct ForecastGlyph:View {
    let code:Int
    var night=false
    private var symbol:String {
        let scene=SkyScene(code,night:night)
        switch scene.kind {
        case .clear:return night ? "moon.stars":"sun.max"
        case .few:return night ? "cloud.moon":"cloud.sun"
        case .cloudy:return "cloud"
        case .fog:return "cloud.fog"
        case .rain:return "cloud.rain"
        case .snow:return "cloud.snow"
        case .storm:return "cloud.bolt.rain"
        }
    }
    var body:some View {
        Image(systemName:symbol).font(.system(size:14)).foregroundStyle(InkColor.hex(CardLook.quiet)).frame(height:18).accessibilityHidden(true)
    }
}
