import SwiftUI

/// Fixed examples for the 320 × 168 gallery. The shell supplies a short
/// highlight. It never changes any quantity, sample, unit or selection.
struct CatalogSystemArt: View {
    let entry: CatalogEntry
    @Environment(\.catalogPulse) private var pulse
    private let p = SystemPalette(.dark)
    private var f: OrbitFormat { .current }
    private var strength: Double { Double(min(1, max(0, pulse))) }
    private static let cores = [0.68,0.80,0.56,0.88,0.76,0.64,0.80,0.86,0.91,0.73,0.72,0.77]
    private static let load = [0.27,0.32,0.25,0.37,0.44,0.48,0.42,0.62,0.75,0.65,0.55,0.42,0.45,0.38,
                               0.46,0.56,0.54,0.63,0.69,0.74,0.70,0.66,0.54,0.36,0.42,0.63,0.78,0.71,0.63,0.68,0.76]
    private static let apps = ["Draft","Sketch","Read"]

    var body: some View {
        artwork
            .font(.system(size: 14, weight: .semibold)).foregroundStyle(p.text)
            .lineLimit(1).minimumScaleFactor(0.82).monospacedDigit()
            .frame(width: 280, height: 132)
            .frame(width: 320, height: 168)
            .allowsHitTesting(false)
    }

    @ViewBuilder private var artwork: some View {
        switch entry {
        case .panel(.system): overview
        case .panel(.cpu): processor
        case .panel(.batteries): batteries
        case .panel(.network): network(summary: false)
        case .panel(.storage): storage(compact: true)
        case .panel(.activity): activity(compact: true)
        case .panel(.devices): connected
        case .tool(.battery): battery
        case .tool(.energy): power
        case .tool(.system): system
        case .tool(.temperature): temperature
        case .tool(.devices): inputs
        case .tool(.cameraMic): privacy
        case .tool(.network): network(summary: true)
        case .tool(.disks): storage(compact: false)
        case .tool(.ports): ports
        case .tool(.timeMachine): backup
        case .tool(.activity): activity(compact: false)
        case .tool(.appTime): usage
        case .tool(.speedTest): speed
        case .tool(.audio): audio
        case .tool(.servers): servers
        default: EmptyView()
        }
    }

    private func point(_ tint: Color, size: CGFloat = 6) -> some View {
        Circle().fill(tint).frame(width: size, height: size)
            .overlay(Circle().stroke(tint.opacity(0.5 * strength), lineWidth: 1.5)
                .frame(width: size + 4 + 9 * pulse, height: size + 4 + 9 * pulse))
    }

    private func track(_ fraction: Double, _ color: Color, height: CGFloat = 7, mark: Bool = false) -> some View {
        GeometryReader { box in
            let width = box.size.width * min(1, max(0, fraction))
            ZStack(alignment: .leading) {
                Capsule().fill(p.plate)
                if width > 0 {
                    Capsule().fill(color).frame(width: width)
                    if mark {
                        point(color, size: 4).offset(x: width - 4)
                    }
                }
            }
        }.frame(height: height)
    }

    private func ring(_ fraction: Double, _ color: Color, side: CGFloat, stroke: CGFloat, mark: Bool = false) -> some View {
        ZStack {
            Circle().strokeBorder(p.plate, lineWidth: stroke)
            Circle().inset(by: stroke / 2).trim(from: 0, to: fraction)
                .stroke(color, style: .init(lineWidth: stroke, lineCap: .round)).rotationEffect(.degrees(-90))
            if mark {
                point(color, size: stroke).offset(y: -(side - stroke) / 2).rotationEffect(.degrees(360 * fraction))
            }
        }.frame(width: side, height: side)
    }

