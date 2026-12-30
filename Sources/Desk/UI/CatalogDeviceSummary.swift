import SwiftUI

/// Gallery-only device summaries. No hardware, feed, session or camera access.
struct CatalogDeviceSummary: View {
    let entry: CatalogEntry

    static func supports(_ entry: CatalogEntry) -> Bool {
        switch entry {
        case .panel(.cpu), .panel(.network), .panel(.desk), .panel(.storage), .panel(.devices),
             .tool(.devices), .tool(.ports), .tool(.timeMachine), .tool(.speedTest), .tool(.audio),
             .tool(.mac), .tool(.mirror), .ink(.cpu), .ink(.network): return true
        default: return false
        }
    }

    private let ink = Color.rgb(0x0A0C10), soft = Color.rgb(0xBBC2CF)
    private let mint = Color.rgb(0x7CF2C4), gold = Color.rgb(0xFFD779)
    private let aqua = Color.rgb(0x65E7E1), lilac = Color.rgb(0xC0A8FF)
    private var format: OrbitFormat { .current }

    var body: some View {
        if Self.supports(entry) {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 20).padding(.vertical, 15)
                .frame(height: 168)
                .background(ink)
                .foregroundStyle(.white).lineLimit(1)
        }
    }

    @ViewBuilder private var content: some View {
        switch entry {
        case .panel(.cpu): processor
        case .panel(.network): traffic(bits: false)
        case .panel(.desk): desk
        case .panel(.storage): storage
        case .panel(.devices): connected
        case .tool(.devices): batteries
        case .tool(.ports): ports
        case .tool(.timeMachine): backup
        case .tool(.speedTest): speed
        case .tool(.audio): audio
        case .tool(.mac): computer
        case .tool(.mirror): mirror
        case .ink(.cpu): cores
        case .ink(.network): traffic(bits: true)
        default: EmptyView()
        }
    }

    private func label(_ value: String, _ size: CGFloat, _ color: Color = .white,
                       _ weight: Font.Weight = .semibold) -> some View {
        Text(verbatim: value).font(.system(size: size, weight: weight))
            .foregroundStyle(color).fixedSize()
    }

    private func number(_ value: String, _ size: CGFloat, _ color: Color = .white) -> some View {
        Text(verbatim: value).font(.system(size: size, weight: .semibold, design: .rounded))
            .monospacedDigit().foregroundStyle(color).fixedSize()
    }

    private func track(_ value: Double, _ tint: Color, height: CGFloat = 7) -> some View {
        GeometryReader { box in
            ZStack(alignment: .leading) {
                Capsule().fill(soft.opacity(0.15))
                Capsule().fill(tint).frame(width: box.size.width * min(1, max(0, value)))
            }
        }.frame(height: height)
    }

    private var rule: some View { Rectangle().fill(soft.opacity(0.18)).frame(height: 1) }

    private func stamp(_ hour: Int, _ minutes: Int) -> String {
        let time = Date(timeIntervalSince1970: Double((hour * 60 + minutes) * 60))
        return orbitText("29 Ara · ", "Dec 29 · ") + format.time(time, zone: .gmt)
    }

    // MARK: Measured examples

    private var processor: some View {
        let timeline = SystemPreview.sample.observations
        let points = timeline.points
        let end = points.last?.time ?? 0
        let start = points.first?.time ?? 0
        let duration = max(1, end - start)
        let values = points.compactMap { point in
            point.values["CPU"].map { CGPoint(x: (point.time - start) / duration, y: $0) }
        }
        return VStack(spacing: 5) {
            HStack {
                label(orbitText("İşlemci yükü", "CPU load"), 18)
                Spacer()
                number(SystemText.percent(points.last?.values["CPU"]), 28, aqua)
            }
            plot(values, tint: aqua)
            HStack {
                label("−" + String(Int(duration)) + orbitText(" sn", " s"), 12, soft, .medium)
                Spacer()
                label(orbitText("Şimdi", "Now"), 12, soft, .medium)
            }
        }
    }

    private var cores: some View {
        // Same twelve simultaneous per-core fractions as the Ink gallery.
        let loads = [0.64,0.34,0.20,0.51,0.35,0.62,0.50,0.39,0.69,0.22,0.58,0.12]
        let mean = loads.reduce(0, +) / Double(loads.count)
        return VStack(spacing: 10) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 6) {
                    label(orbitText("İşlemci yükü", "CPU load"), 14, lilac)
                    number(SystemText.percent(mean), 34)
                }
                VStack(alignment: .trailing, spacing: 6) {
                    label(orbitText("12 çekirdek", "12 cores"), 12, soft, .medium)
                    Canvas { context, size in
                        let pitch = size.width / CGFloat(loads.count)
                        for (i, load) in loads.enumerated() {
                            let rect = CGRect(x: CGFloat(i) * pitch + 1, y: 0, width: pitch - 2, height: size.height)
                            context.fill(Path(roundedRect: rect, cornerRadius: 3), with: .color(lilac.opacity(0.13)))
                            let bar = rect.divided(atDistance: rect.height * load, from: .maxYEdge).slice
                            let tint = Gradient(colors: [.rgb(0xE5D4FF), .rgb(0x9560E4)])
                            context.fill(Path(roundedRect: bar, cornerRadius: 3),
                                         with: .linearGradient(tint, startPoint: bar.origin,
                                                               endPoint: CGPoint(x: bar.minX, y: bar.maxY)))
                        }
                    }
                }
            }
            HStack {
                label("RAM", 15, soft)
                Spacer()
                number(format.number(10, digits: 1) + " / 16 GB", 18)
            }
            track(10 / 16, lilac, height: 9)
        }
    }

    private func traffic(bits: Bool) -> some View {
        let frame = NetworkTrafficFrame.example
        let rates = NetworkRatePair(frame.last, bits: bits)
        let start = frame.now - NetworkTrafficFrame.seconds
        let down = frame.samples.map { CGPoint(x: ($0.end - start) / NetworkTrafficFrame.seconds, y: frame.scale.fraction($0.down)) }
        let up = frame.samples.map { CGPoint(x: ($0.end - start) / NetworkTrafficFrame.seconds, y: frame.scale.fraction($0.up)) }
        return VStack(spacing: 5) {
            HStack(spacing: 12) {
                rate(rates.down, incoming: true)
                rate(rates.up, incoming: false)
            }
            plot(down, tint: aqua, secondary: up)
            HStack {
                label("−" + String(Int(NetworkTrafficFrame.seconds)) + orbitText(" sn", " s"), 12, soft, .medium)
                Spacer()
                label(orbitText("Şimdi", "Now"), 12, soft, .medium)
            }
        }
    }

    private func rate(_ value: MeterReadings.Rate, incoming: Bool, legend: Bool = true) -> some View {
        let color = incoming ? aqua : lilac
        let traffic = incoming ? orbitText("Alınan", "Received") : orbitText("Gönderilen", "Sent")
        let speed = incoming ? orbitText("İndirme", "Download") : orbitText("Yükleme", "Upload")
        return VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 5) {
                Image(systemName: incoming ? "arrow.down" : "arrow.up").font(.system(size: 13, weight: .bold))
                label(legend ? traffic : speed, 13, color)
                if legend {
                    Canvas { context, _ in
                        var line = Path()
                        line.move(to: CGPoint(x: 0, y: 2))
                        line.addLine(to: CGPoint(x: 18, y: 2))
                        context.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: 2, dash: incoming ? [] : [4,3]))
                    }.frame(width: 18, height: 4)
                }
            }.foregroundStyle(color)
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                number(value.number, 28)
                label(value.unit, 14, soft)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func plot(_ values: [CGPoint], tint: Color, secondary: [CGPoint] = []) -> some View {
        Canvas { context, size in
            let rect = CGRect(origin: .zero, size: size).insetBy(dx: 4, dy: 5)
            for i in 1...3 {
                let x = rect.minX + rect.width * CGFloat(i) / 4
                var guide = Path()
                guide.move(to: CGPoint(x: x, y: rect.minY))
                guide.addLine(to: CGPoint(x: x, y: rect.maxY))
                context.stroke(guide, with: .color(soft.opacity(0.2)), style: StrokeStyle(lineWidth: 1, dash: [1, 4]))
            }
            context.fill(Path(CGRect(x: 0, y: rect.maxY, width: size.width, height: 1)), with: .color(soft.opacity(0.16)))
            for (series, color, dashed) in [(values, tint, false), (secondary, lilac, true)] {
                let points = series.map { CGPoint(x: rect.minX + rect.width * $0.x, y: rect.maxY - rect.height * $0.y) }
                guard let first = points.first, let last = points.last else { continue }
                var line = Path()
                if secondary.isEmpty { line.addLines(points) }
                else { line = NetworkTrace.path(points) }
                if !dashed {
                    var fill = line
                    fill.addLine(to: CGPoint(x: last.x, y: rect.maxY))
                    fill.addLine(to: CGPoint(x: first.x, y: rect.maxY))
                    fill.closeSubpath()
                    context.fill(fill, with: .linearGradient(Gradient(colors: [color.opacity(0.30), .clear]),
                                                               startPoint: .zero, endPoint: CGPoint(x: 0, y: rect.maxY)))
                }
                context.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: 2, lineCap: .round,
                                                                               lineJoin: .round, dash: dashed ? [4,4] : []))
                context.fill(Path(ellipseIn: CGRect(x: last.x - 3, y: last.y - 3, width: 6, height: 6)), with: .color(color))
            }
        }
    }

    private var speed: some View {
        VStack(spacing: 8) {
            HStack {
                Image(systemName: "clock").font(.system(size: 14, weight: .medium)).foregroundStyle(soft)
                label(stamp(14, 5), 14, soft)
                Spacer()
            }
            HStack(spacing: 12) {
                rate(.init(number: format.number(82.4, digits: 1), unit: "Mbps"), incoming: true, legend: false)
                rate(.init(number: format.number(18.7, digits: 1), unit: "Mbps"), incoming: false, legend: false)
            }
            rule
            HStack {
                label(orbitText("Gecikme", "Latency"), 15, soft)
                Spacer()
                number("16 ms", 18)
            }
        }
    }


    // MARK: Devices

    private func amount(_ bytes: Int64) -> String {
        let tb: Int64 = 1_000_000_000_000
        if bytes >= tb {
            return format.number(Double(bytes) / Double(tb), digits: bytes % tb == 0 ? 0 : 2) + " TB"
        }
        return format.number(Double(bytes) / 1_000_000_000) + " GB"
    }

    private var storage: some View {
        let disks = SystemPreview.sample.disks
        return VStack(spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: "internaldrive").foregroundStyle(soft)
                label(SystemText.freeSpace, 15, soft)
                Spacer()
            }
            ForEach(disks.indices, id: \.self) { index in
                let disk = disks[index]
                if let free = disk.free, let total = disk.total, total > 0 {
                    let tint = index == 0 ? aqua : lilac
                    VStack(spacing: 5) {
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            label(disk.name, 15)
                            Spacer(minLength: 1)
                            number(amount(free), 18, tint)
                            label("/ " + amount(total), 13, soft)
                        }
                        track(Double(free) / Double(total), tint)
                    }
                }
            }
        }
    }

    private var connected: some View {
        VStack(spacing: 0) {
            device("externaldrive", orbitText("Harici SSD", "External SSD"), "USB · 10 Gb/s", aqua)
            device("display", orbitText("Ekran", "Display"), "2560 × 1440", lilac)
            device("externaldrive.connected.to.line.below", orbitText("USB çoğaltıcı", "USB hub"), "USB · 5 Gb/s", gold)
            device("keyboard", orbitText("Klavye", "Keyboard"), orbitText("Bilinmiyor", "Unknown"), mint)
        }
    }

    private var ports: some View {
        VStack(spacing: 0) {
            device("powerplug", orbitText("Adaptör", "Adapter"), "65 W", aqua)
            rule.padding(.leading, 35)
            device("display", orbitText("Ekran", "Display"), "2560 × 1440", lilac)
            rule.padding(.leading, 35)
            device("externaldrive.connected.to.line.below", orbitText("USB çoğaltıcı", "USB hub"), "5 Gb/s", gold)
        }
    }

    private func device(_ icon: String, _ title: String, _ detail: String, _ color: Color) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon).font(.system(size: 19, weight: .medium)).frame(width: 25).foregroundStyle(color)
            label(title, entry == .tool(.ports) ? 16 : 18)
            Spacer(minLength: 0)
            if entry == .tool(.ports) {
                number(detail, 18, color)
            } else {
                label(detail, 14, soft, .medium)
            }
        }.frame(maxHeight: .infinity)
    }

    private var batteries: some View {
        VStack(alignment: .leading, spacing: 10) {
            label(orbitText("Pil düzeyi", "Battery level"), 15, soft)
            level("keyboard", orbitText("Klavye", "Keyboard"), ratio: 0.82, tint: mint)
            level("computermouse", orbitText("Fare", "Mouse"), ratio: 0.58, tint: aqua)
        }
    }

    private var audio: some View {
        VStack(spacing: 13) {
            level("headphones", orbitText("Kulaklık", "Headphones"), ratio: 0.62, tint: aqua)
            rule
            level("mic", orbitText("Dahili mikrofon", "Internal mic"), ratio: 0.45, tint: mint)
        }
    }

    private func level(_ icon: String, _ title: String, ratio: Double, tint: Color) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 25, weight: .medium)).frame(width: 36).foregroundStyle(tint)
            VStack(spacing: 6) {
                HStack {
                    label(title, 18)
                    Spacer(minLength: 2)
                    number(format.percent(ratio * 100), 21, tint)
                }
                track(ratio, tint)
            }
        }.frame(maxHeight: .infinity)
    }

    private var backup: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle().fill(.linearGradient(colors: [.rgb(0x164C5A), .rgb(0x102438)],
                                              startPoint: .topLeading, endPoint: .bottomTrailing))
                Circle().strokeBorder(mint.opacity(0.80), lineWidth: 2)
                Image(systemName: "clock.arrow.circlepath").font(.system(size: 37, weight: .medium)).foregroundStyle(mint)
            }.frame(width: 65, height: 65)
            VStack(alignment: .leading, spacing: 7) {
                label("Time Machine", 15, soft)
                number(stamp(14, 32), 18)
                HStack {
                    label(orbitText("Yedekleniyor", "Backing up"), 14, mint)
                    Spacer(minLength: 3)
                    number(format.percent(63), 18, mint)
                }.padding(.top, 9)
                track(0.63, mint)
            }
        }
    }

    // MARK: Illustrations

    private var desk: some View {
        // ForecastDesk is the existing static drawing. Only its illustration
        // is fitted to the body, with no clock, shelf, session or live strip.
        Canvas { context, size in
            guard let scene = context.resolveSymbol(id: 0) else { return }
            context.translateBy(x: size.width / 2, y: size.height / 2)
            let factor = (size.height + 22) / scene.size.height
            context.scaleBy(x: factor, y: factor)
            context.draw(scene, at: .zero, anchor: .center)
        } symbols: {
            ForecastDesk().tag(0)
        }
    }

    private var computer: some View {
        HStack(spacing: 12) {
            DeviceNotebook().frame(width: 144, height: 124)
            VStack(alignment: .leading, spacing: 9) {
                Image(systemName: "bolt.fill").font(.system(size: 19)).foregroundStyle(mint)
                number(format.percent(74), 32, mint)
                track(0.74, mint, height: 8)
            }.frame(width: 89)
        }
    }

    private var mirror: some View {
        HStack(spacing: 24) {
            DeviceMirror().frame(width: 99, height: 132)
            VStack(alignment: .leading, spacing: 4) {
                Image(systemName: "video.slash").font(.system(size: 25)).foregroundStyle(soft).padding(.bottom, 7)
                label(orbitText("Kamera", "Camera"), 20, soft)
                label(orbitText("kapalı", "off"), 28)
            }
        }
    }
}

