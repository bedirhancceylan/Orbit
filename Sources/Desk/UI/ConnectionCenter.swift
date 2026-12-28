import SwiftUI
import AppKit

extension OrbitProfile {
    var savedPlace:ForecastPlace? {
        guard let forecastDefault else{return nil}
        return .parse(forecastDefault,name:forecastName ?? "")
    }
}

extension Desktop {
    func showConnections() {
        if connectionsVisible,let window {NSApp.activate(ignoringOtherApps:true);window.makeKeyAndOrderFront(nil);return}
        show()
        connectionsVisible=true
    }
    static let forecasts:Set<PanelID>=[.weather,.air,.radar]
    var profileCards:[Tile] {current.placements.compactMap {item($0.id)}}
    var profileForecasts:[Tile] {profileCards.filter{tile in tile.panel.map(Self.forecasts.contains) == true}}
    func applyConnectionDefaults(_ tile:Tile) {
        guard let id=tile.panel,Self.forecasts.contains(id),!tile.isPreview,
              tile.options["forecastEnabled"]==nil,tile.options["forecastDeclined"]==nil,
              let p=current.savedPlace else{return}
        // No host exists yet. First visible view will start the subscription.
        tile.options["forecastEnabled"]="1"
        tile.options["forecastLocation"]=p.coordinates
        tile.options["forecastLabel"]=p.name
    }
    @MainActor func setProfilePlace(_ place:ForecastPlace?) {
        guard writable,place?.isValid != false else{return}
        var profile=current
        profile.forecastDefault=place?.coordinates
        profile.forecastName=place?.name
        board.current=profile
        for tile in profileForecasts where !tile.isPreview {
            if let p=place {tile.connectForecast(name:p.name,latitude:p.latitude,longitude:p.longitude)}
            else {tile.disconnectForecast()}
        }
        for tile in profileCards where tile.panel == .day {tile.objectWillChange.send()}
        if hasStarted {save()}
    }
}

struct SourceStatus:View {
    @ObservedObject var tile:Tile
    @ObservedObject var forecasts:ForecastSession
    @ObservedObject var market:MarketSession
    init(tile:Tile){self.tile=tile;forecasts=tile.forecasts;market=tile.market}
    var body:some View {Text(tile.stateLabel).lineLimit(1)}
}

