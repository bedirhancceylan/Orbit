import SwiftUI
import Engine

/// Local gallery examples. The host owns the title, actions, clip and spoken result.
/// Designed at the final 292–320 × 168 pt size, with no desktop card or session.
struct CatalogPanelSummary: View {
    let entry: CatalogEntry

    static func supports(_ entry: CatalogEntry) -> Bool {
        switch entry {
        case .panel(.files), .panel(.timer), .panel(.audio), .panel(.weather),
             .panel(.radar), .panel(.activity), .panel(.clipboard), .panel(.caffeine),
             .panel(.shuttle), .panel(.friends), .panel(.limits), .tool(.calendar):
            return true
        default: return false
        }
    }

    private var format: OrbitFormat { .current }
    private let sub = Color.rgb(0xBBC2CF)
    private let mint = Color.rgb(0x7CF2C4)
    private let sky = Color.rgb(0x89D7FF)
    private let gold = Color.rgb(0xFFD779)
    private let lilac = Color.rgb(0xC3ABFF)

    var body: some View {
        result
            .padding(.horizontal, 20)
            .padding(.vertical, 15)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.rgb(0x0A0C10))
            .environment(\.colorScheme, .dark)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    @ViewBuilder private var result: some View {
        switch entry {
        case .panel(.files): files
        case .panel(.timer): timer
        case .panel(.audio): audio
        case .panel(.weather): weather
        case .panel(.radar): radar
        case .panel(.activity): activity
        case .panel(.clipboard): clipboard
        case .panel(.caffeine): awake
        case .panel(.shuttle): shuttle
        case .panel(.friends): friends
        case .panel(.limits): limits
        case .tool(.calendar): calendarNote
        default: EmptyView()
        }
    }

    private func label(_ text: String, _ size: CGFloat, _ color: Color = .white,
                       _ weight: Font.Weight = .semibold) -> some View {
        Text(verbatim: text)
            .font(.system(size: size, weight: weight))
            .monospacedDigit()
            .foregroundStyle(color)
            .lineLimit(1)
            .fixedSize()
    }

    private func clock(_ hour: Int, _ minute: Int = 0) -> String {
        format.time(Date(timeIntervalSince1970: Double(hour * 3600 + minute * 60)), zone: .gmt)
    }

    private var hairline: some View {
        Rectangle().fill(sub.opacity(0.18)).frame(height: 1)
    }

    // M004. Keep the same synthetic files as the desktop preview, in order.
    private var files: some View {
        let names = format.english ? PersonalSamples.files : ["Fatura.pdf", "Göl.jpg", "Fikirler.md"]
        let drawings: [UtilityIllustration] = [.pdf, .image, .text]
        return VStack(spacing: 8) {
            HStack(spacing: 14) {
                label(String(names.count) + orbitText(" dosya", " files"), 20, .white, .bold)
                hairline
            }
            HStack(spacing: 4) {
                ForEach(Array(zip(names, drawings)), id: \.0) { name, drawing in
                    VStack(spacing: 5) {
                        UtilityArtwork(kind: drawing, side: 71)
                            .rotationEffect(.degrees(drawing == .pdf ? -6 : drawing == .text ? 5 : 0))
                        label(name, 14)
                    }.frame(maxWidth: .infinity)
                }
            }
        }
    }

    // M005. The full dial represents a preset. No control or running state.
    @Environment(\.catalogPulse) private var accent
    private var timer: some View {
        ZStack(alignment: .bottom) {
            Canvas { context, size in
                let center = CGPoint(x: size.width * 0.5, y: size.height - 5)
                let radius = min(size.width * 0.5 - 3, size.height - 13)
                let tones = Gradient(colors: [Color.rgb(0x3C91B2), mint, Color.rgb(0xA2FFE3), mint, Color.rgb(0x3C91B2)])
                let ink = GraphicsContext.Shading.linearGradient(tones, startPoint: .zero,
                                                                 endPoint: .init(x: size.width, y: 0))
                let focus = CGPoint(x: center.x, y: center.y - radius + 15)
                context.fill(Path(ellipseIn: CGRect(x: focus.x - 29, y: focus.y - 29, width: 58, height: 58)), with: .radialGradient(
                    Gradient(colors: [mint.opacity(0.10 + 0.22 * Double(accent)), .clear]), center: focus, startRadius: 0, endRadius: 29))
                for tick in 0...60 {
                    let radians = CGFloat.pi * (1 + CGFloat(tick) / 60)
                    let major = tick.isMultiple(of: 5)
                    func point(_ inset: CGFloat) -> CGPoint {
                        .init(x: center.x + (radius - inset) * cos(radians),
                              y: center.y + (radius - inset) * sin(radians))
                    }
                    var ray = Path()
                    ray.move(to: point(tick == 30 ? -4 : 0))
                    ray.addLine(to: point(major ? 17 : 9))
                    context.stroke(ray, with: tick == 30 ? .color(.white) : ink,
                                   style: .init(lineWidth: major ? 3.8 : 2.5, lineCap: .round))
                }
            }
            label("\(Countdown().minutes):00", 57, .white, .bold).padding(.bottom, 9)
        }.frame(height: 136)
    }

