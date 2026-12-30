import SwiftUI

/// Clock and calendar examples are read-only. The four panel designs share
/// their original 09:20:47 fixture. The other clocks share a second instant,
/// matching the Istanbul time shown by the map. Both are civil times in a
/// fixed zone so the computer's clock and zone cannot move the examples.
struct CatalogTimeSummary: View {
    let entry: CatalogEntry

    static func supports(_ entry: CatalogEntry) -> Bool {
        switch entry {
        case .panel(.countdown), .panel(.clock), .panel(.day), .panel(.calendar),
             .tool(.countdown), .tool(.flip), .tool(.word), .tool(.clock), .tool(.year), .tool(.day),
             .tool(.breathe), .ink(.upcoming), .ink(.today), .ink(.rain):
            return true
        default: return false
        }
    }

    static let panelTime = Date(timeIntervalSince1970: 1_798_449_647) // 28 December 2026 09:20:47
    static let clockTime = Date(timeIntervalSince1970: 1_798_609_140) // 30 December 2026 05:39:00
    static let newYear = Date(timeIntervalSince1970: 1_798_761_600)   // 1 January 2027 00:00:00
    private typealias C = InkColor
    private let muted = C.hex(0xBBC2CF)
    private let mint = C.hex(0x7CF2C4)
    private let gold = C.hex(0xFFD779)
    private let coral = C.hex(0xFF8762)
    private let aqua = C.hex(0x83EBF8)
    private let dim = C.hex(0x303645)
    private var format: OrbitFormat { .current }
    private var calendar: Calendar {
        var result = Calendar(identifier: .gregorian)
        result.timeZone = .gmt
        result.firstWeekday = format.firstWeekday
        return result
    }

    var body: some View {
        GeometryReader { proxy in
            content.frame(width: proxy.size.width - 40, height: proxy.size.height - 30)
                .padding(.horizontal, 20).padding(.vertical, 15)
        }
        .lineLimit(1)
        .foregroundStyle(Color.white)
        .background(C.hex(0x0A0C10))
        .environment(\.colorScheme, .dark)
    }

    @ViewBuilder private var content: some View {
        switch entry {
        case .panel(.countdown): countdown(panel: true)
        case .panel(.clock): clock(panel: true)
        case .panel(.day): day(panel: true)
        case .panel(.calendar): month
        case .tool(.countdown): countdown(panel: false)
        case .tool(.flip): flip
        case .tool(.word): words
        case .tool(.clock): clock(panel: false)
        case .tool(.year): periods
        case .tool(.day): day(panel: false)
        case .tool(.breathe): breath
        case .ink(.upcoming): upcoming
        case .ink(.today): study
        case .ink(.rain): rain
        default: EmptyView()
        }
    }

    // MARK: - Deadlines

