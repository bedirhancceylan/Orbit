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
    /// Tools that ask for the weather of a city of their own, the cottage too. Without a city there is nothing to end.
    static let weatherTools:Set<Kind>=[.weather,.air,.radar,.pollen,.landscape]
    var profileWeatherTools:[Tile] {
        profileCards.filter{tile in tile.panel==nil && Self.weatherTools.contains(tile.kind) && tile.sourcePlace != nil}
    }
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
        if place==nil {for tile in profileWeatherTools {tile.forgetSourcePlace()}}
        for tile in profileCards where tile.panel == .day {tile.objectWillChange.send()}
        if hasStarted {save()}
    }
}

struct SourceStatus:View {
    @ObservedObject var tile:Tile
    @ObservedObject var forecasts:ForecastSession
    @ObservedObject var market:MarketSession
    init(tile:Tile){self.tile=tile;forecasts=tile.forecasts;market=tile.market}
    var body:some View {Text(tile.stateLabel).fixedSize(horizontal:false,vertical:true)}
}

struct ConnectionCenter:View {
    @ObservedObject var desk:Desktop
    @State private var place: ForecastPlace?
    @State private var confirmation:ForecastScope?
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduced
    private var style:ShellStyle {ShellStyle(scheme)}
    private var cards:[Tile] {desk.profileCards}
    private var addresses:[Tile] {desk.profileForecasts}
    private var online:[Tile] {cards.filter{$0.onlineSource != nil}}
    private var scope:ForecastScope {ForecastScope(desk:desk)}
    private var height:CGFloat {min(cards.isEmpty ? 466:696,max(320,(desk.window?.contentLayoutRect.height ?? 744)-38))}
    var body:some View {
        VStack(spacing:0) {
            ShellHeading(title:orbitText("Bağlantılar","Connections")) {
                Button(orbitText("Bitti","Done")) {desk.connectionsVisible=false}
                    .keyboardShortcut(.defaultAction).buttonStyle(ShellButton(.primary))
            }
            ScrollView {
                VStack(alignment:.leading,spacing:20) {
                    HStack(spacing:12) {
                        Label(desk.current.title,systemImage:"macwindow").font(ShellStyle.action)
                        Spacer()
                        Text(orbitText("\(cards.count) kart",cards.count==1 ? "1 card":"\(cards.count) cards"))
                            .foregroundStyle(style.muted)
                    }
                    if cards.isEmpty {
                        Button {browse(.all)} label:{
                            Label(orbitText("İlk kartı ekle","Add your first card"),systemImage:"plus")
                        }.buttonStyle(ShellButton())
                    }
                    locationCard
                    category(orbitText("Piyasalar","Markets"),list:[.currency,.stock],emptyTab:.finance)
                    category(orbitText("Medya ve kişisel veriler","Media and personal data"),
                             list:[.music,.audio,.clipboard,.files,.limits,.three,.calendar,.shuttle,.caffeine])
                    if !online.isEmpty {
                        ShellGroup(title:orbitText("Ağ kullanan diğer kartlar","Other cards that use the network")) {rows(online)}
                    }
                    category(orbitText("Bu Mac","This Mac"),
                             list:[.system,.devices,.batteries,.storage,.network,.cpu,.activity])
                }.font(ShellStyle.body).padding(.horizontal,CardLook.inset).padding(.bottom,CardLook.inset)
                    // A place that was connected or given up moves what stands below it.
                    .animation(CardLook.motion(.change,reduced:reduced),value:desk.current.savedPlace)
            }
        }
        .frame(width:512,height:height)
        .background(style.window).foregroundStyle(style.text).tint(style.accent)
        .onExitCommand {desk.connectionsVisible=false}
        .onAppear {selectCurrent()}
        .onChange(of:desk.board.active) {_,_ in selectCurrent()}
        .confirmationDialog(orbitText("Bu profilin hava bağlantıları kesilsin mi?","Disconnect weather sources in this profile?"),
                            isPresented:Binding(get:{confirmation != nil},set:{if !$0 {confirmation=nil}}),
                            titleVisibility:.visible,presenting:confirmation) {target in
            Button(orbitText("Bağlantıyı kes","Disconnect"),role:.destructive) {
                guard target==scope,desk.writable else{return}
                desk.setProfilePlace(nil)
                place=nil
            }
            Button(orbitText("Vazgeç","Cancel"),role:.cancel){}
        } message:{ _ in
            let affected=(addresses+desk.profileWeatherTools).map(\.shownTitle).joined(separator:", ")
            let places=affected.isEmpty ? "":orbitText("Bu kartlar konumlarını da unutur.","These cards also forget their location.")
            Text([desk.current.title,affected,places,sharedNotice].filter{!$0.isEmpty}.joined(separator:"\n"))
        }
    }
    private func selectCurrent(){
        confirmation=nil
        place=desk.current.savedPlace ?? addresses.compactMap(\.forecastPlace).first
    }
    private var sharedNotice:String {
        scope.shared ? orbitText("Ayarlar aynı kartı paylaşan profillere de yansır.",
                                 "Profiles sharing a card share its settings."):""
    }
    private func browse(_ tab:OrbitTab) {
        desk.connectionsVisible=false
        desk.editing=nil
        desk.query=""
        desk.inkCollection=tab == .all
        desk.tab=tab
    }
    private var locationCard:some View {
        ShellGroup(title:orbitText("Hava ve radar","Weather and radar")) {
            if let saved=desk.current.savedPlace {
                Label(saved.displayName,systemImage:"location.fill")
                    .font(ShellStyle.action).foregroundStyle(style.accent).transition(.opacity)
            }
            Text(orbitText("Bu profildeki Saatlik hava, Yağış tahmini, Hava kalitesi ve Yağış radarı kartlarına tek konum uygula. Yeni eklenenler de bu konumu kullanır.",
                           "Use one location for Hourly Weather, Rain Forecast, Air Quality and Rain Radar in this profile, including future additions."))
                .foregroundStyle(style.muted).fixedSize(horizontal:false,vertical:true)
            HStack(spacing:12) {
                PlaceChooser(current:place){place=$0.place}
                Button(orbitText("Konumu bağla","Connect location")) {
                    guard let place,place.isValid,desk.writable else{return}
                    desk.setProfilePlace(place)
                }.buttonStyle(ShellButton(.primary)).disabled(place?.isValid != true || desk.isReadOnly)
            }
            Text(orbitText("Bağlayınca seçili koordinatlar görünür kartlar için Open-Meteo, RainViewer ve Apple Haritalar’a gönderilir. GPS kullanılmaz.",
                           "Visible cards send selected coordinates to Open-Meteo, RainViewer and Apple Maps after you connect. GPS is not used."))
                .font(ShellStyle.note).foregroundStyle(style.muted).fixedSize(horizontal:false,vertical:true)
            if !sharedNotice.isEmpty {Text(sharedNotice).foregroundStyle(style.warning)}
            if !addresses.isEmpty {rows(addresses)}
            if desk.current.savedPlace != nil || addresses.contains(where:{$0.forecastPlace != nil}) || !desk.profileWeatherTools.isEmpty {
                Button(orbitText("Hava bağlantılarını kes","Disconnect weather sources")){confirmation=scope}
                    .buttonStyle(ShellButton()).disabled(desk.isReadOnly)
            }
        }
    }
    @ViewBuilder private func category(_ name:String,list:[PanelID],emptyTab:OrbitTab?=nil)->some View {
        let matching=cards.filter{$0.panel.map(list.contains)==true}
        if !matching.isEmpty || emptyTab != nil {
            ShellGroup(title:name) {
                if matching.isEmpty,let emptyTab {
                    Button {browse(emptyTab)} label:{
                        Label(emptyTab.info.0,systemImage:emptyTab.info.1)
                    }.buttonStyle(ShellButton(.quiet))
                } else {rows(matching)}
            }
        }
    }
    /// The plate under the pointer is wider than the words, which stay in line with the rest of the group.
    private func rows(_ values:[Tile])->some View {
        VStack(spacing:0) {
            ForEach(values){tile in
                let hint=tile.covered ? Desktop.coveredNote:orbitText("Karta git","Show card")
                if tile.id != values.first?.id {Divider().padding(.horizontal,8)}
                Button {
                    guard desk.current.contains(tile.id),desk.item(tile.id)===tile else{return}
                    desk.connectionsVisible=false
                    DispatchQueue.main.async {desk.openStoredCard(tile)}
                } label:{
                    HStack(spacing:12) {
                        Image(systemName:tile.kind.icon).foregroundStyle(style.muted).frame(width:20)
                        VStack(alignment:.leading,spacing:4) {
                            Text(tile.shownTitle).font(ShellStyle.action)
                            if let detail=tile.sourceDetail {Text(detail).foregroundStyle(style.muted)}
                        }
                        Spacer(minLength:6)
                        SourceStatus(tile:tile).foregroundStyle(style.muted).multilineTextAlignment(.trailing)
                        if !tile.covered {
                            Image(systemName:"chevron.right").font(.system(size:11,weight:.medium)).foregroundStyle(style.muted)
                        }
                    }.padding(8)
                }.buttonStyle(ShellPlate(radius:8,bare:true)).padding(.vertical,2).disabled(tile.covered)
                    .accessibilityHint(hint).help(hint)
            }
        }.padding(.horizontal,-8)
    }
}

