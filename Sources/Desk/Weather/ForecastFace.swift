import SwiftUI
import Combine

/// A local sample draws only the label. It has no responder or shortcut.
struct ForecastSelection<Label:View>:View {
    let preview:Bool
    let action:()->Void
    @ViewBuilder let label:()->Label
    var body:some View {
        if preview {label()}
        else {Button(action:action,label:label)}
    }
}

struct ForecastFace: View {
    @ObservedObject var tile:Tile
    let id:PanelID
    @State private var visible=false
    @State private var choosing=false
    @State private var listening=false
    @ObservedObject var feed:ForecastSession
    init(tile:Tile,id:PanelID){self.tile=tile;self.id=id;self.feed=tile.forecasts}
    var body:some View {
        if id == .desk {ForecastDesk()}
        else if tile.isPreview {
            // Gallery and screenshot models are never used by a placed tile.
            display(ForecastResult.example(id),place:nil)
                .overlay(alignment:.topTrailing) {pill("arrow.clockwise",orbitText("Örnek","Example"),stale:false)}
        } else {
            ZStack {
                if let place=tile.forecastPlace {
                    if let result=feed.value,feed.location == place.coordinates {
                        display(result,place:place)
                            .overlay(alignment:.topLeading) {
                                Button { choosing=true } label: {
                                    Color.clear.frame(width:id == .radar ? 206 : 210,height:40).contentShape(Rectangle())
                                }.buttonStyle(.plain)
                                    .accessibilityLabel(orbitText("Konumu değiştir","Change location") + " · " + place.displayName)
                                    .help(orbitText("Konumu değiştir","Change location"))
                            }
                            .overlay(alignment:.topTrailing){refresh(place)}
                            .overlay(alignment:.topTrailing) {
                                if id != .radar {
                                    ForecastInfo(tile:tile,id:id,measurement:measurement).padding(.top,7).padding(.trailing,120)
                                }
                            }
                    } else {
                        VStack(spacing:10) {
                            if feed.error.isEmpty {ProgressView().controlSize(.small)}
                            else {Image(systemName:"exclamationmark.icloud").font(.title)}
                            Text(place.displayName).font(.system(size:18,weight:.semibold,design:.rounded)).lineLimit(1)
                            Text(feed.error.isEmpty ? orbitText("Yükleniyor…","Loading…") : feed.error)
                                .font(.callout).lineLimit(3).multilineTextAlignment(.center)
                            if !feed.loading && !feed.error.isEmpty {
                                Button(orbitText("Tekrar dene","Retry")){feed.load(id,place.coordinates)}
                                    .buttonStyle(.borderedProminent)
                            }
                            if !feed.loading {
                                Button(orbitText("Konumu düzenle","Edit location")){choosing=true}.buttonStyle(.borderless)
                            }
                        }.padding(16)
                    }
                } else {ForecastConnectFace(tile:tile,id:id)}
            }.frame(width:id.size.width,height:id.size.height)
            .popover(isPresented:$choosing) {
                ForecastSettings(tile:tile,id:id).frame(width:276).padding(16)
            }
            .background(MeterVisibility(visible:$visible))
            .onChange(of:visible,initial:true) {_,shown in
                if shown && !listening {
                    listening=true
                    feed.appear(id,place:tile.forecastPlace)
                } else if !shown && listening {
                    listening=false
                    feed.disappear()
                }
            }
            .onDisappear {
                if listening {listening=false;feed.disappear()}
            }
            .onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.didWakeNotification)) { _ in
                feed.resume()
            }
        }
    }

    @ViewBuilder private func display(_ result:ForecastResult,place:ForecastPlace?) -> some View {
        switch result {
        case .weather(let model):ForecastWeather(model:model,place:place,stale:place != nil && !feed.error.isEmpty).id(place?.coordinates)
        case .air(let data):
            ForecastAtmosphere(model:data,preview:tile.isPreview).id(place?.coordinates)
                .overlay(alignment:.topLeading) {
                    Label(place?.displayName ?? ForecastExamples.weather.place,systemImage:"location.fill")
                        .lineLimit(1).font(.system(size:14,weight:.semibold))
                        .frame(width:196,alignment:.leading).offset(x:16,y:13)
                }
        case .radar(let data):ForecastRadar(model:data,place:place)
        }
    }

    private var measurement:String? {
        guard id == .weather,let place=tile.forecastPlace,feed.location==place.coordinates,
              case .weather(let model)? = feed.value else{return nil}
        return model.measured?.label(year:true)
    }

    private func refresh(_ place:ForecastPlace) -> some View {
        let stale = !feed.error.isEmpty
        let stamp=id == .weather ? (measurement ?? ""):feed.stamp
        let state=id == .weather ? tile.forecastStateLabel:""
        return Button { feed.load(id,place.coordinates) } label: {
            pill(feed.loading ? "ellipsis" : stale ? "exclamationmark.triangle.fill" : "arrow.clockwise",
                 id == .weather ? state:feed.badge,stale:stale)
        }.buttonStyle(.plain).disabled(feed.loading)
            .help([stale ? orbitText("Tekrar dene","Retry"):orbitText("Yenile","Refresh"),state,stamp,feed.error].filter{!$0.isEmpty}.joined(separator:" · "))
            .accessibilityLabel(orbitText("Yenile","Refresh"))
            .accessibilityValue([state,stamp,feed.error].filter{!$0.isEmpty}.joined(separator:" · "))
    }

    private func pill(_ symbol:String,_ text:String,stale:Bool)->some View {
        HStack(spacing:5) {
            Image(systemName:symbol)
            if id != .radar {Text(text).monospacedDigit()}
        }.font(.system(size:10,weight:.semibold))
            .foregroundStyle(stale ? .yellow : .white)
            .padding(.horizontal,9).frame(height:id == .radar ? 28 : 22)
            .background(.black.opacity(id == .radar ? 0.55 : 0.23),in:Capsule())
            .padding(.trailing,id == .radar ? 10 : 15).padding(.top,id == .radar ? 10 : 9)
    }
}

