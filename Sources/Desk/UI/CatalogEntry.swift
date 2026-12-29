import SwiftUI

/// PanelID is part of existing archives. A tool keeps its Kind and no panel,
/// even when another design uses the same Kind (e.g. Clock and Saat).
enum CatalogEntry: Hashable, Identifiable {
    case ink(InkDesign)
    case panel(PanelID)
    case tool(Kind)

    // Keep full identity, search and restoration independent of recommendations.
    static let secondary:Set<CatalogEntry>=[
        .panel(.stock),.tool(.trash),.tool(.home),.tool(.temperature),.tool(.timeMachine),
        .tool(.github),.tool(.uptime),.tool(.terminal),.tool(.password),.tool(.crypto),
        .tool(.revenue),.tool(.news),.tool(.football),.tool(.quote),.tool(.stars),
        .tool(.moon),.tool(.mirror)
    ]
    var id: Self {self}
    var dragKey: String {
        switch self {
        case .ink(let design):return "ink."+design.rawValue
        case .panel(let panel):return String(panel.rawValue)
        case .tool(let kind):return "tool."+kind.rawValue
        }
    }
    var kind: Kind {
        switch self {case .ink(let design):return design.panel.kind;case .panel(let panel):return panel.kind; case .tool(let kind):return kind}
    }
    var name: String {
        switch self {case .ink(let design):return design.name;case .panel(let panel):return panel.name; case .tool(let kind):return kind.localizedToolName}
    }
    var size: CGSize {
        switch self {
        case .ink:return InkDesign.size
        case .panel(let panel):return panel.size
        case .tool(let kind):return kind.toolSize
        }
    }
    var symbol:String {
        switch self {
        case .ink(.study):return "timer"
        case .ink(.gap):return "calendar.badge.clock"
        case .ink(.shelf):return "tray"
        case .ink(.lens):return "text.viewfinder"
        case .ink(.overlap):return "globe"
        case .ink(.rain):return "cloud.rain"
        case .ink(.today):return "chart.bar.xaxis"
        case .panel(.friends):return "person.2"
        case .ink(.shuttle),.panel(.shuttle):return "bus"
        case .panel(.caffeine):return "cup.and.saucer"
        default:return kind.icon
        }
    }
    func matches(_ tile:Tile?)->Bool {
        guard let tile else{return false}
        if let design=tile.inkDesign {return self == .ink(design)}
        if let panel=tile.panel {return self == .panel(panel)}
        return self == .tool(tile.kind)
    }
    func isFavorite(_ board:OrbitBoard)->Bool {
        switch self {
        case .ink(let design):return board.inkFavorites?.contains(design.rawValue)==true
        case .panel(let panel):return board.favorites.contains(panel)
        case .tool(let kind):return board.toolFavorites?.contains(kind)==true
        }
    }
    func toggleFavorite(in desk:Desktop) {
        guard desk.writable else{return}
        switch self {
        case .ink(let design):
            var favorites=desk.board.inkFavorites ?? []
            if !favorites.insert(design.rawValue).inserted {favorites.remove(design.rawValue)}
            desk.board.inkFavorites=favorites.isEmpty ? nil:favorites
            desk.save()
        case .panel(let panel):desk.toggleFavorite(panel)
        case .tool(let kind):desk.toggleToolFavorite(kind)
        }
    }
    func draft(in desk:Desktop,group:OrbitTab = .all)->Tile {
        switch self {
        case .ink(let design):return design.draft(desk)
        case .panel(let panel):return desk.draft(panel,in:group)
        case .tool(let kind):
            return Tile(Record(kind:kind,locked:false,finish:desk.defaultStyle,scale:desk.defaultScale),preview:true)
        }
    }
}