    // M010. This is the same volume as PersonalAudio, without a slider.
    private var audio: some View {
        let sample = PersonalSamples.audio
        return HStack(spacing: 10) {
            SummaryHeadset(fraction: CGFloat(sample.2) / 100).frame(width: 120, height: 120)
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: 4) {
                label(sample.0, 19)
                label(sample.1, 15, sub, .medium)
                label(format.percent(Double(sample.2)), 42, mint, .bold).padding(.top, 7)
            }
        }
    }

    // M013. The first wet interval and its amount come from a single fixture.
    private var weather: some View {
        let reading = ForecastExamples.weather
        let rain = reading.hourlyRain.first { ($0.mm ?? 0) > 0 }
        return VStack(spacing: 10) {
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    label(reading.place, 17, sky)
                    label("\(reading.now) °C", 33, .white, .bold)
                }
                Spacer(minLength: 6)
                VStack(spacing: 8) {
                    ForEach(Array(reading.hours.dropFirst().prefix(2)), id: \.name) { hour in
                        HStack(spacing: 11) {
                            if let value = Int(hour.name) { label(clock(value), 13, sub, .medium) }
                            label("\(hour.degrees) °C", 17)
                        }.frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }
            }
            hairline
            if let rain, let amount = rain.mm, let hour = Int(rain.hour.prefix(2)) {
                HStack(spacing: 14) {
                    SummaryRainCloud().frame(width: 66, height: 51)
                    VStack(alignment: .leading, spacing: 4) {
                        label(orbitText("İlk yağış tahmini", "First expected rain"), 14, sub, .medium)
                        label(clock(hour) + " · " + format.number(amount, digits: 1) + " mm", 18, sky)
                    }
                    Spacer(minLength: 0)
                }
            }
        }
    }

    // M017. A single illustrative radar frame, never a feed or a live location.
    private var radar: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 7) {
                label(RadarExamples.panelCity, 21, sky)
                label(clock(14, 20), format.twelveHour ? 26 : 37, .white, .bold)
            }
            Spacer(minLength: 0)
            SummaryRadarMap().frame(width: 129, height: 129)
        }
    }

    // M019. Twelve sample core readings, aggregate CPU and used physical memory.
    private static let cores = SystemPreview.sample.cores
    private static let busiestCore = cores.indices.max { cores[$0] < cores[$1] }
    private var activity: some View {
        let cores = Self.cores
        let used = 9.8, total = 16.0
        return VStack(spacing: 16) {
            HStack(spacing: 15) {
                VStack(alignment: .leading, spacing: 0) {
                    label("CPU", 16, sub)
                    label(format.percent(cores.reduce(0, +) * 100 / Double(cores.count)), 35, mint, .bold)
                }
                HStack(spacing: 4) {
                    ForEach(cores.indices, id: \.self) { i in
                        let gradient = LinearGradient(colors: [mint, sky, lilac], startPoint: .top, endPoint: .bottom)
                        RoundedRectangle(cornerRadius: 3)
                            .fill(Color.rgb(0x222831))
                            .overlay(alignment: .bottom) {
                                RoundedRectangle(cornerRadius: 3).fill(gradient)
                                    .frame(height: 64 * cores[i])
                                    .overlay {
                                        if i == Self.busiestCore {
                                            RoundedRectangle(cornerRadius: 3)
                                                .fill(Color.white.opacity(0.40 * Double(accent)))
                                                .overlay {
                                                    RoundedRectangle(cornerRadius: 3)
                                                        .strokeBorder(Color.white.opacity(Double(accent)), lineWidth: 1.5)
                                                }
                                        }
                                    }
                            }
                    }
                }.frame(height: 64)
            }
            VStack(spacing: 8) {
                HStack {
                    label(orbitText("Bellek", "Memory"), 16, sub)
                    Spacer(minLength: 6)
                    label(format.number(used, digits: 1) + " / " + format.number(total) + " GiB", 20)
                }
                SummaryBar(fraction: used / total, tint: lilac)
            }
        }
    }

    private var clipboard: some View {
        let items = format.english ? PersonalSamples.clipboard : ["Göl kenarında saat 6’da", "example.org"]
        return VStack(spacing: 14) {
            ForEach(Array(items.prefix(2).enumerated()), id: \.offset) { index, item in
                if index > 0 { hairline }
                HStack(spacing: 13) {
                    SummaryClipping(isText: index == 0).frame(width: 35, height: 41)
                    label(item, 18)
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private var awake: some View {
        HStack(spacing: 15) {
            SummaryCup().frame(width: 125, height: 125)
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: 0) {
                label("24", 55, .white, .bold)
                label(orbitText("dk kaldı", "min left"), 21, mint)
            }.padding(.trailing, 10)
        }
    }

    // M025. Both timestamps come from the scheduled trip, including walking time
    // and the safety margin. The card never starts an alert or reads a real route.
    private var shuttle: some View {
        let plan = CampusPlan.example
        let trip = plan.window(at: CampusPlan.exampleMoment)
        let zone = CampusClock.istanbul.timeZone
        return VStack(spacing: 9) {
            if let route = plan.current, let leave = trip.leave, let departure = trip.departures.first {
                HStack(spacing: 2) {
                    VStack(alignment: .leading, spacing: 7) {
                        label(route.direction, 15, sky)
                        label(trip.headline, 20, .white, .bold)
                    }
                    Spacer(minLength: 0)
                    SummaryCoach().frame(width: 100, height: 77)
                }
                HStack(alignment: .center, spacing: 11) {
                    VStack(alignment: .leading, spacing: 1) {
                        label(orbitText("Çıkış", "Leave"), 13, sub, .medium)
                        label(format.time(leave, zone: zone), 18, mint)
                    }
                    Canvas { c, size in
                        let center = size.height / 2
                        let r = CGRect(x: 0, y: center - 0.75, width: size.width, height: 1.5)
                        c.fill(Path(r), with: .linearGradient(Gradient(colors: [mint.opacity(0.56), sky.opacity(0.6)]),
                                                              startPoint: .zero, endPoint: .init(x: size.width, y: 0)))
                        for step in 0...13 {
                            let x = 3 + CGFloat(step) / 13 * (size.width - 6)
                            let radius: CGFloat = step == 0 || step == 13 ? 3 : 1.2
                            c.fill(Path(ellipseIn: CGRect(x: x - radius, y: center - radius,
                                                           width: radius * 2, height: radius * 2)),
                                   with: .color(step == 0 ? mint : step == 13 ? sky : sub))
                        }
                    }.frame(height: 10)
                    VStack(alignment: .trailing, spacing: 1) {
                        label(orbitText("Kalkış", "Departure"), 13, sub, .medium)
                        label(format.time(departure, zone: zone), 18)
                    }
                }
            }
        }
    }

    // M026. Outgoing sharing is independent of the two incoming statuses.
    private var friends: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                label(orbitText("Bugün", "Today"), 14, sub)
                label(format.duration(minutes: 95), 18, .white, .bold)
                Spacer(minLength: 0)
                label(orbitText("Paylaşım kapalı", "Sharing off"), 13, sub, .medium)
            }
            hairline
            ForEach(0..<2, id: \.self) { i in
                HStack(spacing: 10) {
                    SummaryPortrait(studying: i == 0).frame(width: 36, height: 36)
                        .overlay {
                            if i == 0 {
                                Circle().strokeBorder(mint.opacity(Double(accent) * 0.84), lineWidth: 1.6)
                            }
                        }
                    label(i == 0 ? "Ada" : "Deniz", 18)
                    Spacer(minLength: 0)
                    label(i == 0 ? orbitText("Çalışıyor", "Working") : orbitText("Molada", "On a break"),
                          18, i == 0 ? mint : gold)
                }
            }
        }
    }

    // M027. Each remaining amount shares a row with its allowance window.
    private var limits: some View {
        VStack(spacing: 14) {
            ForEach(0..<2, id: \.self) { index in
                let value: Double = index == 0 ? 68 : 42
                let tint = index == 0 ? mint : sky
                let reset = index == 0 ? orbitText("16.40’ta yenilenir", "Resets at 4:40 PM") : orbitText("Cuma", "Friday")
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        label(index == 0 ? orbitText("5 saat", "5 hours") : orbitText("7 gün", "7 days"), 17)
                        Spacer(minLength: 2)
                        label(format.percent(value) + orbitText(" kaldı", " left"), 20, tint, .bold)
                    }
                    SummaryBar(fraction: value / 100, tint: tint)
                    label(reset, 13, sub, .medium)
                }
            }
        }
    }

    // M028. Fixed Wednesday and the existing sample note, independent of Calendar access.
    private var calendarNote: some View {
        let fixture = DateComponents(calendar: Calendar(identifier: .gregorian), timeZone: .gmt,
                                     year: 2026, month: 12, day: 30, hour: 14, minute: 30)
        return HStack(spacing: 6) {
            if let date = fixture.date {
                VStack(alignment: .leading, spacing: 4) {
                    label(format.date(date, zone: .gmt, template: "d MMMM"), 20, gold, .bold)
                    label(format.date(date, zone: .gmt, template: "EEEE"), 15, sub, .medium)
                    label(orbitText("Grup sunumu", "Group presentation"), 18).padding(.top, 12)
                    label(orbitText("Salon B", "Room B") + " · " + format.time(date, zone: .gmt), 14, sub, .medium)
                }
                Spacer(minLength: 0)
                SummaryMemo().frame(width: 79, height: 97)
            }
        }
    }
}