    private func chart(_ series: [Double], tint: Color, minimum: Double = 0, maximum: Double = 1) -> some View {
        GeometryReader { box in
            let area = CGRect(origin: .zero, size: box.size).insetBy(dx: 4, dy: 4)
            let zero = area.maxY - area.height * max(0, -minimum) / (maximum - minimum)
            let points = series.indices.map { i in
                CGPoint(x: area.minX + area.width * Double(i) / Double(max(1, series.count - 1)),
                        y: area.maxY - area.height * (series[i] - minimum) / (maximum - minimum))
            }
            Canvas { context, _ in
                guard let first = points.first, let end = points.last else { return }
                var baseline = Path()
                baseline.move(to: CGPoint(x: first.x, y: zero))
                baseline.addLine(to: CGPoint(x: end.x, y: zero))
                context.stroke(baseline, with: .color(p.line), lineWidth: 1)
                var line = Path()
                line.move(to: first)
                for dot in points.dropFirst() { line.addLine(to: dot) }
                var shape = line
                shape.addLine(to: CGPoint(x: end.x, y: zero))
                shape.addLine(to: CGPoint(x: first.x, y: zero))
                shape.closeSubpath()
                context.fill(shape, with: .linearGradient(.init(colors: [tint.opacity(0.36), tint.opacity(0.025)]),
                                                         startPoint: .zero, endPoint: .init(x: 0, y: area.maxY)))
                context.stroke(line, with: .color(tint), style: .init(lineWidth: 2.3, lineCap: .round, lineJoin: .round))
            }
            if let end = points.last { point(tint).position(end) }
        }
    }

    private var overview: some View {
        HStack(spacing: 21) {
            ZStack {
                ring(0.76, p.aqua, side: 100, stroke: 6, mark: true)
                VStack(spacing: 2) {
                    Text(f.percent(76)).font(.system(size: 27, weight: .bold))
                    Text(orbitText("İşlemci", "CPU")).font(.system(size: 13, weight: .medium)).foregroundStyle(p.sub)
                }
            }
            VStack(spacing: 12) {
                resource(SystemText.memory, percent: 61.25, tint: p.lilac)
                resource(orbitText("Disk kullanımı", "Disk usage"), percent: 69.1, tint: p.warm)
                resource("GPU", percent: 41, tint: p.mint)
            }
        }
    }

    private func resource(_ title: String, percent: Double, tint: Color) -> some View {
        VStack(spacing: 5) {
            HStack {
                Text(title).foregroundStyle(p.sub)
                Spacer(minLength: 3)
                Text(f.percent(percent))
            }.font(.system(size: 13, weight: .semibold))
            track(percent / 100, tint, height: 6)
        }
    }

