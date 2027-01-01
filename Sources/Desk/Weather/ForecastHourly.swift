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

/// Now, one sentence about the rain, and one chart. The switch right above the chart says
/// what it shows: the next hours, the next days or the way of the sun.
struct ForecastWeather:View {
    let model:WeatherReading
    /// An example shows everything and answers nothing.
    let live:Bool
    var stale=false
    @Binding var page:ForecastPage
    @State var selection=0
    private var index:Int {model.hours.indices.contains(selection) ? selection:0}
    private var active:ForecastHour {model.hours[index]}
    private var perceived:String {
        guard live else {return orbitText("Hissedilen \(model.feels)°","Feels like \(model.feels)°")}
        guard let temperature=active.feels else {return orbitText("Hissedilen –","Feels like –")}
        return orbitText("Hissedilen \(temperature)°","Feels like \(temperature)°")
    }
    /// The first rain ahead. A picked hour speaks of its own rain instead.
    private var rain:String {
        if index>0 {return RainWindow.hour(model.rain(at:index))}
        let window=model.hourlyRain.prefix(model.hours.count)
        return RainWindow.summary(hours:window.map(\.hour),amounts:window.map(\.mm))
    }

    var body:some View {
        VStack(alignment:.leading,spacing:0) {
            now.frame(height:60).padding(.top,2)
            Text(rain).font(.system(size:13,weight:.semibold)).foregroundStyle(WorkInk.ice).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.8).workReading(rain,numeric:false).frame(height:18).padding(.top,6)
            CardSwitch(names:ForecastPage.allCases.map(\.name),
                       chosen:Binding(get:{ForecastPage.allCases.firstIndex(of:page) ?? 0},set:{page=ForecastPage.allCases[$0]}))
                .padding(.top,8)
            ZStack {
                switch page {
                case .hours:ForecastTrack(model:model,stale:stale,live:live,selection:$selection).transition(.opacity)
                case .week:ForecastWeek(days:model.days).transition(.opacity)
                case .sun:ForecastSun(model:model).transition(.opacity)
                }
            }.frame(width:WidgetSize.square.content.width,height:ForecastTrack.height).padding(.top,6)
        }.allowsHitTesting(live)
            .onChange(of:model.hours.map {($0.cityTime?.day ?? "")+$0.name}) {_,_ in selection=0}
            .onChange(of:page) {_,_ in selection=0}
    }

    private var now:some View {
        HStack(spacing:6) {
            Text(verbatim:"\(active.degrees)°").clockType(56,WorkInk.white,minimum:0.6).workReading(active.degrees)
                .frame(width:108,alignment:.leading)
            ForecastCloud(code:active.icon,night:active.night)
            VStack(alignment:.leading,spacing:2) {
                Text(index == 0 ? ForecastLabels.condition(model.condition):model.hourLabel(at:index))
                    .workType(15,WorkInk.white,.semibold,minimum:0.7).frame(height:20)
                Text(perceived).workType(13,WorkInk.gray,minimum:0.8).frame(height:17)
                if let range=model.range(at:index) {
                    HStack(spacing:10) {
                        extreme("arrow.down",range.lowerBound)
                        extreme("arrow.up",range.upperBound)
                    }.frame(height:17).accessibilityElement(children:.ignore)
                        .accessibilityLabel(orbitText("En düşük \(range.lowerBound), en yüksek \(range.upperBound) derece",
                                                      "Low \(range.lowerBound), high \(range.upperBound) degrees"))
                }
            }.monospacedDigit().frame(maxWidth:.infinity,alignment:.leading)
        }
    }
    private func extreme(_ symbol:String,_ value:Int)->some View {
        HStack(spacing:3) {
            Image(systemName:symbol).font(.system(size:11,weight:.semibold)).foregroundStyle(WorkInk.gray)
            Text(verbatim:"\(value)°").workType(13,WorkInk.gray,.semibold)
        }
    }
}

/// The hours ahead on one line: degrees as a curve, the sky below every second hour and the
/// rain of each hour as a column. A click or the arrow keys pick an hour. A drag still moves the card.
struct ForecastTrack:View {
    static let height:CGFloat=112
    static let rain:CGFloat=22
    let model:WeatherReading
    let stale:Bool
    let live:Bool
    @Binding var selection:Int
    /// Only the keyboard brings the ring. A panel gives its first control the focus by itself.
    @State private var ring=false
    @FocusState private var focused:Bool
    @Environment(\.workStill) private var still
    @Environment(\.accessibilityReduceMotion) private var reduced

    static func plot(_ degrees:[Int])->HourPlot {
        HourPlot(degrees.map(Double.init),left:16,step:256/CGFloat(max(1,degrees.count-1)),top:28,bottom:50,floor:60,span:4)
    }
    /// The same amount has the same height on every day. Unknown rain has none, which is not zero.
    static func column(_ mm:Double?)->CGFloat? {
        mm.map {CGFloat(RainScale.blocks($0))/CGFloat(RainScale.most)*rain}
    }
    private var plot:HourPlot {Self.plot(model.hours.map(\.degrees))}
    private var picked:Int? {selection>0 && model.hours.indices.contains(selection) ? selection:nil}

