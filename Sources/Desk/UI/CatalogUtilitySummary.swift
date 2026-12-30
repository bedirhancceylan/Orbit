import SwiftUI

/// Local illustrations for the single-card preview only. The caller supplies
/// the final width, frame, accessibility description and interaction policy.
struct CatalogUtilitySummary: View {
    let entry: CatalogEntry

    static func supports(_ entry: CatalogEntry) -> Bool {
        guard case .tool(let kind) = entry else { return false }
        switch kind {
        case .home, .stopwatch, .pomodoro, .hourglass, .world, .reading, .system,
             .activity, .energy, .temperature, .cameraMic, .breaks, .toolbox: return true
        default: return false
        }
    }

    private let ink = Color.rgb(0x0A0C10), soft = Color.rgb(0xBBC2CF)
    private let mint = Color.rgb(0x7CF2C4), gold = Color.rgb(0xFFD779)
    private let aqua = Color.rgb(0x65E7E1), lilac = Color.rgb(0xC0A8FF)
    private let coral = Color.rgb(0xFF8865), warm = Color.rgb(0xFFBC75)
    private var format: OrbitFormat { .current }

    var body: some View {
        if case .tool(let kind) = entry, Self.supports(entry) {
            content(kind)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 20).padding(.vertical, 15)
                .frame(height: 168)
                .background(ink)
                .foregroundStyle(.white).lineLimit(1)
        }
    }

    @ViewBuilder private func content(_ kind: Kind) -> some View {
        switch kind {
        case .home: home
        case .stopwatch: stopwatch
        case .pomodoro: pomodoro
        case .hourglass: hourglass
        case .world: world
        case .reading: reading
        case .system: system
        case .activity: activity
        case .energy: energy
        case .temperature: temperature
        case .cameraMic: privacy
        case .breaks: breaks
        case .toolbox: sleep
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

    private var rule: some View { Rectangle().fill(soft.opacity(0.19)).frame(height: 1) }

    // MARK: Time

    private func duration(_ seconds: TimeInterval) -> String {
        ClockMath.stopwatch(seconds).replacingOccurrences(of: ".", with: format.numberLocale.decimalSeparator ?? ".")
    }

    private var stopwatch: some View {
        let laps = ClockLaps("10,22,31")
        let total = laps.totals.last ?? 0
        let split = laps.splits.last ?? 0
        return VStack(spacing: 0) {
            number(duration(total), 46)
            Spacer(minLength: 4)
            Canvas { context, size in
                // The last highlighted section spans the third lap, 22–31 s.
                let ticks = Int(total * 2)
                for i in 0...ticks {
                    let x = 1.5 + (size.width - 3) * CGFloat(i) / CGFloat(ticks)
                    let selected = Double(i) / 2 >= total - split
                    let major = i % 10 == 0 || i == ticks || i == Int((total - split) * 2)
                    let height: CGFloat = major ? 30 : i.isMultiple(of: 2) ? 19 : 11
                    let color = selected ? mint : soft.opacity(major ? 0.82 : 0.38)
                    let rect = CGRect(x: x - 1, y: size.height - height, width: 2, height: height)
                    context.fill(Path(roundedRect: rect, cornerRadius: 1), with: .color(color))
                }
            }.frame(height: 30)
            Spacer(minLength: 8)
            HStack {
                label(orbitText("Tur", "Lap") + String(format: " %02d", laps.splits.count), 16, soft)
                Spacer()
                number(duration(split), 21, mint)
            }
        }
    }

    private var pomodoro: some View {
        HStack(spacing: 16) {
            ZStack {
                Canvas { context, size in
                    let center = CGPoint(x: size.width / 2, y: size.height / 2)
                    for i in 0..<60 {
                        guard i % 15 != 0 else { continue }
                        let angle = Double(i) * .pi / 30 - .pi / 2
                        let start = i % 5 == 0 ? 47.0 : 50.0
                        var tick = Path()
                        tick.move(to: center.orbitPoint(angle, start))
                        tick.addLine(to: center.orbitPoint(angle, 56))
                        context.stroke(tick, with: .color(coral.opacity(i < 15 ? 1 : 0.47)),
                                       style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
                    }
                }
                number("25:00", 30)
            }.frame(width: 118, height: 118)
            VStack(alignment: .leading, spacing: 8) {
                label(orbitText("Tur 1 / 4", "Round 1 / 4"), 14, soft)
                label(orbitText("25 dk odak", "25 min focus"), 19, coral)
                rule.padding(.vertical, 3)
                label(orbitText("5 dk mola", "5 min break"), 17)
            }
        }
    }

    private var hourglass: some View {
        let remaining = 14 * 60 + 36
        let total = 25 * 60
        return HStack(spacing: 23) {
            SandGlass(fraction: Double(remaining) / Double(total))
                .frame(width: 98, height: 136)
            VStack(alignment: .leading, spacing: 4) {
                if !format.english { label("25 dakikadan", 16, soft, .medium) }
                number(ClockMath.mmss(Double(remaining)), 43)
                label(orbitText("kaldı", "left of 25 min"), 17, warm)
            }
        }
    }

    @ViewBuilder private var world: some View {
        // Both readings are the same instant (30 Dec 2026 at 02:39 UTC).
        let date = Date(timeIntervalSince1970: 1_798_598_340)
        if let istanbul = TimeZone(identifier: "Europe/Istanbul"),
           let newYork = TimeZone(identifier: "America/New_York") {
            VStack(spacing: 0) {
                city(orbitText("İstanbul", "Istanbul"), zone: istanbul, reference: istanbul, date: date, tint: aqua)
                rule
                city("New York", zone: newYork, reference: istanbul, date: date, tint: lilac)
            }
        }
    }

    private func city(_ name: String, zone: TimeZone, reference: TimeZone, date: Date, tint: Color) -> some View {
        let parts = Calendar(identifier: .gregorian).dateComponents(in: zone, from: date)
        let minute = Double(parts.minute ?? 0)
        let hour = Double(parts.hour ?? 0) + minute / 60
        return HStack(spacing: 8) {
            Canvas { context, size in
                let center = CGPoint(x: size.width / 2, y: size.height / 2)
                let face = Path(ellipseIn: CGRect(origin: .zero, size: size))
                context.fill(face, with: .linearGradient(Gradient(colors: [tint.opacity(0.24), tint.opacity(0.06)]),
                                                           startPoint: .zero, endPoint: center.orbitPoint(.pi / 4, 19)))
                for i in 0..<12 {
                    let angle = Double(i) * .pi / 6
                    var tick = Path()
                    tick.move(to: center.orbitPoint(angle, i % 3 == 0 ? 15.5 : 17))
                    tick.addLine(to: center.orbitPoint(angle, 18.5))
                    context.stroke(tick, with: .color(tint), lineWidth: 1.3)
                }
                for (unit, length, width) in [(hour / 12, 10.0, 2.4), (minute / 60, 14.5, 1.6)] {
                    var hand = Path()
                    hand.move(to: center)
                    hand.addLine(to: center.orbitPoint(unit * 2 * .pi - .pi / 2, length))
                    context.stroke(hand, with: .color(.white), style: StrokeStyle(lineWidth: width, lineCap: .round))
                }
                context.fill(Path(ellipseIn: CGRect(x: 19, y: 19, width: 4, height: 4)), with: .color(tint))
            }.frame(width: 42, height: 42)
            VStack(alignment: .leading, spacing: 4) {
                label(name, 18)
                label(ClockZones.description(zone, at: date, relativeTo: reference), 12, soft, .medium)
            }
            Spacer(minLength: 0)
            number(format.time(date, zone: zone), format.twelveHour ? 20 : 24)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }


    // MARK: System

    private var system: some View {
        let sample = SystemPreview.sample
        let cpu = sample.cpu ?? 0
        let ram = sample.system.first { $0.name == "RAM" }?.number ?? 0
        return HStack(spacing: 12) {
            gauge(orbitText("İşlemci", "CPU"), value: cpu, tint: aqua)
            Rectangle().fill(soft.opacity(0.17)).frame(width: 1, height: 95)
            gauge(SystemText.memory, value: ram, tint: lilac)
        }
    }

    private func gauge(_ title: String, value: Double, tint: Color) -> some View {
        VStack(spacing: 3) {
            ZStack {
                Canvas { context, size in
                    let c = CGPoint(x: size.width / 2, y: size.height / 2)
                    func arc(_ fraction: Double) -> Path {
                        var path = Path()
                        path.addArc(center: c, radius: 43, startAngle: .degrees(135),
                                    endAngle: .degrees(135 + 270 * fraction), clockwise: false)
                        return path
                    }
                    let stroke = StrokeStyle(lineWidth: 7, lineCap: .round)
                    context.stroke(arc(1), with: .color(tint.opacity(0.13)), style: stroke)
                    context.stroke(arc(value), with: .linearGradient(Gradient(colors: [tint.opacity(0.65), tint]),
                                   startPoint: CGPoint(x: 5, y: 66), endPoint: CGPoint(x: 79, y: 12)), style: stroke)
                    for i in 0...24 {
                        let angle = (135 + 270 * Double(i) / 24) * .pi / 180
                        var tick = Path()
                        tick.move(to: c.orbitPoint(angle, 34))
                        tick.addLine(to: c.orbitPoint(angle, 36))
                        context.stroke(tick, with: .color(soft.opacity(0.50)), lineWidth: 1)
                    }
                }
                number(format.percent(value * 100), 24)
            }.frame(width: 100, height: 100)
            label(title, 17, tint)
        }.frame(maxWidth: .infinity)
    }

    private var activity: some View {
        let sample = SystemPreview.sample
        return VStack(spacing: 8) {
            HStack(spacing: 12) {
                label("CPU", 14, soft)
                Canvas { context, size in
                    let count = max(1, sample.cores.count)
                    let pitch = size.width / CGFloat(count)
                    for (i, load) in sample.cores.enumerated() {
                        let x = CGFloat(i) * pitch + 2
                        let rect = CGRect(x: x, y: 0, width: pitch - 4, height: size.height)
                        context.fill(Path(roundedRect: rect, cornerRadius: 3), with: .color(aqua.opacity(0.12)))
                        let bar = rect.divided(atDistance: rect.height * load, from: .maxYEdge).slice
                        let tone = Gradient(colors: [aqua, lilac])
                        context.fill(Path(roundedRect: bar, cornerRadius: 3), with: .linearGradient(tone,
                            startPoint: CGPoint(x: x, y: bar.minY), endPoint: CGPoint(x: x, y: bar.maxY)))
                    }
                }.frame(height: 25)
            }.padding(.bottom, 3)
            ForEach(sample.top.indices, id: \.self) { i in
                let process = sample.top[i]
                HStack(spacing: 10) {
                    SystemProgramIcon(name: process.name, side: 26)
                    label(process.name, 18, .white, .medium)
                    Spacer(minLength: 8)
                    number(format.percent(process.load), 19, i == 0 ? aqua : .white)
                }
            }
        }
    }

    private var energy: some View {
        let watts = SystemPreview.sample.powerSource?.netWatts ?? 0
        let limit = 50.0
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: "bolt.fill").font(.system(size: 15)).foregroundStyle(mint)
                label(orbitText("Pile giden güç", "Power into battery"), 15, mint)
            }
            number("+" + format.number(watts, digits: 1) + " W", 35)
            Spacer(minLength: 4)
            Canvas { context, size in
                let w = size.width
                let rail = CGRect(x: 0, y: 0, width: w, height: 12)
                context.fill(Path(roundedRect: rail, cornerRadius: 6), with: .color(soft.opacity(0.16)))
                let fill = CGRect(x: w * 0.5, y: 0, width: w * 0.5 * watts / limit, height: 12)
                context.fill(Path(roundedRect: fill, cornerRadius: 3),
                              with: .linearGradient(Gradient(colors: [aqua.opacity(0.68), mint]),
                                                    startPoint: CGPoint(x: w * 0.5, y: 0),
                                                    endPoint: CGPoint(x: fill.maxX, y: 0)))
                for i in 0...20 {
                    let x = 1 + CGFloat(i) / 20 * (w - 2)
                    let major = i.isMultiple(of: 5)
                    let tick = CGRect(x: x - 0.75, y: i == 10 ? -4 : 17, width: 1.5,
                                      height: i == 10 ? 28 : major ? 7 : 3)
                    context.fill(Path(tick), with: .color(i == 10 ? .white : soft.opacity(major ? 0.68 : 0.38)))
                }
            }.frame(height: 27)
            HStack {
                label("−50 W", 13, soft)
                Spacer()
                label("0 W", 13)
                Spacer()
                label("+50 W", 13, soft)
            }
        }
    }

    private var temperature: some View {
        let sample = SystemPreview.sample
        let points = sample.observations.points
        let degrees = sample.powerSource?.celsius ?? 0
        let thermal = sample.powerSource?.thermalLabel ?? ""
        return VStack(spacing: 8) {
            HStack(alignment: .center) {
                number(format.number(degrees, digits: 1) + " °C", 32, warm)
                Spacer(minLength: 6)
                VStack(alignment: .trailing, spacing: 3) {
                    label(orbitText("Son dakika", "Last minute"), 13)
                    label(orbitText("Sistem · ", "System · ") + thermal, 12, soft, .medium)
                }
            }
            HStack(spacing: 10) {
                VStack(alignment: .trailing, spacing: 0) {
                    label("35°", 12, soft, .medium)
                    Spacer()
                    label("30°", 12, soft, .medium)
                    Spacer()
                    label("25°", 12, soft, .medium)
                }
                Canvas { context, size in
                    let bottom = size.height - 7
                    let range = size.height - 14
                    for i in 0...2 {
                        let line = CGRect(x: 0, y: 7 + CGFloat(i) * range * 0.5, width: size.width, height: 1)
                        context.fill(Path(line), with: .color(soft.opacity(0.15)))
                    }
                    let window = sample.observations.window
                    let start = (points.last?.time ?? 0) - window
                    let series: [CGPoint] = points.compactMap { point in
                        guard let value = point.values["temperature"] else { return nil }
                        return CGPoint(x: (point.time - start) / window * (size.width - 6),
                                       y: bottom - range * (value - 25) / 10)
                    }
                    guard let first = series.first, let last = series.last else { return }
                    var line = Path()
                    line.addLines(series)
                    var area = line
                    area.addLine(to: CGPoint(x: last.x, y: bottom))
                    area.addLine(to: CGPoint(x: first.x, y: bottom))
                    area.closeSubpath()
                    context.fill(area, with: .linearGradient(Gradient(colors: [warm.opacity(0.37), warm.opacity(0)]),
                                                              startPoint: .zero, endPoint: CGPoint(x: 0, y: bottom)))
                    context.stroke(line, with: .color(warm),
                                   style: StrokeStyle(lineWidth: 2.1, lineCap: .round, lineJoin: .round))
                    let dot = CGRect(x: last.x - 3, y: last.y - 3, width: 6, height: 6)
                    context.fill(Path(ellipseIn: dot.insetBy(dx: -3, dy: -3)), with: .color(warm.opacity(0.19)))
                    context.fill(Path(ellipseIn: dot), with: .color(warm))
                }
            }
        }
    }

    private var privacy: some View {
        HStack(spacing: 10) {
            inactive("video.slash", title: orbitText("Kamera", "Camera"))
            Rectangle().fill(soft.opacity(0.20)).frame(width: 1, height: 110)
            inactive("mic.slash", title: orbitText("Mikrofon", "Microphone"))
        }
    }

    private func inactive(_ symbol: String, title: String) -> some View {
        VStack(spacing: 5) {
            Image(systemName: symbol).font(.system(size: 32, weight: .regular))
                .foregroundStyle(soft).frame(height: 42).padding(.bottom, 6)
            label(title, 18)
            label(orbitText("kapalı", "off"), 18, soft, .medium)
        }.frame(maxWidth: .infinity)
    }


    // MARK: Shortcuts, reading and reminders

    private var home: some View {
        HStack(spacing: 24) {
            NightDesk().frame(width: 118, height: 128)
            VStack(alignment: .leading, spacing: 11) {
                label(orbitText("Gece", "Night"), 29)
                HStack(spacing: 7) {
                    Canvas { context, _ in
                        var branch = Path()
                        branch.move(to: CGPoint(x: 4, y: 0))
                        branch.addLine(to: CGPoint(x: 4, y: 38))
                        branch.addQuadCurve(to: CGPoint(x: 11, y: 46), control: CGPoint(x: 4, y: 46))
                        branch.addLine(to: CGPoint(x: 17, y: 46))
                        branch.move(to: CGPoint(x: 4, y: 10))
                        branch.addLine(to: CGPoint(x: 17, y: 10))
                        context.stroke(branch, with: .color(soft.opacity(0.45)), lineWidth: 1.4)
                        for (y, tint) in [(10.0, mint), (46.0, lilac)] {
                            context.fill(Path(ellipseIn: CGRect(x: 14, y: y - 3, width: 6, height: 6)), with: .color(tint))
                        }
                    }.frame(width: 21, height: 56)
                    VStack(alignment: .leading, spacing: 14) {
                        label(orbitText("Masa", "Desk"), 18, mint).frame(height: 22)
                        label(orbitText("Perde", "Curtain"), 18, lilac).frame(height: 22)
                    }
                }
            }
        }
    }

    private var reading: some View {
        VStack(spacing: 0) {
            book(orbitText("Gün ışığında renk", "Color in daylight"), address: "example.org/light", day: true)
            rule.padding(.leading, 63)
            book(orbitText("Kent çizimleri", "City sketches"), address: "example.org/city", day: false)
        }
    }

    private func book(_ title: String, address: String, day: Bool) -> some View {
        HStack(spacing: 16) {
            BookCover(day: day).frame(width: 47, height: 54)
            VStack(alignment: .leading, spacing: 5) {
                label(title, 19)
                label(address, 15, soft, .medium)
            }
            Spacer(minLength: 0)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var breaks: some View {
        VStack(spacing: 0) {
            reminder(orbitText("Göz molası", "Eye break"), minutes: CatalogIntervalExample.eye, tint: aqua, icon: "eye")
            rule
            reminder(orbitText("Ayağa kalk", "Stand up"), minutes: CatalogIntervalExample.stand, tint: lilac, icon: "figure.stand")
        }
    }

    private func reminder(_ name: String, minutes: Int, tint: Color, icon: String) -> some View {
        HStack(spacing: 7) {
            Image(systemName: icon).font(.system(size: 25, weight: .medium)).foregroundStyle(tint).frame(width: 31)
            Text(verbatim: name).font(.system(size: 16, weight: .semibold))
            Spacer(minLength: 0)
            Text(verbatim: CatalogIntervalExample.interval(minutes, format: format))
                .font(.system(size: 18, weight: .semibold, design: .rounded)).monospacedDigit()
                .foregroundStyle(tint).layoutPriority(1)
        }
        .minimumScaleFactor(0.88)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var sleep: some View { CatalogAwakeExample() }
}

// Static catalog samples only. The reminder intervals are not countdowns.
enum CatalogIntervalExample {
    static let eye = 20, stand = 50, awake = 30

    static func interval(_ value: Int, format: OrbitFormat) -> String {
        let duration = format.minutes(value)
        return format.english ? "Every " + duration : duration + " arayla"
    }
}

struct CatalogAwakeExample: View {
    var body: some View {
        let format = OrbitFormat.current
        let duration = format.minutes(CatalogIntervalExample.awake)
        HStack(spacing: 12) {
            SleepingDisplay().frame(width: 108, height: 92)
            VStack(alignment: .leading, spacing: 4) {
                if format.english {
                    Text("Mac stays awake").font(.system(size: 16, weight: .semibold))
                    Text(verbatim: "for " + duration).font(.system(size: 26, weight: .bold, design: .rounded))
                } else {
                    Text(verbatim: "Mac " + duration).font(.system(size: 26, weight: .bold, design: .rounded))
                    Text("uyanık kalır").font(.system(size: 17, weight: .semibold))
                }
                Text(orbitText("Ekran uyuyabilir", "Display can sleep"))
                    .font(.system(size: 15, weight: .semibold)).foregroundStyle(Color.rgb(0xC0A8FF))
                    .padding(.top, 6)
            }.monospacedDigit().lineLimit(1).minimumScaleFactor(0.88)
        }
    }
}

private extension CGPoint {
    func orbitPoint(_ radians: Double, _ radius: Double) -> CGPoint {
        CGPoint(x: x + cos(radians) * radius, y: y + sin(radians) * radius)
    }
}

private struct SummaryArt {
    let canvas: GraphicsContext

    func shape(_ points: [(Double, Double)]) -> Path {
        var path = Path()
        path.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
        path.closeSubpath()
        return path
    }
    func rect(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ radius: Double = 0) -> Path {
        Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: radius)
    }
    func oval(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> Path {
        Path(ellipseIn: CGRect(x: x, y: y, width: w, height: h))
    }
    func fill(_ path: Path, _ color: Color) {
        canvas.fill(path, with: .color(color))
    }
    func wash(_ path: Path, _ colors: [Color], horizontal: Bool = false) {
        let bounds = path.boundingRect
        let end = horizontal ? CGPoint(x: bounds.maxX, y: bounds.minY) : CGPoint(x: bounds.minX, y: bounds.maxY)
        canvas.fill(path, with: .linearGradient(Gradient(colors: colors), startPoint: bounds.origin, endPoint: end))
    }
    func line(_ points: [(Double, Double)], _ color: Color, _ width: Double) {
        var path = Path()
        path.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
        canvas.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
    }
    func crescent(_ x: Double, _ y: Double, _ r: Double) {
        func p(_ dx: Double, _ dy: Double) -> CGPoint { CGPoint(x: x + r * dx, y: y + r * dy) }
        var moon = Path()
        moon.move(to: p(0.29, -0.96))
        moon.addCurve(to: p(-1, 0), control1: p(-0.43, -1.13), control2: p(-1, -0.65))
        moon.addCurve(to: p(0.97, 0.30), control1: p(-1, 1.17), control2: p(0.57, 1.40))
        moon.addCurve(to: p(0.29, -0.96), control1: p(0.28, 0.44), control2: p(-0.17, -0.36))
        moon.closeSubpath()
        wash(moon, [.rgb(0xFFFBE2), .rgb(0xFFBA76)])
    }
    func star(_ x: Double, _ y: Double, _ radius: Double, _ color: Color) {
        let center = CGPoint(x: x, y: y)
        var path = Path()
        path.addLines((0..<8).map { i in
            center.orbitPoint(Double(i) * .pi / 4, i.isMultiple(of: 2) ? radius : radius * 0.3)
        })
        path.closeSubpath()
        fill(path, color)
    }
}

private struct NightDesk: View {
    var body: some View {
        Canvas { context, _ in
            let art = SummaryArt(canvas: context)
            let mint = Color.rgb(0x7CF2C4), violet = Color.rgb(0xC0A8FF)
            let gold = Color.rgb(0xFFD779), blue = Color.rgb(0x273966)
            art.fill(art.rect(20, 7, 86, 92, 6), .rgb(0x41446D))
            art.wash(art.rect(23, 10, 80, 84, 4), [.rgb(0x121B3F), .rgb(0x4A478A), .rgb(0xD08498)])
            for (x, y, r) in [(33.0, 23.0, 2.0), (71, 17, 2.4), (38, 38, 1), (69, 41, 1.5), (57, 20, 0.8)] {
                art.star(x, y, r, .white)
            }
            art.crescent(53, 34, 8.5)
            art.fill(art.shape([(23, 76), (41, 61), (55, 68), (70, 53), (99, 65), (99, 91), (23, 91)]), blue)
            for (x, top, width) in [(24.0, 67.0, 10.0), (38, 74, 11), (48, 66, 16), (66, 72, 10), (78, 61, 17)] {
                art.fill(art.rect(x, top, width, 92 - top), .rgb(0x171D39))
                art.fill(art.rect(x + 3, top + 4, 2, 4), gold.opacity(0.8))
            }
            art.line([(63, 10), (63, 93)], .rgb(0x41446D), 2.5)
            art.line([(22, 50), (99, 50)], .rgb(0x41446D), 2.5)
            art.fill(art.rect(15, 92, 95, 6, 2), .rgb(0x616594))
            art.line([(18, 5), (112, 5)], violet, 2.4)
            for i in 0..<4 {
                let x = 74.0 + 8 * Double(i)
                let shade = art.shape([(x, 5), (x + 9, 5), (x + 10, 93), (x - 2, 95), (x + 1, 56)])
                art.wash(shade, [.rgb(0x473878), .rgb(0x9780D5), .rgb(0x564294)], horizontal: true)
            }
            art.wash(art.rect(2, 111, 114, 10, 4), [.rgb(0x9C725C), .rgb(0x362C42)])
            art.fill(art.oval(37, 106, 48, 8), gold.opacity(0.40))
            art.wash(art.shape([(42, 72), (60, 69), (83, 109), (30, 109)]), [gold.opacity(0.57), gold.opacity(0.08)])
            art.line([(23, 108), (13, 80), (35, 58), (46, 63)], .rgb(0x3D857E), 5.2)
            art.line([(23, 108), (13, 80), (35, 58), (46, 63)], mint, 2)
            art.fill(art.oval(9, 76, 8, 8), mint)
            art.fill(art.oval(11, 78, 4, 4), blue)
            art.wash(art.rect(10, 106, 26, 5, 2), [mint, .rgb(0x2F777D)])
            art.wash(art.shape([(39, 68), (43, 57), (52, 56), (63, 68), (43, 74)]), [mint, .rgb(0x216F6C)])
            art.line([(43, 74), (62, 68)], .rgb(0xFFE5A4), 3)
            art.wash(art.rect(63, 105, 38, 6, 2), [.rgb(0xE0D3FC), violet])
            art.fill(art.rect(67, 100, 30, 5, 1), gold)
        }
    }
}

private struct BookCover: View {
    let day: Bool
    var body: some View {
        Canvas { context, _ in
            let art = SummaryArt(canvas: context)
            let gold = Color.rgb(0xFFD779)
            let deep = day ? Color.rgb(0x123E4C) : .rgb(0x272348)
            let accent = day ? Color.rgb(0x7CF2C4) : .rgb(0xC0A8FF)
            art.fill(art.rect(3, 6, 40, 47, 4), deep)
            art.fill(art.rect(5, 41, 37, 10, 3), .rgb(0xDFD5B8))
            art.wash(art.rect(3, 1, 40, 47, 4), [accent, deep])
            if day {
                art.fill(art.oval(14, 13, 16, 16), .rgb(0xFFEDAD))
                art.fill(art.shape([(5, 37), (16, 25), (28, 34), (42, 23), (42, 45), (5, 45)]), deep.opacity(0.72))
                art.line([(12, 38), (36, 38)], accent.opacity(0.6), 1)
                art.line([(17, 41), (33, 41)], accent.opacity(0.6), 1)
            } else {
                for (x, y) in [(10.0, 27.0), (17, 19), (24, 24), (31, 14)] {
                    art.fill(art.rect(x, y, 6, 42 - y), deep)
                    art.fill(art.rect(x + 2, y + 3, 2, 3), gold)
                }
                art.star(13, 12, 3, .white)
            }
            art.line([(8, 4), (8, 45)], .white.opacity(0.26), 1)
            art.fill(art.shape([(30, 1), (36, 1), (36, 13), (33, 10), (30, 13)]), gold)
        }
    }
}


private struct SandGlass: View {
    let fraction: Double

    var body: some View {
        Canvas { context, _ in
            let art = SummaryArt(canvas: context)
            let glass = Color.rgb(0x8BCFE2), honey = Color.rgb(0xFFAE5A)
            let bright = Color.rgb(0xFFDB87), copper = Color.rgb(0xAC6740)
            let frame = [copper, bright, honey, .rgb(0xB56138)]
            art.wash(art.oval(2, 119, 94, 15), [.rgb(0x454B61), .rgb(0x151C30)])
            art.fill(art.oval(9, 117, 80, 13), copper)
            art.wash(art.oval(8, 114, 82, 12), frame, horizontal: true)
            for x in [10.0, 85.0] {
                art.wash(art.rect(x, 13, 3, 108), frame, horizontal: true)
            }
            let body = art.shape([(15, 16), (83, 16), (51, 68), (83, 120), (15, 120), (47, 68)])
            art.wash(body, [glass.opacity(0.4), glass.opacity(0.07), glass.opacity(0.29)], horizontal: true)
            // In a triangular cross-section area scales with height squared.
            // The two sand polygons therefore occupy f and (1 − f) exactly.
            let scale = sqrt(min(1, max(0, fraction)))
            let left = 49 - 34 * scale
            let right = 49 + 34 * scale
            let high = 68 - 52 * scale
            let low = 68 + 52 * scale
            art.wash(art.shape([(left, high), (right, high), (49, 68)]), [bright, honey, copper])
            art.wash(art.shape([(left, low), (right, low), (83, 120), (15, 120)]), [bright, honey])
            art.fill(art.oval(left, high - 1.6, right - left, 3.2), bright)
            art.fill(art.oval(left, low - 1.5, right - left, 3), bright)
            art.fill(art.oval(15, 117, 68, 5), honey)
            for i in 0..<10 {
                let y = 69 + (low - 69) * Double(i) / 10
                art.fill(art.oval(i.isMultiple(of: 3) ? 48.3 : 47.9, y, 1.8, 2), bright)
            }
            art.line([(15, 16), (47, 68), (15, 120)], glass.opacity(0.5), 1.2)
            art.line([(83, 16), (51, 68), (83, 120)], glass.opacity(0.5), 1.2)
            art.line([(22, 19), (30, 32)], .white.opacity(0.40), 2)
            art.line([(65, 98), (75, 114)], .white.opacity(0.36), 2)
            art.wash(art.rect(8, 8, 82, 8, 3), frame, horizontal: true)
            art.wash(art.oval(8, 2, 82, 13), [bright, honey])
        }
    }
}


/// Vector rendering of the display motif at final preview size.
private struct SleepingDisplay: View {
    @Environment(\.catalogPulse) private var pulse
    var body: some View {
        Canvas { context, _ in
            let art = SummaryArt(canvas: context)
            let metal = [Color.rgb(0x4D679A), .rgb(0xB5CAFE), .rgb(0x686DB2)]
            art.wash(art.shape([(45, 60), (63, 60), (67, 79), (41, 79)]), metal, horizontal: true)
            art.fill(art.shape([(44, 65), (64, 65), (66, 74), (42, 74)]), .rgb(0x161D41).opacity(0.48))
            art.wash(art.shape([(41, 78), (67, 78), (78, 81), (78, 84), (30, 84), (30, 81)]), metal, horizontal: true)
            art.line([(32, 81), (76, 81)], .rgb(0xD1E3FF), 1)
            art.wash(art.rect(1, 6, 106, 64, 8), [.rgb(0xCAFBFF), .rgb(0x79BAD7), .rgb(0x494C86), .rgb(0x989AC9)])
            art.fill(art.rect(3, 8, 102, 60, 6), .rgb(0x10132D))
            art.wash(art.rect(6, 11, 96, 54, 4), [.rgb(0x20213C), .rgb(0x414482), .rgb(0x8884DF)])
            let halo = Gradient(colors: [Color.rgb(0xFCE58A).opacity(0.45 + 0.4 * Double(pulse)), .clear])
            context.fill(art.oval(34, 11, 48, 42), with: .radialGradient(halo, center: CGPoint(x: 58, y: 32),
                                                                          startRadius: 6, endRadius: 22))
            art.crescent(58, 32 - 3.5 * Double(pulse), 12.5)
            art.star(29, 23, 5, .white)
            art.star(76, 30, 3.5, .white)
            art.star(89, 17, 2.5, .white)
            art.wash(art.shape([(6, 48), (22, 39), (38, 44), (50, 53), (80, 40), (91, 44), (102, 37),
                                (102, 60), (6, 60)]), [.rgb(0x84DAED), .rgb(0x314487)])
            var ridge = Path()
            ridge.move(to: CGPoint(x: 6, y: 42))
            ridge.addCurve(to: CGPoint(x: 63, y: 53), control1: CGPoint(x: 27, y: 40), control2: CGPoint(x: 43, y: 65))
            ridge.addCurve(to: CGPoint(x: 102, y: 43), control1: CGPoint(x: 78, y: 43), control2: CGPoint(x: 95, y: 45))
            ridge.addLine(to: CGPoint(x: 102, y: 60))
            ridge.addLine(to: CGPoint(x: 6, y: 60))
            ridge.closeSubpath()
            art.fill(ridge, .rgb(0x193C6B))
            art.fill(art.rect(6, 54, 96, 11, 4), .rgb(0x1A2851))
            art.fill(art.shape([(6, 50), (29, 55), (45, 55), (71, 48), (92, 52), (102, 49),
                                (102, 58), (6, 58)]), .rgb(0x1A2851))
        }
    }
}
