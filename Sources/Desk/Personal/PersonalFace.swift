import SwiftUI

/// Reference time and examples are separate from widget geometry. The desktop
/// uses a running clock and Calendar unless the host requests a fixed preview.
enum PersonalSamples {
    static let now = Date(timeIntervalSince1970: 1_798_449_647)
    static let zone = TimeZone(secondsFromGMT: 0)!
    static let target = Date(timeIntervalSince1970: 1_798_761_600)
    static let dayProgress = 0.39
    static let sunPosition = 0.35
    static let files = ["Invoice.pdf", "Lake.jpg", "Ideas.md"]
    static let clipboard = ["See you at 6 by the lake", "example.org"]
    static let audio = ("AirPods Pro","Bluetooth",62)
    static let rates = ["EUR":1.0, "USD":1.1389, "GBP":0.8552, "CHF":0.9284]
    static let rising = PersonalStock(code: "AAPL", unit: "USD", price: 222.22, percent: 3.84,
        samples: [0.37,0.16,0.17,0.12,0.18,0.28,0.27,0.33,0.47,0.61,0.59,0.49,0.45,0.42,0.37,0.29,0.39,0.53,0.54,0.46,0.51,0.63,0.71,0.76,0.88,0.92])
    static let falling = PersonalStock(code: "AAPL", unit: "USD", price: 211.40, percent: -1.22,
        samples: [0.65,0.67,0.73,0.64,0.67,0.76,0.81,0.62,0.66,0.60,0.64,0.48,0.35,0.39,0.42,0.30,0.33,0.26,0.27,0.24,0.16,0.24,0.12])
}

struct PersonalFace: View {
    @ObservedObject var tile: Tile
    let id: PanelID

    var body: some View {
        Group {
            switch id {
            case .clock, .countdown, .day, .calendar: PersonalDates(tile: tile, id: id)
            case .files: PersonalFiles(tile: tile)
            case .audio: PersonalAudio(tile: tile)
            case .music: PersonalPlayer(tile: tile)
            case .clipboard: PersonalClipboard(tile: tile)
            case .stock: PersonalPrice(tile: tile)
            case .currency: PersonalCurrency(tile: tile)
            default: EmptyView()
            }
        }
        .buttonStyle(.plain)
        .lineLimit(1)
    }
}

extension Tile {
    func personalOption(_ key: String, _ fallback: String = "") -> Binding<String> {
        Binding(get: { self.options[key] ?? fallback }, set: { self.options[key] = $0 })
    }
    func personalData<T: Decodable>(_ type: T.Type, _ key: String) -> T? {
        guard let raw = options[key] else { return nil }
        return try? JSONDecoder().decode(type, from: Data(raw.utf8))
    }
    func savePersonalData<T: Encodable>(_ value: T, _ key: String) {
        if let data = try? JSONEncoder().encode(value) {
            options[key] = String(decoding: data, as: UTF8.self)
        }
    }
}

struct PersonalSettings: View {
    @ObservedObject var tile: Tile
    let id: PanelID
    @ViewBuilder var body: some View {
        switch id {
        case .clock, .day:
            Picker(orbitText("Saat dilimi","Time zone"), selection: tile.personalOption("pZone")) {
                Text(orbitText("Mac ile aynı","Same as Mac")).tag("")
                ForEach(TimeZone.knownTimeZoneIdentifiers, id: \.self) { zone in
                    Text(zone.replacingOccurrences(of: "_", with: " ")).tag(zone)
                }
            }
            if id == .day { PersonalDaylight(tile:tile) }
            if id == .clock {
                let format = OrbitFormat.current
                Picker(orbitText("Saat biçimi","Time format"),selection: Binding(get: {
                    format.usesTwelveHour(tile.options["12h"]) ? "1" : "0"
                },set: { tile.options["12h"] = $0 })) {
                    Text(orbitText("24 saat","24-hour")).tag("0")
                    Text(orbitText("12 saat","12-hour")).tag("1")
                }.pickerStyle(.segmented)
            }
        case .countdown:
            let date = PersonalDateModel(tile:tile,date:.now)
            TextField(orbitText("Başlık","Title"),text: tile.personalOption("pHeading",orbitText("Yılbaşı","New Year")))
            DatePicker(orbitText("Hedef","Target"),selection: Binding(get: {
                PersonalDateModel(tile:tile,date:.now).target
            },set: { tile.options["pTarget"] = String($0.timeIntervalSince1970) }))
                .environment(\.locale, date.pickerLocale)
                .environment(\.calendar, date.calendar)
                .environment(\.timeZone, date.calendar.timeZone)
            Button(orbitText("Bir sonraki yılbaşı","Next New Year")) {
                tile.options.removeValue(forKey:"pHeading")
                let next = PersonalDateModel(date:.now,preview:false,options:[:]).target
                tile.options["pTarget"] = String(next.timeIntervalSince1970)
            }
        case .calendar:
            Button(orbitText("Bugüne dön","Today")) { tile.options.removeValue(forKey: "pSelection") }
            Text(orbitText("Ayı oklarla değiştir, günü takvimden seç.","Change the month with the arrows, then select a date.")).font(.caption)
        case .files:
            PersonalFileOptions(tile:tile)
        case .audio:
            PersonalOutputSettings(tile:tile)
        case .music:
            PersonalPlayerSettings(tile:tile)
        case .currency, .stock:
            PersonalPriceOptions(tile: tile, currency: id == .currency)
        case .clipboard:
            Text(orbitText("Masaüstü kartında Takibi başlat’ı seç. Onaydan sonraki son iki metin bellekte tutulur. Bir satıra tıklayarak tekrar kopyala.",
                           "Choose Start tracking on the desktop card. The two newest texts copied after you confirm stay in memory. Click a row to copy again."))
                .font(.callout).fixedSize(horizontal:false,vertical:true)
            if tile.trackingClipboard {
                Button(orbitText("Durdur ve sil","Stop and clear")) {tile.clipboardSession.stop()}
            }
        default: EmptyView()
        }
    }
}