    private var processor: some View {
        VStack(spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
                Text(orbitText("İşlemci yükü", "CPU load")).font(.system(size: 16, weight: .bold))
                Spacer()
                Text(f.percent(76)).font(.system(size: 32, weight: .bold)).foregroundStyle(p.aqua)
            }
            chart(Self.load, tint: p.aqua)
            HStack {
                Text(orbitText("−60 sn", "−60 s"))
                Spacer()
                Text(orbitText("Şimdi", "Now"))
            }.font(.system(size: 12, weight: .medium)).foregroundStyle(p.sub)
        }
    }

    private var system: some View {
        VStack(spacing: 8) {
            HStack {
                Text(orbitText("İşlemci", "CPU")).font(.system(size: 15, weight: .bold))
                Text(f.percent(76)).font(.system(size: 22, weight: .bold)).foregroundStyle(p.aqua)
                Spacer()
                Text(orbitText("Son dakika", "Last minute")).foregroundStyle(p.sub).font(.system(size: 12, weight: .medium))
            }
            chart(Self.load, tint: p.aqua)
            HStack(spacing: 14) {
                resource(orbitText("Disk kullanımı", "Disk usage"), percent: 69.1, tint: p.warm)
                resource(SystemText.memory, percent: 61.25, tint: p.lilac)
            }
        }
    }

    private func coreBars(mark: Bool) -> some View {
        GeometryReader { box in
            let spacing: CGFloat = box.size.width < 160 ? 3 : 6
            let width = (box.size.width - 11 * spacing) / 12
            HStack(spacing: spacing) {
                ForEach(Self.cores.indices, id: \.self) { i in
                    let value = Self.cores[i]
                    let shape = RoundedRectangle(cornerRadius: min(4, width / 3))
                    ZStack(alignment: .bottom) {
                        shape.fill(p.plate)
                        shape.fill(LinearGradient(colors: [p.aqua, p.lilac], startPoint: .top, endPoint: .bottom))
                            .frame(height: box.size.height * value)
                            .overlay { if mark && i == 8 { shape.strokeBorder(.white.opacity(strength), lineWidth: 1.5) } }
                    }.frame(width: width)
                }
            }
        }
    }

    private func processes(_ compact: Bool) -> some View {
        VStack(spacing: compact ? 12 : 6) {
            ForEach(Self.apps.indices, id: \.self) { i in
                let name = Self.apps[i]
                HStack(spacing: 7) {
                    SystemProgramIcon(name: name, side: compact ? 20 : 21)
                    Text(name)
                    Spacer(minLength: 2)
                    Text(f.percent([82.0,48.0,19.0][i]))
                        .foregroundStyle(i == 0 ? p.aqua : p.text)
                        .background(Capsule().fill(p.aqua.opacity(!compact && i == 0 ? strength * 0.22 : 0)).padding(-5))
                }.font(.system(size: compact ? 13 : 14, weight: .medium))
            }
        }
    }

    @ViewBuilder private func activity(compact: Bool) -> some View {
        if compact {
            VStack(spacing: 12) {
                HStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("CPU")
                            Spacer()
                            Text(f.percent(76)).foregroundStyle(p.aqua)
                        }
                        coreBars(mark: true)
                    }.frame(width: 122)
                    processes(true)
                }
                VStack(spacing: 6) {
                    HStack {
                        Text(SystemText.memory).foregroundStyle(p.sub)
                        Spacer()
                        Text(f.number(9.8, digits: 1) + orbitText(" / 16 GiB kullanılıyor", " of 16 GiB used"))
                    }.font(.system(size: 12, weight: .medium))
                    track(0.6125, p.lilac)
                }
            }
        } else {
            VStack(spacing: 6) {
                HStack {
                    Text(SystemText.processes).font(.system(size: 16, weight: .bold))
                    Spacer()
                    Text("CPU").foregroundStyle(p.aqua)
                }
                coreBars(mark: false).frame(height: 25)
                processes(false)
            }
        }
    }

    private var batteries: some View {
        HStack(spacing: 5) {
            ForEach(0..<3, id: \.self) { i in
                let value = [0.87, 0.72, 0.58][i]
                let name = [orbitText("Bu Mac", "This Mac"), orbitText("Kulaklık", "Headphones"), orbitText("Fare", "Mouse")][i]
                VStack(spacing: 6) {
                    ZStack {
                        ring(value, p.mint, side: 61, stroke: 5, mark: i == 0)
                        Image(systemName: ["laptopcomputer","headphones","computermouse"][i])
                            .font(.system(size: 23, weight: .medium))
                    }.overlay(alignment: .bottomTrailing) {
                        if i == 0 {
                            Image(systemName: "bolt.fill").font(.system(size: 12, weight: .bold)).foregroundStyle(p.onMint)
                                .frame(width: 18, height: 18).background(p.mint, in: Circle())
                        }
                    }
                    Text(f.percent(value * 100)).font(.system(size: 20, weight: .bold))
                    Text(name).font(.system(size: 13, weight: .medium)).foregroundStyle(p.sub)
                }.frame(maxWidth: .infinity)
            }
        }
    }


    private func network(summary: Bool) -> some View {
        let frame = NetworkTrafficFrame.example
        let sample = summary ? frame.summary?.average : frame.last
        let rates = NetworkRatePair(sample, bits: false)
        return VStack(spacing: summary ? 7 : 12) {
            if summary {
                HStack {
                    Text(orbitText("Ortalama", "Average"))
                    Spacer()
                    Text(orbitText("Son 30 sn", "Last 30 s")).font(.system(size: 12, weight: .medium)).foregroundStyle(p.sub)
                }
            }
            HStack(spacing: 14) {
                rate(rates.down, incoming: true, compact: summary)
                rate(rates.up, incoming: false, compact: summary)
            }
            Canvas { context, size in
                let plot = CGRect(origin: .zero, size: size).insetBy(dx: 3, dy: 3)
                if frame.hasActivity {
                    for i in 1...3 {
                        let x = plot.minX + plot.width * CGFloat(i) / 4
                        var line = Path()
                        line.move(to: .init(x: x, y: plot.minY))
                        line.addLine(to: .init(x: x, y: plot.maxY))
                        context.stroke(line, with: .color(p.line), style: .init(lineWidth: 1, dash: [1, 4]))
                    }
                }
                for run in frame.runs {
                    let idle = run.allSatisfy { $0.peak == 0 }
                    for incoming in [true,false] where incoming || !idle {
                        let values = run.map { frame.point($0, incoming: incoming, edge: frame.now, plot: plot) }
                        guard let first = values.first, let end = values.last else { continue }
                        let tint = idle ? p.sub : (incoming ? p.aqua : p.lilac)
                        var path = Path()
                        path.move(to: first)
                        for value in values.dropFirst() { path.addLine(to: value) }
                        if !idle {
                            var fill = path
                            fill.addLine(to: .init(x: end.x, y: plot.maxY))
                            fill.addLine(to: .init(x: first.x, y: plot.maxY))
                            fill.closeSubpath()
                            let fade = Gradient(colors: [tint.opacity(0.25), tint.opacity(0.01)])
                            context.fill(fill, with: .linearGradient(fade, startPoint: .zero, endPoint: .init(x: 0, y: plot.maxY)))
                        }
                        context.stroke(path, with: .color(tint), style: .init(lineWidth: 2, lineCap: .round, lineJoin: .round,
                                                                               dash: incoming || idle ? [] : [5, 4]))
                        if plot.maxY - end.y > 3 {
                            context.fill(Path(ellipseIn: .init(x: end.x - 2.8, y: end.y - 2.8, width: 5.6, height: 5.6)),
                                         with: .color(tint))
                        }
                    }
                }
            }
        }
    }

    private func rate(_ value: MeterReadings.Rate, incoming: Bool, compact: Bool) -> some View {
        let color = incoming ? p.aqua : p.lilac
        return VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 5) {
                Image(systemName: incoming ? "arrow.down" : "arrow.up")
                Text(incoming ? orbitText("Alınan", "Received") : orbitText("Gönderilen", "Sent"))
                Path { path in
                    path.move(to: .init(x: 0, y: 3))
                    path.addLine(to: .init(x: 18, y: 3))
                }.stroke(style: .init(lineWidth: 1.7, lineCap: .round, dash: incoming ? [] : [4, 3]))
                    .frame(width: 18, height: 6)
            }.font(.system(size: 13, weight: .semibold)).foregroundStyle(color)
                .background(Capsule().fill(color.opacity(incoming ? strength * 0.20 : 0)).padding(-5))
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value.number).font(.system(size: compact ? 24 : 29, weight: .bold, design: .rounded))
                Text(value.unit).font(.system(size: 13, weight: .medium)).foregroundStyle(p.sub)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func storage(compact: Bool) -> some View {
        let local = MeterReadings.Disk(name: orbitText("Yerel disk", "Local drive"), available: "", used: 0.691,
                                      free: 309_000_000_000, total: 1_000_000_000_000)
        let archive = MeterReadings.Disk(name: orbitText("Arşiv", "Archive"), available: "", used: 0.665,
                                        free: 1_340_000_000_000, total: 4_000_000_000_000)
        return HStack(spacing: 18) {
            if compact {
                VStack(spacing: 9) {
                    SensorDriveArt()
                    Text(SystemText.freeSpace).font(.system(size: 13, weight: .medium)).foregroundStyle(p.sub)
                }
            }
            VStack(spacing: 14) {
                if !compact {
                    HStack {
                        Text(orbitText("Depolama", "Storage")).font(.system(size: 17, weight: .bold))
                        Spacer()
                        Text(SystemText.freeSpace).foregroundStyle(p.sub)
                    }
                }
                disk(local, compact: compact, tint: p.aqua, mark: true)
                disk(archive, compact: compact, tint: p.lilac, mark: false)
            }
        }
    }

    private func disk(_ item: MeterReadings.Disk, compact: Bool, tint: Color, mark: Bool) -> some View {
        HStack(spacing: 13) {
            if !compact {
                Image(systemName: mark ? "internaldrive.fill" : "externaldrive.fill").font(.system(size: 21))
                    .foregroundStyle(tint).frame(width: 30)
            }
            VStack(spacing: 7) {
                HStack {
                    Text(item.name)
                    Spacer(minLength: 4)
                    Text(item.freeLabel).foregroundStyle(tint)
                }.font(.system(size: compact ? 13 : 14, weight: .semibold))
                if let fraction = item.freeFraction { track(fraction, tint, height: compact ? 6 : 8, mark: mark) }
            }
        }
    }

    private var battery: some View {
        HStack(spacing: 23) {
            ZStack {
                RoundedRectangle(cornerRadius: 4).fill(InkColor.hex(0xA5BDD3)).frame(width: 31, height: 10).offset(y: -55)
                RoundedRectangle(cornerRadius: 17).fill(LinearGradient(colors: [InkColor.hex(0x647088),InkColor.hex(0x192741)],
                    startPoint: .leading, endPoint: .trailing)).frame(width: 69, height: 113)
                RoundedRectangle(cornerRadius: 15).fill(InkColor.hex(0x13253A)).frame(width: 63, height: 107)
                RoundedRectangle(cornerRadius: 12).fill(LinearGradient(colors: [InkColor.hex(0xBFFFD2),InkColor.hex(0x14A58A)],
                    startPoint: .top, endPoint: .bottom)).frame(width: 54, height: 98 * 0.87).offset(y: 49 * 0.13)
                Image(systemName: "bolt.fill").font(.system(size: 29, weight: .medium))
                    .shadow(color: .white.opacity(strength * 0.85), radius: 7 * pulse)
                Capsule().fill(.white.opacity(0.12)).frame(width: 6, height: 89).offset(x: -23)
                Capsule().fill(.white.opacity(0.24)).frame(width: 2, height: 87).offset(x: 25)
            }.rotationEffect(.degrees(-8)).frame(width: 97, height: 124)
            VStack(alignment: .leading, spacing: 6) {
                Text(orbitText("Bu Mac", "This Mac")).foregroundStyle(p.sub)
                Text(f.percent(87)).font(.system(size: 44, weight: .bold))
                Text(orbitText("Şarj oluyor", "Charging")).font(.system(size: 17, weight: .semibold)).foregroundStyle(p.mint)
                Text(orbitText("Dolmasına 18 dk", "18 min until full")).font(.system(size: 12, weight: .medium)).foregroundStyle(p.sub)
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var power: some View {
        VStack(spacing: 9) {
            HStack {
                Text(orbitText("Pil gücü", "Battery power")).font(.system(size: 16, weight: .bold))
                Spacer()
                Text(orbitText("Pile giden güç", "Power into battery")).foregroundStyle(p.mint).font(.system(size: 13, weight: .semibold))
            }
            HStack {
                Text("+" + f.number(21.5, digits: 1) + " W").font(.system(size: 32, weight: .bold))
                Spacer()
            }
            HStack(spacing: 8) {
                VStack(alignment: .trailing, spacing: 0) {
                    Text("+30")
                    Spacer(minLength: 0)
                    Text("0 W")
                    Spacer(minLength: 0)
                    Text("−30")
                }.font(.system(size: 11, weight: .medium)).foregroundStyle(p.sub)
                chart([-10,-12,-9,-12,-14,-13,-12,-16,-11,-13,-10,-9,0,0,12,18,22,20,19,23,24,22,23,20,19,21.5],
                      tint: p.mint, minimum: -30, maximum: 30)
            }
        }
    }

    private var temperature: some View {
        VStack(spacing: 7) {
            HStack {
                Text(orbitText("Pil sıcaklığı", "Battery temperature")).font(.system(size: 15, weight: .bold))
                Spacer()
                Text(orbitText("Sistem · Normal", "System · Nominal")).font(.system(size: 12, weight: .medium)).foregroundStyle(p.sub)
            }
            Text(f.number(32.4, digits: 1) + " °C").font(.system(size: 35, weight: .bold))
                .foregroundStyle(p.warm).frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 8) {
                VStack(alignment: .trailing, spacing: 0) {
                    Text("35°")
                    Spacer(minLength: 0)
                    Text("25°")
                }.font(.system(size: 11, weight: .medium)).foregroundStyle(p.sub)
                chart([26.7,26.7,26.8,27.2,27.6,28.5,29.1,29.3,29.2,28.9,28.5,28.5,29.1,30,30.4,30.7,30.5,
                       31.0,31.8,32.4,32.8,32.6,32.5,32.4], tint: p.warm, minimum: 25, maximum: 35)
            }
        }
    }


    private func symbol(_ icon: String, tint: Color, side: CGFloat = 29, active: Bool = false) -> some View {
        let plate = RoundedRectangle(cornerRadius: side * 0.29, style: .continuous)
        return Image(systemName: icon).font(.system(size: side * 0.54, weight: .medium))
            .foregroundStyle(tint).frame(width: side, height: side)
            .background(p.plate, in: plate)
            .overlay { if active { plate.strokeBorder(tint.opacity(strength), lineWidth: 1.5) } }
    }

    private var connected: some View {
        VStack(spacing: 10) {
            HStack {
                Text(orbitText("Bağlı aygıtlar", "Connected devices")).font(.system(size: 16, weight: .bold))
                Spacer()
                Text("4").foregroundStyle(p.sub)
            }
            HStack(spacing: 12) {
                connection("externaldrive", orbitText("Harici SSD", "External SSD"), "USB · 10 Gb/s", p.aqua, true)
                connection("display", orbitText("Ekran", "Display"), "2560 × 1440", p.lilac)
            }
            Divider()
            HStack(spacing: 12) {
                connection("powerplug", orbitText("Adaptör", "Adapter"), "65 W", p.warm)
                connection("keyboard", orbitText("Klavye", "Keyboard"), "USB", p.mint)
            }
        }
    }

    private func connection(_ icon: String, _ title: String, _ info: String, _ tint: Color, _ selected: Bool = false) -> some View {
        HStack(spacing: 8) {
            symbol(icon, tint: tint, side: 34, active: selected)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 13, weight: .semibold))
                Text(info).font(.system(size: 12, weight: .medium)).foregroundStyle(p.sub)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private var ports: some View {
        VStack(spacing: 8) {
            row("display", orbitText("Ekran", "Display"), "2560 × 1440", p.lilac, true)
            row("externaldrive.connected.to.line.below", orbitText("USB çoğaltıcı", "USB hub"), "USB · 5 Gb/s", p.aqua)
            row("powerplug", orbitText("Adaptör", "Adapter"), "65 W", p.warm)
        }
    }

    private func row(_ icon: String, _ title: String, _ value: String, _ tint: Color, _ active: Bool = false) -> some View {
        HStack(spacing: 10) {
            symbol(icon, tint: tint, side: 33, active: active)
            Text(title)
            Spacer(minLength: 1)
            Text(value).foregroundStyle(p.sub).font(.system(size: 13, weight: .medium))
        }
    }

    private var inputs: some View {
        VStack(spacing: 18) {
            level("keyboard", name: orbitText("Klavye", "Keyboard"), amount: 0.82, color: p.mint, active: false)
            level("computermouse", name: orbitText("Fare", "Mouse"), amount: 0.58, color: p.mint, active: true)
        }
    }

    private func level(_ icon: String, name: String, amount: Double, color: Color, active: Bool) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon).font(.system(size: 29, weight: .medium)).foregroundStyle(p.aqua)
                .frame(width: 43, height: 42)
            VStack(spacing: 8) {
                HStack {
                    Text(name)
                    Spacer()
                    Text(f.percent(amount * 100))
                }
                track(amount, color, height: 8, mark: active)
            }
        }
    }

    private var privacy: some View {
        HStack(spacing: 0) {
            channel("video", orbitText("Kamera", "Camera"), orbitText("Kullanılmıyor", "Not in use"), active: false)
            Rectangle().fill(p.line).frame(width: 1, height: 100)
            channel("mic", orbitText("Mikrofon", "Microphone"), "02:14", active: true)
        }
    }

    private func channel(_ icon: String, _ title: String, _ state: String, active: Bool) -> some View {
        let color = active ? p.warm : p.sub
        return VStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 26, weight: .medium)).foregroundStyle(color)
                .frame(width: 63, height: 63)
                .background(LinearGradient(colors: [p.line, p.plate], startPoint: .top, endPoint: .bottom), in: Circle())
                .overlay {
                    if active {
                        Circle().strokeBorder(color, lineWidth: 1.4 + 0.8 * pulse).padding(4)
                        Circle().strokeBorder(color.opacity(0.65 * strength), lineWidth: 1)
                    }
                }
            Text(title).font(.system(size: 15, weight: .semibold))
            Text(state).foregroundStyle(color).font(.system(size: 14, weight: .medium))
        }.frame(maxWidth: .infinity)
    }

    private var audio: some View {
        VStack(spacing: 11) {
            sound("speaker.wave.2", title: orbitText("Ses çıkışı", "Audio output"),
                  device: orbitText("Kulaklık", "Headphones"), value: 0.72, color: p.aqua, mark: true)
            Divider()
            sound("mic", title: orbitText("Mikrofon", "Microphone"),
                  device: orbitText("Dahili mikrofon", "Internal mic"), value: 0.45, color: p.mint, mark: false)
        }
    }

    private func sound(_ icon: String, title: String, device: String, value: Double, color: Color, mark: Bool) -> some View {
        HStack(spacing: 12) {
            symbol(icon, tint: color, side: 38, active: mark)
            VStack(spacing: 6) {
                HStack {
                    Text(title).font(.system(size: 14, weight: .semibold))
                    Spacer()
                    Text(device).font(.system(size: 12, weight: .medium)).foregroundStyle(p.sub)
                }
                HStack(spacing: 11) {
                    track(value, color)
                    Text(f.percent(value * 100)).font(.system(size: 13, weight: .semibold))
                }
            }
        }
    }

    private var backup: some View {
        HStack(spacing: 17) {
            Image(systemName: "clock.arrow.circlepath").font(.system(size: 47, weight: .medium))
                .foregroundStyle(p.mint).frame(width: 79, height: 79)
                .background(InkColor.hex(0x103142), in: Circle())
                .overlay(Circle().strokeBorder(LinearGradient(colors: [p.mint, InkColor.hex(0x147271)],
                                                               startPoint: .top, endPoint: .bottom), lineWidth: 3))
            VStack(alignment: .leading, spacing: 8) {
                Text(orbitText("Son yedek", "Last backup")).foregroundStyle(p.sub).font(.system(size: 13, weight: .medium))
                Text(orbitText("29 Ara", "Dec 29") + " · " + time).font(.system(size: 17, weight: .bold))
                HStack {
                    Text(orbitText("Yedekleniyor", "Backing up"))
                    Spacer()
                    Text(f.percent(63))
                }.font(.system(size: 13, weight: .medium)).foregroundStyle(p.mint)
                track(0.63, p.mint, mark: true)
            }
        }
    }

    private var time: String { f.twelveHour ? orbitText("ÖS 2:32", "2:32 PM") : "14:32" }

    private var usage: some View {
        let minutes = [72,45,18]
        let colors = [p.aqua, p.lilac, p.warm]
        return VStack(spacing: 10) {
            HStack {
                Text(orbitText("Bugün", "Today")).font(.system(size: 17, weight: .bold))
                Spacer()
                Text(f.duration(minutes: 135)).foregroundStyle(p.mint).font(.system(size: 19, weight: .bold))
            }
            ForEach(Self.apps.indices, id: \.self) { i in
                HStack(spacing: 8) {
                    SystemProgramIcon(name: Self.apps[i], side: 22)
                    Text(Self.apps[i]).frame(width: 50, alignment: .leading)
                    track(Double(minutes[i]) / 72, colors[i], height: 8, mark: i == 1)
                    Text(f.duration(minutes: minutes[i])).frame(width: 80, alignment: .trailing)
                }.font(.system(size: 13, weight: .medium))
            }
        }
    }

    private var speed: some View {
        VStack(spacing: 12) {
            HStack {
                Text(orbitText("Hız testi", "Speed test")).font(.system(size: 16, weight: .bold))
                Spacer()
                let clock = f.twelveHour ? orbitText("ÖS 2:05", "2:05 PM") : "14:05"
                Text(orbitText("29 Ara · ", "Dec 29 · ") + clock)
                    .foregroundStyle(p.sub).font(.system(size: 13, weight: .medium))
            }
            HStack(spacing: 20) {
                speedValue(82.4, incoming: true)
                speedValue(18.7, incoming: false)
            }
            HStack {
                Text(orbitText("Gecikme", "Latency")).foregroundStyle(p.sub)
                Spacer()
                Text("16 ms")
            }.font(.system(size: 13, weight: .semibold))
        }
    }

    private func speedValue(_ value: Double, incoming: Bool) -> some View {
        let color = incoming ? p.aqua : p.lilac
        return HStack(alignment: .top, spacing: 7) {
            Image(systemName: incoming ? "arrow.down" : "arrow.up").font(.system(size: 21, weight: .bold))
                .foregroundStyle(color).padding(.top, 5)
                .background(Circle().fill(color.opacity(incoming ? strength * 0.2 : 0)).padding(-6))
            VStack(alignment: .leading, spacing: 2) {
                Text(f.number(value, digits: 1)).font(.system(size: 30, weight: .bold))
                Text("Mbps").font(.system(size: 12, weight: .semibold)).foregroundStyle(p.sub)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private var servers: some View {
        VStack(spacing: 9) {
            HStack {
                Text(orbitText("Yerel sunucular", "Local servers")).font(.system(size: 16, weight: .bold))
                Spacer()
                Text("TCP").font(.system(size: 12, weight: .bold)).foregroundStyle(p.sub)
            }
            server(port: "3000", process: "Node", color: p.aqua, selected: true)
            server(port: "5173", process: "Vite", color: p.lilac)
            server(port: "8080", process: "Python", color: p.mint)
        }
    }

    private func server(port: String, process: String, color: Color, selected: Bool = false) -> some View {
        HStack(spacing: 13) {
            Text(port).font(.system(size: 14, weight: .bold, design: .monospaced)).foregroundStyle(color)
                .frame(width: 64, height: 25)
                .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 7))
                .overlay { if selected { RoundedRectangle(cornerRadius: 7).strokeBorder(color.opacity(strength), lineWidth: 1.3) } }
            Text(process)
            Spacer()
            Text("localhost").font(.system(size: 13, weight: .medium, design: .monospaced)).foregroundStyle(p.sub)
        }
    }
}