extension Kind {
    var localizedToolName:String {orbitText(name,english)}
    var toolSize:CGSize {CGSize(width:352,height:tall ? 352:176)}
    private var aliases:String {
        switch self {
        case .toolbox:return "Araç kutusu Toolbox Uyku ekran açık tut keep display on display sleep"
        case .pomodoro:return "odak focus 25 5 mola"
        case .hourglass,.stopwatch:return "timer sayac süre"
        case .breaks:return "dinlenme ara rest"
        case .git,.pulls,.github:return "github git repo pr"
        case .currencies,.stocks,.crypto,.revenue:return "finans finance"
        case .energy,.temperature,.battery:return "battery batarya"
        case .mirror:return "kamera camera"
        case .audio:return "volume sound ses"
        case .convert:return "ölçü dönüştürücü"
        case .clipboard:return "kopyala paste"
        case .note:return "notlar notes"
        case .dropZone:return "raf dosya files shelf"
        case .simpleClock,.flip,.word,.clock:return "saat clock klasik classic"
        default:return ""
        }
    }
    private static let previousNames:[Kind:String]=[
        .calendar:"Takvim Calendar",
        .weather:"Hava durumu Weather",
        .air:"Hava kalitesi Air Quality",
        .radar:"Yağış radarı Rain Radar",
        .news:"Haberler News",
        .home:"Akıllı ev Smart Home",
        .countdown:"Geri sayım Countdown",
        .word:"Kelime saati Word Clock",
        .world:"Dünya saati World Clock",
        .clock:"Saat Clock",
        .year:"Dönem ilerlemesi Year Progress",
        .day:"Günün akışı Day Progress",
        .apps:"Uygulamalar Apps",
        .shortcut:"Kestirmeler Shortcut",
        .clipboard:"Pano Clipboard",
        .dropZone:"Dosya rafı Drop Zone",
        .web:"Web sayfası Web Page",
        .github:"GitHub GitHub",
        .git:"Git projesi Git Project",
        .pulls:"Pull request’ler Pull Requests",
        .uptime:"Erişilebilirlik Uptime",
        .terminal:"Terminal Terminal",
        .compare:"Metin karşılaştır Text Compare",
        .system:"Sistem System",
        .activity:"İşlemci yükü Activity",
        .battery:"Pil Battery",
        .energy:"Pil gücü Energy",
        .temperature:"Pil sıcaklığı Temperature",
        .devices:"Giriş aygıtları Devices",
        .cameraMic:"Kamera ve mikrofon Camera & Mic",
        .network:"Ağ trafiği Network",
        .disks:"Diskler Disks",
        .ports:"USB ve ekranlar Ports",
        .timeMachine:"Time Machine Time Machine",
        .appTime:"Uygulama süresi App Time",
        .breaks:"Molalar Breaks",
        .breathe:"Nefes Breathe",
        .water:"Su Water",
        .pollen:"Polen Pollen",
        .currencies:"Döviz Currencies",
        .stocks:"Hisse Stocks",
        .crypto:"Kripto Crypto",
        .revenue:"Gelir Revenue",
        .password:"Parola üreteci Password Generator",
        .toolbox:"Araç kutusu Toolbox",
        .dropTools:"Dosya araçları Drop Tools",
        .music:"Müzik Music",
        .audio:"Ses aygıtları Audio",
        .football:"Futbol Football",
        .quote:"Günün sözü Quote",
        .landscape:"Kır evi Landscape",
        .mac:"Bilgisayarım My Mac",
        .concert:"Sahne Concert",
        .moon:"Ay Moon",
        .sun:"Güneş Sunrise & Sunset"
    ]
    private static let searchKeys=Dictionary(uniqueKeysWithValues:Kind.allCases.map {kind in
        (kind,PanelID.normalized([kind.name,kind.english,kind.aliases,Self.previousNames[kind] ?? ""].joined(separator:" ")))
    })
    var toolSearchKey:String {Self.searchKeys[self] ?? ""}
}

