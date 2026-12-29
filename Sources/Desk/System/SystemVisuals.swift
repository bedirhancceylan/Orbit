import SwiftUI

struct SystemPalette {
    let light: Bool
    init(_ scheme: ColorScheme) { light = scheme == .light }
    private func color(_ dark: Int, _ lightMode: Int) -> Color { InkColor.hex(light ? lightMode : dark) }
    var text: Color { color(0xF7F9FC, 0x151920) }
    var sub: Color { color(0xBBC2CF, 0x505969) }
    var plate: Color { color(0x20252F, 0xE4E9F1) }
    var line: Color { color(0x333A47, 0xCDD5DF) }
    var mint: Color { color(0x91F5D2, 0x096B58) }
    var aqua: Color { color(0x65E7E1, 0x006D72) }
    var lilac: Color { color(0xC0A8FF, 0x6B42B9) }
    var warm: Color { color(0xFFBC75, 0x974800) }
    var onMint: Color { color(0x0D211C, 0xFFFFFF) }
    var background: Color { color(0x090B10, 0xF8F9FC) }
    func resource(_ key: String) -> Color {
        switch key {
        case "RAM": return lilac
        case "Disk": return warm
        case "GPU": return mint
        default: return aqua
        }
    }
}

enum SystemText {
    static var wait: String { orbitText("Ölçülüyor…", "Measuring…") }
    static var unavailable: String { orbitText("Ölçülemedi", "Reading unavailable") }
    static var resume: String { orbitText("Devam et", "Resume") }
    static var freeSpace: String { orbitText("Boş alan", "Free space") }
    static var memory: String { orbitText("Bellek", "Memory") }
    static var processes: String { orbitText("Yoğun işlemler", "Top processes") }
    static var cancel: String { orbitText("Vazgeç", "Cancel") }
    static var stop: String { orbitText("Durdur", "Stop") }
    static func percent(_ value: Double?) -> String {
        guard let value, value.isFinite else { return "—" }
        return OrbitFormat.current.percent(value * 100)
    }
    static func one(_ value: Double) -> String {
        let rounded = (value * 10).rounded() / 10
        return OrbitFormat.current.number(rounded, digits: rounded == rounded.rounded() ? 0 : 1)
    }
    static func bytes(_ bytes: Int64) -> String {
        let count = Double(bytes)
        let f = OrbitFormat.current
        if count >= 1e12 {
            let tera = (count / 1e10).rounded() / 100
            let digits = tera == tera.rounded() ? 0 : tera * 10 == (tera * 10).rounded() ? 1 : 2
            return f.number(tera, digits: digits) + " TB"
        }
        if count >= 1e9 { return one(count / 1e9) + " GB" }
        if count >= 1e6 { return f.number(count / 1e6) + " MB" }
        if count >= 1000 { return f.number(count / 1000) + " kB" }
        return f.number(count) + " B"
    }
    static func stamp(_ date: Date) -> String {
        OrbitFormat.current.date(date, template: "d MMM") + " · " + OrbitFormat.current.time(date)
    }
    static func duration(_ seconds: Double) -> String {
        let n = Int(max(0, seconds))
        if n < 60 { return orbitText("\(n) sn", "\(n) s") }
        return OrbitFormat.current.duration(minutes: n / 60)
    }
}

struct SystemBar: View {
    let value: Double?
    let color: Color
    var height: CGFloat = 7
    var instant = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduced
    var body: some View {
        GeometryReader { size in
            ZStack(alignment: .leading) {
                Capsule().fill(SystemPalette(scheme).plate)
                if let value, value.isFinite, value > 0 {
                    Capsule().fill(color).frame(width: size.size.width * min(1, value))
                }
            }.clipShape(Capsule())
        }
        .frame(height: height)
        .animation(instant || reduced ? nil : .easeOut(duration: 0.16), value: value)
        .accessibilityHidden(true)
    }
}