    var body:some View {
        if live {control} else {drawing}
    }
    private var control:some View {
        drawing.contentShape(Rectangle())
            .gesture(SpatialTapGesture().onEnded {tap in
                let hour=plot.nearest(tap.location.x) ?? 0
                selection=selection == hour ? 0:hour
            })
            .focusable(true,interactions:.edit).focusEffectDisabled().focused($focused)
            .onChange(of:focused) {_,now in ring=now && NSApp?.currentEvent?.type == .keyDown}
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
                selection=0
                return .handled
            }
            .overlay {RoundedRectangle(cornerRadius:10,style:.continuous).strokeBorder(WorkInk.ice,lineWidth:2).opacity(ring ? 1:0).allowsHitTesting(false)}
            .accessibilityElement()
            .accessibilityLabel(orbitText("Önümüzdeki saatler","Next hours"))
            .accessibilityValue(spoken(picked ?? 0))
            .accessibilityAdjustableAction {way in pick(selection+(way == .increment ? 1:-1))}
            .help(orbitText("Ayrıntısı için bir saate tıkla. Mavi sütunlar yağışı gösterir.","Click an hour for its details. The blue columns show rain."))
    }
    private func pick(_ hour:Int) {
        selection=min(model.hours.count-1,max(0,hour))
        ring=focused
    }

    private var drawing:some View {
        let plot=self.plot,picked=self.picked
        return ZStack(alignment:.topLeading) {
            HourCurve(plot:plot,lineWidth:2.6)
            if let picked,let top=plot.points[picked]?.y {
                Rectangle().fill(WorkInk.white.opacity(0.35)).frame(width:1,height:60-top).position(x:plot.x(picked),y:(top+60)/2)
            }
            ForEach(model.hours.indices,id:\.self) {hour in
                column(hour).position(x:plot.x(hour),y:84).opacity(picked == nil || picked == hour ? 1:0.45)
            }
            ForEach(Array(stride(from:0,to:model.hours.count,by:2)),id:\.self) {hour in
                let distance=picked.map {abs(plot.x($0)-plot.x(hour))}
                mark(hour,plot,strong:false).opacity(distance.map {$0<30 ? 0:0.35} ?? 1)
            }
            if let picked {mark(picked,plot,strong:true)}
        }.frame(width:288,height:Self.height).workChange(plot)
            .animation(still || reduced ? nil:.easeOut(duration:0.12),value:picked)
    }
    @ViewBuilder private func column(_ hour:Int)->some View {
        ZStack(alignment:.bottom) {
            if let high=Self.column(model.rain(at:hour)) {
                if high>0 {RoundedRectangle(cornerRadius:2,style:.continuous).fill(Color.rgb(0x59b8ff)).frame(width:10,height:high)}
                else {Capsule().fill(WorkInk.track).frame(width:10,height:1.5)}
            } else {Text(verbatim:"–").workType(11,WorkInk.gray)}
        }.frame(width:20,height:Self.rain,alignment:.bottom)
    }
    /// The dot with its degrees, the sky and the hour.
    @ViewBuilder private func mark(_ hour:Int,_ plot:HourPlot,strong:Bool)->some View {
        let x=plot.x(hour),y=plot.points[hour]?.y ?? 40,inside=min(262,max(26,x))
        Circle().fill(WorkInk.white).frame(width:8,height:8).overlay {Circle().stroke(WorkInk.ice,lineWidth:1.5)}.position(x:x,y:y)
        Text(verbatim:"\(model.hours[hour].degrees)°").workType(13,WorkInk.white,.semibold).monospacedDigit().fixedSize().position(x:x,y:y-14)
        ForecastIcon(code:model.hours[hour].icon,night:model.hours[hour].night).frame(width:22,height:18).position(x:x,y:68)
        Text(verbatim:name(hour)).workType(11,strong || hour == 0 ? WorkInk.white:WorkInk.gray).monospacedDigit().fixedSize()
            .position(x:strong || (hour == 0 && stale) ? inside:x,y:104)
    }
    private func name(_ hour:Int)->String {
        // After a failed refresh the first hour is no longer now.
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
                    Text(verbatim:ForecastLabels.weekday(day.name)).workType(12,WorkInk.gray).position(x:20,y:7)
                    ForecastIcon(code:day.icon).frame(width:22,height:18).position(x:20,y:24)
                    LinearGradient(colors:[.rgb(0xffe46c),.rgb(0x8be1d0),.rgb(0x59cced)],startPoint:.top,endPoint:.bottom)
                        .mask(alignment:.top) {Capsule().frame(width:Self.thin,height:bar.height).offset(y:bar.top)}
                        .frame(width:Self.thin,height:Self.height).position(x:20,y:Self.top+Self.height/2)
                    Text(verbatim:"\(day.high)°").workType(12.5,WorkInk.white,.semibold).fixedSize().position(x:20,y:Self.top+bar.top-9)
                    Text(verbatim:"\(day.low)°").workType(12,WorkInk.gray).fixedSize().position(x:20,y:Self.top+bar.top+bar.height+9)
                }.frame(width:40,height:ForecastTrack.height).monospacedDigit().frame(maxWidth:.infinity)
                    .accessibilityElement(children:.ignore).accessibilityLabel(ForecastLabels.weekday(day.name))
                    .accessibilityValue(orbitText("en düşük \(day.low), en yüksek \(day.high) derece","low \(day.low), high \(day.high) degrees"))
            }
        }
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

