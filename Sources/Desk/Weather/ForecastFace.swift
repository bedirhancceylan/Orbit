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
                    if id == .radar {pill("arrow.clockwise",stale:false)}
                }
        } else {
            ZStack {
                if let place=tile.forecastPlace {
                    if let result=feed.value,feed.location == place.coordinates {
                        if id != .radar {display(result,place:place)}
                        else {
                            display(result,place:place)
                                .overlay(alignment:.topLeading) {
                                    Button { choosing=true } label: {
                                        Color.clear.frame(width:206,height:40).contentShape(Rectangle())
                                    }.buttonStyle(.plain)
                                        .accessibilityLabel(orbitText("Konumu değiştir","Change location") + " · " + place.displayName)
                                        .help(orbitText("Konumu değiştir","Change location"))
                                }
                                .overlay(alignment:.topTrailing){refresh(place)}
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
            frame(place,credit:PlaceSource.credit(.weather,short:false)) {
                ForecastWeather(model:model,live:place != nil,stale:place != nil && !feed.error.isEmpty,page:$tile.forecastPage).id(place?.coordinates)
            }
        case .air(let data):
            frame(place,credit:PlaceSource.credit(.air,short:age.caution(.now))) {
                ForecastAtmosphere(model:data,live:place != nil,page:$tile.airPage).id(place?.coordinates)
            }
        case .radar(let data):ForecastRadar(model:data,place:place)
        }
    }

    private func frame<Content:View>(_ place:ForecastPlace?,credit:(title:String,url:URL),@ViewBuilder content:@escaping ()->Content)->some View {
        ForecastFrame(place:place?.displayName ?? ForecastExamples.weather.place,age:age,credit:place == nil ? nil:credit,
                      busy:place != nil && feed.loading,open:{choosing=true},
                      refresh:{if let place {feed.load(id,place.coordinates)}},content:content)
            .allowsHitTesting(place != nil)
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
            pill(feed.loading ? "ellipsis" : stale ? "exclamationmark.triangle.fill" : "arrow.clockwise",stale:stale)
        }.buttonStyle(.plain).keyboardRest(feed.loading)
            .help([stale ? orbitText("Tekrar dene","Retry"):orbitText("Yenile","Refresh"),feed.stamp,feed.error].filter{!$0.isEmpty}.joined(separator:" · "))
            .accessibilityLabel(orbitText("Yenile","Refresh"))
            .accessibilityValue([feed.stamp,feed.error].filter{!$0.isEmpty}.joined(separator:" · "))
    }

    private func pill(_ symbol:String,stale:Bool)->some View {
        Image(systemName:symbol).font(.system(size:10,weight:.semibold))
            .foregroundStyle(stale ? .yellow : .white)
            .padding(.horizontal,9).frame(height:28)
            .background(.black.opacity(0.55),in:Capsule())
            .padding(.trailing,10).padding(.top,10)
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


struct ForecastInfo:View {
    var tile:Tile?=nil
    private let id=PanelID.weather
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
                        Link("CC BY 4.0",destination:URL(string:"https://creativecommons.org/licenses/by/4.0/")!)
                    }
                    Text(orbitText("Veriler yuvarlanarak grafikle gösterilir.","Values are rounded and charted."))
                        .foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                }.frame(width:252,alignment:.leading).padding(16).foregroundStyle(.primary).buttonStyle(.automatic)
            }
    }
}
