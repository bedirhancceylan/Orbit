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
    var size: CGSize { spec.2 }
    private var spec: ((String,String), Kind, CGSize) {
        let banner = Metrics.grid(2,1), square = Metrics.grid(2,2)
        switch self {
        case .friends: return (("Çalışıyorum","Studying"),.clock,Metrics.grid(3,2))
        case .limits: return (("AI Limitleri","AI Limits"),.aiLimits,Metrics.grid(3,2))
        case .three: return (("Bugünün Üçü","Today's Three"),.reminders,square)
        case .shuttle: return (("Kampüsten Çıkış","Campus Shuttle"),.clock,banner)
        case .air: return (("Hava kalitesi","Air Quality"), .air, Metrics.grid(3,2))
        case .countdown: return (("Geri sayım","Countdown"), .countdown, Metrics.grid(1,2))
        case .clock: return (("Saat","Clock"), .clock, banner)
        case .files: return (("Dosya alanı","Files"), .dropZone, banner)
        case .timer: return (("Sayaç","Timer"), .timer, banner)
        case .day: return (("Günün akışı","Day Progress"), .day, square)
        case .system: return (("Sistem","System"), .system, banner)
        case .currency: return (("Döviz","Currency"), .currencies, banner)
        case .cpu: return (("CPU geçmişi","CPU History"), .activity, banner)
        case .audio: return (("Ses çıkışı","Audio Device"), .audio, banner)
        case .stock: return (("Borsa","Stock"), .stocks, banner)
        case .music: return (("Şimdi çalıyor","Now Playing"), .music, banner)
        case .weather: return (("Hava durumu","Weather"), .weather, CGSize(width: 486, height: 361))
        case .batteries: return (("Piller","Batteries"), .battery, banner)
        case .network: return (("Ağ etkinliği","Network Activity"), .network, banner)
        case .desk: return (("Çalışma masası","Desk"), .mac, square)
        case .radar: return (("Yağış radarı","Rain Radar"), .radar, square)
        case .storage: return (("Depolama","Storage"), .disks, banner)
        case .activity: return (("CPU ve bellek","CPU & Memory"), .activity, square)
        case .calendar: return (("Takvim","Calendar"), .calendar, square)
        case .clipboard: return (("Pano","Clipboard"), .clipboard, banner)
        case .devices: return (("Bağlı aygıtlar","Devices"), .ports, square)
        case .caffeine: return (("Uyanık tut","Caffeine"), .toolbox, banner)
        }
    }
    func record(style: Finish = .liquid, scale: Double = 1) -> Record {
        var row = Record(kind: kind, locked: false, finish: style, scale: scale)
        row.panel = self
        return row
    }
    static let galleryOrder: [PanelID] = [.timer,.weather,.clock,.batteries,.system] +
        allCases.filter { ![.timer,.weather,.clock,.batteries,.system].contains($0) }
}

enum Metrics {
    static let unit: CGFloat = 118, gap: CGFloat = 16
    static let white = Color.rgb(0xfafaff)
    static let blue = Color.rgb(0x347de9)
    static let cyan = Color.rgb(0x54c9ee)
    static let mint = Color.rgb(0x55d498)
    static let green = Color.rgb(0x57d779)
    static let amber = Color.rgb(0xf6b743)
    static let lilac = Color.rgb(0xaa8ceb)
    static func grid(_ x: Int,_ y: Int) -> CGSize {
        func edge(_ n: Int) -> CGFloat { CGFloat(n) * (unit + gap) - gap }
        return .init(width: edge(x),height: edge(y))
    }
    static func radius(_ size: CGSize) -> CGFloat { min(21, min(size.width,size.height) * 0.176) }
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
    var style = Finish.liquid
    var scale = 1.0
    var hidden = false
    var avoidDesktopIcons:Bool?
    var reserveColumns:Bool?
    // Absent in existing v1/v2 archives. Only an explicit true enables motion.
    var autoMoveWidgets:Bool?
}

extension NSScreen {
    var displayKey: UInt32 { (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0 }
}

/// The app defaults to Turkish unless the user has chosen English in the app.
enum OrbitLanguage {
    static var english = false
}
func orbitText(_ tr: String, _ en: String) -> String { OrbitLanguage.english ? en : tr }
