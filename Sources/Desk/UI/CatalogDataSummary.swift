import SwiftUI

/// Sample results only. The catalog supplies its own clip, label and actions.
/// No repository, shell, local file, location or website is accessed.
struct CatalogDataSummary: View {
    let entry: CatalogEntry
    @Environment(\.catalogPulse) private var catalogPulse
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var pulse: CGFloat { reduceMotion ? 0 : min(1, max(0, catalogPulse)) }
    private var format: OrbitFormat { .current }
    private let soft = Color.rgb(0xbbc2cf)
    private let mint = Color.rgb(0x7cf2c4)
    private let rose = Color.rgb(0xff839d)
    private let gold = Color.rgb(0xffd779)
    private let sky = Color.rgb(0x88d9ff)

    static func supports(_ entry: CatalogEntry) -> Bool {
        switch entry {
        case .panel(.air), .panel(.currency), .panel(.stock), .tool(.web), .tool(.github),
             .tool(.git), .tool(.uptime), .tool(.terminal), .tool(.revenue): return true
        default: return false
        }
    }

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 20).padding(.vertical, 15)
            .background(Color.rgb(0x0a0c10))
            .foregroundStyle(Color.white)
            .lineLimit(1)
    }

    @ViewBuilder private var content: some View {
        switch entry {
        case .panel(.air): quality
        case .panel(.currency): rates
        case .panel(.stock): stock
        case .tool(.web): site
        case .tool(.github): repository
        case .tool(.git): changes
        case .tool(.uptime): availability
        case .tool(.terminal): calendar
        case .tool(.revenue): revenue
        default: EmptyView()
        }
    }

    private func text(_ label: String, _ size: CGFloat = 14, _ tint: Color? = nil) -> some View {
        Text(verbatim: label).font(.system(size: size, weight: .semibold))
            .monospacedDigit().foregroundStyle(tint ?? soft)
    }

    private func value(_ label: String, _ size: CGFloat, _ tint: Color = .white) -> some View {
        Text(verbatim: label).font(.system(size: size, weight: .bold, design: .rounded))
            .monospacedDigit().foregroundStyle(tint)
    }

    private func mark(_ symbol: String, _ tint: Color, _ size: CGFloat = 16) -> some View {
        Image(systemName: symbol).font(.system(size: size, weight: .semibold)).foregroundStyle(tint)
            .shadow(color: tint.opacity(0.1 + pulse * 0.3), radius: 4 + 3 * pulse)
    }

    private var month: String { format.date(FinanceExamples.midnight, zone: .gmt, template: "MMMM y") }
    private var time: String { format.time(Date(timeIntervalSince1970: 50700), zone: .gmt) }
    private var rule: some View { Rectangle().fill(soft.opacity(0.19)).frame(height: 1) }

    private var quality: some View {
        let model = ForecastExamples.air
        return VStack(spacing: 0) {
            HStack {
                text(ForecastExamples.weather.place, 15, .white)
                Spacer()
                if let hour = model.hours.first { text(ForecastLabels.clock(hour.hour)) }
            }
            Spacer(minLength: 0)
            HStack(alignment: .center, spacing: 9) {
                value(String(model.index), 38, mint)
                VStack(alignment: .leading, spacing: 2) {
                    text(orbitText("Avrupa AQI", "EU AQI"), 13, .white)
                    text(ForecastLabels.quality(model.description), 13, mint)
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 2) {
                    text("PM₂.₅", 13)
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        value(model.descriptors.first ?? "–", 19)
                        text("µg/m³", 13)
                    }
                }
            }
            Spacer(minLength: 0)
            HStack(alignment: .bottom, spacing: 4) {
                ForEach(model.hours.indices, id: \.self) { i in
                    let item = model.hours[i]
                    Capsule().fill(i == 0 ? Color.white : sky.opacity(0.62 + 0.28 * pulse))
                        .frame(maxWidth: .infinity).frame(height: min(38, (item.particles ?? 0) * 2))
                }
            }.frame(height: 38, alignment: .bottom)
            HStack {
                text(orbitText("Şimdi", "Now"), 12)
                Spacer()
                if let end = model.hours.last { text(ForecastLabels.clock(end.hour), 12) }
            }.padding(.top, 4)
        }
    }

    private var rates: some View {
        let pairs = [("USD", FinanceExamples.usd), ("GBP", FinanceExamples.gbp), ("CHF", FinanceExamples.chf)]
        return HStack(spacing: 17) {
            VStack(spacing: 8) {
                ZStack {
                    Circle().fill(LinearGradient(colors: [.white, gold, .rgb(0xe89726)],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing))
                    Circle().inset(by: 4).stroke(Color.rgb(0x9d5418).opacity(0.75),
                        style: StrokeStyle(lineWidth: 2, dash: [1, 2])).rotationEffect(.degrees(4 * pulse))
                    value("€", 33, .rgb(0x6c3911))
                }.frame(width: 58, height: 58).shadow(color: gold.opacity(0.15 + pulse * 0.2), radius: 9)
                value("1 EUR", 19, gold)
                text(format.date(FinanceExamples.midnight, zone: .gmt, template: "d MMM"), 13)
            }.frame(width: 74)
            VStack(spacing: 0) {
                ForEach(pairs.indices, id: \.self) { i in
                    if i != 0 { rule }
                    HStack(spacing: 4) {
                        text(pairs[i].0, 14, [sky, rose, mint][i])
                        Spacer(minLength: 2)
                        value(format.number(pairs[i].1, digits: 4), 21)
                    }.frame(maxHeight: .infinity)
                }
            }
        }
    }

    private var stock: some View {
        let series = FinanceExamples.stock
        let start = series.ticks.first?.date ?? series.close
        return VStack(spacing: 0) {
            HStack {
                value(series.code, 20)
                Spacer()
                text(format.date(series.close, zone: .gmt, template: "d MMM"))
            }
            Spacer(minLength: 0)
            HStack(alignment: .firstTextBaseline) {
                value(series.personalPrice(format), 24)
                Spacer()
                text("+" + format.percent(series.change, digits: 2), 17, mint)
            }
            HStack {
                text(orbitText("Önceki kapanış", "Previous close"), 12)
                Spacer()
                text(format.number(series.previous, digits: 2) + " USD", 12)
            }.padding(.top, 2)
            Spacer(minLength: 0)
            priceCurve(series.ticks).frame(height: 38)
            HStack {
                text(format.time(start, zone: .gmt, twelveHour: format.english), 12)
                Spacer()
                text(format.time(series.close, zone: .gmt, twelveHour: format.english), 12)
            }
        }
    }

    // Keep the missing samples on the time axis. Start a new path after a gap.
    private func priceCurve(_ ticks: [PriceSample]) -> some View {
        let prices = ticks.map(\.price)
        let glow = pulse
        let tint = mint
        return Canvas { context, size in
            guard let low = prices.min(), let high = prices.max(), high > low,
                  let start = ticks.first?.date, let end = ticks.last?.date, end > start else { return }
            var path = Path()
            var previous: Int?
            for tick in ticks {
                guard let stamp = tick.date else { previous = nil; continue }
                let x = stamp.timeIntervalSince(start) / end.timeIntervalSince(start)
                let y = (high - tick.price) / (high - low)
                let p = CGPoint(x: 3 + x * (size.width - 10), y: 7 + y * (size.height - 11))
                if tick.segment == previous { path.addLine(to: p) } else { path.move(to: p) }
                previous = tick.segment
            }
            context.stroke(path, with: .color(tint), style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
            if let tip = path.currentPoint {
                let point = CGRect(x: tip.x - 3, y: tip.y - 3, width: 6, height: 6)
                let spread = -2 - 2 * glow
                context.fill(Path(ellipseIn: point.insetBy(dx: spread, dy: spread)), with: .color(tint.opacity(0.3)))
                context.fill(Path(ellipseIn: point), with: .color(.white))
            }
        }
    }

    private var site: some View {
        VStack(spacing: 0) {
            HStack {
                text("example.org", 15, .white)
                Spacer()
                text(month, 13)
            }
            Spacer(minLength: 0)
            coast.frame(height: 78).clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
            Spacer(minLength: 0)
            value(orbitText("Kıyı atölyesi", "Coast studio"), 19)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var coast: some View {
        let glow = pulse
        return Canvas { context, size in
            let w = size.width, h = size.height
            let sky = Gradient(colors: [.rgb(0x454287), .rgb(0xba779c), .rgb(0xffbd81)])
            let sea = Gradient(colors: [.rgb(0x79659c), .rgb(0x272947)])
            let horizon = CGPoint(x: 0, y: 0.60 * h)
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(sky, startPoint: .zero, endPoint: horizon))
            context.fill(Path(ellipseIn: CGRect(x: w * 0.65 - 16, y: 19, width: 32, height: 32)), with: .color(.rgb(0xffedba)))
            context.fill(Path(CGRect(origin: horizon, size: size)),
                         with: .linearGradient(sea, startPoint: horizon, endPoint: CGPoint(x: 0, y: h)))
            for i in 0..<9 {
                let length = CGFloat(32 - i * 3)
                let offset = sin(CGFloat(i) * 4) * (4 + glow * 4)
                let rect = CGRect(x: w * 0.65 - length / 2 + offset, y: horizon.y + CGFloat(i * 3), width: length, height: 1.2)
                context.fill(Path(roundedRect: rect, cornerRadius: 1), with: .color(.rgb(0xffdaab).opacity(0.84 - 0.075 * Double(i))))
            }
            func coastLine(_ points: [CGPoint], _ color: Color) {
                var path = Path()
                path.addLines(points.map { CGPoint(x: $0.x * w, y: $0.y * h) })
                path.closeSubpath()
                context.fill(path, with: .color(color))
            }
            coastLine([.init(x: 0, y: 0.28), .init(x: 0.22, y: 0.45), .init(x: 0.29, y: 0.4),
                       .init(x: 0.56, y: 0.62), .init(x: 0, y: 0.62)], .rgb(0x695689))
            coastLine([.init(x: 1, y: 0.22), .init(x: 0.88, y: 0.49), .init(x: 0.81, y: 0.52),
                       .init(x: 0.72, y: 0.69), .init(x: 1, y: 0.69)], .rgb(0x3e3966))
            coastLine([.init(x: 0, y: 0.45), .init(x: 0.16, y: 0.60), .init(x: 0.25, y: 0.63),
                       .init(x: 0.47, y: 0.88), .init(x: 0, y: 0.96)], .rgb(0x23253e))
        }
    }

    private var repository: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                value("studio/atlas", 20)
                Spacer()
                mark("arrow.triangle.branch", mint, 14)
                text("main", 16, mint)
            }
            Spacer(minLength: 0)
            HStack(spacing: 7) {
                mark("star.fill", gold, 19)
                value("128", 24)
                text(orbitText("yıldız", "stars"), 13)
                Spacer(minLength: 4)
                mark("arrow.triangle.branch", sky, 17)
                value("16", 24)
                text(orbitText("fork", "forks"), 13)
            }
            Spacer(minLength: 0)
            rule
            Spacer(minLength: 0)
            HStack(spacing: 9) {
                value("#37", 19, mint)
                text(orbitText("Harita kontrastı", "Improve map contrast"), 15, .white)
                Spacer(minLength: 0)
            }
        }
    }

    private var changes: some View {
        let rows = [("Staged", 3, mint), ("Untracked", 2, gold), (orbitText("Çakışma", "Conflict"), 1, rose)]
        return VStack(spacing: 0) {
            HStack(spacing: 7) {
                mark("arrow.triangle.branch", mint)
                value("feature/atlas", 19)
                Spacer()
            }
            Spacer(minLength: 0)
            rule
            ForEach(rows.indices, id: \.self) { i in
                let row = rows[i]
                Spacer(minLength: 0)
                HStack(spacing: 4) {
                    text(row.0, 15, .white)
                    Spacer()
                    ForEach(0..<row.1, id: \.self) { _ in
                        RoundedRectangle(cornerRadius: 3).fill(row.2.opacity(0.82 + 0.18 * pulse))
                            .frame(width: 14, height: 8)
                    }
                    value(String(row.1), 19, row.2).frame(width: 27, alignment: .trailing)
                }
            }
        }
    }

    private var availability: some View {
        VStack(spacing: 0) {
            HStack(spacing: 5) {
                text("example.org", 16, .white)
                Spacer(minLength: 1)
                text(orbitText("Son kontrol", "Last checked") + " · " + time, 12)
            }
            Spacer(minLength: 0)
            value("200 OK", 31, mint).frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 0)
            HStack(alignment: .center, spacing: 4) {
                ForEach(0..<24, id: \.self) { i in
                    let failed = i == 6 || i == 14
                    let missing = i == 9 || i == 10
                    Capsule().fill(missing ? .clear : failed ? rose : mint)
                        .frame(maxWidth: .infinity).frame(height: failed ? 16 : 33)
                        .shadow(color: i == 23 ? mint.opacity(0.25 + 0.4 * pulse) : .clear, radius: 5)
                }
            }
            Spacer(minLength: 0)
            HStack(spacing: 5) {
                Capsule().fill(rose).frame(width: 6, height: 12)
                text(orbitText("Hata", "Failed"), 12)
                Spacer()
                text(orbitText("Boşluk = veri yok", "Gap = no data"), 12)
            }
        }
    }

    private var calendar: some View {
        let jan = Date(timeIntervalSince1970: 1798761600)
        let days = format.english ? ["Su","Mo","Tu","We","Th","Fr","Sa"] : ["Pa","Pt","Sa","Ça","Pe","Cu","Ct"]
        return VStack(spacing: 0) {
            HStack(spacing: 4) {
                mark("terminal", mint, 13)
                text("cal", 15, .white)
                Spacer(minLength: 1)
                text(orbitText("Son çıktı", "Last output") + " · " + time, 12)
            }
            Spacer(minLength: 0)
            value(format.date(jan, zone: .gmt, template: "MMMM y"), 18)
            Spacer(minLength: 0)
            // January 2027 starts on Friday and ends on Sunday.
            Grid(horizontalSpacing: 0, verticalSpacing: 0) {
                GridRow {
                    ForEach(days, id: \.self) { day in
                        text(day, 12, mint).frame(maxWidth: .infinity).frame(height: 14)
                    }
                }
                ForEach(0..<6, id: \.self) { week in
                    GridRow {
                        ForEach(0..<7, id: \.self) { column in
                            let day = week * 7 + column - 4
                            text((1...31).contains(day) ? String(day) : "", 12, column == 0 ? gold : .white)
                                .frame(maxWidth: .infinity).frame(height: 13.5)
                        }
                    }
                }
            }
        }
    }

    private var revenue: some View {
        let group = LocalRevenue.Group(sales: 100, refunds: 25)
        let sales = NSDecimalNumber(decimal: group.sales).doubleValue
        let refunds = NSDecimalNumber(decimal: group.refunds).doubleValue
        let net = NSDecimalNumber(decimal: group.net).doubleValue
        return VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                text("Net", 18, mint)
                value(format.number(net), 30)
                text("TRY", 15, .white)
                Spacer(minLength: 2)
                text(month, 13)
            }
            Spacer(minLength: 0)
            HStack(spacing: 3) {
                ForEach(0..<20, id: \.self) { i in
                    let retained = (Double(i) + 0.5) * sales / 20 <= net
                    RoundedRectangle(cornerRadius: 3)
                        .fill(retained ? mint.opacity(0.68 + 0.31 * CGFloat(i) / 15) : rose)
                        .frame(maxWidth: .infinity)
                        .shadow(color: retained ? mint.opacity(0.14 * pulse) : .clear, radius: 6)
                }
            }.frame(height: 34)
            Spacer(minLength: 0)
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    text(orbitText("Brüt", "Gross"), 13)
                    value("+" + format.number(sales) + " TRY", 18)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    text(orbitText("İade", "Refund"), 13)
                    value("−" + format.number(refunds) + " TRY", 18, rose)
                }
            }
        }
    }
}
