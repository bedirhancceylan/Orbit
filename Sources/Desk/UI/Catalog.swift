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
        case .countdown: return ("Tarihe geri sayım", "calendar.badge.clock", "Event Countdown", "Zaman")
        case .flip: return ("Kartlı saat", "rectangle.split.2x1", "Flip Clock", "Zaman")
        case .word: return ("Yazıyla saat", "textformat.abc", "Word Clock", "Zaman")
        case .world: return ("Dünya saatleri", "globe", "World Clocks", "Zaman")
        case .year: return ("Takvim ilerlemesi", "chart.bar.xaxis", "Calendar Progress", "Zaman")
        case .day: return ("Gün ilerlemesi", "sun.horizon", "Day Progress · Gauge", "Zaman")
        case .clock: return ("Kadranlı saat", "clock", "Clock Face", "Günlük")
        case .simpleClock: return ("Sade saat", "textformat.size", "Simple Clock", "Günlük")
        case .calendar: return ("Gün notları", "calendar", "Calendar Notes", "Günlük")
        case .reminders: return ("Anımsatıcılar", "checklist", "Reminders", "Günlük")
        case .weather: return ("Hava özeti", "cloud.sun", "Weather Summary", "Günlük")
        case .air: return ("Hava kirleticileri", "aqi.medium", "Air Pollutants", "Günlük")
        case .radar: return ("Radar geçmişi", "cloud.heavyrain", "Radar History", "Günlük")
        case .news: return ("Haber akışı", "newspaper", "News Feed", "Günlük")
        case .music: return ("Müzik denetimi", "music.note", "Music Controls", "Günlük")
        case .audio: return ("Ses giriş ve çıkışı", "speaker.wave.2", "Audio Devices", "Günlük")
        case .hourglass: return ("Kum saati", "hourglass", "Hourglass", "Üç boyutlu")
        case .landscape: return ("Kır evi", "mountain.2", "Country Cottage", "Üç boyutlu")
        case .mac: return ("Mac’im", "laptopcomputer", "My Mac", "Üç boyutlu")
        case .concert: return ("Müzik sahnesi", "hifispeaker.2", "Music Stage", "Üç boyutlu")
        case .system: return ("Sistem ayrıntıları", "cpu", "System Overview", "Sistem")
        case .activity: return ("Yoğun işlemler", "chart.bar", "Top Processes", "Sistem")
        case .battery: return ("Pil ayrıntıları", "battery.75percent", "Battery Details", "Sistem")
        case .energy: return ("Pil gücü", "bolt", "Battery Power", "Sistem")
        case .temperature: return ("Pil sıcaklığı", "thermometer.medium", "Battery Temperature", "Sistem")
        case .devices: return ("Giriş aygıtları", "keyboard", "Input Devices", "Sistem")
        case .cameraMic: return ("Kamera ve mikrofon", "mic", "Camera & Microphone", "Sistem")
        case .network: return ("Ağ özeti", "arrow.up.arrow.down", "Network Summary", "Sistem")
        case .disks: return ("Diskler", "internaldrive", "Volumes", "Sistem")
        case .ports: return ("USB ve ekranlar", "cable.connector", "USB & Displays", "Sistem")
        case .timeMachine: return ("Son yedek", "clock.arrow.circlepath", "Last Backup", "Sistem")
        case .appTime: return ("Uygulama süresi", "app.dashed", "App Usage", "Sistem")
        case .github: return ("GitHub deposu", "chevron.left.forwardslash.chevron.right", "GitHub Repository", "Sistem")
        case .speedTest: return ("Hız testi", "speedometer", "Speed Test", "Sistem")
        case .note: return ("Not", "note.text", "Sticky Note", "Çalışma alanı")
        case .quote: return ("Günün sözü", "quote.opening", "Daily Quote", "Çalışma alanı")
        case .photos: return ("Fotoğraflar", "photo", "Photos", "Çalışma alanı")
        case .apps: return ("Uygulamalar", "square.grid.2x2", "App Launcher", "Çalışma alanı")
        case .shortcut: return ("Kestirmeler", "command", "Shortcuts", "Çalışma alanı")
        case .home: return ("Ev kestirmeleri", "house", "Home Shortcuts", "Çalışma alanı")
        case .web: return ("Web görünümü", "safari", "Web View", "Çalışma alanı")
        case .git: return ("Yerel Git durumu", "point.3.connected.trianglepath.dotted", "Local Git Status", "Çalışma alanı")
        case .reading: return ("Okuma listesi", "book", "Reading List", "Çalışma alanı")
        case .breaks: return ("Mola hatırlatıcısı", "figure.stand", "Break Reminder", "Sağlık")
        case .breathe: return ("Nefes ritmi", "wind", "Breathing Pace", "Sağlık")
        case .water: return ("Su takibi", "drop", "Water Log", "Sağlık")
        case .pollen: return ("Polen tahmini", "leaf", "Pollen Forecast", "Sağlık")
        case .clipboard: return ("Pano geçmişi", "clipboard", "Clipboard History", "Araçlar ve veri")
        case .dropZone: return ("Dosya rafı", "tray.and.arrow.down", "File Shelf", "Araçlar ve veri")
        case .folder: return ("Klasör", "folder", "Folder", "Araçlar ve veri")
        case .trash: return ("Çöp Sepeti", "trash", "Trash", "Araçlar ve veri")
        case .calculator: return ("Hesap makinesi", "plus.forwardslash.minus", "Calculator", "Araçlar ve veri")
        case .convert: return ("Birim çevirici", "ruler", "Unit Converter", "Araçlar ve veri")
        case .currencies: return ("Döviz çevir", "banknote", "Currency Converter", "Araçlar ve veri")
        case .stocks: return ("Seans grafiği", "chart.xyaxis.line", "Trading Session", "Araçlar ve veri")
        case .crypto: return ("Kripto fiyatı", "bitcoinsign.circle", "Crypto Price", "Araçlar ve veri")
        case .password: return ("Parola üret", "key", "Password Generator", "Araçlar ve veri")
        case .toolbox: return ("Uyku seçenekleri", "moon.zzz", "Sleep Controls", "Araçlar ve veri")
        case .dropTools: return ("Dosya araçları", "wand.and.stars", "File Tools", "Araçlar ve veri")
        case .revenue: return ("CSV gelir özeti", "chart.pie", "CSV Revenue", "Araçlar ve veri")
        case .terminal: return ("Sistem komutları", "terminal", "System Commands", "Araçlar ve veri")
        case .compare: return ("Metin farkı", "text.badge.checkmark", "Text Diff", "Araçlar ve veri")
        case .aiLimits: return ("AI Limitleri", "gauge.with.dots.needle.50percent", "AI Limits", "Geliştirici")
        case .servers: return ("Yerel sunucular", "server.rack", "Local Servers", "Geliştirici")
        case .pulls: return ("Açık PR’lar", "arrow.triangle.branch", "Open Pull Requests", "Geliştirici")
        case .uptime: return ("Site yanıtı", "network", "Website Response", "Geliştirici")
        case .map: return ("Dünya haritası", "globe.europe.africa", "World Map", "Görsel")
        case .moon: return ("Ay evreleri", "moon.stars", "Moon Phases", "Görsel")
        case .sun: return ("Güneş saatleri", "sun.max", "Sunrise & Sunset", "Görsel")
        case .football: return ("Maçlar", "soccerball", "Football Scores", "Görsel")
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