private struct ForecastSun:View {
    let model:WeatherReading
    var body:some View {
        ZStack(alignment:.topLeading) {
            Canvas {context,_ in
                func position(_ t:Double)->CGPoint {CGPoint(x:14+t*260,y:78-sin(t * .pi)*64)}
                func line(_ t:Double)->Path {
                    Path {p in
                        p.move(to:position(0))
                        for i in 1...72 {p.addLine(to:position(t*Double(i)/72))}
                    }
                }
                context.stroke(line(1),with:.color(WorkInk.track),style:.init(lineWidth:2,lineCap:.round,dash:[3,4]))
                var horizon=Path()
                horizon.move(to:position(0));horizon.addLine(to:position(1))
                context.stroke(horizon,with:.color(WorkInk.track),lineWidth:1.25)
                if let at=model.sun {
                    context.stroke(line(at),with:.color(.orange),style:.init(lineWidth:3,lineCap:.round))
                    let p=position(at)
                    context.fill(Path(ellipseIn:.init(x:p.x-6.5,y:p.y-6.5,width:13,height:13)),with:.color(.rgb(0xffd04e)))
                }
            }.accessibilityHidden(true)
            HStack {
                time("sunrise.fill",orbitText("Gün doğumu","Sunrise"),model.rise)
                Spacer()
                time("sunset.fill",orbitText("Gün batımı","Sunset"),model.set)
            }.offset(y:89)
        }.frame(width:288,height:ForecastTrack.height,alignment:.topLeading)
    }
    private func time(_ symbol:String,_ name:String,_ hour:String)->some View {
        HStack(spacing:6) {
            Image(systemName:symbol).font(.system(size:13)).foregroundStyle(WorkInk.gold)
            Text(verbatim:ForecastLabels.clock(hour)).workType(15,WorkInk.white,.semibold).monospacedDigit()
        }.accessibilityElement(children:.ignore).accessibilityLabel(name).accessibilityValue(ForecastLabels.clock(hour)).help(name)
    }
}

private struct ForecastCloud: View {
    let code: Int
    var night=false
    var body: some View {
        ZStack {
            if code == 0 || night || code == 45 || code == 48 || code >= 70 && !(80...82).contains(code) {
                ForecastIcon(code:code,night:night).frame(width:54,height:54)
            } else {
                if (1...2).contains(code) {
                    Circle().fill(Color.rgb(0xFFCF45)).frame(width:27,height:27).offset(x:-17,y:-24)
                }
                if code > 45 {
                    ForEach(0..<4, id:\.self) { i in
                        Capsule().fill(LinearGradient(colors:[Color.rgb(0xBCDFFF),Color.rgb(0x8CCDFC)],startPoint:.top,endPoint:.bottom))
                            .frame(width:4,height:i == 1 ? 21 : 15).rotationEffect(.degrees(23))
                            .offset(x:-15 + CGFloat(i)*10,y:i == 1 ? 19 : 17)
                    }
                }
                ZStack {
                    Circle().fill(Color.rgb(0xE6E3EC).opacity(0.88)).frame(width:31,height:31).offset(x:-11,y:-6)
                    Circle().fill(Color.rgb(0xF5F4FA)).frame(width:36,height:36).offset(x:7,y:-12)
                    Circle().fill(.white).frame(width:24,height:24).offset(x:20,y:-3)
                    Circle().fill(.white).frame(width:20,height:20).offset(x:-22,y:-1)
                    Capsule().fill(.white).frame(width:57,height:17).offset(x:-1,y:1)
                }.compositingGroup().shadow(color:.black.opacity(0.18),radius:2,y:2)
            }
        }.frame(width:65,height:65).accessibilityHidden(true)
    }
}

private struct ForecastIcon: View {
    let code: Int
    var night=false
    var symbol: String {
        switch code {
        case 0: return night ? "moon.stars.fill" : "sun.max.fill"
        case 1...2: return night ? "cloud.moon.fill" : "cloud.sun.fill"
        case 3: return "cloud.fill"
        case 45,48: return "cloud.fog.fill"
        case 71...77,85,86: return "cloud.snow.fill"
        case 95...99: return "cloud.bolt.rain.fill"
        default: return "cloud.rain.fill"
        }
    }
    var body: some View {
        Image(systemName:symbol).resizable().scaledToFit().symbolRenderingMode(.palette)
            .foregroundStyle(code == 0 ? Color.yellow : WorkInk.white,code <= 2 ? Color.yellow : Color.rgb(0x91D7FF),Color.yellow)
            .accessibilityHidden(true)
    }
}
