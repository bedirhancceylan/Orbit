import SwiftUI

/// PanelID is part of existing archives. A tool keeps its Kind and no panel,
/// even when another design uses the same Kind (e.g. Clock and Saat).
enum CatalogEntry: Hashable, Identifiable {
    case panel(PanelID)
    case tool(Kind)

    var id: Self {self}
    var dragKey: String {
        switch self {
        case .panel(let panel):return String(panel.rawValue)
        case .tool(let kind):return "tool."+kind.rawValue
        }
    }
    var kind: Kind {
        switch self {case .panel(let panel):return panel.kind; case .tool(let kind):return kind}
    }
    var name: String {
        switch self {case .panel(let panel):return panel.name; case .tool(let kind):return kind.localizedToolName}
    }
    var size: CGSize {
        switch self {
        case .panel(let panel):return panel.size
        case .tool(let kind):return kind.toolSize
        }
    }
    func subtitle(_ group:OrbitTab)->String {
        switch self {
        case .panel(let panel):return panel == .timer && group != .study ? "1 × 1  ·  2 × 1":panel.sizes
        case .tool:return "\(Int(size.width)) × \(Int(size.height)) pt"
        }
    }
    var backdrop:Int {
        switch self {
        case .panel(let panel):return [3,5,2,4,1,0][panel.rawValue%6]
        case .tool(let kind):return Self.backdrops[kind] ?? 1
        }
    }
    private static let backdrops=Dictionary(uniqueKeysWithValues:Kind.allCases.enumerated().map { ($0.element,[5,0,3,2,4,1][$0.offset%6]) })
    func matches(_ tile:Tile?)->Bool {
        guard let tile else{return false}
        if let panel=tile.panel {return self == .panel(panel)}
        return self == .tool(tile.kind)
    }
    func isFavorite(_ board:OrbitBoard)->Bool {
        switch self {
        case .panel(let panel):return board.favorites.contains(panel)
        case .tool(let kind):return board.toolFavorites?.contains(kind)==true
        }
    }
    func toggleFavorite(in desk:Desktop) {
        switch self {
        case .panel(let panel):desk.toggleFavorite(panel)
        case .tool(let kind):desk.toggleToolFavorite(kind)
        }
    }
    func draft(in desk:Desktop,group:OrbitTab = .all)->Tile {
        switch self {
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
        default:return ""
        }
    }
    private static let searchKeys=Dictionary(uniqueKeysWithValues:Kind.allCases.map {kind in
        (kind,PanelID.normalized([kind.name,kind.english,kind.aliases].joined(separator:" ")))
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
    var catalogCount:Int {kinds.count + tools.count}
}

extension Desktop {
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
        guard !key.isEmpty else{return result}
        // A literal name outranks a related keyword, e.g. Pomodoro vs Timer.
        var exact=[CatalogEntry](), related=[CatalogEntry]()
        for entry in result {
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
        normalized.isEmpty || (panel?.searchKey ?? kind.toolSearchKey).contains(normalized) ||
        PanelID.normalized(modeTitle).contains(normalized)
    }
}
