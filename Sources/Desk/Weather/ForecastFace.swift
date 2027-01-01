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
                .overlay(alignment:.topTrailing) {
                    if id != .weather {pill("arrow.clockwise",orbitText("Örnek","Example"),stale:false)}
                }
        } else {
            ZStack {
                if let place=tile.forecastPlace {
                    if let result=feed.value,feed.location == place.coordinates {
                        if id == .weather {display(result,place:place)}
                        else {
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
                                    if id == .air {ForecastInfo(tile:tile,id:id).padding(.top,7).padding(.trailing,120)}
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
        case .weather(let model):
            ForecastFrame(place:place?.displayName ?? model.place,age:age,credit:place == nil ? nil:PlaceSource.credit(.weather,short:false),
                          busy:place != nil && feed.loading,open:{choosing=true},refresh:{reload(place)}) {
                ForecastWeather(model:model,live:place != nil,stale:place != nil && !feed.error.isEmpty,page:$tile.forecastPage).id(place?.coordinates)
            }.allowsHitTesting(place != nil)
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

    private func reload(_ place:ForecastPlace?) {
        if let place {feed.load(id,place.coordinates)}
    }
    /// When the values came. Each card reads again by itself, so twice that time is late.
    private var age:WorkAge {
        guard !tile.isPreview else {return WorkAge(example:true)}
        return WorkAge(date:feed.updated,limit:Double(ForecastSource.minutes(id)*120),failed:!feed.error.isEmpty,
                       reason:feed.error.isEmpty ? nil:feed.error)
    }

    private func refresh(_ place:ForecastPlace) -> some View {
        let stale = !feed.error.isEmpty
        return Button { feed.load(id,place.coordinates) } label: {
            pill(feed.loading ? "ellipsis" : stale ? "exclamationmark.triangle.fill" : "arrow.clockwise",feed.badge,stale:stale)
        }.buttonStyle(.plain).disabled(feed.loading)
            .help([stale ? orbitText("Tekrar dene","Retry"):orbitText("Yenile","Refresh"),feed.stamp,feed.error].filter{!$0.isEmpty}.joined(separator:" · "))
            .accessibilityLabel(orbitText("Yenile","Refresh"))
            .accessibilityValue([feed.stamp,feed.error].filter{!$0.isEmpty}.joined(separator:" · "))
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


struct ForecastInfo:View {
    var tile:Tile?=nil
    var id:PanelID = .weather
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
                        if !tile.forecasts.stamp.isEmpty {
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
