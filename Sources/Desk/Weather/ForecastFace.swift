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
    @State private var listening=false
    @ObservedObject var feed:ForecastSession
    init(tile:Tile,id:PanelID){self.tile=tile;self.id=id;self.feed=tile.forecasts}
    var body:some View {
        if id == .desk {ForecastDesk()}
        else if tile.isPreview {
            // Gallery and screenshot models are never used by a placed tile.
            display(ForecastResult.example(id),place:nil)
        } else {
            ZStack {
                if let place=tile.forecastPlace {
                    if let result=feed.value,feed.location == place.coordinates {
                        display(result,place:place)
                            .overlay(alignment:.topLeading) {
                                Button { tile.desktop?.show(tile) } label: {
                                    Color.clear.frame(width:206,height:43).contentShape(Rectangle())
                                }.buttonStyle(.plain)
                                    .accessibilityLabel(orbitText("Konumu değiştir","Change location") + " · " + place.displayName)
                                    .help(orbitText("Konumu değiştir","Change location"))
                            }
                            .overlay(alignment:.topTrailing){refresh(place)}
                            .overlay(alignment:.topTrailing) {
                                if id != .radar {
                                    ForecastInfo(tile:tile,id:id).padding(.top,7).padding(.trailing,100)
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
                                Button(orbitText("Yeniden dene","Retry")){feed.load(id,place.coordinates)}
                                    .buttonStyle(.borderedProminent)
                            }
                            Button(orbitText("Konumu düzenle","Edit location")){tile.desktop?.show(tile)}.buttonStyle(.borderless)
                        }.padding(16)
                    }
                } else {ForecastConnectFace(tile:tile,id:id)}
            }.frame(width:id.size.width,height:id.size.height)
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
        case .weather(let model):ForecastWeather(model:model,place:place).id(feed.updated)
        case .air(let data):
            ForecastAtmosphere(model:data)
                .overlay(alignment:.topLeading) {
                    if let place {
                        Text(place.displayName).lineLimit(1).font(.system(size:11,weight:.semibold))
                            .frame(width:167).offset(x:20,y:10)
                    }
                }
        case .radar(let data):ForecastRadar(model:data,place:place)
        }
    }

    private func refresh(_ place:ForecastPlace) -> some View {
        let stale = !feed.error.isEmpty
        return Button { feed.load(id,place.coordinates) } label: {
            HStack(spacing:5) {
                Image(systemName:feed.loading ? "ellipsis" : stale ? "exclamationmark.triangle.fill" : "arrow.clockwise")
                if id != .radar {
                    Text(stale ? orbitText("Eski","Stale") : feed.stamp).monospacedDigit()
                }
            }.font(.system(size:10,weight:.semibold))
                .foregroundStyle(stale ? .yellow : .white)
                .padding(.horizontal,9).frame(height:id == .radar ? 28 : 22)
                .background(.black.opacity(id == .radar ? 0.55 : 0.23),in:Capsule())
        }.buttonStyle(.plain).disabled(feed.loading)
            .help([orbitText("Yenile","Refresh"),feed.stamp,feed.error].filter{!$0.isEmpty}.joined(separator:" · "))
            .accessibilityLabel(orbitText("Yenile","Refresh"))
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
    private var name:String {
        switch id {
        case .radar:return orbitText("Yağış radarı","Rain radar")
        case .air:return orbitText("Hava kalitesi","Air quality")
        default:return orbitText("Hava durumu","Weather")
        }
    }
    var body:some View {
        ZStack {
            RadialGradient(colors:[Color.rgb(id == .air ? 0x39d8a4:0x62c6ff).opacity(0.32),.clear],center:.topLeading,startRadius:0,endRadius:id.size.width*0.8)
            VStack(spacing:id == .weather ? 14 : 9) {
                Image(systemName:icon).font(.system(size:id == .weather ? 37 : 27,weight:.medium))
                    .symbolRenderingMode(.palette).foregroundStyle(.white,Color.rgb(0xfee277))
                Text(name).font(.system(size:19,weight:.semibold,design:.rounded))
                PlaceChooser(current: place, capsule: true) { place = $0.place }
                    .frame(width: 182)
                Text(orbitText("Koordinatlar paylaşılır","Shares coordinates")+" · "+String(ForecastSource.minutes(id))+orbitText(" dk"," min")+"\n"+ForecastSource.name(id))
                    .font(.system(size:11,weight:.medium)).foregroundStyle(.white.opacity(0.85))
                    .multilineTextAlignment(.center).lineLimit(3).lineSpacing(1)
                Button {
                    guard let place else { return }
                    tile.connectForecast(name:place.name,latitude:place.latitude,longitude:place.longitude)
                } label:{
                    Label(orbitText("Bağlan","Connect"),systemImage:"arrow.clockwise")
                        .font(.system(size:13,weight:.semibold))
                        .foregroundStyle(.white).frame(width:146,height:32)
                        .background(Color.rgb(0x396bf2),in:Capsule())
                }.buttonStyle(.plain).disabled(place == nil).opacity(place == nil ? 0.5 : 1)
            }.padding(14)
        }
    }
}


