import SwiftUI

struct MeterActivity: View {
    let data: MeterReadings
    private let colors = [MeterInk.blue, Color.rgb(0xFF9952), MeterInk.violet]

    var body: some View {
        ZStack {
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Text("CPU").font(.system(size: 11, weight: .medium)).tracking(1.1).foregroundStyle(MeterInk.secondary)
                Text(data.cpu.map { MeterReadings.percent($0) + " %" } ?? "–").font(.system(size: 21, weight: .medium, design: .rounded)).monospacedDigit()
                Spacer()
            }.frame(width: 220).position(x: 126, y: 27)
            Button {
                if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.ActivityMonitor") {
                    NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
                }
            } label: {
                Image(systemName: "arrow.up.right").font(.system(size: 12, weight: .medium))
                    .foregroundStyle(MeterInk.tertiary).frame(width: 28,height: 28).contentShape(Rectangle())
            }.position(x: 227, y: 25).help("Etkinlik Monitörü’nü aç").accessibilityLabel("Etkinlik Monitörü’nü aç")
            cores.frame(width: 220, height: 41).position(x: 126, y: 64.5)
            HStack(spacing: 6) {
                Text("Memory").foregroundStyle(MeterInk.secondary)
                Text(data.memory).fontWeight(.medium).monospacedDigit()
                Spacer(minLength: 0)
                if !data.pressure.isEmpty {
                    Circle().fill(data.measuredAt == nil ? MeterInk.green : MeterInk.blue).frame(width: 7,height: 7)
                    Text(data.pressure).font(.system(size: 11.4)).foregroundStyle(MeterInk.secondary).monospacedDigit()
                }
            }.font(.system(size: 13)).lineLimit(1).frame(width: 220).position(x: 126, y: 103)
            MeterStack(fractions: data.segments, colors: colors)
                .frame(width: 220, height: 5).position(x: 126, y: 118)
            legend.frame(width: 220, alignment: .leading).position(x: 126, y: 131)
            HStack(spacing: 4) {
                Text("BUSIEST").tracking(1.3).font(.system(size: 10.3, weight: .semibold))
                Image(systemName: "arrow.up.arrow.down").font(.system(size: 9))
            }.foregroundStyle(MeterInk.tertiary)
                .frame(width: 220,alignment: .leading).position(x: 126,y: 156)
            if data.top.isEmpty {
                Text("–").foregroundStyle(MeterInk.secondary).position(x: 126, y: 199)
            } else {
                ForEach(0..<min(3,data.top.count), id: \.self) { index in
                    let row = data.top[index]
                    HStack {
                        Text(row.name).lineLimit(1)
                        Spacer(minLength: 8)
                        Text(String(format: "%.0f %%", row.load)).monospacedDigit().fixedSize()
                    }.font(.system(size: 13.2, weight: .regular)).frame(width: 220)
                        .position(x: 126, y: 179 + 23 * CGFloat(index)).accessibilityElement(children: .combine)
                }
            }
        }.frame(width: 252,height: 252)
    }

    private var cores: some View {
        HStack(alignment: .bottom, spacing: data.cores.count > 20 ? 1.5 : 3.5) {
            ForEach(0..<max(1, data.cores.count), id: \.self) { index in
                let load = data.cores.isEmpty ? 0 : data.cores[index]
                RoundedRectangle(cornerRadius: 2, style: .continuous).fill(.white.opacity(0.08))
                    .overlay(alignment: .bottom) {
                        RoundedRectangle(cornerRadius: 1.6, style: .continuous)
                            .fill(load >= 0.5 ? MeterInk.amber : MeterInk.mint)
                            .frame(height: 41 * max(0,min(1,load)))
                    }
                    .accessibilityLabel("Çekirdek \(index + 1)").accessibilityValue(data.cores.isEmpty ? "–" : MeterReadings.percent(load) + "%")
            }
        }
    }

    private var legend: some View {
        HStack(spacing: 8) {
            ForEach(0..<3, id: \.self) { i in
                HStack(spacing: 3.5) {
                    Circle().fill(colors[i]).frame(width: 6, height: 6)
                    Text(["App","Wired","Compressed"][i]).font(.system(size: 10.4)).foregroundStyle(MeterInk.secondary)
                }
                .accessibilityElement(children: .combine)
                .accessibilityValue(data.segments.indices.contains(i) ? MeterReadings.percent(data.segments[i]) + "%" : "–")
            }
        }
    }
}