private struct DeviceNotebook: View {
    var body: some View {
        Canvas { context, _ in
            func polygon(_ points: [(Double, Double)], _ color: Color) {
                var shape = Path()
                shape.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
                shape.closeSubpath()
                context.fill(shape, with: .color(color))
            }
            polygon([(1,14),(103,5),(110,70),(8,83)], .rgb(0xBCCBE5))
            polygon([(3,16),(101,7),(108,68),(10,81)], .rgb(0x18223B))
            polygon([(6,19),(99,10),(105,64),(12,77)], .rgb(0x5388D6))
            context.fill(Path(ellipseIn: CGRect(x: 71, y: 20, width: 18, height: 18)), with: .color(.rgb(0xFFDB8D)))
            polygon([(11,62),(38,41),(58,56),(78,38),(105,55),(105,65),(12,77)], .rgb(0x514997))
            polygon([(12,70),(40,56),(66,66),(88,49),(105,57),(105,65),(12,77)], .rgb(0x302F63))
            polygon([(8,83),(110,70),(143,99),(143,102),(43,119),(8,87)], .rgb(0x7C8498))
            polygon([(8,83),(110,70),(143,99),(43,115)], .rgb(0xD2D7E4))
            for row in 0..<4 {
                for column in 0..<12 {
                    let x = 19 + 4.6 * Double(row) + 7.05 * Double(column)
                    let y = 84 + 4.3 * Double(row) - 0.96 * Double(column)
                    polygon([(x,y),(x+5.6,y-0.7),(x+8.7,y+2.3),(x+3.0,y+3.0)], .rgb(0x21273D))
                }
            }
            polygon([(65,99),(94,94),(103,102),(74,107)], .rgb(0xA6ADBF))
        }
    }
}