extension OrbitTab {
    // A tool has one primary section. Study, Campus and some related sections
    // also have shortcuts. All and Favorites enumerate each design once.
    private var primaryTools:[Kind] {
        switch self {
        case .time:return [.stopwatch,.pomodoro,.hourglass,.countdown,.flip,.simpleClock,.word,.world,.clock,.year,.day]
        case .everyday:return [.calendar,.reminders,.weather,.air,.radar,.news,.home]
        case .workspace:return [.note,.reading,.apps,.shortcut,.clipboard,.dropZone,.folder,.trash,.web]
        case .code:return [.github,.git,.pulls,.servers,.uptime,.terminal,.compare]
        case .system:return [.system,.activity,.battery,.energy,.temperature,.devices,.cameraMic,.network,.disks,.ports,.timeMachine,.appTime,.speedTest]
        case .wellbeing:return [.breaks,.breathe,.water,.pollen]
        case .finance:return [.currencies,.stocks,.crypto,.revenue]
        case .tools:return [.calculator,.convert,.password,.toolbox,.dropTools]
        case .leisure:return [.music,.audio,.photos,.football,.quote]
        case .visuals:return [.landscape,.mac,.concert,.map,.moon,.sun,.stars,.mirror]
        case .all,.desktop,.favorites,.study,.campus:return []
        }
    }
    static let allTools=allCases.flatMap(\.primaryTools)
    var tools:[Kind] {
        switch self {
        case .all,.favorites:return Self.allTools
        case .study:return [.pomodoro,.stopwatch,.hourglass,.note,.reading,.reminders,.breaks,.calculator]
        case .campus:return [.reminders,.calendar,.map,.pollen,.note]
        case .visuals:return [.hourglass]+primaryTools
        case .leisure:return primaryTools+[.concert]
        case .system:return primaryTools+[.audio]
        default:return primaryTools
        }
    }
    var inkDesigns:[InkDesign] {InkDesign.allCases.filter{ k in
        switch self {
        case .all,.favorites:return true
        case .desktop:return false
        case .study:return InkDesign.work.contains(k) || k == .gap
        default:return kinds.contains(k.panel)
        }
    }}
    var catalogCount:Int {kinds.count + tools.count + inkDesigns.count}
}

extension Desktop {
    func displayedCatalog(_ query:String,group:OrbitTab,expanded:Bool=false)->[CatalogEntry] {
        let entries=catalog(query,group:group)
        if !query.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty {return entries}
        if group == .all || group == .favorites || group == .desktop {return entries.galleryOrder}
        if group == .campus {
            let first:[CatalogEntry]=[.ink(.upcoming),.ink(.rain),.ink(.shuttle),.panel(.shuttle),
                                      .panel(.radar),.panel(.air),.tool(.reminders),.tool(.map)]
            return first.filter(entries.contains)+entries.filter{!first.contains($0)}
        }
        return entries.recommended+entries.otherDesigns
    }
    func catalog(_ query:String,group:OrbitTab)->[CatalogEntry] {
        let key=PanelID.normalized(query.trimmingCharacters(in:.whitespacesAndNewlines))
        let panels=lookup(query,group:group).map(CatalogEntry.panel)
        let tools=group.tools.filter {
            (group != .favorites || board.toolFavorites?.contains($0)==true) &&
            (key.isEmpty || $0.toolSearchKey.contains(key))
        }.map(CatalogEntry.tool)
        let result:[CatalogEntry]
        switch group {
        case .all,.favorites,.campus:result=panels+tools
        default:
            // Surface tools in the first row alongside the primary designs.
            let first=group == .study ? 3:1
            result=Array(panels.prefix(first)) + tools + panels.dropFirst(first)
        }
        let ink=group.inkDesigns.filter { design in
            (group != .favorites || board.inkFavorites?.contains(design.rawValue)==true) &&
            (key.isEmpty || design.searchKey.contains(key))
        }.map(CatalogEntry.ink)
        guard !key.isEmpty else{return result+ink}
        // A literal name outranks a related keyword, e.g. Pomodoro vs Timer.
        var exact=[CatalogEntry](), related=[CatalogEntry]()
        for entry in ink+result {
            if PanelID.normalized(entry.name)==key ||
                (entry.matchesTool && (PanelID.normalized(entry.kind.english)==key || PanelID.normalized(entry.kind.name)==key)) {
                exact.append(entry)
            } else { related.append(entry) }
        }
        return exact + related
    }
}

private extension CatalogEntry {
    var matchesTool:Bool {if case .tool = self {return true};return false}
}

extension Tile {
    func catalogMatches(_ normalized:String)->Bool {
        normalized.isEmpty || inkDesign?.searchKey.contains(normalized)==true || (panel?.searchKey ?? kind.toolSearchKey).contains(normalized) ||
        PanelID.normalized(modeTitle).contains(normalized)
    }
}