private struct SummaryBar: View {
    let fraction: Double
    let tint: Color

    var body: some View {
        GeometryReader { area in
            Capsule().fill(tint.opacity(0.14))
                .overlay(alignment: .leading) {
                    Capsule().fill(LinearGradient(colors: [tint.opacity(0.64), tint], startPoint: .leading, endPoint: .trailing))
                        .frame(width: area.size.width * fraction)
                }
        }.frame(height: 9)
    }
}

// Small vector drawing primitives. All geometry is painted at the host scale.
private struct SummaryPaint {
    let c: GraphicsContext

    func pigment(_ colors: [Int], in box: CGRect, horizontal: Bool = false) -> GraphicsContext.Shading {
        .linearGradient(Gradient(colors: colors.map { Color.rgb($0) }), startPoint: box.origin,
                        endPoint: horizontal ? CGPoint(x: box.maxX, y: box.minY) : CGPoint(x: box.minX, y: box.maxY))
    }

    func paint(_ shape: Path, _ colors: [Int], horizontal: Bool = false) {
        c.fill(shape, with: pigment(colors, in: shape.boundingRect, horizontal: horizontal))
    }

    func oval(_ cx: CGFloat, _ cy: CGFloat, _ x: CGFloat, _ y: CGFloat, _ colors: [Int]) {
        paint(Path(ellipseIn: CGRect(x: cx - x, y: cy - y, width: x * 2, height: y * 2)), colors)
    }