private struct ForecastAtmosphere: View {
    let model: AtmosphereReading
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
    var body: some View {
        ZStack(alignment:.topLeading) {
            ZStack {
                Circle().trim(from:0,to:0.75)
                    .stroke(.white.opacity(0.125),style:StrokeStyle(lineWidth:6.8,lineCap:.round))
                Circle().trim(from:0,to:0.75 * min(1, Double(model.index)/100))
                    .stroke(tint,style:StrokeStyle(lineWidth:6.8,lineCap:.round))
            }.frame(width:146,height:146).rotationEffect(.degrees(135)).position(x:104,y:105)
            Text(String(model.index)).font(.system(size:44,weight:.semibold,design:.rounded))
                .monospacedDigit().position(x:104,y:97)
            Text("AQI").font(.system(size:12.5,weight:.medium)).foregroundStyle(.white.opacity(0.77)).position(x:104,y:127)
            Text(model.description).font(.system(size:16,weight:.semibold)).position(x:104,y:198)
            Text("EU AQI").font(.system(size:12.5,weight:.medium)).foregroundStyle(.white.opacity(0.75)).position(x:104,y:222)
            Text("µg/m³").font(.system(size:11,weight:.medium)).foregroundStyle(.white.opacity(0.68)).offset(x:201,y:18)
            ForEach(0..<4,id:\.self) { i in
                HStack(spacing:4) {
                    Circle().fill(i == 2 ? green : cyan).frame(width:6,height:6)
                    Text(["PM2.5","PM10","O₃","NO₂"][i]).foregroundStyle(.white.opacity(0.75))
                    Text(model.descriptors[i]).monospacedDigit()
                }.font(.system(size:13,weight:.medium))
                    .offset(x:i.isMultiple(of:2) ? 201 : 287, y:i < 2 ? 37 : 62)
            }
            HStack(alignment:.bottom,spacing:1.45) {
                ForEach(model.history.indices,id:\.self) { i in
                    let sample = model.history[i] ?? 0
                    RoundedRectangle(cornerRadius:1.5)
                        .fill(sample > 60 ? .orange : sample > 40 ? Color.rgb(0xF5C544) : green)
                        .frame(width:5.25,height:min(47,max(0,sample*0.98)))
                }
            }.frame(width:164,height:48,alignment:.bottomLeading).offset(x:201,y:87)
            HStack(spacing:5) {
                Image(systemName:"sun.max.fill").foregroundStyle(Color.rgb(0xFFAE45)).font(.system(size:11))
                Text("UV").foregroundStyle(.white.opacity(0.77))
                Text(model.ultraviolet).monospacedDigit()
            }.font(.system(size:13,weight:.medium)).offset(x:198,y:148)
            ForEach(0..<3,id:\.self) { i in
                HStack(spacing:5) {
                    Circle().fill([Color.rgb(0xF6D158),green,.white.opacity(0.28)][i]).frame(width:6,height:6)
                    Text(["Birch","Grass","Alder"][i]).foregroundStyle(.white.opacity(0.76))
                    Text(model.pollen[i]).monospacedDigit()
                }.font(.system(size:13,weight:.medium)).offset(x:201,y:172+CGFloat(i)*23)
            }
        }
        .frame(width:386,height:252)
        .accessibilityElement(children:.combine)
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
            Capsule().fill(.white.opacity(0.17))
            Capsule().fill(LinearGradient(colors:[Color.rgb(0x59CCED),Color.rgb(0x8BE1D0),Color.rgb(0xFFE46C)],startPoint:.leading,endPoint:.trailing))
                .frame(width:max(h,width*(area.upperBound-area.lowerBound))).offset(x:width*area.lowerBound)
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
    @State private var selection = 0
    private var index: Int { model.hours.indices.contains(selection) ? selection : 0 }
    private var active: ForecastHour { model.hours[index] }
    private var perceived:String {
        guard place != nil else{return "Feels like \(model.feels)°"}
        guard let temperature=active.feels else{return orbitText("Hissedilen –","Feels like –")}
        return orbitText("Hissedilen \(temperature)°","Feels like \(temperature)°")
    }
    private var summary:String {
        if index != 0 {return active.name + ":00"}
        guard place != nil else{return model.condition}
        let captions=["Clear sky":"Açık","Partly cloudy":"Parçalı bulutlu","Overcast":"Kapalı",
                      "Fog":"Sis","Snow":"Kar","Thunderstorms":"Gök gürültülü","Rain":"Yağmur"]
        return orbitText(captions[model.condition] ?? model.condition,model.condition)
    }
    var body: some View {
        ZStack(alignment:.topLeading) {
            if (50...69).contains(active.icon) || (80...82).contains(active.icon) {
                ForecastDrops()
            }
            Rectangle().fill(.white.opacity(0.17)).frame(width:1,height:331).offset(x:277,y:15)
            HStack(spacing:5) {
                Image(systemName:"location.fill").font(.system(size:12)).foregroundStyle(Color.rgb(0x3980ED))
                Text(place?.displayName ?? model.place).font(.system(size:14.5,weight:.semibold)).lineLimit(1)
            }.frame(width:189,alignment:.leading).offset(x:16,y:17)
            Text(summary)
                .font(.system(size:13,weight:.medium)).foregroundStyle(.white.opacity(0.80)).offset(x:16,y:43)
            ForecastCloud(code:active.icon,night:active.night).position(x:242,y:52)
            Text("\(active.degrees)°").monospacedDigit().font(.system(size:69,weight:.semibold,design:.rounded))
                .frame(width:222,height:87,alignment:.leading).offset(x:11,y:48)
            HStack(spacing:5) {
                Text(perceived).lineLimit(1).minimumScaleFactor(0.8).frame(width:103,alignment:.leading)
                Text("\(model.minimum)°")
                ForecastRange(low:model.minimum, high:model.maximum, minValue:model.minimum,
                              maxValue:model.maximum,current:active.degrees).frame(height:5)
                Text("\(model.maximum)°")
            }.monospacedDigit().font(.system(size:12,weight:.medium)).foregroundStyle(.white.opacity(0.78))
                .frame(width:245).offset(x:16,y:142)
            HStack(spacing:5) {
                Image(systemName:"umbrella.fill").font(.system(size:11)).foregroundStyle(Color.rgb(0x73D8FF))
                Text(model.rainMessage).font(.system(size:12.5,weight:.medium)).foregroundStyle(Color.rgb(0xCDE7FF))
                Spacer(minLength:2)
                ForecastRainBars(samples:model.intensities).frame(width:87,height:15)
            }.frame(width:245,height:20).offset(x:16,y:164)
            HStack(spacing:5) {
                ForEach(model.hours.indices,id:\.self) { i in
                    hourlyCell(i)
                }
            }.offset(x:16,y:192)
            ForecastGraph(values:model.temperatures, captions:model.times).offset(x:16,y:286)
            Text(place == nil ? "FORECAST" : orbitText("TAHMİN","FORECAST")).font(.system(size:10,weight:.semibold)).tracking(1.22)
                .foregroundStyle(.white.opacity(0.73)).offset(x:292,y:17)
            weeklyRows
            ForecastSun(model:model).offset(x:290,y:267)
        }.frame(width:486,height:361)
    }

    private func hourlyCell(_ i:Int) -> some View {
        let hour = model.hours[i]
        let shape = RoundedRectangle(cornerRadius:14,style:.continuous)
        return Button { selection = i } label: {
            VStack(spacing:0) {
                Text(i==0 && place != nil ? orbitText("Şimdi","Now"):hour.name).font(.system(size:12,weight:.medium))
                    .foregroundStyle(.white.opacity(i == index ? 0.96 : 0.75)).frame(height:26)
                ForecastIcon(code:hour.icon,night:hour.night).frame(width:23,height:24)
                Text("\(hour.degrees)°").font(.system(size:15.5,weight:.medium,design:.rounded)).frame(height:25)
            }
            .monospacedDigit().frame(width:45,height:83)
            .background(i == index ? Color.rgb(0x94B3FF).opacity(0.26) : .white.opacity(0.054),in:shape)
            .overlay(shape.strokeBorder(.white.opacity(i == index ? 0.32 : 0.12),lineWidth:0.95))
            .contentShape(shape)
        }.buttonStyle(.plain).accessibilityLabel("\(hour.name) · \(hour.degrees)°")
            .accessibilityAddTraits(i == index ? .isSelected : [])
    }
    private var weeklyRows: some View {
        let lower = model.days.map(\.low).min() ?? 0
        let upper = model.days.map(\.high).max() ?? 1
        return VStack(spacing:0) {
            ForEach(model.days.indices,id:\.self) { i in
                let day = model.days[i]
                HStack(spacing:0) {
                    Text(day.name).frame(width:33,alignment:.leading)
                    ForecastIcon(code:day.icon).frame(width:16,height:15)
                    Text("\(day.low)°").frame(width:30)
                    ForecastRange(low:day.low,high:day.high,minValue:lower,maxValue:upper).frame(width:67,height:11)
                    Text("\(day.high)°").frame(width:31,alignment:.trailing)
                }.font(.system(size:11.5,weight:.medium)).monospacedDigit().frame(width:177,height:28.25)
                    .accessibilityElement(children:.combine)
            }
        }.offset(x:292,y:32)
    }
}

private struct ForecastDrops: View {
    var body: some View {
        Canvas { context, size in
            for i in 1...62 {
                let x = CGFloat((i*271)%471)+7, y = CGFloat((i*i*41)%332)+3
                var stroke = Path()
                stroke.move(to:.init(x:x,y:y))
                stroke.addLine(to:.init(x:x-2,y:y+CGFloat(i%11)+8))
                context.stroke(stroke,with:.color(.white.opacity(i%4 == 0 ? 0.13 : 0.08)),lineWidth:0.66)
                if i.isMultiple(of:3) {
                    let dot = CGRect(x:x,y:y,width:3 + CGFloat(i%4),height:5 + CGFloat(i%4))
                    context.fill(Path(ellipseIn:dot),with:.linearGradient(.init(colors:[.black.opacity(0.1),.white.opacity(0.27)]),startPoint:dot.origin,endPoint:.init(x:dot.midX,y:dot.maxY)))
                }
            }
        }.frame(width:486,height:361).allowsHitTesting(false)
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

private struct ForecastRainBars: View {
    let samples:[Double]
    var body: some View {
        HStack(alignment:.bottom,spacing:1.8) {
            ForEach(samples.indices,id:\.self) { i in
                Capsule().fill(samples[i] > 0 ? Color.rgb(0x66D7FA) : .white.opacity(0.22))
                    .frame(height:max(2,14*min(1,samples[i])))
            }
        }.accessibilityHidden(true)
    }
}

private struct ForecastGraph: View {
    let values:[Double], captions:[String]
    var body: some View {
        ZStack(alignment:.topLeading) {
            let high = values.max() ?? 1
            let low = values.min() ?? 0
            Canvas { context, size in
                let points:[CGPoint] = values.enumerated().map { i,v in
                    let px = 5 + CGFloat(i) / CGFloat(max(1,values.count-1)) * 233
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
                context.fill(Path(ellipseIn:.init(x:p.x-3,y:p.y-3,width:6,height:6)),with:.color(.white))
            }.frame(width:245,height:45)
            Text("\(Int(high.rounded()))°").offset(x:25,y:-6)
            Text("\(Int(low.rounded()))°").offset(x:205,y:21)
            HStack(spacing:0) {
                ForEach(captions.indices,id:\.self) { i in
                    Text(captions[i]).foregroundStyle(.white.opacity(0.65))
                    if i+1 < captions.count { Spacer() }
                }
            }.frame(width:241).offset(x:0,y:49)
        }.font(.system(size:10.5,weight:.medium)).monospacedDigit().frame(width:245,height:62,alignment:.topLeading)
    }
}

private struct ForecastSun: View {
    let model:WeatherReading
    var body: some View {
        ZStack(alignment:.topLeading) {
            Canvas { context, size in
                func position(_ t:Double) -> CGPoint {
                    CGPoint(x:3 + t*173, y:61 - sin(t * .pi)*55)
                }
                func line(_ t: Double) -> Path {
                    Path { p in
                        p.move(to:position(0))
                        for i in 1...72 { p.addLine(to:position(t*Double(i)/72)) }
                    }
                }
                context.stroke(line(1),with:.color(.white.opacity(0.27)),style:.init(lineWidth:1.6,lineCap:.round,dash:[3,4]))
                var horizon = Path()
                horizon.move(to:CGPoint(x:3,y:61)); horizon.addLine(to:CGPoint(x:176,y:61))
                context.stroke(horizon,with:.color(.white.opacity(0.26)),lineWidth:1.25)
                if let at = model.sun {
                    context.stroke(line(at),with:.color(.orange),style:.init(lineWidth:2.7,lineCap:.round))
                    let p = position(at)
                    context.fill(Path(ellipseIn:.init(x:p.x-5.7,y:p.y-5.7,width:11.4,height:11.4)),with:.color(.rgb(0xFFD04E)))
                }
            }.frame(width:179,height:64)
            HStack {
                Label(model.rise,systemImage:"sunrise.fill")
                Spacer()
                Label(model.set,systemImage:"sunset.fill")
            }.monospacedDigit().font(.system(size:11.5,weight:.medium)).frame(width:171).offset(x:4,y:66)
        }.frame(width:179,height:79,alignment:.topLeading)
    }
}

struct ForecastInfo:View {
    var tile:Tile?=nil
    var id:PanelID = .weather
    @State private var open=false
    var body:some View {
        Button {open.toggle()} label:{
            Image(systemName:"info.circle").font(.system(size:16,weight:.medium))
                .frame(width:26,height:26).contentShape(Circle())
        }.buttonStyle(.plain)
            .help(orbitText("Tahmin ve kaynak","Forecast and source"))
            .accessibilityLabel(orbitText("Tahmin ve kaynak","Forecast and source"))
            .popover(isPresented:$open) {
                VStack(alignment:.leading,spacing:12) {
                    if let tile,!tile.isPreview {
                        Text(tile.forecastPlace?.displayName ?? orbitText("Konum","Location")).font(.headline)
                        if !tile.forecasts.stamp.isEmpty {
                            LabeledContent(orbitText("Güncellendi","Updated"),value:tile.forecasts.stamp)
                        }
                        HStack {
                            Button(orbitText("Konumu değiştir","Change location")){
                                open=false
                                tile.desktop?.show(tile)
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