private struct DeviceMirror: View {
    var body: some View {
        Canvas { context, _ in
            let metal = Gradient(colors: [.rgb(0x454C68), .rgb(0xD3E6FF), .rgb(0x9CB8DB), .rgb(0x393E62)])
            func silver(_ path: Path) {
                let box = path.boundingRect
                context.fill(path, with: .linearGradient(metal, startPoint: box.origin, endPoint: CGPoint(x: box.maxX, y: box.minY)))
            }
            silver(Path(ellipseIn: CGRect(x: 12, y: 118, width: 75, height: 13)))
            silver(Path(roundedRect: CGRect(x: 45, y: 109, width: 9, height: 16), cornerRadius: 3))
            var stand = Path()
            stand.move(to: CGPoint(x: 4, y: 55))
            stand.addCurve(to: CGPoint(x: 95, y: 55), control1: CGPoint(x: 2, y: 132), control2: CGPoint(x: 97, y: 132))
            context.stroke(stand, with: .color(.rgb(0x9BB4D8)), lineWidth: 3.5)
            silver(Path(roundedRect: CGRect(x: 1, y: 51, width: 97, height: 8), cornerRadius: 4))
            silver(Path(ellipseIn: CGRect(x: 9, y: 2, width: 81, height: 106)))
            let glass = Path(ellipseIn: CGRect(x: 13, y: 6, width: 73, height: 98))
            let tint = Gradient(colors: [.rgb(0x95C5F8), .rgb(0xC6E3F8), .rgb(0x646F9D), .rgb(0x323D67)])
            context.fill(glass, with: .linearGradient(tint, startPoint: CGPoint(x: 24, y: 8), endPoint: CGPoint(x: 74, y: 98)))
            context.stroke(glass, with: .color(.rgb(0x334469)), lineWidth: 1.3)
            context.clip(to: glass)
            var glint = Path()
            glint.move(to: CGPoint(x: 0, y: 81))
            glint.addLine(to: CGPoint(x: 80, y: 0))
            context.stroke(glint, with: .color(.white.opacity(0.16)), lineWidth: 17)
        }
    }
}
