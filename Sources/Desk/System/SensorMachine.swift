import SwiftUI

struct SensorCores: View {
    let cores: [Double]
    var ink = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduced
    var body: some View {
        let p = SystemPalette(scheme)
        GeometryReader { proxy in
            let step = proxy.size.width / CGFloat(max(1, cores.count))
            let width = max(1, step * 0.78)
            HStack(spacing: max(0, step - width)) {
                ForEach(cores.indices, id: \.self) { index in
                    let value = min(1, max(0, cores[index]))
                    ZStack(alignment: .bottom) {
                        RoundedRectangle(cornerRadius: min(4, width / 3)).fill(p.plate)
                        RoundedRectangle(cornerRadius: min(4, width / 3))
                            .fill(LinearGradient(colors: ink ? [InkColor.hex(0xE3D7FF), InkColor.hex(0x8454D5)] :
                                                    [p.aqua, p.lilac], startPoint: .top, endPoint: .bottom))
                            .frame(height: proxy.size.height * value)
                    }.frame(width: width)
                }
            }
        }.animation(reduced ? nil : .easeOut(duration: 0.20), value: cores)
            .accessibilityHidden(true)
    }
}

struct SystemProgramIcon: View {
    let name: String
    let side: CGFloat
    private var appearance: (String, Color, Color) {
        switch name {
        case "Draft": return ("doc.text", InkColor.hex(0x70DAF5), InkColor.hex(0x335BC6))
        case "Sketch": return ("diamond", InkColor.hex(0xFFCF77), InkColor.hex(0xEB603A))
        case "Read": return ("book.closed", InkColor.hex(0xD7A6FF), InkColor.hex(0x8053D6))
        default: return ("app.dashed", InkColor.hex(0x7D90AB), InkColor.hex(0x405476))
        }
    }
    var body: some View {
        let (symbol, top, bottom) = appearance
        Group {
            if symbol == "app.dashed" { Text(String(name.prefix(1)).uppercased()) }
            else { Image(systemName: symbol) }
        }.font(.system(size: side * 0.56, weight: .medium)).foregroundStyle(.white)
            .frame(width: side, height: side)
            .background(LinearGradient(colors: [top, bottom], startPoint: .top, endPoint: .bottom),
                        in: RoundedRectangle(cornerRadius: side * 0.27, style: .continuous))
            .accessibilityHidden(true)
    }
}