struct MeterDevices: View {
    var data: MeterReadings
    var sampled: Bool
    var refresh: () -> Void
    @State private var page = 0
    @State private var turns = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let n = max(1, (data.devices.count + 3) / 4)
        let visible = Array(data.devices.dropFirst((page % n) * 4).prefix(4))
        ZStack {
            if visible.isEmpty {
                Text(sampled ? orbitText("Bağlı aygıt bulunamadı","No devices found") : orbitText("Aygıtlar aranıyor…","Scanning devices…"))
                    .font(.system(size: 12)).foregroundStyle(MeterInk.secondary)
            }
            ForEach(visible.indices, id: \.self) { idx in
                let entry = visible[idx]
                HStack(spacing: 11) {
                    glyph(entry.icon).frame(width: 27,height: 29)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title(entry)).font(.system(size: 14.4, weight: .regular))
                        Text(detail(entry)).font(.system(size: 11.8)).foregroundStyle(MeterInk.secondary).monospacedDigit()
                    }.lineLimit(1).truncationMode(.middle)
                }
                .frame(width: 226, alignment: .leading)
                .position(x: 126, y: 31.5 + CGFloat(idx) * 43.8).accessibilityElement(children: .combine)
                .help(title(entry) + " · " + detail(entry))
            }
            if let ports = data.ports {
                portLine(ports).position(x: 126, y: 232)
            } else if sampled {
                Rectangle().fill(.white.opacity(0.12)).frame(width: 222, height: 0.7).position(x: 126, y: 201)
                HStack(spacing: 9) {
                    if let time = data.measuredAt {
                        Circle().fill(data.devices.isEmpty ? MeterInk.tertiary : MeterInk.mint)
                            .frame(width: 6, height: 6)
                        Text(time, format: .dateTime.hour().minute().second()).monospacedDigit()
                            .accessibilityLabel(orbitText("Son tarama", "Last scan"))
                            .accessibilityValue(time.formatted(date:.omitted, time:.standard))
                    }
                    Spacer(minLength: 0)
                    if n > 1 {
                        Button {
                            page = (page + 1) % n
                        } label: {
                            HStack(spacing: 4) {
                                Text("\((page % n) + 1) / \(n)").monospacedDigit()
                                Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold))
                            }.padding(.horizontal, 8).frame(height: 24).background(.white.opacity(0.10), in: Capsule())
                        }.help(orbitText("Diğer aygıtlar", "More devices"))
                    }
                    Button {
                        if !reduceMotion { withAnimation(.easeOut(duration:0.43)) { turns += 1 } }
                        refresh()
                    } label: {
                        Image(systemName:"arrow.clockwise").font(.system(size: 12, weight:.semibold))
                            .rotationEffect(.degrees(360 * Double(turns)))
                            .frame(width: 28,height: 28).background(.white.opacity(0.11),in: Circle())
                            .contentShape(Circle())
                    }.help(orbitText("Aygıtları yenile","Refresh devices"))
                     .accessibilityLabel(orbitText("Aygıtları yenile","Refresh devices"))
                }.font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(MeterInk.secondary)
                    .frame(width: 222).position(x: 126, y: 225)
            }
        }.frame(width: 252, height: 252)
    }

    private func title(_ row: MeterReadings.Device) -> String {
        guard sampled else { return row.name }
        switch (row.icon,row.name) {
        case (.plug,"Adaptör"): return orbitText("Adaptör","Power adapter")
        case (.battery,"Bu Mac"): return orbitText("Bu Mac","This Mac")
        case (.display,"Dahili ekran"): return orbitText("Dahili ekran","Built-in display")
        case (.display,"Harici ekran"): return orbitText("Harici ekran","External display")
        default: return row.name
        }
    }

    private func detail(_ row: MeterReadings.Device) -> String {
        guard sampled else { return row.details }
        switch row.icon {
        case .disk:
            return row.details.replacingOccurrences(of:" free",with:orbitText(" boş"," free"))
        case .plug:
            return row.details.replacingOccurrences(of:" kapasite", with:orbitText(" kapasite"," capacity"))
                .replacingOccurrences(of:"Harici güç", with:orbitText("Harici güç","External power"))
        case .battery:
            return row.details.replacingOccurrences(of:"Pil", with:orbitText("Pil","Battery"))
        default: return row.details
        }
    }

    @ViewBuilder private func glyph(_ kind: MeterReadings.Device.Glyph) -> some View {
        let blue = LinearGradient(colors: [Color.rgb(0x8DDCFF), Color.rgb(0x338AF2), Color.rgb(0x376BE5)], startPoint: .top, endPoint: .bottom)
        switch kind {
        case .battery:
            Image(systemName:"laptopcomputer")
                .font(.system(size: 21, weight:.medium)).foregroundStyle(MeterInk.green)
        case .usb:
            Image(systemName:"cable.connector")
                .font(.system(size: 21, weight:.medium)).foregroundStyle(blue)
        case .plug:
            Canvas { context, _ in
                var p = Path()
                p.move(to: CGPoint(x: 7, y: 14))
                p.addCurve(to: CGPoint(x: 21, y: 20), control1: CGPoint(x: 7, y: 31), control2: CGPoint(x: 21, y: 28))
                p.addLine(to: CGPoint(x: 21,y: 8))
                let green = Color.rgb(0x47D865)
                context.stroke(p, with: .color(green), style: StrokeStyle(lineWidth: 2.1,lineCap: .round))
                for x: CGFloat in [4, 9] {
                    context.fill(Path(roundedRect: CGRect(x: x,y: 1,width: 1.8,height: 7), cornerRadius: 1), with: .color(.white.opacity(0.80)))
                }
                let rect = Path(roundedRect: CGRect(x: 1, y: 5, width: 12,height: 14), cornerRadius: 3.5)
                context.fill(rect, with: .linearGradient(Gradient(colors: [Color.rgb(0x8DFF87), green, Color.rgb(0x1AA753)]),
                                                   startPoint: .zero, endPoint: CGPoint(x: 13,y: 19)))
                context.fill(Path(roundedRect: CGRect(x: 15, y: 7,width: 12,height: 4), cornerRadius: 1.8), with: .color(green))
            }
        case .hub:
            ZStack {
                Capsule().fill(blue).frame(width: 3,height: 15).offset(y: -6)
                Capsule().fill(blue).frame(width: 6,height: 8).offset(y: -10)
                RoundedRectangle(cornerRadius: 3).fill(blue).frame(width: 27,height: 10)
                    .overlay {
                        HStack(spacing: 2) {
                            ForEach(0..<3,id:\.self) { _ in
                                RoundedRectangle(cornerRadius: 1).fill(.black.opacity(0.62)).frame(width: 5,height: 3)
                            }
                        }
                    }.offset(y: 6)
            }
        case .display:
            ZStack {
                Capsule().fill(.white.opacity(0.58)).frame(width: 4,height: 8).offset(y: 8)
                Capsule().fill(.white.opacity(0.68)).frame(width: 11,height: 1.7).offset(y: 12)
                RoundedRectangle(cornerRadius: 2.7).fill(blue)
                    .overlay(RoundedRectangle(cornerRadius: 2.7).strokeBorder(.white.opacity(0.52),lineWidth: 1))
                    .frame(width: 26.5,height: 18).offset(y: -1)
            }
        case .disk:
            ZStack {
                Path { p in
                    p.move(to: CGPoint(x: 0.5,y: 18)); p.addLine(to: CGPoint(x: 4.5,y: 7))
                    p.addQuadCurve(to: CGPoint(x: 7,y: 5),control: CGPoint(x: 5,y: 5))
                    p.addLine(to: CGPoint(x: 20,y: 5)); p.addQuadCurve(to: CGPoint(x: 22.5,y: 7),control: CGPoint(x: 22,y: 5))
                    p.addLine(to: CGPoint(x: 26.5,y: 18)); p.closeSubpath()
                }.fill(blue)
                RoundedRectangle(cornerRadius: 2.4).fill(blue).frame(width: 26.5,height: 6)
                    .overlay(alignment: .trailing) { Circle().fill(.white).frame(width: 2,height: 2).padding(.trailing, 3) }
                    .offset(y: 5)
            }
        }
    }

    private func portLine(_ filled: [Bool]) -> some View {
        HStack(spacing: 6) {
            ForEach(filled.indices, id: \.self) { index in
                if index == 3 {
                    Text("\(filled.filter { !$0 }.count) free")
                        .font(.system(size: 10.3)).foregroundStyle(MeterInk.secondary).padding(.horizontal, 4)
                }
                RoundedRectangle(cornerRadius: index == 0 ? 1.3 : 3)
                    .fill(.white.opacity(filled[index] ? 0.83 : 0))
                    .overlay(RoundedRectangle(cornerRadius: index == 0 ? 1.3 : 3)
                        .strokeBorder(.white.opacity(filled[index] ? 0 : 0.57), lineWidth: 1.1))
                    .frame(width: [25,16,16,16,20][index % 5], height: index == 0 ? 6 : 5)
            }
            Spacer(minLength: 0)
        }.frame(width: 228)
    }
}
