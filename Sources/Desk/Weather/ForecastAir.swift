import SwiftUI

/// What stands below the index. The choice stays with the card.
enum AirPage:String,CaseIterable {
    case hours,substances,season
    static let key="airPage"
    var name:String {
        switch self {
        case .hours:return orbitText("Saatler","Hours")
        case .substances:return orbitText("Kirleticiler","Pollutants")
        case .season:return orbitText("UV ve polen","UV and pollen")
        }
    }
}

extension Tile {
    var airPage:AirPage {
        get {options[AirPage.key].flatMap(AirPage.init(rawValue:)) ?? .hours}
        set {options[AirPage.key]=newValue == .hours ? nil:newValue.rawValue}
    }
}

/// How good the air is, in one number and one word. The index never changes its place
/// while the part below it shows the hours, the other pollutants or the season.
struct ForecastAtmosphere:View {
    let model:AtmosphereReading
    /// An example shows everything and answers nothing.
    let live:Bool
    var stale=false
    @Binding var page:AirPage
    @State var selected:Int?
    static let amount="µg/m³"
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body:some View {
        Arriving(ready:true) {run in card(run)}.allowsHitTesting(live)
            .onChange(of:model.hours.map(\.hour)) {_,_ in selected=nil}
            .onChange(of:page) {_,_ in selected=nil}
    }
    private func card(_ run:Double)->some View {
        VStack(alignment:.leading,spacing:0) {
            index(run).frame(height:88).padding(.top,4)
            CardSwitch(names:AirPage.allCases.map(\.name),
                       chosen:Binding(get:{AirPage.allCases.firstIndex(of:page) ?? 0},set:{page=AirPage.allCases[$0]}))
                .padding(.top,6)
            ZStack(alignment:.top) {
                switch page {
                case .hours:AirTrack(model:model,live:live,stale:stale,run:run,selected:$selected).transition(.opacity)
                case .substances:AirRows(rows:substances).transition(.opacity)
                case .season:AirRows(rows:season).transition(.opacity)
                }
            }.frame(width:ForecastTrack.width,height:AirTrack.height,alignment:.top).padding(.top,8)
        }
    }

    private func index(_ run:Double)->some View {
        let value=Double(model.index),line=StrokeStyle(lineWidth:7,lineCap:.round)
        return HStack(spacing:16) {
            ZStack {
                AirGauge(share:1).stroke(WorkInk.white.opacity(0.14),style:line)
                AirGauge(share:min(1,value/100),run:run).stroke(AirTone.steps[AirScale.level(value)],style:line)
                    .animation(CardLook.travel(reduced:reduced),value:model.index)
            }.frame(width:77,height:77)
                .overlay {CardNumber(run:run,value:value,role:.figure,color:WorkInk.white) {OrbitFormat.current.number($0)}}
                .frame(width:84,height:88)
            VStack(alignment:.leading,spacing:4) {
                Text(ForecastLabels.quality(model.description)).cardText(.figure,AirTone.word(value),minimum:0.6)
                Text(orbitText("Avrupa hava endeksi","European air index")).cardText(.label,WorkInk.gray)
            }.frame(maxWidth:.infinity,alignment:.leading)
        }.accessibilityElement(children:.ignore)
            .accessibilityLabel(orbitText("Avrupa hava kalitesi endeksi","European air quality index"))
            .accessibilityValue("\(model.index), "+ForecastLabels.quality(model.description))
    }

    private var substances:[AirRows.Row] {
        let list:[PollutantSeries.Substance]=[.fine,.coarse,.ozone,.nitrogen]
        return list.indices.map {.init(name:list[$0].word(),mark:list[$0].symbol,value:model.descriptors[$0],unit:Self.amount)}
    }
    private var season:[AirRows.Row] {
        let sun=model.uvValue.map {OrbitFormat.current.number($0,digits:1)}
        let plants=[orbitText("Huş","Birch"),orbitText("Çimen","Grass"),orbitText("Kızılağaç","Alder")]
        return [.init(name:"UV",mark:"",value:sun ?? "–",unit:model.uvValue.map {ForecastLabels.quality(AirScale.ultraviolet($0))} ?? "")]
            + plants.indices.map {.init(name:plants[$0],mark:"",value:model.pollen[$0],unit:orbitText("tane/m³","grains/m³"))}
    }
}