private struct ForecastConnectFace:View {
    @ObservedObject var tile:Tile
    let id:PanelID
    @State private var place: ForecastPlace?
    private var icon:String {
        switch id {
        case .radar:return "dot.radiowaves.left.and.right"
        case .air:return "aqi.medium"
        default:return "cloud.sun.fill"
        }
    }
    private var name:String { id.name }
    var body:some View {
        ZStack {
            RadialGradient(colors:[Color.rgb(id == .air ? 0x39d8a4:0x62c6ff).opacity(0.32),.clear],center:.topLeading,startRadius:0,endRadius:id.size.width*0.8)
            VStack(spacing:id == .weather ? 14 : 9) {
                Image(systemName:icon).font(.system(size:id == .weather ? 37 : 27,weight:.medium))
                    .symbolRenderingMode(.palette).foregroundStyle(.white,Color.rgb(0xfee277))
                Text(name).font(.system(size:19,weight:.semibold,design:.rounded))
                PlaceChooser(current: place, capsule: true) { place = $0.place }
                    .frame(width: 182)
                if let place {
                    let service = ForecastSource.name(id)
                    let interval = OrbitFormat.current.minutes(ForecastSource.minutes(id))
                    Text(orbitText("Koordinatlar paylaşılır","Shares coordinates")+" · "+interval+"\n"+service)
                        .font(.system(size:11,weight:.medium)).foregroundStyle(.white.opacity(0.85))
                        .multilineTextAlignment(.center).lineLimit(3).lineSpacing(1)
                    Button {
                        tile.connectForecast(name:place.name,latitude:place.latitude,longitude:place.longitude)
                    } label:{
                        Label(orbitText("Bağlan","Connect"),systemImage:"arrow.clockwise")
                            .font(.system(size:13,weight:.semibold))
                            .foregroundStyle(.white).frame(width:146,height:32)
                            .background(Color.rgb(0x396bf2),in:Capsule())
                    }.buttonStyle(.plain)
                }
            }.padding(14)
        }
    }
}