struct ForecastScope:Equatable {
    let profile:UUID
    let saved:ForecastPlace?
    let members:[UUID:ForecastPlace?]
    let shared:Bool
    init(desk:Desktop) {
        let current=desk.current
        profile=current.id
        saved=current.savedPlace
        members=Dictionary(uniqueKeysWithValues:desk.profileForecasts.map{($0.id,$0.forecastPlace)}+desk.profileWeatherTools.map{($0.id,$0.sourcePlace)})
        let identifiers=Set(members.keys)
        shared=desk.board.profiles.contains {other in
            other.id != current.id && other.placements.contains{identifiers.contains($0.id)}
        }
    }
}

extension Tile {
    /// Ends the connection of a weather tool, also a request on its way. Each view of the card owns its session and
    /// clears it as soon as the city is another one or gone.
    func forgetSourcePlace() {
        var copy=options
        for key in ["query","queryPlace"] {copy.removeValue(forKey:key)}
        options=copy
    }
    /// Whom a tool asks over the network. Nothing for one that stays on this Mac, and a main card has its own group.
    var onlineSource:String? {
        guard panel==nil else{return nil}
        switch kind {
        case .weather,.air,.radar,.pollen,.landscape,.currencies,.stocks,.crypto,.football:return Feed.hint(kind).name
        case .github,.pulls:return "GitHub"
        case .news,.web,.uptime:
            if covered {return orbitText("Örtülü","Covered")}
            return URL(string:options["publicSource"] ?? "")?.host ?? orbitText("Seçilmedi","Not selected")
        case .speedTest:return "Apple"
        // Covers come from the network only after somebody allowed it.
        case .music:return options["spotifyCovers"]=="1" ? "Spotify":options["appleCovers"]=="1" ? "Apple":nil
        default:return nil
        }
    }
    /// What the source is asked for.
    var sourceDetail:String? {
        switch panel {
        case nil where !covered:
            switch kind {
            case .weather,.air,.radar,.pollen,.landscape:return sourcePlace?.displayName
            case .stocks,.crypto:return options["query"] ?? Feed.hint(kind).example
            case .github,.pulls:return options["publicSource"]
            default:return nil
            }
        case .currency:return options["pBase"] ?? "EUR"
        case .stock:
            let symbol=(options["pCode"] ?? "AAPL").trimmingCharacters(in:.whitespacesAndNewlines)
            return symbol.isEmpty ? orbitText("Seçilmedi","Not selected"):symbol
        default:return nil
        }
    }
}