    private func countdown(panel: Bool) -> some View {
        let remaining = Int(Self.newYear.timeIntervalSince(panel ? Self.panelTime : Self.clockTime))
        let parts = [remaining / 86400, remaining / 3600 % 24, remaining / 60 % 60, remaining % 60]
        let labels = format.english
            ? [parts[0] == 1 ? "day" : "days", "hours", "minutes", "seconds"]
            : ["gün", "saat", "dakika", "saniye"]
        let date = format.date(Self.newYear, zone: .gmt, template: "d MMM y")
        let colors = [mint, C.violet, aqua, gold]
        return Group {
            if panel {
                HStack(spacing: 12) {
                    ZStack {
                        Circle().stroke(dim, lineWidth: 5)
                        Circle().trim(from: 0, to: CGFloat(remaining) / (4 * 86400))
                            .stroke(AngularGradient(colors: [aqua, C.violet, mint], center: .center),
                                    style: StrokeStyle(lineWidth: 5, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        VStack(spacing: -4) {
                            Text(String(parts[0])).font(.system(size: 45, weight: .bold, design: .rounded))
                            Text(labels[0]).font(.system(size: 15, weight: .medium)).foregroundStyle(muted)
                        }
                    }.frame(width: 90, height: 90)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(orbitText("Yılbaşı", "New Year")).font(.system(size: 23, weight: .semibold))
                        HStack(spacing: 0) {
                            ForEach(1..<4, id: \.self) { index in
                                if index > 1 { Spacer(minLength: 6) }
                                VStack(spacing: 2) {
                                    Text(String(format: "%02d", parts[index]))
                                        .font(.system(size: 24, weight: .semibold, design: .rounded))
                                        .foregroundStyle(colors[index])
                                    Text(labels[index]).font(.system(size: 12, weight: .medium)).foregroundStyle(muted)
                                }.fixedSize()
                            }
                        }
                        Text(date).font(.system(size: 15, weight: .medium)).foregroundStyle(muted).padding(.top, 3)
                    }
                }
            } else {
                VStack(spacing: 13) {
                    HStack {
                        Text(orbitText("Yeni yıl", "New Year")).font(.system(size: 20, weight: .semibold)).foregroundStyle(gold)
                        Spacer()
                        Text(date).font(.system(size: 15, weight: .medium)).foregroundStyle(muted)
                    }
                    HStack(spacing: 2) {
                        ForEach(parts.indices, id: \.self) { index in
                            VStack(spacing: 2) {
                                Text(String(format: "%02d", parts[index]))
                                    .font(.system(size: 34, weight: .semibold, design: .rounded))
                                    .foregroundStyle(index == 0 ? gold : .white)
                                Text(labels[index]).font(.system(size: 13, weight: .medium)).foregroundStyle(muted)
                            }.frame(maxWidth: .infinity)
                        }
                    }
                }
            }
        }.monospacedDigit()
    }

    // MARK: - Clock faces

    private func clock(panel: Bool) -> some View {
        let instant = panel ? Self.panelTime : Self.clockTime
        let parts = calendar.dateComponents([.hour, .minute, .second], from: instant)
        return HStack(spacing: 14) {
            dial(parts, panel: panel).frame(width: 118, height: 118)
            VStack(alignment: .leading, spacing: 5) {
                Text(panel ? format.date(instant, zone: .gmt, template: "EEEE") : ClockISOWeek(instant, zone: .gmt).title)
                    .font(.system(size: 15, weight: .semibold)).foregroundStyle(panel ? aqua : gold)
                Text(format.time(instant, zone: .gmt))
                    .font(.system(size: format.twelveHour ? 25 : 37, weight: .semibold, design: .rounded))
                    .tracking(-0.5).monospacedDigit()
                Text(format.date(instant, zone: .gmt, template: panel ? "d MMMM" : "EEE d MMM"))
                    .font(.system(size: 15, weight: .medium)).foregroundStyle(muted)
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func dial(_ parts: DateComponents, panel: Bool) -> some View {
        Canvas { ctx, size in
            let c = size.width / 2
            let center = CGPoint(x: c, y: c)
            let seconds = Double(parts.second ?? 0)
            let minutes = Double(parts.minute ?? 0) + seconds / 60
            let hours = Double(parts.hour ?? 0) * 5 + minutes / 12
            func point(_ step: Double, _ r: CGFloat) -> CGPoint {
                let a = 2 * Double.pi * step / 60
                return CGPoint(x: c + sin(a) * r, y: c - cos(a) * r)
            }
            func line(_ step: Double, _ lo: CGFloat, _ hi: CGFloat, _ color: Color, _ width: CGFloat) {
                var p = Path()
                p.move(to: point(step, lo))
                p.addLine(to: point(step, hi))
                ctx.stroke(p, with: .color(color), style: .init(lineWidth: width, lineCap: .round))
            }
            let face = Path(ellipseIn: CGRect(origin: .zero, size: size).insetBy(dx: 1.5, dy: 1.5))
            let shades = panel ? [C.hex(0x2B3D5C), C.hex(0x141C34), C.hex(0x0E1120)] : [C.black, C.hex(0x1B1E27)]
            ctx.fill(face, with: .radialGradient(Gradient(colors: shades), center: CGPoint(x: c-16, y: c-14),
                                                  startRadius: 1, endRadius: 73))
            ctx.stroke(face, with: .color(.white.opacity(0.17)), lineWidth: 1.2)
            if panel {
                var ring = Path()
                ring.addArc(center: center, radius: c - 1.5, startAngle: .degrees(-90),
                            endAngle: .degrees(seconds * 6 - 90), clockwise: false)
                ctx.stroke(ring, with: .linearGradient(Gradient(colors: [C.violet, aqua]), startPoint: .zero,
                                                       endPoint: .init(x: c*2, y: c*2)),
                           style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
            }
            for i in 0..<60 {
                let big = i.isMultiple(of: 5)
                let color: Color = panel && i != 0 ? .white : gold
                line(Double(i), c - (big ? 14 : 9), c - 6, big ? color : .white.opacity(0.47), big ? 2.2 : 1)
            }
            if !panel {
                for h in [3, 6, 9, 12] {
                    let label = Text(String(h)).font(.system(size: 12, weight: .medium)).foregroundColor(muted)
                    ctx.draw(label, at: point(Double(h) * 5, c-23))
                }
            }
            line(hours, -4, 26, .white, 5)
            line(minutes, -3, 41, panel ? aqua : .white, 3)
            line(seconds, -9, 47, panel ? gold : coral, 1.6)
            let drawing = InkDrawing(ctx: ctx, time: 0)
            drawing.dot(c, c, 4.6, panel ? gold : coral)
            drawing.dot(c, c, 1.8, .black)
        }
    }

    private var flip: some View {
        let stamp = format.time(Self.clockTime, zone: .gmt, seconds: true)
        let components = stamp.split(separator: " ")
        let numbers = components.first(where: { $0.contains(":") }) ?? ""
        let suffix = components.first(where: { !$0.contains(":") })
        let pieces = numbers.split(separator: ":").map { $0.count == 1 ? "0" + $0 : String($0) }
        return VStack(spacing: 12) {
            HStack {
                Text(format.date(Self.clockTime, zone: .gmt))
                    .font(.system(size: 16, weight: .medium)).foregroundStyle(muted)
                Spacer()
                if let suffix { Text(String(suffix)).font(.system(size: 15, weight: .semibold)).foregroundStyle(coral) }
            }
            HStack(spacing: 6) {
                ForEach(pieces.indices, id: \.self) { index in
                    ZStack {
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .fill(.linearGradient(colors: [C.hex(0x393E4D), C.hex(0x181C25)], startPoint: .top, endPoint: .bottom))
                        Text(pieces[index]).font(.system(size: 49, weight: .semibold))
                            .tracking(-1).monospacedDigit().foregroundStyle(index == 2 ? coral : .white)
                        Rectangle().fill(C.black.opacity(0.82)).frame(height: 1.5)
                        HStack {
                            Capsule().fill(C.black).frame(width: 4, height: 10)
                            Spacer()
                            Capsule().fill(C.black).frame(width: 4, height: 10)
                        }.padding(.horizontal, 3)
                    }
                }
            }.frame(height: 88)
        }
    }

    private var words: some View {
        let reading = WordReading(at: Self.clockTime, english: format.english, calendar: calendar)
        let rows = format.english ? [0, 1, 2, 3, 5] : [2, 6, 7, 9]
        return HStack(spacing: 12) {
            VStack(spacing: 9) {
                Text(format.time(Self.clockTime, zone: .gmt))
                    .font(.system(size: format.twelveHour ? 24 : 34, weight: .semibold)).monospacedDigit()
                HStack(spacing: 7) {
                    ForEach(0..<4) { i in
                        Circle().fill(i < reading.remainder ? mint : dim).frame(width: 8, height: 8)
                    }
                }
            }.frame(width: 105)
            VStack(alignment: .leading, spacing: 3) {
                ForEach(rows, id: \.self) { index in
                    let lit = reading.lit[index]
                    HStack(spacing: 5) {
                        ForEach(reading.rows[index].filter { lit.contains($0) || $0.count <= 4 }, id: \.self) { value in
                            Text(value).font(.system(size: lit.contains(value) ? 18 : 12, weight: .semibold, design: .monospaced))
                                .foregroundStyle(lit.contains(value) ? mint : C.hex(0x515966))
                        }
                    }
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: - Calendar and progress

    private var weekdays: [String] {
        let keys = format.english ? ["Sun","Mon","Tue","Wed","Thu","Fri","Sat"] : ["Paz","Pzt","Sal","Çar","Per","Cum","Cmt"]
        return (0..<7).map { keys[($0 + calendar.firstWeekday - 1) % 7] }
    }

    private var month: some View {
        let instant = Self.panelTime
        let first = calendar.dateInterval(of: .month, for: instant)?.start ?? instant
        let count = calendar.range(of: .day, in: .month, for: instant)?.count ?? 0
        let offset = (calendar.component(.weekday, from: first) - calendar.firstWeekday + 7) % 7
        let today = calendar.component(.day, from: instant)
        let ticks = weekdays
        return VStack(spacing: 4) {
            HStack {
                Text(format.date(instant, zone: .gmt, template: "MMMM y"))
                    .font(.system(size: 18, weight: .semibold))
                Spacer()
                Text(format.date(instant, zone: .gmt, template: "EEE d"))
                    .font(.system(size: 14, weight: .semibold)).foregroundStyle(mint)
            }
            Grid(horizontalSpacing: 0, verticalSpacing: 0) {
                GridRow {
                    ForEach(ticks, id: \.self) { name in
                        Text(name).font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(muted).frame(maxWidth: .infinity).frame(height: 18)
                    }
                }
                ForEach(0..<((count + offset + 6) / 7), id: \.self) { row in
                    GridRow {
                        ForEach(0..<7) { col in
                            let day = row * 7 + col - offset + 1
                            let selected = day == today
                            Text(day > 0 && day <= count ? String(day) : "")
                                .font(.system(size: 13, weight: selected ? .bold : .medium)).monospacedDigit()
                                .foregroundStyle(selected ? C.black : .white)
                                .frame(width: 26, height: 18)
                                .background { if selected { Capsule().fill(mint) } }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder private func day(panel: Bool) -> some View {
        let stamp = panel ? Self.panelTime : Self.clockTime
        let reading = ClockDayReading(date: stamp, calendar: calendar)
        if panel {
            VStack(spacing: 0) {
                HStack {
                    Text(format.date(stamp, zone: .gmt, template: "EEEE"))
                    Spacer()
                    Text(format.date(stamp, zone: .gmt, template: "d MMMM")).foregroundStyle(muted)
                }.font(.system(size: 15, weight: .semibold))
                SummaryHorizon(position: reading.fraction)
                    .mask(LinearGradient(stops: [
                        .init(color: .clear, location: 0), .init(color: .black, location: 0.21),
                        .init(color: .black, location: 0.80), .init(color: .clear, location: 1)
                    ], startPoint: .top, endPoint: .bottom))
                    .padding(.horizontal, -20)
                HStack(alignment: .firstTextBaseline) {
                    Text(reading.percent).font(.system(size: 34, weight: .bold, design: .rounded))
                    Spacer()
                    Text(reading.timeLeft).font(.system(size: 16, weight: .medium))
                }
            }
        } else {
            VStack(spacing: 10) {
                HStack {
                    Text(reading.dateLabel)
                    Spacer(minLength: 3)
                    Text(reading.time)
                }.font(.system(size: 15, weight: .medium)).foregroundStyle(muted)
                HStack(alignment: .bottom, spacing: 6) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(reading.percent).font(.system(size: 43, weight: .semibold, design: .rounded))
                        Text(reading.timeLeft).font(.system(size: 15, weight: .semibold)).foregroundStyle(mint)
                    }
                    Spacer(minLength: 0)
                    Canvas { ctx, size in
                        let radius = size.width / 2 - 6
                        let center = CGPoint(x: size.width / 2, y: size.height - 6)
                        func arc(_ fraction: Double) -> Path {
                            var p = Path()
                            p.addArc(center: center, radius: radius, startAngle: .degrees(180),
                                     endAngle: .degrees(180 + 180 * fraction), clockwise: false)
                            return p
                        }
                        let stroke = StrokeStyle(lineWidth: 6, lineCap: .round)
                        ctx.stroke(arc(1), with: .color(dim), style: stroke)
                        let fill = Gradient(colors: [aqua, C.violet])
                        ctx.stroke(arc(reading.fraction), with: .linearGradient(fill, startPoint: .zero,
                            endPoint: CGPoint(x: size.width, y: 0)), style: stroke)
                        let end = Double.pi * reading.fraction
                        let x = center.x - cos(end) * radius, y = center.y - sin(end) * radius
                        InkDrawing(ctx: ctx, time: 0).dot(x, y, 5.2, .white)
                    }.frame(width: 121, height: 72)
                }.padding(.bottom, 5)
            }
        }
    }

    private func ticks(progress: Double, count: Int, color: Color, height: CGFloat) -> some View {
        Canvas { ctx, size in
            let step = size.width / CGFloat(count)
            let w = step * 0.66
            for i in 0..<count {
                let x = (CGFloat(i) + 0.17) * step
                let rect = CGRect(x: x, y: 0, width: w, height: size.height)
                let bar = Path(roundedRect: rect, cornerRadius: w / 2)
                ctx.fill(bar, with: .color(dim))
                let part = min(1, max(0, progress * Double(count) - Double(i)))
                if part > 0 {
                    var filled = ctx
                    filled.clip(to: Path(CGRect(x: x, y: 0, width: w * part, height: size.height)))
                    filled.fill(bar, with: .color(color))
                }
            }
        }.frame(height: height)
    }

    private var periods: some View {
        let components: [Calendar.Component] = [.year, .month, .weekOfYear, .day]
        let week = orbitText("Hafta", "Week") + " · " + weekdays[0]
        let names = [orbitText("Yıl", "Year"), orbitText("Ay", "Month"), week, orbitText("Gün", "Day")]
        let colors = [C.violet, aqua, mint, gold]
        return VStack(spacing: 8) {
            HStack {
                Text(format.date(Self.clockTime, zone: .gmt, template: "EEE d MMM y"))
                Spacer()
                Text(format.time(Self.clockTime, zone: .gmt))
            }.font(.system(size: 15, weight: .semibold))
            ForEach(components.indices, id: \.self) { index in
                let fraction = ClockMath.progress(components[index], Self.clockTime, calendar: calendar)
                HStack(spacing: 7) {
                    Text(names[index]).font(.system(size: 13, weight: .medium))
                        .foregroundStyle(muted).frame(width: 78, alignment: .leading)
                    ticks(progress: fraction, count: 25, color: colors[index], height: 14)
                    Text(format.percent(fraction * 100, digits: 1))
                        .font(.system(size: 15, weight: .semibold)).monospacedDigit()
                        .foregroundStyle(colors[index]).frame(width: 55, alignment: .trailing)
                }
            }
        }
    }

    private var breath: some View {
        HStack(spacing: 18) {
            ZStack {
                Circle().fill(RadialGradient(colors: [C.violet.opacity(0.19), .clear], center: .center,
                                              startRadius: 0, endRadius: 60))
                Circle().stroke(LinearGradient(colors: [C.violet, C.blue, mint],
                                               startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 5)
                VStack(spacing: -3) {
                    Text("4").font(.system(size: 45, weight: .medium, design: .rounded))
                    Text(orbitText("saniye", "seconds")).font(.system(size: 14, weight: .medium)).foregroundStyle(muted)
                }
            }.frame(width: 105, height: 105)
            VStack(alignment: .leading, spacing: 6) {
                Text(orbitText("Kutu nefesi", "Box breathing"))
                    .font(.system(size: 15, weight: .medium)).foregroundStyle(muted)
                Text(orbitText("Nefes al", "Breathe in")).font(.system(size: 23, weight: .semibold))
                HStack(spacing: 5) {
                    ForEach(0..<4) { index in
                        Capsule().fill(index == 0 ? mint : dim).frame(height: 4)
                    }
                }.padding(.top, 8)
            }
        }
    }

    // MARK: - Ink

    private var upcoming: some View {
        let title = orbitText("Fizik dersi", "Physics")
        let due = Date(timeIntervalSince1970: 52_200)
        let advance = Int(due.timeIntervalSince(InkDay.sample.now) / 60)
        let gold = C.hex(0xFFB861)
        return ZStack {
            Canvas { ctx, size in
                let scale = size.width / 272
                ctx.translateBy(x: -24 * scale, y: -15)
                ctx.scaleBy(x: scale, y: 1)
                let d = InkDrawing(ctx: ctx, time: 0)
                func y(_ x: Double) -> Double { 70 + 43 * pow((x - 160) / 136, 2) }
                let marker = 24 + 272 * Double(advance) / 60
                for i in 0...4 {
                    var p = Path()
                    for x in stride(from: 24.0, through: 296, by: 2) {
                        let point = CGPoint(x: x, y: y(x) + Double(i) * 4.2)
                        if x == 24 { p.move(to: point) } else { p.addLine(to: point) }
                    }
                    ctx.stroke(p, with: .color(gold.opacity(i == 0 ? 0.66 : 0.2)), lineWidth: i == 0 ? 2 : 1.4)
                }
                for i in 0...60 {
                    let x = 24 + Double(i) * 272 / 60, h = i % 5 == 0 ? 10.0 : 4
                    d.line(x, y(x)-3, x+(x-160)*h/220, y(x)-h-3, gold.opacity(x <= marker ? 1 : 0.35), i % 5 == 0 ? 1.4 : 0.9)
                }
                d.dot(24, 113, 4, gold)
                d.dot(296, 113, 3, gold.opacity(0.5))
                let point = CGPoint(x: marker, y: y(marker))
                ctx.fill(Path(CGRect(x: 0, y: 0, width: 320, height: 138)),
                         with: .radialGradient(Gradient(colors: [C.orange.opacity(0.68), .clear]),
                                               center: point, startRadius: 1, endRadius: 52))
                d.line(marker, point.y, marker, 124, gold.opacity(0.4), 1)
                d.dot(marker, point.y, 16, gold.opacity(0.25))
                d.fill(.init(x: marker-11, y: point.y-11, width: 22, height: 22), 11,
                       d.gradient(point.y-11, point.y+11, [C.hex(0xFFEDAA), C.orange]))
            }
            VStack(spacing: 0) {
                HStack {
                    Text(title)
                    Spacer()
                    Text(format.time(due, zone: .gmt)).foregroundStyle(gold)
                }.font(.system(size: 20, weight: .semibold))
                Spacer()
                HStack {
                    Text(format.minutes(advance) + orbitText(" kaldı", " left")).foregroundStyle(gold)
                    Spacer()
                    Text("1 / 3").foregroundStyle(muted)
                }.font(.system(size: 16, weight: .semibold))
            }
        }
    }

    private var study: some View {
        let day = InkDay.sample
        let (start, end) = day.bounds
        func total(_ label: String, _ value: Int, _ color: Color, align: HorizontalAlignment) -> some View {
            VStack(alignment: align, spacing: 2) {
                Text(label).font(.system(size: 14, weight: .medium)).foregroundStyle(color)
                Text(format.duration(minutes: value / 60))
                    .font(.system(size: 20, weight: .semibold)).monospacedDigit()
            }
        }
        return VStack(spacing: 6) {
            HStack {
                total(orbitText("Net ders", "Study time"), day.seconds, C.blue, align: .leading)
                Spacer(minLength: 4)
                total(orbitText("Tüm sayaçlar", "All timers"), day.counters, muted, align: .trailing)
            }
            Canvas { ctx, size in
                let d = InkDrawing(ctx: ctx, time: 0)
                let base = size.height - 5
                func x(_ date: Date) -> CGFloat { size.width * date.timeIntervalSince(start) / end.timeIntervalSince(start) }
                for i in 0...64 { d.dot(CGFloat(i) * size.width / 64, base, 1, muted.opacity(0.5)) }
                for (idx, span) in day.spans.enumerated() {
                    let color = [C.blue, C.violet, C.mint][idx % 3]
                    let width = x(span.end) - x(span.start)
                    let height = min(base - 5, 9 + span.seconds / 60)
                    let rect = CGRect(x: x(span.start), y: base - height, width: width, height: height)
                    d.fill(rect, min(7, width / 3), d.gradient(rect.minY, base, [color, color.opacity(0.4)]))
                    for u in stride(from: rect.minX + 4, to: rect.maxX - 2, by: 5) {
                        d.line(u, rect.minY + 2, u, base - 1, .white.opacity(0.38), 0.8)
                    }
                }
                let cursor = x(day.now)
                d.line(cursor, 5, cursor, base + 3, .white.opacity(0.7), 1)
                d.dot(cursor, 5, 3, .white)
            }.frame(height: 58)
            HStack {
                Text(format.time(start, zone: day.calendar.timeZone))
                Spacer()
                Text(format.time(end, zone: day.calendar.timeZone))
            }.font(.system(size: 14, weight: .medium)).monospacedDigit().foregroundStyle(muted)
        }
    }

    private var rain: some View {
        let amounts: [Double] = [0.3, 0.9, 1.3, 2.1, 3.2, 2.4, 1.6, 0.9, 0.2, 0.2, 0]
        let selected = 4
        let hours = amounts.indices.map { Date(timeIntervalSince1970: Double(10 + $0) * 3600) }
        let first = amounts.firstIndex { $0 > 0 } ?? 0
        return VStack(spacing: 3) {
            HStack {
                Image(systemName: "cloud.rain.fill").font(.system(size: 21)).foregroundStyle(C.blue)
                Text(RainWindow.amount(amounts[selected])).font(.system(size: 25, weight: .semibold))
                Spacer()
                Text(format.time(hours[selected], zone: .gmt))
                    .font(.system(size: 19, weight: .semibold)).foregroundStyle(C.blue)
            }
            Text(orbitText("İlk yağış tahmini", "First expected rain") + " · " + format.time(hours[first], zone: .gmt)
                 + " · " + RainWindow.amount(amounts[first]))
                .font(.system(size: 12.5, weight: .medium)).foregroundStyle(muted)
                .frame(maxWidth: .infinity, alignment: .leading)
            Canvas { ctx, size in
                let d = InkDrawing(ctx: ctx, time: 0)
                let step = size.width / Double(amounts.count)
                let pitch = (size.height - 2) / 9
                for (index, amount) in amounts.enumerated() {
                    let x = step * (Double(index) + 0.5)
                    let n = Int(ceil(9 * amount / amounts[selected]))
                    if n == 0 { d.line(x-5, size.height-3, x+5, size.height-3, muted, 1.6) }
                    for j in 0..<n {
                        let bar = CGRect(x: x-step*0.34, y: size.height-Double(j+1)*pitch,
                                         width: step*0.68, height: pitch*0.67)
                        let tone = index == selected ? C.hex(0xA1DBFF) : C.hex(0x3399F9)
                        d.fill(bar, bar.height/2, .color(tone))
                    }
                    if n > 0 && n < 7 {
                        let top = min(6 + Double(index*13 % 15), size.height - Double(n)*pitch - 7)
                        d.line(x+1, top, x, top+3, C.sky.opacity(0.9), 1.9)
                    }
                }
            }.frame(height: 60)
            GeometryReader { geo in
                let step = geo.size.width / CGFloat(amounts.count)
                ForEach([0, selected, amounts.count-1], id: \.self) { idx in
                    Text(format.time(hours[idx], zone: .gmt))
                        .font(.system(size: 12, weight: .medium)).monospacedDigit()
                        .foregroundStyle(idx == selected ? C.blue : muted)
                        .frame(width: 74, alignment: idx == 0 ? .leading : idx == selected ? .center : .trailing)
                        .position(x: idx == 0 ? 37 : idx == selected ? step * 4.5 : geo.size.width - 37, y: 8)
                }
            }.frame(height: 16)
        }
    }
}

// Local, still landscape from the panel design in CatalogPersonalArt.
private struct SummaryHorizon: View {
    let position: Double
    private let cdPulse: CGFloat = 0
    private let horizon: CGFloat = 89

    var body: some View {
        Canvas { graphics, size in
            let viewport = size
            graphics.scaleBy(x: size.width / 252, y: size.height / 130)
            let size = CGSize(width:252,height:130)
            let bounds = CGRect(origin: .zero, size: size)
            let night = position < 0.2 || position > 0.82
            let light = night ? Color.rgb(0xade1ff) : Color.rgb(0xffd487)
            let sky = night ? [0x141736,0x304181,0x546289] : [0x162348,0x715ea2,0xeb837f,0xffba78]
            let bottom = CGPoint(x: 0, y: horizon)
            graphics.fill(Path(bounds), with: .linearGradient(Gradient(colors: sky.map(Color.rgb)),
                                                               startPoint: .zero, endPoint: bottom))

            func point(_ fraction: Double) -> CGPoint {
                CGPoint(x: 18 + 216*fraction, y: 78 - 49*sin(.pi*fraction))
            }
            let center = point(position)
            let halo = Gradient(colors: [light.opacity(0.92),light.opacity(0.24),light.opacity(0)])
            graphics.fill(Path(bounds), with: .radialGradient(halo, center: center, startRadius: 1, endRadius: 67))
            for i in 0..<29 {
                let x = Double((i*83+17)%248), y = Double((i*37+9)%58)
                let r = i.isMultiple(of: 5) ? 1.65 : 0.85
                let star = Path(ellipseIn: CGRect(x: x, y: y, width: r, height: r))
                graphics.fill(star, with: .color(.white.opacity(night ? 0.82 : 0.47)))
            }
            func trail(_ start: Double, _ end: Double) -> Path {
                var path = Path()
                path.move(to: point(start))
                for i in 1...72 { path.addLine(to: point(start + (end-start)*Double(i)/72)) }
                return path
            }
            graphics.stroke(trail(0,position), with: .color(light),
                            style: StrokeStyle(lineWidth: 2, lineCap: .round))
            graphics.stroke(trail(position,1), with: .color(.white.opacity(0.77)),
                            style: StrokeStyle(lineWidth: 1.4, lineCap: .round, dash: [1.35,4.5]))
            let water = Path(CGRect(x: 0, y: horizon, width: size.width, height: size.height-horizon))
            let waterColors = Gradient(colors: [.rgb(0x7667b1),.rgb(0x253372),.rgb(0x11244b)])
            graphics.fill(water, with: .linearGradient(waterColors, startPoint: bottom,
                                                        endPoint: CGPoint(x: 0, y: size.height)))
            for i in 0..<14 {
                let index = Double(i)
                let dx = 4*sin(position * 12 + index*3.7) + 4*cos(index*4.7)
                let width = (31 - 1.35*index) * (0.75 + 0.22*cos(index*4.5 + position*9))
                let ripple = CGRect(x: center.x+dx-width/2, y: horizon+1+index*2.35, width: width, height: 1.15)
                graphics.fill(Path(roundedRect: ripple, cornerRadius: 0.57), with: .color(light.opacity(0.85-index*0.06)))
            }
            func ridge(_ points: [CGPoint], top: Int, base: Int) {
                var path = Path()
                path.addLines(points)
                path.closeSubpath()
                let gradient = Gradient(colors: [.rgb(top), .rgb(base)])
                graphics.fill(path, with: .linearGradient(gradient,
                    startPoint: CGPoint(x: 0,y: path.boundingRect.minY), endPoint: CGPoint(x: 0,y: path.boundingRect.maxY)))
            }
            ridge([.init(x:0,y:54),.init(x:18,y:61),.init(x:35,y:58),.init(x:65,y:71),.init(x:80,y:69),
                   .init(x:118,y:82),.init(x:130,y:80),.init(x:146,y:74),.init(x:163,y:76),.init(x:177,y:70),
                   .init(x:191,y:72),.init(x:226,y:56),.init(x:240,y:59),.init(x:252,y:51),
                   .init(x:252,y:89),.init(x:0,y:89)], top: 0x7e6bae, base: 0x534d91)
            ridge([.init(x:0,y:66),.init(x:25,y:71),.init(x:47,y:81),.init(x:66,y:80),.init(x:101,y:90),
                   .init(x:0,y:94)], top: 0x354e88, base: 0x1e3166)
            ridge([.init(x:252,y:60),.init(x:224,y:74),.init(x:197,y:74),.init(x:180,y:82),.init(x:156,y:85),
                   .init(x:141,y:90),.init(x:252,y:94)], top: 0x454184, base: 0x1b2b61)
            ridge([.init(x:0,y:79),.init(x:19,y:84),.init(x:45,y:94),.init(x:76,y:97),.init(x:39,y:103),
                   .init(x:0,y:119)], top: 0x1f2855, base: 0x0f193e)
            ridge([.init(x:252,y:81),.init(x:239,y:86),.init(x:222,y:93),.init(x:181,y:99),
                   .init(x:228,y:113),.init(x:252,y:118)], top: 0x14294a, base: 0x0d142c)
            for i in 0..<26 {
                let t = CGFloat(i % 13)
                let x = i < 13 ? t*4 : 252-t*4
                let h = 6 + (13-t)*0.75 + abs(7*sin(CGFloat(i)*3.86))
                let y = 81+t*1.24
                var pine = Path()
                for j in 0..<3 {
                    let spread = 1.7+CGFloat(j)
                    let tip = y-h+CGFloat(j)*h/4
                    pine.move(to: CGPoint(x:x,y:tip))
                    pine.addLine(to: CGPoint(x:x-spread,y:tip+h*0.62))
                    pine.addLine(to: CGPoint(x:x+spread,y:tip+h*0.62))
                    pine.closeSubpath()
                }
                graphics.fill(pine, with: .color(.rgb(0x182449)))
            }
            // Return to local points so the marker remains circular at both widths.
            graphics.scaleBy(x:252.0/viewport.width,y:130.0/viewport.height)
            let disc = CGRect(x:center.x*viewport.width/252-9.5,y:center.y*viewport.height/130-9.5,width:19,height:19)
            graphics.fill(Path(ellipseIn: disc), with: .linearGradient(
                Gradient(colors: [.white,light]), startPoint: CGPoint(x:disc.midX,y:disc.minY),
                endPoint: CGPoint(x:disc.midX,y:disc.maxY)))
            graphics.stroke(Path(ellipseIn: disc.insetBy(dx: -3.5, dy: -3.5)),
                            with: .color(light.opacity(0.66 + Double(cdPulse)*0.34)), lineWidth: 0.8 + cdPulse*1.35)
        }
    }
}