/// Three quarters of a ring, open at the bottom. Its end runs to the value once and travels to every new one.
private struct AirGauge:Shape {
    var share:Double
    var run=1.0
    var animatableData:AnimatablePair<Double,Double> {
        get {.init(share,run)}
        set {
            share=newValue.first
            run=newValue.second
        }
    }
    func path(in rect:CGRect)->Path {
        let sweep=270*max(0,min(1,share*CardArrival.share(run)))
        var path=Path()
        path.addArc(center:CGPoint(x:rect.midX,y:rect.midY),radius:min(rect.width,rect.height)/2,
                    startAngle:.degrees(135),endAngle:.degrees(135+sweep),clockwise:false)
        return path
    }
}

/// One hour. It grows from the ground with its neighbours while the card arrives.
private struct AirColumn:View,Animatable {
    let high:CGFloat
    let color:Color
    let index:Int,count:Int
    var run:Double
    var animatableData:Double {get{run} set{run=newValue}}
    var body:some View {
        RoundedRectangle(cornerRadius:2,style:.continuous).fill(color)
            .frame(width:8,height:high*CGFloat(CardArrival.share(run,index,of:count)))
    }
}

/// Fine dust for the next day, one column for each hour. A click or the arrow keys pick one.
struct AirTrack:View {
    static let height:CGFloat=112,step:CGFloat=ForecastTrack.width/24,tall:CGFloat=70
    let model:AtmosphereReading
    let live:Bool
    var stale=false
    /// Where the arrival of the card stands.
    var run=1.0
    @Binding var selected:Int?
    /// Only the keyboard brings the ring. A panel gives its first control the focus by itself.
    @State private var ring=false
    @FocusState private var focused:Bool

    /// Every third hour has its name. Those beside midnight leave the place to the word for the next day.
    static func ticks(_ count:Int,midnight:Int?)->[Int] {
        stride(from:0,to:count,by:3).filter {tick in midnight.map {abs(tick-$0)>=3} ?? true}
    }
    /// A tenth of a unit is still seen. Unknown is not zero.
    static func column(_ value:Double?,limit:Double)->CGFloat? {
        value.map {max(1.5,tall*CGFloat(limit>0 ? min(1,$0/limit):0))}
    }
    static func midnight(_ hours:[String])->Int? {hours.indices.dropFirst().first {hours[$0].hasPrefix("00:")}}
    private var most:Double {model.hours.compactMap(\.particles).max() ?? 0}
    private var picked:Int? {selected.flatMap {model.hours.indices.contains($0) ? $0:nil}}
    private func amount(_ value:Double?)->String {
        value.map {SourceFormatting.number($0,format:.current)+" "+ForecastAtmosphere.amount} ?? "–"
    }
    /// Old values have no now, they name the hour that they begin with.
    private var start:String {
        guard stale else {return orbitText("Şimdi","Now")}
        return model.hours.first.map {ForecastLabels.clock($0.hour)} ?? orbitText("Son veri","Last data")
    }
    var reading:String {
        guard let picked else {return start+"  "+model.descriptors[0]+(model.descriptors[0] == "–" ? "":" "+ForecastAtmosphere.amount)}
        return ForecastLabels.clock(model.hours[picked].hour)+"  "+amount(model.hours[picked].particles)
    }

