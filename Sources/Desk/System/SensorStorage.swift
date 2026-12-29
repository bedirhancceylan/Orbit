import SwiftUI

struct SensorDriveArt: View {
    var body: some View {
        ZStack {
            let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
            shape.fill(InkColor.hex(0x192239)).frame(width: 88, height: 75)
            shape.fill(LinearGradient(colors: [InkColor.hex(0x97A4DC), InkColor.hex(0x3B5382)],
                                      startPoint: .top, endPoint: .bottom))
                .frame(width: 88, height: 65).offset(y: -5)
            shape.fill(LinearGradient(colors: [InkColor.hex(0x90BFEA), InkColor.hex(0x677AA8)],
                                      startPoint: .top, endPoint: .bottom))
                .frame(width: 82, height: 59).offset(y: -5)
            ZStack {
                Circle().fill(LinearGradient(colors: [InkColor.hex(0xD8F0FF), InkColor.hex(0x91A2EC)],
                                             startPoint: .leading, endPoint: .trailing))
                    .overlay(Circle().strokeBorder(InkColor.hex(0x415780), lineWidth: 2))
                Circle().fill(InkColor.hex(0x5369A6)).frame(width: 16)
                Circle().fill(InkColor.hex(0xD6F3FF)).frame(width: 6)
                Capsule().fill(InkColor.hex(0x2B3C6E)).frame(width: 23, height: 4)
                    .rotationEffect(.degrees(34)).offset(x: 18, y: 11)
                Capsule().fill(.white).frame(width: 21, height: 2)
                    .rotationEffect(.degrees(34)).offset(x: 18, y: 10)
            }.frame(width: 44, height: 44).offset(y: -6)
            Capsule().fill(InkColor.hex(0x090F20)).frame(width: 28, height: 3).offset(x: -18, y: 32)
            Circle().fill(InkColor.hex(0x91F5D2)).frame(width: 4, height: 4).offset(x: 30, y: 32)
        }.frame(width: 88, height: 75).accessibilityHidden(true)
    }
}

extension MeterReadings.Disk {
    /// Standalone storage always describes free space. Never reconstruct
    /// a ratio by parsing an old label or reversing a rounded percentage.
    var freeFraction: Double? {
        guard let free, let total, total > 0, (0...total).contains(free) else { return nil }
        return Double(free) / Double(total)
    }
    var freeLabel: String {
        if let free { return free < 0 ? "—" : SystemText.bytes(free) }
        return available.isEmpty ? "—" : available
    }
    var detailLines: [String] {
        let freeText = freeLabel + orbitText(" boş", " free")
        guard let total, total > 0, freeFraction != nil else { return [freeText] }
        return [freeText, SystemText.bytes(total) + orbitText(" toplam", " total")]
    }
    var summary: String { detailLines.joined(separator: " · ") }
    var spoken: String {
        let full = name + ", " + summary
        guard let fraction = freeFraction else { return full }
        return full + ", " + OrbitFormat.current.percent(fraction * 100, digits: 1) + orbitText(" boş", " free")
    }
}
