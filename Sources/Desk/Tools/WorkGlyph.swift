import Foundation

/// The picture on the tile of a scene. It illustrates the name of the shortcut
/// and never claims that a lamp is on, because the card cannot know that.
struct WorkGlyph: Equatable {
    enum Tint: CaseIterable { case mint, violet, ice, gold, pink, lime, ember }
    let symbol: String
    let tint: Tint

    /// A stem opens a word. With = in front it has to be the whole word.
    static let table: [(stems: [String], symbol: String, tint: Tint)] = [
        (["gece", "night", "uyku", "sleep", "yatak", "=bed", "bedtime", "bedroom"], "moon.fill", .violet),
        (["sabah", "morning", "gunaydin", "wake"], "sun.max.fill", .gold),
        (["aksam", "evening", "sunset"], "sunset.fill", .ember),
        (["lamba", "lamp", "isik", "light", "avize"], "lightbulb.fill", .gold),
        (["perde", "curtain", "panjur", "blind", "shade"], "curtains.closed", .ice),
        (["film", "movie", "sinema", "cinema", "=tv"], "film.fill", .pink),
        (["klima", "kombi", "isit", "heat", "cool", "thermostat", "=ac"], "thermometer.medium", .ice),
        (["=fan", "vantilator"], "fan.fill", .ice),
        (["kapi", "door", "garaj", "garage"], "door.left.hand.closed", .mint),
        (["kilit", "lock", "alarm", "guvenlik", "security"], "lock.fill", .mint),
        (["odak", "focus", "calisma", "=calis", "study", "=work"], "target", .violet),
        (["=not", "notlar", "note", "=yaz", "write"], "square.and.pencil", .gold),
        (["sunum", "present", "slide"], "play.rectangle.fill", .ice),
        (["muzik", "music", "sarki", "playlist"], "music.note", .pink),
        (["mesaj", "message", "mail", "posta"], "envelope.fill", .ice),
        (["foto", "photo", "resim", "image", "ekran", "screen"], "photo.fill", .pink),
        (["zaman", "timer", "sayac"], "timer", .mint),
        (["=ev", "=eve", "=home"], "house.fill", .mint)
    ]

    static func pick(_ name: String, home: Bool) -> WorkGlyph {
        let plain = folded(name)
        let words = plain.split { !$0.isLetter && !$0.isNumber }
        func fits(_ stem: String) -> Bool {
            stem.hasPrefix("=") ? words.contains { $0 == stem.dropFirst() } : words.contains { $0.hasPrefix(stem) }
        }
        if let row = table.first(where: { $0.stems.contains(where: fits) }) { return .init(symbol: row.symbol, tint: row.tint) }
        // The color of any other name comes from its letters. It stays the same
        // when a scene before it leaves.
        let sum = plain.utf8.reduce(UInt32(2_166_136_261)) { ($0 ^ UInt32($1)) &* 16_777_619 }
        return .init(symbol: home ? "house.fill" : "play.fill", tint: [Tint.mint, .violet, .ice, .gold, .pink, .lime][Int(sum % 6)])
    }

    /// Small letters without accents. The Turkish ı counts as i.
    static func folded(_ name: String) -> String {
        name.lowercased().replacingOccurrences(of: "ı", with: "i").folding(options: [.diacriticInsensitive, .widthInsensitive], locale: nil)
    }
}
