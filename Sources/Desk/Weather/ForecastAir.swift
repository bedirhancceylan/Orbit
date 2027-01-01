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
    @Binding var page:AirPage
    @State var selected:Int?
    static let amount="µg/m³"
    private var tint:Color {
        switch model.index {
        case ...20:return .rgb(0x56d2cc)
        case 21...40:return .rgb(0x79d978)
        case 41...60:return .rgb(0xf4ce54)
        case 61...80:return .orange
        default:return .red
        }
    }

    var body:some View {
        VStack(alignment:.leading,spacing:0) {
            index.frame(height:88).padding(.top,4)
            CardSwitch(names:AirPage.allCases.map(\.name),
                       chosen:Binding(get:{AirPage.allCases.firstIndex(of:page) ?? 0},set:{page=AirPage.allCases[$0]}))
                .padding(.top,6)
            ZStack(alignment:.top) {
                switch page {
                case .hours:AirTrack(model:model,live:live,selected:$selected).transition(.opacity)
                case .substances:AirRows(rows:substances).transition(.opacity)
                case .season:AirRows(rows:season).transition(.opacity)
                }
            }.frame(width:WidgetSize.square.content.width,height:AirTrack.height,alignment:.top).padding(.top,8)
        }.allowsHitTesting(live)
            .onChange(of:model.hours.map(\.hour)) {_,_ in selected=nil}
            .onChange(of:page) {_,_ in selected=nil}
    }

    private var index:some View {
        HStack(spacing:16) {
            ZStack {
                Circle().trim(from:0,to:0.75).stroke(WorkInk.white.opacity(0.14),style:StrokeStyle(lineWidth:7,lineCap:.round))
                Circle().trim(from:0,to:0.75*min(1,Double(model.index)/100))
                    .stroke(tint,style:StrokeStyle(lineWidth:7,lineCap:.round)).workChange(model.index)
            }.frame(width:77,height:77).rotationEffect(.degrees(135))
                .overlay {Text(String(model.index)).clockType(32,WorkInk.white,.bold,minimum:0.5).workReading(model.index).frame(width:60)}
                .frame(width:84,height:88)
            VStack(alignment:.leading,spacing:2) {
                Text(ForecastLabels.quality(model.description)).clockType(26,tint,.bold,minimum:0.6)
                Text(orbitText("Avrupa hava endeksi","European air index")).workType(13,WorkInk.gray)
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

/// Fine dust for the next day, one column for each hour. A click or the arrow keys pick one.
struct AirTrack:View {
    static let height:CGFloat=112,step:CGFloat=12,tall:CGFloat=70
    let model:AtmosphereReading
    let live:Bool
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
    private var reading:String {
        guard let picked else {return orbitText("Şimdi","Now")+"  "+model.descriptors[0]+(model.descriptors[0] == "–" ? "":" "+ForecastAtmosphere.amount)}
        return ForecastLabels.clock(model.hours[picked].hour)+"  "+amount(model.hours[picked].particles)
    }

    var body:some View {
        VStack(spacing:0) {
            HStack(spacing:8) {
                Text(verbatim:PollutantSeries.Substance.fine.symbol).workType(13,WorkInk.gray,.semibold)
                Text(verbatim:reading).workType(13,WorkInk.white,.semibold).workReading(reading)
                Spacer(minLength:4)
                if most>0 {
                    Text(orbitText("En yüksek ","Peak ")+SourceFormatting.number(most,format:.current)).workType(13,WorkInk.gray)
                }
            }.monospacedDigit().frame(height:20).accessibilityHidden(true)
            if model.hours.isEmpty {
                Text(orbitText("Saatlik tahmin yok","No hourly forecast")).workType(13,WorkInk.gray).frame(maxHeight:.infinity)
            } else if live {control} else {drawing}
        }.frame(width:288,height:Self.height,alignment:.top)
    }
    private var control:some View {
        drawing.contentShape(Rectangle())
            .gesture(SpatialTapGesture().onEnded {tap in
                let hour=min(model.hours.count-1,max(0,Int(tap.location.x/Self.step)))
                selected=selected == hour ? nil:hour
            })
            .focusable(true,interactions:.edit).focusEffectDisabled().focused($focused)
            .onChange(of:focused) {_,now in ring=now && NSApp?.currentEvent?.type == .keyDown}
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
                Text(verbatim:RainWindow.tick(model.hours[hour].hour)).workType(11,WorkInk.gray).fixedSize().position(x:x(hour),y:84)
            }
            if let midnight {
                Text(orbitText("Yarın","Tomorrow")).workType(11,WorkInk.white,.semibold).fixedSize().position(x:min(260,max(28,x(midnight))),y:84)
            }
        }.monospacedDigit().frame(width:288,height:92,alignment:.topLeading)
    }
    private func x(_ hour:Int)->CGFloat {(CGFloat(hour)+0.5)*Self.step}
    @ViewBuilder private func column(_ hour:Int)->some View {
        ZStack(alignment:.bottom) {
            if let high=Self.column(model.hours[hour].particles,limit:most) {
                RoundedRectangle(cornerRadius:2,style:.continuous).fill(picked == hour ? WorkInk.white:Color.rgb(0x56d2cc).opacity(0.86))
                    .frame(width:8,height:high)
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
                    Text(verbatim:row.name).workType(14,WorkInk.white,.semibold)
                    Text(verbatim:row.mark).workType(12,WorkInk.gray)
                    Spacer(minLength:6)
                    Text(verbatim:row.value).workType(15,known ? WorkInk.white:WorkInk.gray,.semibold)
                    if known {Text(verbatim:row.unit).workType(12,WorkInk.gray)}
                }.monospacedDigit().frame(height:27)
                    .overlay(alignment:.bottom) {if index<rows.count-1 {Rectangle().fill(WorkInk.track).frame(height:1)}}
                    .accessibilityElement(children:.combine)
            }
        }
    }
}