    var body:some View {
        VStack(spacing:0) {
            HStack(spacing:8) {
                Text(verbatim:PollutantSeries.Substance.fine.symbol).cardText(.label,WorkInk.gray)
                Text(verbatim:reading).cardText(.label,WorkInk.white).workReading(reading)
                Spacer(minLength:4)
                if most>0 {
                    Text(orbitText("En yüksek ","Peak ")+SourceFormatting.number(most,format:.current)).cardText(.label,WorkInk.gray)
                }
            }.frame(height:20).accessibilityHidden(true)
            if model.hours.isEmpty {
                Text(orbitText("Saatlik tahmin yok","No hourly forecast")).workType(13,WorkInk.gray).frame(maxHeight:.infinity)
            } else if live {control} else {drawing}
        }.frame(width:ForecastTrack.width,height:Self.height,alignment:.top)
    }
    private var control:some View {
        drawing.contentShape(Rectangle())
            .gesture(SpatialTapGesture().onEnded {tap in
                let hour=min(model.hours.count-1,max(0,Int(tap.location.x/Self.step)))
                selected=selected == hour ? nil:hour
            })
            .focusable(true,interactions:.edit).focusEffectDisabled().focused($focused).takesKeys($focused)
            .keyboardMark($ring,focused:focused)
            .onKeyPress(keys:[.leftArrow,.rightArrow,.home,.end]) {press in
                switch press.key {
                case .home:pick(0)
                case .end:pick(model.hours.count-1)
                case .leftArrow:pick((picked ?? 0)-1)
                default:pick((picked ?? -1)+1)
                }
                return .handled
            }
            .onKeyPress(.escape) {
                guard picked != nil else {return .ignored}
                selected=nil
                return .handled
            }
            .overlay {RoundedRectangle(cornerRadius:10,style:.continuous).strokeBorder(WorkInk.ice,lineWidth:2).opacity(ring ? 1:0).allowsHitTesting(false)}
            .accessibilityElement()
            .accessibilityLabel(PollutantSeries.Substance.fine.name()+", "+orbitText("24 saat","24 hours"))
            .accessibilityValue(reading)
            .accessibilityAdjustableAction {way in pick((picked ?? 0)+(way == .increment ? 1:-1))}
            .help(orbitText("Bir saatin değeri için sütununa tıkla","Click a column for the value of its hour"))
    }
    private func pick(_ hour:Int) {
        selected=min(model.hours.count-1,max(0,hour))
        ring=focused
    }
    private var drawing:some View {
        let midnight=Self.midnight(model.hours.map(\.hour))
        return ZStack(alignment:.topLeading) {
            ForEach(model.hours.indices,id:\.self) {hour in
                column(hour).position(x:x(hour),y:4+Self.tall/2)
            }
            ForEach(Self.ticks(model.hours.count,midnight:midnight),id:\.self) {hour in
                // The first column is too narrow to centre a label like "10A" without crossing the edge.
                let first=hour==0
                Text(verbatim:RainWindow.tick(model.hours[hour].hour)).workType(11,WorkInk.gray).fixedSize()
                    .frame(width:first ? ForecastTrack.width:nil,alignment:.leading)
                    .position(x:first ? ForecastTrack.width/2:x(hour),y:84)
            }
            if let midnight {
                Text(orbitText("Yarın","Tomorrow")).workType(11,WorkInk.white,.semibold).fixedSize().position(x:min(ForecastTrack.width-28,max(28,x(midnight))),y:84)
            }
        }.monospacedDigit().frame(width:ForecastTrack.width,height:92,alignment:.topLeading)
    }
    private func x(_ hour:Int)->CGFloat {(CGFloat(hour)+0.5)*Self.step}
    @ViewBuilder private func column(_ hour:Int)->some View {
        ZStack(alignment:.bottom) {
            if let high=Self.column(model.hours[hour].particles,limit:most) {
                // The first hour is now and has the accent. Dust has no good or bad colour of its own here.
                AirColumn(high:high,color:picked == hour ? WorkInk.white:hour==0 && !stale ? WorkInk.ice:WorkInk.gray,index:hour,count:model.hours.count,run:run)
            } else {Text(verbatim:"–").workType(11,WorkInk.gray)}
        }.frame(width:Self.step,height:Self.tall,alignment:.bottom)
    }
}

/// Four values in a table. The name leads, the unit steps back.
struct AirRows:View {
    struct Row {
        let name:String,mark:String,value:String,unit:String
    }
    let rows:[Row]
    var body:some View {
        VStack(spacing:0) {
            ForEach(rows.indices,id:\.self) {index in
                let row=rows[index],known=row.value != "–"
                HStack(alignment:.firstTextBaseline,spacing:7) {
                    Text(verbatim:row.name).cardText(.label,WorkInk.white)
                    Text(verbatim:row.mark).cardText(.note,WorkInk.gray)
                    Spacer(minLength:6)
                    Text(verbatim:row.value).cardText(.title,known ? WorkInk.white:WorkInk.gray)
                    if known {Text(verbatim:row.unit).cardText(.note,WorkInk.gray)}
                }.monospacedDigit().frame(height:27)
                    .overlay(alignment:.bottom) {if index<rows.count-1 {Rectangle().fill(WorkInk.track).frame(height:1)}}
                    .accessibilityElement(children:.combine)
            }
        }
    }
}
