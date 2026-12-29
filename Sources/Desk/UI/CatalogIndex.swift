import SwiftUI

enum OrbitTab:String, CaseIterable, Identifiable {
    case all, favorites, desktop, study, campus, everyday, time, workspace, code, system, wellbeing, finance, tools, leisure, visuals
    var id:String {rawValue}
    var info:(String,String) {
        switch self {
        case .all:return (orbitText("Kategoriler","Categories"),"square.grid.2x2")
        case .favorites:return (orbitText("Favoriler","Favorites"),"star")
        case .desktop:return (orbitText("Masaüstünde","On desktop"),"macwindow")
        case .study:return (orbitText("Ders","Study"),"book.closed")
        case .campus:return (orbitText("Kampüs","Campus"),"bus")
        case .code:return (orbitText("Geliştirme","Development"),"chevron.left.forwardslash.chevron.right")
        case .everyday:return (orbitText("Günlük","Everyday"),"sun.max")
        case .system:return (orbitText("Sistem","System"),"cpu")
        case .leisure:return (orbitText("Keyif","Leisure"),"headphones")
        case .time:return (orbitText("Saat ve sayaç","Clocks & timers"),"clock")
        case .workspace:return (orbitText("Çalışma alanı","Workspace"),"rectangle.3.group")
        case .wellbeing:return (orbitText("Sağlık","Wellbeing"),"heart")
        case .finance:return (orbitText("Finans","Finance"),"chart.line.uptrend.xyaxis")
        case .tools:return (orbitText("Araçlar","Utilities"),"wrench.and.screwdriver")
        case .visuals:return (orbitText("3B ve görsel","3D & visuals"),"cube")
        }
    }
    var kinds:[PanelID] {
        switch self {
        case .study:return [.timer,.friends,.three,.calendar,.files,.countdown]
        case .campus:return [.shuttle,.calendar,.weather,.radar,.air]
        case .code:return [.limits,.files,.cpu,.network,.activity,.timer,.clipboard,.caffeine]
        case .everyday:return [.clock,.calendar,.day,.weather,.countdown,.three,.currency,.stock]
        case .system:return [.system,.batteries,.network,.activity,.devices,.storage,.cpu,.audio]
        case .leisure:return [.desk,.music,.audio,.caffeine,.day]
        case .time:return [.timer,.clock,.countdown,.day]
        case .workspace:return [.files,.clipboard,.three,.caffeine]
        case .wellbeing:return []
        case .finance:return [.currency,.stock]
        case .tools:return []
        case .visuals:return [.desk]
        case .desktop:return []
        case .all,.favorites:return PanelID.galleryOrder
        }
    }
}
extension PanelID {
    var alias:String {
        switch self {
        case .timer:return "sayaç sayac timer odak study focus pomodoro 25 50"
        case .limits:return "ai limits limit kota yapay zeka codex chatgpt claude cursor github copilot"
        case .three:return "bugünün üçü görev today tasks today reminders to do"
        case .friends:return "çalışıyorum calisiyorum study friends arkadaş hesap durum google yakınlar yakinlar peer paylaş"
        case .shuttle:return "campus shuttle servis kampüs ring otobüs ulaşım"
        case .calendar:return "calendar sıradaki ders teslimler exam upcoming takvim"
        case .caffeine:return "caffeine kahve awake stay awake uyanık tut"
        case .desk:return "desk mac kahve bilgisayar steam mirror"
        default:return ""
        }
    }
    var sizes:String {
        switch self {
        case .limits,.air,.friends:return "3 × 2"
        case .countdown:return "1 × 2"
        case .weather:return "4 × 3"
        default:return size.height==252 ? "2 × 2":"2 × 1"
        }
    }
    static func normalized(_ s:String)->String {
        s.replacingOccurrences(of:"ı",with:"i").folding(options:[.diacriticInsensitive,.caseInsensitive],locale:Locale(identifier:"en_US_POSIX")).lowercased()
    }
    private static let previousNames:[Int:String]=[
        2:"Geri sayım Countdown",
        3:"Saat Clock",
        4:"Dosya alanı Files",
        7:"Sistem System",
        8:"Döviz Currency",
        9:"CPU geçmişi CPU History",
        10:"Ses çıkışı Audio Device",
        11:"Borsa Stock",
        13:"Hava durumu Weather",
        15:"Ağ Network",
        19:"CPU ve bellek CPU & Memory",
        20:"Takvim Calendar",
        21:"Pano Clipboard",
        22:"Bağlı aygıtlar Devices",
        23:"Uyanık tut Caffeine",
        25:"Bugünün Üçü Today's Three",
        26:"Kampüsten Çıkış Campus Shuttle",
        27:"Çalışıyorum Studying",
        28:"AI Limitleri AI Limits"
    ]
    private static let keys = Dictionary(uniqueKeysWithValues:PanelID.allCases.map {
        ($0,Self.normalized([$0.names.0,$0.names.1,$0.kind.name,$0.kind.english,$0.alias,Self.previousNames[$0.rawValue] ?? ""].joined(separator:" ")))
    })
    var searchKey:String {Self.keys[self] ?? ""}
    func matches(_ query:String)->Bool {query.isEmpty || searchKey.contains(Self.normalized(query))}
}
extension Tile {
    var sample:Bool {isPreview}
    @MainActor var stateLabel:String {
        if isPreview{return orbitText("Önizleme","Preview")}
        if panel == .shuttle || (panel == .calendar && mode=="upcoming") {return campusSourceText}
        switch panel {
        case .weather,.air,.radar:return forecastStateLabel
        case .limits:return limitProvider.name
        case .friends:return desktop?.social.sharing==true || desktop?.social.circle.people.contains(where: \.sharing)==true ? orbitText("Paylaşılıyor","Sharing"):orbitText("Özel","Private")
        case .currency,.stock:return market.status
        case .audio:return outputLive ? "Core Audio":orbitText("Kapalı","Off")
        case .music:return options["pMusicSource"] ?? orbitText("Oynatıcı seç","Choose player")
        case .files:return personalPaths.isEmpty ? orbitText("Dosya seç","Choose files"):orbitText("Yerel","Local")
        case .clipboard:return trackingClipboard ? orbitText("Bu oturum","This session"):orbitText("Kapalı","Off")
        case .system,.cpu,.activity,.storage,.devices,.network,.batteries:return orbitText("Bu Mac","This Mac")
        default:return orbitText("Yerel","Local")
        }
    }
}