private struct ForecastAtmosphere: View {
    let model: AtmosphereReading
    let preview:Bool
    private let green = Color.rgb(0x79D978)
    private let cyan = Color.rgb(0x56D2CC)
    private var tint: Color {
        switch model.index {
        case ...20: return cyan
        case 21...40: return green
        case 41...60: return .rgb(0xF4CE54)
        case 61...80: return .orange
        default: return .red
        }
    }
    @State private var selected: Int?
    @State private var details = false
    /// One column per hour of a day.
    private static let room = WidgetSize.square.content.width, step = room / 24
    private static let bars: CGFloat = 82

    private var particle: String {
        guard let selected else {return model.descriptors[0]}
        guard model.hours.indices.contains(selected), let value=model.hours[selected].particles else {return "–"}
        return SourceFormatting.number(value,format:.current)
    }

    private var hour: String {
        guard let selected,model.hours.indices.contains(selected) else {return orbitText("Şimdi","Now")}
        return ForecastLabels.clock(model.hours[selected].hour)
    }

    var body: some View {
        ZStack(alignment:.topLeading) {
            if details {
                detailView
            } else {
                overview
            }
            Group {
                Text(preview ? orbitText("Örnek veri","Example data"):"CAMS ENSEMBLE · Open-Meteo · CC BY 4.0")
                    .font(.system(size:10.5,weight:.medium)).foregroundStyle(.white.opacity(0.78))
                    .offset(x:18,y:283)
                Button {
                    details.toggle()
                } label: {
                    Text(details ? orbitText("Geri","Back") : orbitText("UV ve polen","UV and pollen"))
                        .font(.system(size:11.5,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                        .frame(width:116,height:23)
                        .background(.white.opacity(0.10),in:Capsule())
                }.buttonStyle(.plain).offset(x:186,y:278)
            }
        }
        .frame(width:WidgetSize.width,height:WidgetSize.width,alignment:.topLeading)
        .onChange(of:model.hours.map(\.hour)) {_,_ in selected=nil}
    }

    private var overview: some View {
        VStack(alignment:.leading,spacing:18) {
            HStack(spacing:14) {
                ZStack {
                    Circle().trim(from:0,to:0.75)
                        .stroke(.white.opacity(0.125),style:StrokeStyle(lineWidth:6,lineCap:.round))
                    Circle().trim(from:0,to:0.75*min(1,Double(model.index)/100))
                        .stroke(tint,style:StrokeStyle(lineWidth:6,lineCap:.round))
                        .readingChange(model.index)
                }.frame(width:96,height:96).rotationEffect(.degrees(135))
                .overlay {
                    VStack(spacing:0) {
                        Text(String(model.index)).font(.system(size:32,weight:.semibold,design:.rounded))
                        Text(orbitText("Avrupa AQI","EU AQI")).lineLimit(1).minimumScaleFactor(0.7)
                            .font(.system(size:10,weight:.medium)).foregroundStyle(.white.opacity(0.8))
                    }.frame(width:78)
                }
                .overlay(alignment:.bottom) {
                    Text(ForecastLabels.quality(model.description)).font(.system(size:12.5,weight:.semibold))
                        .lineLimit(1).minimumScaleFactor(0.72).frame(width:112).offset(y:7)
                }
                .frame(width:110)
                VStack(alignment:.leading,spacing:8) {
                    HStack {
                        Text("PM₂.₅")
                        Spacer()
                        Text(hour).foregroundStyle(.white.opacity(0.82))
                    }.font(.system(size:13,weight:.medium))
                    HStack(alignment:.firstTextBaseline,spacing:5) {
                        Text(particle).font(.system(size:27,weight:.semibold,design:.rounded))
                        Text("µg/m³").foregroundStyle(.white.opacity(0.82))
                    }
                    HStack(spacing:6) {
                        ForEach(1..<4,id:\.self) {i in
                            Text(["PM₁₀","O₃","NO₂"][i-1]).foregroundStyle(.white.opacity(0.82))
                            Text(model.descriptors[i])
                        }
                    }.font(.system(size:11)).lineLimit(1).minimumScaleFactor(0.7)
                }.font(.system(size:12)).monospacedDigit()
            }
            hourPlot
        }.frame(width:Self.room).offset(x:16,y:46)
    }

    private var hourPlot: some View {
        let limit = max(1, model.hours.compactMap(\.particles).max() ?? 0)
        let midnight = model.hours.indices.dropFirst().first { model.hours[$0].hour.hasPrefix("00:") }
        return HStack(spacing: 0) {
            ForEach(model.hours.indices, id: \.self) { index in
                particleColumn(index, limit: limit)
            }
        }
        .overlay(alignment: .topLeading) {
            if let selected, model.hours.indices.contains(selected) {
                Capsule().fill(.white).frame(width: 10, height: 2)
                    .offset(x: 1 + Self.step * CGFloat(selected), y: -5)
                    .readingChange(selected)
            }
        }
        .overlay(alignment: .bottomLeading) {
            if let midnight {
                Text(orbitText("Yarın","Tomorrow")).font(.system(size: 10.5, weight: .medium))
                    .lineLimit(1).fixedSize().foregroundStyle(.white.opacity(0.83))
                    .offset(x: min(Self.room - 44, CGFloat(midnight) * Self.step), y: 14)
            }
        }
        .frame(width:Self.room,height:Self.bars+16,alignment:.leading)
    }

    private func particleColumn(_ index: Int, limit: Double) -> some View {
        let slot = model.hours[index]
        let chosen = selected == index
        let value = slot.particles.map { SourceFormatting.number($0, format:.current)+" µg/m³" } ?? "–"
        return ForecastSelection(preview: preview) { selected = index } label: {
            VStack(spacing: 0) {
                ZStack(alignment: .bottom) {
                    if let amount = slot.particles {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(chosen ? Color.white : cyan.opacity(0.86))
                            .frame(width: chosen ? 11 : 8, height: max(0,Self.bars*amount/limit))
                    } else {
                        Text("–").foregroundStyle(.white.opacity(0.82))
                    }
                }.frame(width: Self.step,height: Self.bars,alignment: .bottom)
                Text(index%3 == 0 ? RainWindow.tick(slot.hour) : "")
                    .lineLimit(1).fixedSize().font(.system(size: 11,weight: .medium))
                    .frame(width: Self.step,height: 16)
            }.background(chosen ? Color.white.opacity(0.12) : Color.clear, in: RoundedRectangle(cornerRadius:4))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(chosen ? .isSelected : [])
            .accessibilityLabel(ForecastLabels.clock(slot.hour)+" · PM₂.₅ · "+value)
            .help(ForecastLabels.clock(slot.hour)+" · "+value)
    }

    private var detailView:some View {
        VStack(alignment:.leading,spacing:10) {
            Label("UV · "+ForecastLabels.ultraviolet(model),systemImage:"sun.max.fill")
                .font(.system(size:16,weight:.semibold))
            Divider()
            HStack {
                Text(orbitText("Polen","Pollen"))
                Spacer()
                Text(orbitText("tane/m³","grains/m³"))
            }.font(.system(size:12,weight:.medium)).foregroundStyle(.secondary)
            ForEach(0..<3,id:\.self) {i in
                HStack {
                    Text([orbitText("Huş","Birch"),orbitText("Çimen","Grass"),orbitText("Kızılağaç","Alder")][i])
                    Spacer()
                    Text(model.pollen[i]).monospacedDigit()
                }
            }
        }.frame(width:Self.room).offset(x:16,y:58)
    }
}


struct ForecastRange: View {
    let low: Int, high: Int, minValue:Int, maxValue:Int
    var current: Int?
    static func bounds(low:Int, high:Int, min:Int, max:Int) -> ClosedRange<Double> {
        let span = Double(max-min)
        guard span > 0 else { return 0...1 }
        let start = Swift.min(1,Swift.max(0,Double(low-min)/span))
        return start...Swift.max(start,Swift.min(1,Double(high-min)/span))
    }
    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width, h = geo.size.height
            let area = Self.bounds(low:low,high:high,min:minValue,max:maxValue)
            let bar = min(width,max(h,width*(area.upperBound-area.lowerBound)))
            Capsule().fill(.white.opacity(0.17))
            Capsule().fill(LinearGradient(colors:[Color.rgb(0x59CCED),Color.rgb(0x8BE1D0),Color.rgb(0xFFE46C)],startPoint:.leading,endPoint:.trailing))
                .frame(width:bar).offset(x:min(width-bar,width*area.lowerBound))
            if let current {
                let pos = Double(current-minValue)/Double(max(1,maxValue-minValue))
                Circle().fill(.white).frame(width:h+1,height:h+1)
                    .shadow(color:.black.opacity(0.32),radius:1).position(x:width*min(1,max(0,pos)),y:h/2)
            }
        }.accessibilityHidden(true)
    }
}

private struct ForecastWeather: View {
    let model: WeatherReading
    let place: ForecastPlace?
    var stale=false
    @State private var selection = 0
    private var index: Int { model.hours.indices.contains(selection) ? selection : 0 }
    private var active: ForecastHour { model.hours[index] }
    private func slot(_ hour:String)->String {
        guard stale,hour == "Now",let time=model.measured else{return hour}
        return OrbitFormat.current.time(time.instant,zone:time.zone,twelveHour:false)
    }
    private var perceived:String {
        guard place != nil else{return orbitText("Hissedilen \(model.feels)°","Feels like \(model.feels)°")}
        guard let temperature=active.feels else{return orbitText("Hissedilen –","Feels like –")}
        return orbitText("Hissedilen \(temperature)°","Feels like \(temperature)°")
    }
    private var window: [(hour:String,mm:Double?)] {Array(model.hourlyRain.prefix(model.hours.count))}
    private var summary:String {RainWindow.summary(hours:window.map(\.hour),amounts:window.map(\.mm))}