struct ConnectionCenter:View {
    @ObservedObject var desk:Desktop
    @State private var place: ForecastPlace?
    @State private var changed=false
    @State private var confirmClear=false
    private var cards:[Tile] {desk.profileCards}
    private var addresses:[Tile] {desk.profileForecasts}
    private let financial:[PanelID]=[.currency,.stock]
    private let personal:[PanelID]=[.music,.audio,.clipboard,.files,.limits,.three,.calendar,.shuttle,.caffeine]
    private var height:CGFloat {min(696,max(340,(NSScreen.main?.visibleFrame.height ?? 810)-120))}
    var body:some View {
        VStack(spacing:0) {
            HStack(spacing:13){
                Image(nsImage:OrbitMark.icon).resizable().frame(width:46,height:46)
                VStack(alignment:.leading,spacing:2){
                    Text(orbitText("Bağlantılar","Connections")).font(.system(size:21,weight:.bold,design:.rounded))
                    Text(desk.current.title+"  ·  "+String(cards.count)+" widget").font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                Button(orbitText("Bitti","Done")) {desk.connectionsVisible=false}
                    .keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent)
            }.padding(.horizontal,22).padding(.vertical,16)
            Divider()
            ScrollView {
                VStack(alignment:.leading,spacing:16) {
                    HStack(spacing:13) {
                        Image(systemName:"laptopcomputer").font(.system(size:24)).foregroundStyle(Color.mint)
                        VStack(alignment:.leading,spacing:3) {
                            Label(orbitText("Bu Mac","This Mac"),systemImage:"checkmark.circle.fill")
                                .foregroundStyle(Color.mint).font(.headline)
                            Text(orbitText("Sistem, aygıtlar, pil, ses, disk ve ağ kartları yerel ölçüm kullanır. İnternet gerekmez.","System, devices, battery, audio, storage and network use local readings. No internet required."))
                                .font(.callout).fixedSize(horizontal:false,vertical:true)
                        }
                        Spacer(minLength:0)
                    }.padding(15).background(.mint.opacity(0.10),in:RoundedRectangle(cornerRadius:16))
                    locationCard
                    category(orbitText("Piyasalar","Markets"),list:financial)
                    category(orbitText("Medya ve kişisel veriler","Media and personal data"),list:personal)
                    Text(orbitText("Ayarlar aynı kartı paylaşan profillere de yansır. Diğer araçların bağlantıları kartın üzerinde yönetilir.","Profiles sharing a widget share its settings. Connect other tools directly on their cards."))
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                }.padding(20)
            }
        }
        .frame(width:530,height:height)
        .onExitCommand {desk.connectionsVisible=false}
        .onAppear {selectCurrent()}
        .onChange(of:desk.board.active) {_,_ in selectCurrent()}
        .confirmationDialog(orbitText("Bu profilin hava bağlantıları kesilsin mi?","Disconnect weather sources in this profile?"),isPresented:$confirmClear,titleVisibility:.visible) {
            Button(orbitText("Bağlantıyı kes","Disconnect"),role:.destructive){desk.setProfilePlace(nil);changed=false;place=nil}
        }
    }
    private func selectCurrent(){
        place = desk.current.savedPlace ?? addresses.compactMap(\.forecastPlace).first
        changed = false
    }
    private var locationCard:some View {
        VStack(alignment:.leading,spacing:12) {
            HStack {
                Image(systemName:"cloud.sun.rain.fill").symbolRenderingMode(.multicolor).font(.title2)
                Text(orbitText("Hava ve radar","Weather and radar")).font(.headline)
                Spacer()
                if let p=desk.current.savedPlace { Label(p.displayName,systemImage:"location.fill").font(.caption.weight(.medium)).foregroundStyle(.secondary).lineLimit(1) }
            }
            Text(orbitText("Bu profildeki Hava Durumu, Hava Kalitesi ve Yağış Radarı kartlarına tek konum uygula. Yeni eklenenler de bu konumu kullanır.","Use one location for Weather, Air Quality and Rain Radar in this profile, including future additions."))
                .font(.callout).fixedSize(horizontal:false,vertical:true)
            HStack(spacing:10) {
                PlaceChooser(current: place) { selection in
                    place = selection.place
                    changed = false
                }
                Button(orbitText("Konumu bağla","Connect location")) {
                    if let place {desk.setProfilePlace(place);changed=true}
                }.buttonStyle(.borderedProminent).disabled(place==nil || desk.isReadOnly)
            }
            Text(orbitText("Bağlayınca seçili koordinatlar görünür kartlar için Open-Meteo, RainViewer ve Apple Haritalar’a gönderilir. GPS kullanılmaz.","Visible widgets send selected coordinates to Open-Meteo, RainViewer and Apple Maps after you connect. GPS is not used."))
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            if changed && place==desk.current.savedPlace {
                Label(orbitText("Konum kaydedildi","Location saved"),systemImage:"checkmark.circle.fill").foregroundStyle(.mint).font(.callout)
            }
            if !addresses.isEmpty {rows(addresses)}
            if desk.current.savedPlace != nil || addresses.contains(where:{$0.forecastPlace != nil}) {
                Button(orbitText("Hava bağlantılarını kes","Disconnect weather sources")){confirmClear=true}.buttonStyle(.link).disabled(desk.isReadOnly)
            }
        }
        .padding(15)
        .background(LinearGradient(colors:[.indigo.opacity(0.14),.blue.opacity(0.06)],startPoint:.topLeading,endPoint:.bottomTrailing),in:RoundedRectangle(cornerRadius:16))
        .overlay(RoundedRectangle(cornerRadius:16).strokeBorder(.indigo.opacity(0.22)))
    }
    private func category(_ name:String,list:[PanelID])->some View {
        let matching=cards.filter{$0.panel.map(list.contains)==true}
        return VStack(alignment:.leading,spacing:10) {
            Text(name).font(.headline)
            if matching.isEmpty {
                Text(orbitText("Bir kart eklediğinde bağlantısı burada görünür.","Add a widget to manage its connection here.")).font(.callout).foregroundStyle(.secondary)
            } else {rows(matching)}
        }.frame(maxWidth:.infinity,alignment:.leading)
            .padding(15).background(.primary.opacity(0.045),in:RoundedRectangle(cornerRadius:16))
    }
    private func rows(_ values:[Tile])->some View {
        VStack(spacing:0){
            ForEach(values){t in
                Divider()
                Button {
                    desk.connectionsVisible=false
                    desk.editing=t
                } label:{
                    HStack(spacing:8) {
                        Image(systemName:t.kind.icon).foregroundStyle(Color.accentColor).frame(width:22)
                        Text(t.modeTitle).lineLimit(1)
                        Spacer()
                        SourceStatus(tile:t).foregroundStyle(.secondary).font(.callout)
                        Image(systemName:"chevron.right").font(.caption.weight(.medium)).foregroundStyle(.tertiary)
                    }.contentShape(Rectangle()).padding(.vertical,9)
                }.buttonStyle(.plain)
            }
        }
    }
}