    func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ corner: CGFloat,
             _ colors: [Int], horizontal: Bool = false) {
        paint(Path(roundedRect: .init(x: x, y: y, width: w, height: h), cornerRadius: corner),
              colors, horizontal: horizontal)
    }

    func path(_ points: [(CGFloat, CGFloat)]) -> Path {
        var p = Path()
        p.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
        return p
    }

    func sheet(_ points: [(CGFloat, CGFloat)], _ colors: [Int]) {
        var p = path(points)
        p.closeSubpath()
        paint(p, colors)
    }

    func line(_ points: [(CGFloat, CGFloat)], _ color: Int, _ width: CGFloat = 1) {
        c.stroke(path(points), with: .color(.rgb(color)),
                 style: .init(lineWidth: width, lineCap: .round, lineJoin: .round))
    }
}

private struct SummaryHeadset: View {
    let fraction: CGFloat

    var body: some View {
        Canvas { context, size in
            context.scaleBy(x: size.width / 128, y: size.height / 128)
            let point = CGPoint(x: 64, y: 64)
            let drawing = SummaryPaint(c: context)
            context.fill(Path(ellipseIn: .init(x: 4, y: 4, width: 120, height: 120)),
                         with: .radialGradient(Gradient(colors: [Color.rgb(0x33283E), .clear]),
                                               center: point, startRadius: 8, endRadius: 60))
            let ink = drawing.pigment([0x89A8FF, 0xD890FF, 0xFF839D, 0xFFD779],
                                       in: .init(x: 0, y: 0, width: 128, height: 128), horizontal: true)
            for i in 0..<50 {
                let angle = CGFloat.pi * (128 + 284 * CGFloat(i) / 49) / 180
                let radius: CGFloat = i.isMultiple(of: 5) || i == 49 ? 51 : 54
                let ray = drawing.path([(64 + radius * cos(angle), 64 + radius * sin(angle)),
                                        (64 + 61 * cos(angle), 64 + 61 * sin(angle))])
                context.stroke(ray, with: CGFloat(i) < fraction * 50 ? ink : .color(.rgb(0x363644)),
                               style: .init(lineWidth: 3, lineCap: .round))
            }
            var band = Path()
            band.move(to: .init(x: 35, y: 75))
            band.addLine(to: .init(x: 35, y: 62))
            band.addArc(center: .init(x: 64, y: 62), radius: 29,
                        startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
            band.addLine(to: .init(x: 93, y: 75))
            let light = drawing.pigment([0xFCFDFF, 0x9797D0, 0xD9DBF6], in: band.boundingRect)
            context.stroke(band, with: light, style: .init(lineWidth: 7, lineCap: .round))
            var cushion = Path()
            cushion.addArc(center: .init(x: 64, y: 62), radius: 25,
                           startAngle: .degrees(204), endAngle: .degrees(336), clockwise: false)
            context.stroke(cushion, with: .color(.rgb(0x615F92)), style: .init(lineWidth: 4, lineCap: .round))
            for side in [1, -1] {
                var ear = context
                ear.translateBy(x: 64, y: 79)
                ear.scaleBy(x: CGFloat(side), y: 1)
                ear.rotate(by: .degrees(-11))
                let metal = SummaryPaint(c: ear)
                metal.box(-36, -13, 14, 28, 7, [0x7475AE, 0xE5EAFF, 0xA89EDF, 0x69649F], horizontal: true)
                metal.box(-27, -16, 11, 34, 5, [0x8B87AC, 0x474572, 0x292A4D], horizontal: true)
                metal.line([(-24, -10), (-24, 12)], 0xB3AFD4, 1.3)
                metal.line([(-32, -6), (-32, 5)], 0xFCFAFF, 1.4)
            }
        }
    }
}

private struct SummaryRainCloud: View {
    var body: some View {
        Canvas { c, size in
            c.scaleBy(x: size.width / 66, y: size.height / 51)
            let d = SummaryPaint(c: c)
            d.oval(39, 15, 14, 14, [0xEDF8FF, 0xABC9FA, 0x87B1E3])
            d.oval(51, 23, 12, 11, [0xCEE7FF, 0x84B6DF])
            d.oval(23, 19, 12, 12, [0xFFFFFF, 0xC6D9F0])
            d.box(4, 16, 54, 18, 9, [0xF6FCFF, 0xC3DAF5, 0x87ACDF])
            for index in 0..<5 {
                let x = CGFloat(index) * 10 + 14
                let y: CGFloat = index.isMultiple(of: 2) ? 45 : 49
                d.line([(x, 38), (x - 3, y)], index.isMultiple(of: 2) ? 0x86D9FF : 0x579CFF, 2.7)
            }
        }
    }
}

private struct SummaryRadarMap: View {
    var body: some View {
        Canvas { c, size in
            c.scaleBy(x: size.width / 132, y: size.height / 132)
            let edge = Path(ellipseIn: CGRect(x: 1, y: 1, width: 130, height: 130))
            c.clip(to: edge)
            let map = SummaryPaint(c: c)
            map.paint(edge, [0x263B49, 0x1B303D, 0x16202C])
            var channel = Path()
            channel.move(to: .init(x: 88, y: -1))
            channel.addCurve(to: .init(x: 70, y: 50), control1: .init(x: 54, y: 23), control2: .init(x: 99, y: 29))
            channel.addCurve(to: .init(x: 58, y: 93), control1: .init(x: 54, y: 73), control2: .init(x: 81, y: 76))
            channel.addCurve(to: .init(x: 13, y: 140), control1: .init(x: 39, y: 107), control2: .init(x: 41, y: 135))
            c.stroke(channel, with: .color(.rgb(0x081724)), lineWidth: 16)
            c.stroke(channel, with: .color(.rgb(0x0A2031)), lineWidth: 11)
            for i in 0..<14 {
                let x = CGFloat(i) * 12 - 20
                let shift = CGFloat(i % 4) * 11
                let path = map.path([(x - 12, -4), (x + 3, 25 + shift), (x + 1, 38 + shift), (x + 39, 140)])
                c.stroke(path, with: .color(.white.opacity(0.15)), lineWidth: 0.65)
                let crossing = map.path([(-4, x + 13), (33 + shift, x), (79 + shift, x - 31), (140, x - 37)])
                c.stroke(crossing, with: .color(.white.opacity(0.16)), lineWidth: 0.7)
            }
            let shades = [0x294EAD, 0x306DF0, 0x299EF7, 0x37D6F3, 0x46E2C6, 0x90F399, 0xF4E780]
            for (x,y,r) in [(CGFloat(89), CGFloat(33), CGFloat(31)), (34, 98, 24)] {
                for (layer, hex) in shades.enumerated() {
                    let radius = r * (1 - CGFloat(layer) * 0.145)
                    var contour = Path()
                    for index in 0..<120 {
                        let a = 2 * CGFloat.pi * CGFloat(index) / 120
                        let noise = 1 + 0.1 * sin(8 * a) + 0.12 * sin(3 * a + x) + 0.07 * cos(21 * a + y)
                        let u = cos(a) * radius * noise
                        let v = sin(a) * radius * noise * 1.8
                        let p = CGPoint(x: x + u * 0.78 - v * 0.63, y: y + u * 0.63 + v * 0.78)
                        if index == 0 { contour.move(to: p) } else { contour.addLine(to: p) }
                    }
                    contour.closeSubpath()
                    c.fill(contour, with: .color(.rgb(hex).opacity(0.83)))
                }
            }
            for radius in [CGFloat(22), 44, 65] {
                let ring = Path(ellipseIn: .init(x: 66 - radius, y: 66 - radius, width: 2 * radius, height: 2 * radius))
                c.stroke(ring, with: .color(.white.opacity(0.28)), lineWidth: 0.9)
            }
            map.oval(66, 66, 6.5, 6.5, [0xFFFFFF, 0xE1EFFF])
            map.oval(66, 66, 4, 4, [0x308CEA, 0x1261DA])
        }
    }
}

private struct SummaryClipping: View {
    let isText: Bool
    var body: some View {
        Canvas { c, size in
            c.scaleBy(x: size.width / 35, y: size.height / 41)
            let d = SummaryPaint(c: c)
            if isText {
                d.sheet([(3, 3), (22, 3), (32, 13), (32, 38), (3, 38)], [0xD7FFF0, 0x69CFAE])
                d.sheet([(22, 3), (22, 13), (32, 13)], [0x6CCFB1, 0x479B92])
                d.line([(9, 19), (26, 19)], 0x176463, 1.8)
                d.line([(9, 24), (26, 24)], 0x176463, 1.8)
                d.line([(9, 29), (19, 29)], 0x176463, 1.8)
            } else {
                d.oval(17.5, 20.5, 16, 16, [0xBCEBFF, 0x71BFFF, 0x8477E4])
                let globe = Path(ellipseIn: .init(x: 10, y: 5, width: 15, height: 31))
                c.stroke(globe, with: .color(.rgb(0x254D88)), lineWidth: 1.5)
                d.line([(2.5, 20.5), (32.5, 20.5)], 0x254D88, 1.5)
                for i in [-1, 1] {
                    let edge = 20.5 + CGFloat(i) * 8.5
                    var latitude = Path()
                    latitude.move(to: .init(x: 5.5, y: edge))
                    latitude.addQuadCurve(to: .init(x: 29.5, y: edge),
                                          control: .init(x: 17.5, y: edge - CGFloat(i) * 3))
                    c.stroke(latitude, with: .color(.rgb(0x254D88)), lineWidth: 1.2)
                }
            }
        }
    }
}

private struct SummaryCup: View {
    var body: some View {
        Canvas { c, size in
            c.scaleBy(x: size.width / 128, y: size.height / 128)
            let d = SummaryPaint(c: c)
            d.oval(61, 104, 53, 15, [0x162839, 0x03151C])
            d.oval(61, 100, 53, 15, [0x5AAFB8, 0x146487, 0x07334D])
            d.oval(61, 97, 53, 15, [0x50999D, 0xE1FFFB, 0x4DDBD3])
            d.oval(61, 96, 48, 13, [0x08485D, 0x168CA5, 0x57D9D4])
            d.oval(60, 98, 37, 8, [0x07324A, 0x084666])
            var handle = Path()
            handle.move(to: .init(x: 91, y: 54))
            handle.addCurve(to: .init(x: 104, y: 79), control1: .init(x: 117, y: 36), control2: .init(x: 124, y: 67))
            handle.addQuadCurve(to: .init(x: 84, y: 84), control: .init(x: 94, y: 84))
            let enamel = d.pigment([0x94F6EF, 0x2AB1C0, 0x09516C], in: handle.boundingRect)
            c.stroke(handle, with: enamel, lineWidth: 10)
            c.stroke(handle, with: .color(.white.opacity(0.35)), lineWidth: 1.7)
            var bowl = Path()
            bowl.move(to: .init(x: 17, y: 52))
            bowl.addCurve(to: .init(x: 59, y: 101), control1: .init(x: 18, y: 81), control2: .init(x: 30, y: 101))
            bowl.addCurve(to: .init(x: 100, y: 52), control1: .init(x: 86, y: 101), control2: .init(x: 99, y: 83))
            bowl.closeSubpath()
            d.paint(bowl, [0x075267, 0x13A1B7, 0xAEF4E4, 0x52D7D5, 0x1298B1, 0x0C5570, 0x08334A], horizontal: true)
            d.oval(58.5, 52, 41.5, 14, [0x6ABCBA, 0xEDFDFB, 0xBBFFF4])
            d.oval(58.5, 52, 38, 11.8, [0x753917, 0xBE682C, 0xFBC583])
            d.oval(58.5, 52.3, 34, 9.8, [0xB16023, 0xDD8C46, 0xEFA76B])
            d.oval(58.5, 52.7, 30, 8.1, [0xD88638, 0xB96628])
            for i in 0..<3 {
                var foam = c
                foam.translateBy(x: 58.5, y: 52 + CGFloat(i))
                foam.scaleBy(x: 1 - CGFloat(i) * 0.26, y: 1 - CGFloat(i) * 0.27)
                var heart = Path()
                heart.move(to: .init(x: 0, y: -2))
                heart.addCurve(to: .init(x: 0, y: 9), control1: .init(x: -21, y: -15), control2: .init(x: -36, y: -2))
                heart.addCurve(to: .init(x: 0, y: -2), control1: .init(x: 36, y: -2), control2: .init(x: 21, y: -15))
                foam.fill(heart, with: .color(.rgb(i == 1 ? 0xE2A360 : 0xFFF3CC)))
            }
            for index in 0..<3 {
                let x = CGFloat(42 + index * 17)
                var steam = Path()
                steam.move(to: .init(x: x, y: 34))
                steam.addCurve(to: .init(x: x + 2, y: index == 1 ? 3 : 9),
                               control1: .init(x: x + 10, y: 24), control2: .init(x: x - 11, y: 22))
                let fog = Gradient(colors: [.white.opacity(0.10), Color.rgb(0xFFEBCB).opacity(0.90), .white.opacity(0.18)])
                c.stroke(steam, with: .linearGradient(fog, startPoint: .init(x: x, y: 3), endPoint: .init(x: x, y: 34)),
                         style: .init(lineWidth: index == 1 ? 3 : 2.5, lineCap: .round))
            }
        }
    }
}

private struct SummaryCoach: View {
    var body: some View {
        Canvas { c, size in
            c.scaleBy(x: size.width / 104, y: size.height / 80)
            let d = SummaryPaint(c: c)
            d.oval(52, 70, 48, 8, [0x09151D, 0x070B11])
            d.sheet([(11, 17), (74, 4), (100, 14), (99, 56), (45, 73), (12, 68)], [0x83D9E1, 0x246485, 0x14354B])
            d.sheet([(10, 17), (17, 11), (76, 3), (100, 14), (45, 25)], [0xD8FBFF, 0x61B1D4])
            d.line([(21, 15), (74, 8)], 0xF8FCFF, 2)
            d.sheet([(49, 25), (99, 16), (98, 40), (49, 52)], [0x2A4D65, 0x152E45])
            d.sheet([(51, 26), (73, 22), (50, 41)], [0x507C9A, 0x1D3B56])
            for index in 0...5 {
                let x = CGFloat(index) * 9
                d.line([(51 + x, 25 - x * 0.18), (51 + x, 51 - x * 0.24)], 0x8BBEDB, 1)
            }
            d.line([(49, 55), (98, 43)], 0xC9F5FF, 2)
            d.line([(49, 59), (98, 47)], 0x3DB1C4, 2)
            d.sheet([(10, 17), (46, 24), (45, 74), (8, 66)], [0xEDFEFF, 0x9BDAE9, 0x4BABC9])
            d.sheet([(11, 22), (44, 28), (44, 54), (10, 48)], [0x577D98, 0x263F57, 0x11273F])
            d.sheet([(12, 23), (36, 28), (11, 40)], [0x90B3C8, 0x3E607D])
            d.line([(10, 63), (43, 69)], 0x236B8A, 3)
            d.line([(12, 54), (19, 55)], 0xFFF5BB, 3)
            d.line([(35, 58), (42, 59)], 0xFFF5BB, 3)
            d.line([(22, 66), (31, 67)], 0xFFE395, 2)
            d.line([(10, 30), (4, 29), (4, 35)], 0xC5E8FF, 1.6)
            d.oval(4, 36, 2.5, 4, [0x395F81, 0x0D2232])
            d.line([(45, 34), (53, 33), (53, 38)], 0xC5E8FF, 1.6)
            d.oval(53, 40, 2.2, 4, [0x395F81, 0x0D2232])
            for (x, y, k) in [(CGFloat(57), CGFloat(68), CGFloat(1)), (90, 58, 0.84)] {
                d.oval(x, y, 7.2 * k, 9 * k, [0x0C1A25, 0x020508])
                d.oval(x, y, 5 * k, 6.8 * k, [0x3D526A, 0x1F3048])
                d.oval(x, y, 3.3 * k, 4.6 * k, [0xB6D1DD, 0x53697E])
                d.oval(x, y, 1.5 * k, 2.7 * k, [0x0F2D47, 0x25374A])
            }
        }
    }
}

private struct SummaryPortrait: View {
    let studying: Bool