    private enum Page: Int, CaseIterable { case week, trend, sun }
    @State private var page = Page.week
    private var pageName: String {
        switch page {
        case .week: return orbitText("7 gün","7 days")
        case .trend: return orbitText("Sıcaklık","Temperature")
        case .sun: return orbitText("Güneş","Sun")
        }
    }

    var body: some View {
        ZStack(alignment:.topLeading) {
            if (50...69).contains(active.icon) || (80...82).contains(active.icon) {
                ForecastDrops()
            }
            VStack(alignment:.leading,spacing:0) {
                HStack(spacing:5) {
                    Image(systemName:"location.fill").font(.system(size:12)).foregroundStyle(Color.rgb(0x3980ED))
                    Text(place?.displayName ?? model.place).font(.system(size:14.5,weight:.semibold)).lineLimit(1)
                }.frame(width:158,height:20,alignment:.leading)
                now.frame(height:66).padding(.top,2)
                Text(summary).font(.system(size:12.5,weight:.semibold)).foregroundStyle(Color.rgb(0xCDE7FF))
                    .lineLimit(1).minimumScaleFactor(0.76).frame(height:22)
                HStack(spacing:5) {
                    ForEach(model.hours.indices,id:\.self) { i in hourlyCell(i) }
                }
                Spacer(minLength:6)
                Button {
                    page = Page(rawValue:(page.rawValue+1)%Page.allCases.count) ?? .week
                } label: {
                    VStack(spacing:0) {
                        Group {
                            switch page {
                            case .week: weeklyColumns
                            case .trend:
                                ForecastGraph(values:model.temperatures,captions:model.times.map {RainWindow.tick(slot($0))},selection:index)
                            case .sun: ForecastSun(model:model)
                            }
                        }.frame(maxWidth:.infinity).frame(height:70)
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain).allowsHitTesting(place != nil)
                    .accessibilityLabel(pageName)
                    .accessibilityHint(orbitText("Sonraki görünümü gösterir","Shows the next view"))
                    .help(orbitText("Hafta, sıcaklık ve güneş arasında geç","Switch between the week, temperature and sun"))
                footer
            }.frame(width:WidgetSize.square.content.width,height:WidgetSize.width-26,alignment:.topLeading)
                .padding(.horizontal,WidgetSize.inset).padding(.top,13)
        }.frame(width:WidgetSize.width,height:WidgetSize.width,alignment:.topLeading)
            .onChange(of:model.hours.map { ($0.cityTime?.day ?? "")+$0.name }) {_,_ in selection=0}
    }

    private var now: some View {
        HStack(spacing:6) {
            Text("\(active.degrees)°").monospacedDigit().font(.system(size:56,weight:.semibold,design:.rounded))
                .lineLimit(1).minimumScaleFactor(0.7).frame(width:104,alignment:.leading)
            ForecastCloud(code:active.icon,night:active.night)
            VStack(alignment:.leading,spacing:4) {
                Text(index == 0 ? ForecastLabels.condition(model.condition) : model.hourLabel(at:index))
                    .font(.system(size:13.5,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.75)
                Text(perceived).lineLimit(1).minimumScaleFactor(0.75)
                HStack(spacing:4) {
                    if let range=model.range(at:index) {
                        Text("\(range.lowerBound)°")
                        ForecastRange(low:range.lowerBound,high:range.upperBound,minValue:range.lowerBound,
                                      maxValue:range.upperBound,current:active.degrees).frame(height:5)
                        Text("\(range.upperBound)°")
                    } else {Text("–").frame(maxWidth:.infinity)}
                }.monospacedDigit()
            }.font(.system(size:12,weight:.medium)).foregroundStyle(.white.opacity(0.85))
                .frame(maxWidth:.infinity,alignment:.leading)
        }
    }

    private var footer: some View {
        HStack(spacing:6) {
            if place != nil {
                Link(destination:URL(string:"https://open-meteo.com/")!) {
                    Text("Open-Meteo").underline().contentShape(Rectangle())
                }.buttonStyle(.plain)
                if let source=model.measured {
                    Text(source.label(year:true)).monospacedDigit()
                        .accessibilityLabel(orbitText("Veri zamanı","Data time")+" · "+source.label(year:true))
                }
            } else {
                Text(pageName)
            }
            Spacer(minLength:4)
            HStack(spacing:4) {
                ForEach(Page.allCases,id:\.self) { option in
                    Capsule().fill(.white.opacity(option == page ? 0.9 : 0.28))
                        .frame(width:option == page ? 12 : 5,height:5)
                }
            }.accessibilityHidden(true).padding(.trailing,8)
        }.font(.system(size:10.5,weight:.medium)).foregroundStyle(.white.opacity(0.85))
            .lineLimit(1).minimumScaleFactor(0.85).padding(.leading,8).frame(height:18)
    }

    private func hourlyCell(_ i:Int) -> some View {
        let hour=model.hours[i]
        let rain=model.rain(at:i)
        let amount=RainWindow.amount(rain)
        let label=model.hourLabel(at:i,stale:stale)
        let shape=RoundedRectangle(cornerRadius:14,style:.continuous)
        return ForecastSelection(preview:place==nil) { selection=i } label: {
            VStack(spacing:0) {
                Text(ForecastLabels.clock(slot(hour.name),compact:true)).lineLimit(1).minimumScaleFactor(0.78)
                    .font(.system(size:12,weight:.medium))
                    .foregroundStyle(.white.opacity(i == index ? 0.96 : 0.75)).frame(height:18)
                ForecastIcon(code:hour.icon,night:hour.night).frame(width:22,height:22)
                Text("\(hour.degrees)°").font(.system(size:15.5,weight:.medium,design:.rounded)).frame(height:20)
                HStack(spacing:2) {
                    if i == index,let rain,rain > 0 {
                        Image(systemName:"drop.fill").font(.system(size:9)).foregroundStyle(Color.rgb(0x91E3FF))
                    }
                    Text(amount).lineLimit(1).minimumScaleFactor(0.8).font(.system(size:11,weight:.semibold))
                }.foregroundStyle(.white.opacity(0.9)).frame(height:16)
                    .readingChange(i == index)
            }
            .monospacedDigit().padding(.horizontal,2).frame(maxWidth:.infinity).frame(height:80)
            .background(i == index ? Color.rgb(0x84C9FF).opacity(0.19) : .white.opacity(0.054),in:shape)
            .overlay {
                shape.strokeBorder(i == index ? Color.rgb(0x91E3FF):.white.opacity(0.15),lineWidth:i == index ? 1.7:1)
                    .readingChange(i == index)
            }
            .contentShape(shape)
        }.buttonStyle(.plain).accessibilityLabel("\(label) · \(hour.degrees)° · \(amount)")
            .accessibilityAddTraits(i == index ? .isSelected : [])
            .help("\(label) · \(hour.degrees)° · \(amount)")
    }

    private var weeklyColumns: some View {
        let lower = model.days.map(\.low).min() ?? 0
        let upper = model.days.map(\.high).max() ?? 1
        return HStack(spacing:0) {
            ForEach(model.days.indices,id:\.self) { i in
                let day = model.days[i]
                VStack(spacing:3) {
                    Text(ForecastLabels.weekday(day.name)).foregroundStyle(.white.opacity(0.78))
                    ForecastIcon(code:day.icon).frame(width:19,height:16)
                    Text("\(day.high)°").fontWeight(.semibold)
                    ForecastRange(low:day.low,high:day.high,minValue:lower,maxValue:upper).frame(width:28,height:4)
                    Text("\(day.low)°").foregroundStyle(.white.opacity(0.78))
                }.font(.system(size:11.5,weight:.medium)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
                    .frame(maxWidth:.infinity).accessibilityElement(children:.combine)
            }
        }
    }
}

private struct ForecastDrops: View {
    var body: some View {
        Canvas { context, size in
            for i in 1...62 {
                let x = CGFloat((i*271)%Int(size.width-15))+7, y = CGFloat((i*i*41)%Int(size.height-29))+3
                var stroke = Path()
                stroke.move(to:.init(x:x,y:y))
                stroke.addLine(to:.init(x:x-2,y:y+CGFloat(i%11)+8))
                context.stroke(stroke,with:.color(.white.opacity(i%4 == 0 ? 0.13 : 0.08)),lineWidth:0.66)
                if i.isMultiple(of:3) {
                    let dot = CGRect(x:x,y:y,width:3 + CGFloat(i%4),height:5 + CGFloat(i%4))
                    context.fill(Path(ellipseIn:dot),with:.linearGradient(.init(colors:[.black.opacity(0.1),.white.opacity(0.27)]),startPoint:dot.origin,endPoint:.init(x:dot.midX,y:dot.maxY)))
                }
            }
        }.allowsHitTesting(false)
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
            .foregroundStyle(code == 0 ? Color.yellow : .white,code <= 2 ? Color.yellow : Color.rgb(0x91D7FF),Color.yellow)
            .accessibilityHidden(true)
    }
}

private struct ForecastGraph: View {
    let values:[Double], captions:[String]
    let selection:Int
    var body: some View {
        ZStack(alignment:.topLeading) {
            let high = values.max() ?? 1
            let low = values.min() ?? 0
            Canvas { context, size in
                let points:[CGPoint] = values.enumerated().map { i,v in
                    let px = 5 + CGFloat(i) / CGFloat(max(1,values.count-1)) * 276
                    let py = 10 + 28 * (high-v) / max(1,high-low)
                    return CGPoint(x:px,y:py)
                }
                guard let p = points.first else { return }
                var line = Path()
                line.move(to:p)
                for i in 1..<points.count {
                    let previous = points[i-1], current = points[i]
                    let middle = (current.x + previous.x) * 0.5
                    line.addCurve(to:current,control1:.init(x:middle,y:previous.y),control2:.init(x:middle,y:current.y))
                }
                let color = GraphicsContext.Shading.linearGradient(.init(colors:[Color.rgb(0xA7DEFF),Color.rgb(0x68D5DF),Color.rgb(0xFDE85F)]),startPoint:.zero,endPoint:.init(x:235,y:0))
                context.stroke(line,with:color,style:.init(lineWidth:2.25,lineCap:.round))
                let point=points.indices.contains(selection) ? points[selection]:p
                context.fill(Path(ellipseIn:.init(x:point.x-3,y:point.y-3,width:6,height:6)),with:.color(.white))
            }.frame(height:45)
            Text("\(Int(high.rounded()))°").offset(x:25,y:-6)
            Text("\(Int(low.rounded()))°").offset(x:246,y:21)
            HStack(spacing:0) {
                ForEach(captions.indices,id:\.self) { i in
                    Text(captions[i]).foregroundStyle(.white.opacity(0.65))
                    if i+1 < captions.count { Spacer() }
                }
            }.offset(x:0,y:49)
        }.font(.system(size:10.5,weight:.medium)).monospacedDigit().frame(height:64,alignment:.topLeading)
    }
}

private struct ForecastSun: View {
    let model:WeatherReading
    var body: some View {
        ZStack(alignment:.topLeading) {
            Canvas { context, size in
                func position(_ t:Double) -> CGPoint {
                    CGPoint(x:8 + t*272, y:49 - sin(t * .pi)*42)
                }
                func line(_ t: Double) -> Path {
                    Path { p in
                        p.move(to:position(0))
                        for i in 1...72 { p.addLine(to:position(t*Double(i)/72)) }
                    }
                }
                context.stroke(line(1),with:.color(.white.opacity(0.27)),style:.init(lineWidth:1.6,lineCap:.round,dash:[3,4]))
                var horizon = Path()
                horizon.move(to:position(0)); horizon.addLine(to:position(1))
                context.stroke(horizon,with:.color(.white.opacity(0.26)),lineWidth:1.25)
                if let at = model.sun {
                    context.stroke(line(at),with:.color(.orange),style:.init(lineWidth:2.7,lineCap:.round))
                    let p = position(at)
                    context.fill(Path(ellipseIn:.init(x:p.x-5.7,y:p.y-5.7,width:11.4,height:11.4)),with:.color(.rgb(0xFFD04E)))
                }
            }.frame(height:56)
            HStack {
                Label(ForecastLabels.clock(model.rise),systemImage:"sunrise.fill")
                Spacer()
                Label(ForecastLabels.clock(model.set),systemImage:"sunset.fill")
            }.lineLimit(1).minimumScaleFactor(0.85).monospacedDigit().font(.system(size:11.5,weight:.medium)).padding(.horizontal,4).offset(y:54)
        }.frame(height:70,alignment:.topLeading)
    }
}

struct ForecastInfo:View {
    var tile:Tile?=nil
    var id:PanelID = .weather
    var measurement:String?=nil
    @State private var open=false
    @State private var changing=false
    var body:some View {
        Button {open.toggle()} label:{
            Image(systemName:"info.circle").font(.system(size:16,weight:.medium))
                .frame(width:26,height:26).contentShape(Circle())
        }.buttonStyle(.plain)
            .help(orbitText("Tahmin ve kaynak","Forecast and source"))
            .accessibilityLabel(ForecastSource.name(id)+" · "+orbitText("Tahmin ve kaynak","Forecast and source"))
            .popover(isPresented:$open) {
                VStack(alignment:.leading,spacing:12) {
                    if let tile,!tile.isPreview {
                        Text(tile.forecastPlace?.displayName ?? orbitText("Konum","Location")).font(.headline)
                        if let measurement {
                            LabeledContent(orbitText("Veri zamanı","Data time"),value:measurement)
                        } else if !tile.forecasts.stamp.isEmpty {
                            LabeledContent(orbitText("Güncellendi","Updated"),value:tile.forecasts.stamp)
                        }
                        HStack {
                            Button(orbitText("Konumu değiştir","Change location")){changing=true}
                                .popover(isPresented:$changing) {
                                    ForecastSettings(tile:tile,id:id).frame(width:276).padding(16)
                                }
                            Button(orbitText("Yenile","Refresh")){
                                if let place=tile.forecastPlace {tile.forecasts.load(id,place.coordinates)}
                                open=false
                            }.disabled(tile.forecasts.loading)
                        }
                        Divider()
                    }
                    HStack {
                        Link("Open-Meteo",destination:URL(string:"https://open-meteo.com/")!)
                        if id == .air {Link("CAMS ENSEMBLE",destination:URL(string:"https://open-meteo.com/en/docs/air-quality-api")!)}
                        Link("CC BY 4.0",destination:URL(string:"https://creativecommons.org/licenses/by/4.0/")!)
                    }
                    Text(orbitText("Veriler yuvarlanarak grafikle gösterilir.","Values are rounded and charted."))
                        .foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                }.frame(width:252,alignment:.leading).padding(16).foregroundStyle(.primary).buttonStyle(.automatic)
            }
    }
}
