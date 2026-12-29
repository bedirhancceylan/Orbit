import SwiftUI

enum Kind: String, Codable, CaseIterable, Identifiable {
    case timer, stopwatch, pomodoro, countdown, flip, word, world, year, day
    case clock, simpleClock, calendar, reminders, weather, air, radar, news, music, audio
    case hourglass, landscape, mac, concert
    case system, activity, battery, energy, temperature, devices, cameraMic, network, disks, ports, timeMachine, appTime, github, speedTest
    case note, quote, photos, apps, shortcut, home, web, git, reading
    case breaks, breathe, water, pollen
    case clipboard, dropZone, folder, trash, calculator, convert, currencies, stocks, crypto, password, toolbox, dropTools, revenue, terminal, compare
    case aiLimits, servers, pulls, uptime
    case map, moon, sun, football, stars, mirror

    var id: String { rawValue }
    var name: String { info.0 }
    var icon: String { info.1 }
    var english: String { info.2 }
    var category: String { info.3 }
    static let categories = ["Zaman","Günlük","Üç boyutlu","Sistem","Çalışma alanı","Sağlık","Araçlar ve veri","Geliştirici","Görsel"]
    private var info: (String, String, String, String) {
        switch self {
        case .timer: return ("Zamanlayıcı", "timer", "Timer", "Zaman")
        case .stopwatch: return ("Kronometre", "stopwatch", "Stopwatch", "Zaman")
        case .pomodoro: return ("Pomodoro", "brain.head.profile", "Pomodoro", "Zaman")
        case .countdown: return ("Geri sayım", "calendar.badge.clock", "Countdown", "Zaman")
        case .flip: return ("Kartlı saat", "rectangle.split.2x1", "Flip Clock", "Zaman")
        case .word: return ("Kelime saati", "textformat.abc", "Word Clock", "Zaman")
        case .world: return ("Dünya saati", "globe", "World Clock", "Zaman")
        case .year: return ("Dönem ilerlemesi", "chart.bar.xaxis", "Year Progress", "Zaman")
        case .day: return ("Günün akışı", "sun.horizon", "Day Progress", "Zaman")
        case .clock: return ("Saat", "clock", "Clock", "Günlük")
        case .simpleClock: return ("Sade saat", "textformat.size", "Simple Clock", "Günlük")
        case .calendar: return ("Takvim", "calendar", "Calendar", "Günlük")
        case .reminders: return ("Anımsatıcılar", "checklist", "Reminders", "Günlük")
        case .weather: return ("Hava durumu", "cloud.sun", "Weather", "Günlük")
        case .air: return ("Hava kalitesi", "aqi.medium", "Air Quality", "Günlük")
        case .radar: return ("Yağış radarı", "cloud.heavyrain", "Rain Radar", "Günlük")
        case .news: return ("Haberler", "newspaper", "News", "Günlük")
        case .music: return ("Müzik", "music.note", "Music", "Günlük")
        case .audio: return ("Ses aygıtları", "speaker.wave.2", "Audio", "Günlük")
        case .hourglass: return ("Kum saati", "hourglass", "Hourglass", "Üç boyutlu")
        case .landscape: return ("Kır evi", "mountain.2", "Landscape", "Üç boyutlu")
        case .mac: return ("Bilgisayarım", "laptopcomputer", "My Mac", "Üç boyutlu")
        case .concert: return ("Sahne", "hifispeaker.2", "Concert", "Üç boyutlu")
        case .system: return ("Sistem", "cpu", "System", "Sistem")
        case .activity: return ("İşlemci yükü", "chart.bar", "Activity", "Sistem")
        case .battery: return ("Pil", "battery.75percent", "Battery", "Sistem")
        case .energy: return ("Pil gücü", "bolt", "Energy", "Sistem")
        case .temperature: return ("Pil sıcaklığı", "thermometer.medium", "Temperature", "Sistem")
        case .devices: return ("Giriş aygıtları", "keyboard", "Devices", "Sistem")
        case .cameraMic: return ("Kamera ve mikrofon", "mic", "Camera & Mic", "Sistem")
        case .network: return ("Ağ etkinliği", "arrow.up.arrow.down", "Network Activity", "Sistem")
        case .disks: return ("Diskler", "internaldrive", "Disks", "Sistem")
        case .ports: return ("USB ve ekranlar", "cable.connector", "Ports", "Sistem")
        case .timeMachine: return ("Time Machine", "clock.arrow.circlepath", "Time Machine", "Sistem")
        case .appTime: return ("Uygulama süresi", "app.dashed", "App Time", "Sistem")
        case .github: return ("GitHub", "chevron.left.forwardslash.chevron.right", "GitHub", "Sistem")
        case .speedTest: return ("Hız testi", "speedometer", "Speed Test", "Sistem")
        case .note: return ("Not", "note.text", "Sticky Note", "Çalışma alanı")
        case .quote: return ("Günün sözü", "quote.opening", "Quote", "Çalışma alanı")
        case .photos: return ("Fotoğraflar", "photo", "Photos", "Çalışma alanı")
        case .apps: return ("Uygulamalar", "square.grid.2x2", "Apps", "Çalışma alanı")
        case .shortcut: return ("Kestirmeler", "command", "Shortcut", "Çalışma alanı")
        case .home: return ("Akıllı ev", "house", "Smart Home", "Çalışma alanı")
        case .web: return ("Web sayfası", "safari", "Web Page", "Çalışma alanı")
        case .git: return ("Git projesi", "point.3.connected.trianglepath.dotted", "Git Project", "Çalışma alanı")
        case .reading: return ("Okuma listesi", "book", "Reading List", "Çalışma alanı")
        case .breaks: return ("Molalar", "figure.stand", "Breaks", "Sağlık")
        case .breathe: return ("Nefes", "wind", "Breathe", "Sağlık")
        case .water: return ("Su", "drop", "Water", "Sağlık")
        case .pollen: return ("Polen", "leaf", "Pollen", "Sağlık")
        case .clipboard: return ("Pano", "clipboard", "Clipboard", "Araçlar ve veri")
        case .dropZone: return ("Dosya rafı", "tray.and.arrow.down", "Drop Zone", "Araçlar ve veri")
        case .folder: return ("Klasör", "folder", "Folder", "Araçlar ve veri")
        case .trash: return ("Çöp Sepeti", "trash", "Trash", "Araçlar ve veri")
        case .calculator: return ("Hesap makinesi", "plus.forwardslash.minus", "Calculator", "Araçlar ve veri")
        case .convert: return ("Birim çevirici", "ruler", "Unit Converter", "Araçlar ve veri")
        case .currencies: return ("Döviz", "banknote", "Currencies", "Araçlar ve veri")
        case .stocks: return ("Hisse", "chart.xyaxis.line", "Stocks", "Araçlar ve veri")
        case .crypto: return ("Kripto", "bitcoinsign.circle", "Crypto", "Araçlar ve veri")
        case .password: return ("Parola üreteci", "key", "Password Generator", "Araçlar ve veri")
        case .toolbox: return ("Araç kutusu", "wrench.and.screwdriver", "Toolbox", "Araçlar ve veri")
        case .dropTools: return ("Dosya araçları", "wand.and.stars", "Drop Tools", "Araçlar ve veri")
        case .revenue: return ("Gelir", "chart.pie", "Revenue", "Araçlar ve veri")
        case .terminal: return ("Terminal", "terminal", "Terminal", "Araçlar ve veri")
        case .compare: return ("Metin karşılaştır", "text.badge.checkmark", "Text Compare", "Araçlar ve veri")
        case .aiLimits: return ("AI Limitleri", "gauge.with.dots.needle.50percent", "AI Limits", "Geliştirici")
        case .servers: return ("Yerel sunucular", "server.rack", "Local Servers", "Geliştirici")
        case .pulls: return ("Pull request’ler", "arrow.triangle.branch", "Pull Requests", "Geliştirici")
        case .uptime: return ("Erişilebilirlik", "network", "Uptime", "Geliştirici")
        case .map: return ("Dünya haritası", "globe.europe.africa", "World Map", "Görsel")
        case .moon: return ("Ay", "moon.stars", "Moon", "Görsel")
        case .sun: return ("Güneş", "sun.max", "Sunrise & Sunset", "Görsel")
        case .football: return ("Futbol", "soccerball", "Football", "Görsel")
        case .stars: return ("Yıldızlar", "sparkles", "Starfield", "Görsel")
        case .mirror: return ("Ayna", "camera", "Mirror", "Görsel")
        }
    }

    var isTimer: Bool { self == .timer || self == .hourglass }

    var tall: Bool {
        switch self {
        case .calendar, .word, .world, .stopwatch, .map, .sun, .moon,
             .note, .photos, .apps, .shortcut, .home, .git, .reading, .clipboard, .dropZone, .folder,
             .calculator, .convert, .dropTools, .terminal, .compare, .reminders, .music,
             .hourglass, .landscape, .mac, .concert, .weather, .air, .radar, .news, .pollen, .web,
             .currencies, .stocks, .crypto, .revenue, .github, .aiLimits, .pulls, .uptime, .football, .mirror: return true
        default: return false
        }
    }

    var groupIndex: Int { Self.categories.firstIndex(of: category) ?? 0 }
    var accent: Color { [Color.indigo, .orange, .purple, .teal, .blue, .pink, .mint, .cyan, .purple][groupIndex] }
}