    var body: some View {
        Canvas { c, size in
            c.scaleBy(x: size.width / 40, y: size.height / 40)
            let circle = Path(ellipseIn: .init(x: 0, y: 0, width: 40, height: 40))
            c.clip(to: circle)
            let d = SummaryPaint(c: c)
            d.paint(circle, studying ? [0x8975CE, 0x343D60] : [0xDF9B53, 0x7D4247])
            d.oval(20, 20, 11, 13, [0x392539, 0x1D2032])
            if studying { d.oval(25, 9, 6.8, 6.8, [0x573F55, 0x241A32]) }
            d.oval(20, 42, 16, 12, studying ? [0x9EFFE2, 0x288C93] : [0xFFDF8A, 0xCC7029])
            d.box(16.5, 24, 7, 9, 3, [0xA9664D, 0xFFC598])
            d.oval(20, 20, 8.4, 9.5, studying ? [0xFFC9A1, 0xF3A477] : [0xD7956B, 0xB76649])
            if studying {
                d.oval(15, 13, 6.4, 4, [0x412B40, 0x32263B])
                d.oval(24, 12, 5.8, 3.4, [0x412B40, 0x32263B])
            } else {
                for x in [CGFloat(12), 16, 20, 24, 28] {
                    d.oval(x, 11 + abs(x - 20) / 4, 4.2, 4.1, [0x533539, 0x291C28])
                }
            }
            d.oval(16.5, 20, 0.9, 1.2, [0x342232, 0x261B30])
            d.oval(23.5, 20, 0.9, 1.2, [0x342232, 0x261B30])
            d.line([(18, 24), (20, 25), (22, 24)], 0x874237, 1.1)
        }
    }
}

private struct SummaryMemo: View {
    var body: some View {
        Canvas { c, size in
            c.scaleBy(x: size.width / 79, y: size.height / 97)
            c.translateBy(x: 4, y: 3)
            c.rotate(by: .degrees(4))
            let d = SummaryPaint(c: c)
            d.box(3, 7, 69, 81, 5, [0xAF681D, 0x814925])
            d.box(3, 3, 69, 81, 4, [0xF1AB32, 0xD69C39])
            d.sheet([(3, 0), (72, 0), (72, 68), (57, 83), (3, 83)], [0xFFF3A7, 0xFFD971, 0xEAA838])
            d.box(3, 0, 69, 13, 2, [0xFFE070, 0xEEBD44])
            for y in stride(from: CGFloat(23), through: 67, by: 9) {
                d.line([(11, y), (63, y)], 0xDBAA4D, 0.8)
            }
            d.sheet([(57, 68), (72, 68), (57, 83)], [0xFFFAAD, 0xFFDA64])
            var ink = Path()
            ink.move(to: .init(x: 12, y: 39))
            ink.addCurve(to: .init(x: 42, y: 34), control1: .init(x: 27, y: 17), control2: .init(x: 15, y: 44))
            c.stroke(ink, with: .color(.rgb(0x996235)), style: .init(lineWidth: 1.6, lineCap: .round))
            d.line([(12, 47), (20, 48), (29, 44), (37, 47)], 0x966037, 1.4)
            c.translateBy(x: 59, y: 5)
            c.rotate(by: .degrees(19))
            let pencil = SummaryPaint(c: c)
            pencil.box(0, 0, 7.2, 63, 1.2, [0xFFAA79, 0xEB764A, 0xC8492C], horizontal: true)
            pencil.box(0, 0, 7.2, 7, 1.3, [0xFFABA4, 0xF5706E])
            pencil.box(0, 6, 7.2, 3, 0, [0xDAEDFE, 0xA2B1CB])
            pencil.sheet([(0, 63), (7.2, 63), (3.6, 73)], [0xFFE2B0, 0xD79D5A])
            pencil.sheet([(2.2, 69), (5, 69), (3.6, 73)], [0x48404A, 0x24232F])
        }
    }
}
