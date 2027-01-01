import SwiftUI

/// Design units are points before a user scale is applied. Photographic test
/// positions never dictate the layout on a real display.
enum PanelID: Int, CaseIterable, Identifiable, Codable {
    case air = 1, countdown, clock, files, timer, day, system, currency, cpu, audio, stock, music, weather, batteries, network, desk, radar, storage, activity, calendar, clipboard, devices, caffeine
    // 24 was retired in 4.1. These values are persisted in user layouts.
    case three = 25, shuttle, friends, limits

    var id: Int { rawValue }
    var name: String { orbitText(spec.0.0,spec.0.1) }
    var names: (String,String) { spec.0 }
    var kind: Kind { spec.1 }
    var widgetSize: WidgetSize { spec.2 }
    var size: CGSize { widgetSize.size }
    /// Data-rich panels use the points of the card itself instead of a sheet.
    var room: CGSize {
        switch self {
        case .air, .weather, .shuttle, .friends, .limits, .activity, .countdown, .currency, .stock, .network, .system, .cpu, .batteries: size
        default: widgetSize.sheet
        }
    }
    private var spec: ((String,String), Kind, WidgetSize) {
        switch self {
        case .friends: return (("Çalışıyorum","Study Status"),.clock,.square)
        case .limits: return (("AI sınırları · çubuklar","AI Limits · Bars"),.aiLimits,.square)
        case .three: return (("Bugünün Üçü · liste","Today’s Three · List"),.reminders, .square)
        case .shuttle: return (("Kampüsten çıkış","Leave for Campus Shuttle"),.clock, .wide)
        case .air: return (("Hava kalitesi","Air Quality"), .air, .square)
        case .countdown: return (("Hedefe kalan süre","Date Countdown"), .countdown, .wide)
        case .clock: return (("Analog ve dijital saat","Dual Clock"), .clock, .wide)
        case .files: return (("Dosya alanı","File Tray"), .dropZone, .wide)
        case .timer: return (("Hazır süreli sayaç","Preset Timer"), .timer, .wide)
        case .day: return (("Günün akışı","Day Progress · Landscape"), .day, .square)
        case .system: return (("Sistem özeti","System Summary"), .system, .wide)
        case .currency: return (("Çapraz kurlar","Exchange Rates"), .currencies, .wide)
        case .cpu: return (("İşlemci geçmişi","CPU History"), .activity, .wide)
        case .audio: return (("Ses çıkışı","Audio Output"), .audio, .wide)
        case .stock: return (("Hisse fiyatı","Stock Price"), .stocks, .wide)
        case .music: return (("Şimdi çalıyor","Now Playing"), .music, .wide)
        case .weather: return (("Saatlik hava","Hourly Weather"), .weather, .square)
        case .batteries: return (("Piller","Batteries"), .battery, .wide)
        case .network: return (("Ağ trafiği · bayt","Network Traffic · Bytes"), .network, .wide)
        case .desk: return (("Çalışma masası","Desk"), .mac, .square)
        case .radar: return (("Yağış radarı","Rain Radar"), .radar, .square)
        case .storage: return (("Depolama","Storage"), .disks, .wide)
        case .activity: return (("İşlemci ve bellek","CPU & Memory · Apps"), .activity, .square)
        case .calendar: return (("Aylık takvim","Monthly Calendar"), .calendar, .square)
        case .clipboard: return (("Son iki kopya","Recent Clipboard"), .clipboard, .wide)
        case .devices: return (("Bağlı aygıtlar","Connected Devices"), .ports, .square)
        case .caffeine: return (("Uyanık tut","Keep Awake"), .toolbox, .wide)
        }
    }
    func record(style: Finish = Preferences().style, scale: Double = 1) -> Record {
        var row = Record(kind: kind, locked: false, finish: style, scale: scale)
        row.panel = self
        return row
    }
    static let galleryOrder: [PanelID] = [.timer,.weather,.clock,.batteries,.system] +
        allCases.filter { ![.timer,.weather,.clock,.batteries,.system].contains($0) }
}

enum Metrics {
    static let white = Color.rgb(CardLook.text)
    static let blue = Color.rgb(0x347de9)
    static let cyan = Color.rgb(0x54c9ee)
    static let mint = Color.rgb(0x55d498)
    static let green = Color.rgb(0x57d779)
    static let amber = Color.rgb(0xf6b743)
    static let lilac = Color.rgb(0xaa8ceb)
    static let scales: [Double] = [0.75, 0.90, 1, 1.175, 1.25, 1.5, 1.75, 2]
}

extension Finish {
    static let surfaces: [Finish] = [.clear, .liquid, .dusk]
    var surface: Finish {
        switch self { case .clear: return .clear; case .dusk: return .dusk; default: return .liquid }
    }
    var surfaceName: String {
        switch self { case .clear: return orbitText("Saydam","Clear"); case .dusk: return orbitText("Koyu","Dark"); default: return orbitText("Cam","Glass") }
    }
}

/// Relative to the usable screen, from the top left, excluding all shadow margins.
struct ScreenSpot: Codable, Equatable {
    var screen: UInt32
    let x: CGFloat
    let y: CGFloat
    init(screen: UInt32, bounds: CGRect, rect: CGRect) {
        self.screen = screen
        x = min(1,max(0,(rect.minX-bounds.minX)/max(1,bounds.width-rect.width)))
        y = min(1,max(0,(bounds.maxY-rect.maxY)/max(1,bounds.height-rect.height)))
    }
    func location(in bounds: CGRect, size: CGSize) -> CGPoint {
        CGPoint(x: bounds.minX+x*max(0,bounds.width-size.width),
                y: bounds.maxY-size.height-y*max(0,bounds.height-size.height))
    }
}

struct Preferences: Codable, Equatable {
    // The gallery and a newly created board start on the same dark ground.
    // An archived or explicitly selected material still takes precedence.
    var style = Finish.dusk
    var scale = 1.0
    var hidden = false
    var avoidDesktopIcons:Bool?
    var reserveColumns:Bool?
    // Absent in existing v1/v2 archives. Only an explicit true enables motion.
    var autoMoveWidgets:Bool?
    // Absent means on. A moving card takes the lines of the cards around it.
    var alignCards:Bool?
    // Private cards are covered. It ends only by a command, never by a restart.
    var coverPrivate:Bool?
    // Index of a system-wide shortcut for it. Absent means none.
    var coverShortcut:Int?
    // The tools of older layouts follow the general scale and style since this was true.
    var toolsJoined:Bool?
}

extension NSScreen {
    var displayKey: UInt32 { (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0 }
}
