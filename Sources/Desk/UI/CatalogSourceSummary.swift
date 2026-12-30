import SwiftUI

/// Read-only local examples for the detail panel. The parent supplies the
/// bounds, rounded clip and accessibility label. No tile or service is created.
struct CatalogSourceSummary: View {
    let entry: CatalogEntry
    @Environment(\.catalogPulse) private var catalogPulse
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let soft = Color.rgb(0xbbc2cf)
    private let mint = Color.rgb(0x7cf2c4)
    private let gold = Color.rgb(0xffd779)
    private let sky = Color.rgb(0x88d9ff)
    private let lilac = Color.rgb(0xc5b1ff)
    private var pulse: CGFloat { reduceMotion ? 0 : min(1, max(0, catalogPulse)) }
    private var format: OrbitFormat { .current }

    static func supports(_ entry: CatalogEntry) -> Bool {
        guard case .tool(let kind) = entry else { return false }
        switch kind {
        case .weather, .air, .radar, .pollen, .servers, .network, .currencies,
             .stocks, .crypto, .convert, .football, .quote: return true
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
        case .tool(.weather):
            if let data = SourceExamples.reading(.weather) { weather(data) }
        case .tool(.air):
            if let data = SourceExamples.reading(.air) { air(data) }
        case .tool(.pollen):
            if let data = SourceExamples.reading(.pollen) { pollen(data) }
        case .tool(.radar): radar
        case .tool(.servers): servers
        case .tool(.network): network
        case .tool(.currencies): currency
        case .tool(.stocks): market(FinanceExamples.stock)
        case .tool(.crypto): market(FinanceExamples.crypto)
        case .tool(.convert): length
        case .tool(.football): matches
        case .tool(.quote): quote
        default: EmptyView()
        }
    }

    private func note(_ text: String, _ size: CGFloat = 13, _ color: Color? = nil) -> some View {
        Text(verbatim: text).font(.system(size: size, weight: .semibold))
            .monospacedDigit().foregroundStyle(color ?? soft)
    }

    private func value(_ text: String, _ size: CGFloat = 23, _ color: Color = .white) -> some View {
        Text(verbatim: text).font(.system(size: size, weight: .bold, design: .rounded))
            .monospacedDigit().foregroundStyle(color)
    }

    private var rule: some View { Rectangle().fill(soft.opacity(0.19)).frame(height: 1) }

    private func weather(_ data: Reading) -> some View {
        VStack(spacing: 0) {
            HStack {
                note("Rettenberg", 15, .white)
                Spacer()
                note(data.sub)
            }
            Spacer(minLength: 0)
            HStack {
                value(data.headline, 38)
                Spacer()
                Image(systemName: data.symbol).font(.system(size: 32))
                    .foregroundStyle(LinearGradient(colors: [.white, sky], startPoint: .top, endPoint: .bottom))
                    .shadow(color: sky.opacity(0.3), radius: 12 + 3 * pulse)
                    .offset(x: -4 - 4 * pulse)
            }
            Spacer(minLength: 0)
            rule
            Spacer(minLength: 0)
            HStack(spacing: 0) {
                ForEach(data.forecastHours.indices.prefix(3), id: \.self) { i in
                    let hour = data.forecastHours[i]
                    if i > 0 { Rectangle().fill(soft.opacity(0.2)).frame(width: 1, height: 28) }
                    VStack(spacing: 2) {
                        note(SourceFormatting.clock(hour.hour), 12)
                        value(hour.temp.map { format.number($0) + "°" } ?? "–", 19, sky)
                    }.frame(maxWidth: .infinity)
                }
            }
        }
    }

    private func air(_ data: Reading) -> some View {
        VStack(spacing: 0) {
            HStack {
                note("Rettenberg", 15, .white)
                Spacer()
                if let hour = data.observedHour { note(SourceFormatting.clock(hour)) }
            }
            Spacer(minLength: 0)
            HStack(spacing: 8) {
                value(data.headline, 39, mint)
                note(data.sub, 14, .white)
                Spacer(minLength: 2)
                Image(systemName: data.symbol).font(.system(size: 31, weight: .medium))
                    .foregroundStyle(mint).opacity(0.82 + 0.18 * pulse)
                    .scaleEffect(1 + 0.07 * pulse)
            }
            Spacer(minLength: 0)
            rule
            Spacer(minLength: 0)
            HStack(spacing: 0) {
                ForEach(data.rows.indices.prefix(2), id: \.self) { i in
                    let fields = data.rows[i].split(separator: " ")
                    if i > 0 { Spacer(minLength: 5) }
                    if fields.count == 3 {
                        VStack(alignment: .leading, spacing: 3) {
                            note(String(fields[0]))
                            HStack(alignment: .firstTextBaseline, spacing: 4) {
                                value(String(fields[1]), 20)
                                note(String(fields[2]))
                            }
                        }
                    }
                }
            }
        }
    }

    private var radar: some View {
        let frames = RadarExamples.historyFrames
        let index = RadarExamples.selected
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 0) {
                note(RadarExamples.historyCity, 16, .white)
                Spacer()
                value(RadarExamples.clock(frames[index]), 24, sky)
                Spacer()
                HStack(spacing: 4) {
                    ForEach(frames.indices, id: \.self) { i in
                        Capsule().fill(i == index ? sky : soft.opacity(0.38))
                            .frame(maxWidth: .infinity).frame(height: i == index ? 7 : 4)
                    }
                }.frame(height: 8)
                HStack(spacing: 4) {
                    if let first = frames.first, let last = frames.last {
                        note(RadarExamples.clock(first), 12)
                        Spacer(minLength: 0)
                        note(RadarExamples.clock(last), 12)
                    }
                }.padding(.top, 7)
            }.padding(.vertical, 8)
            ZStack {
                Image(decorative: RadarTerrain.land, scale: 1).resizable()
                Image(decorative: RadarTerrain.band, scale: 1).resizable()
                Circle().stroke(.white.opacity(0.35), lineWidth: 1).frame(width: 68, height: 68)
                Circle().stroke(.white.opacity(0.85 - pulse * 0.45), lineWidth: 1.5)
                    .frame(width: 17 + pulse * 10, height: 17 + pulse * 10)
                Circle().fill(.white).frame(width: 7, height: 7)
            }.frame(width: 110, height: 110).clipShape(Circle())
                .overlay(Circle().strokeBorder(sky.opacity(0.4), lineWidth: 1))
        }
    }

    private func pollen(_ data: Reading) -> some View {
        let days = Array(data.plantDays.prefix(3))
        return VStack(spacing: 0) {
            HStack {
                note("Rettenberg", 15, .white)
                Spacer(minLength: 4)
                note(data.sub, 12)
            }
            Spacer(minLength: 3)
            Grid(horizontalSpacing: 5, verticalSpacing: 7) {
                GridRow {
                    Image(systemName: data.symbol).font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(mint).frame(width: 70, alignment: .leading)
                    ForEach(days, id: \.self) { day in
                        note(format.date(day, zone: .gmt, template: "d MMM"), 12).frame(maxWidth: .infinity)
                    }
                }
                ForEach(data.plants.indices.prefix(3), id: \.self) { index in
                    let plant = data.plants[index]
                    GridRow {
                        note(orbitText(plant.labelTR, plant.labelEN), 13, .white)
                            .frame(width: 70, alignment: .leading)
                        ForEach(days.indices, id: \.self) { i in
                            let amount = i < plant.amounts.count ? plant.amounts[i] : nil
                            let tint = index == 0 ? gold : index == 1 ? mint : soft
                            value(amount.map { format.number($0) } ?? "–", 18, tint)
                                .frame(maxWidth: .infinity)
                                .background {
                                    if let amount, amount > 0 {
                                        RoundedRectangle(cornerRadius: 6)
                                            .fill(tint.opacity((0.12 + pulse * 0.06) * amount / 38))
                                    }
                                }
                        }
                    }
                }
            }
        }
    }

    private var servers: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "point.3.connected.trianglepath.dotted")
                    .font(.system(size: 16, weight: .medium)).foregroundStyle(mint)
                note("TCP", 14)
                Spacer()
                note(orbitText("2 adres", "2 addresses"))
            }
            Spacer(minLength: 0)
            server("localhost:3000", "Node", mint)
            Spacer(minLength: 0)
            rule
            Spacer(minLength: 0)
            server("localhost:8080", "Python", sky)
            Spacer(minLength: 0)
        }
    }

    private func server(_ address: String, _ name: String, _ tint: Color) -> some View {
        HStack(spacing: 8) {
            Circle().fill(tint).frame(width: 7, height: 7)
                .shadow(color: tint.opacity(0.35 + pulse * 0.35), radius: 4 + 3 * pulse)
            Text(verbatim: address).font(.system(size: 18, weight: .semibold, design: .monospaced))
            Spacer(minLength: 0)
            note(name, 14, tint)
        }
    }

    private var network: some View {
        let sample = NetworkTrafficFrame.example
        let rates = NetworkRatePair(sample.last, bits: false)
        let points = sample.samples
        let range = max(1, sample.now - (points.first?.end ?? 0))
        let origin = points.first?.end ?? 0
        return VStack(spacing: 0) {
            HStack {
                note("192.0.2.18")
                Spacer()
                note(orbitText("Son 30 sn", "Last 30 s"))
            }
            Spacer(minLength: 0)
            HStack {
                rate(rates.down, orbitText("Alınan", "Received"), "arrow.down", mint)
                Spacer(minLength: 8)
                rate(rates.up, orbitText("Gönderilen", "Sent"), "arrow.up", sky)
            }
            Spacer(minLength: 0)
            ZStack {
                trace([points.map { CGPoint(x: ($0.end - origin) / range, y: sample.scale.fraction($0.down)) }], mint, traffic: true)
                trace([points.map { CGPoint(x: ($0.end - origin) / range, y: sample.scale.fraction($0.up)) }], sky, dashed: true, traffic: true)
            }.frame(height: 53)
        }
    }

    private func rate(_ rate: MeterReadings.Rate, _ name: String, _ symbol: String, _ tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Image(systemName: symbol).font(.system(size: 13, weight: .bold))
                note(name, 13, tint)
            }.foregroundStyle(tint)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                value(rate.number, 26)
                note(rate.unit, 14)
            }
        }
    }

    private var currency: some View {
        let amount = FinanceExamples.amount
        let result = amount * FinanceExamples.usd
        return VStack(spacing: 0) {
            Spacer(minLength: 0)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                value(format.number(amount, digits: 2), 26)
                note("EUR", 14, .white)
                Spacer(minLength: 1)
                Image(systemName: "arrow.right").font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(mint).offset(x: 2 * pulse)
                Spacer(minLength: 1)
                value(format.number(result, digits: 2), 26, mint)
                note("USD", 14, mint)
            }
            Spacer(minLength: 0)
            rule
            Spacer(minLength: 0)
            HStack(spacing: 6) {
                Image(systemName: "eurosign.circle.fill").font(.system(size: 18)).foregroundStyle(gold)
                note(FinanceExamples.unitRate(format), 15, .white)
                Spacer(minLength: 0)
            }
            note(format.date(FinanceExamples.midnight, zone: .gmt, template: "d MMM y"))
                .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 6)
        }
    }

    private func market(_ series: FinanceExamples.Series) -> some View {
        let tint = series.isCrypto ? gold : mint
        let start = series.ticks.first?.date ?? series.close
        let delta = "+" + format.percent(series.change, digits: series.isCrypto ? 0 : 2)
        let interval = series.isCrypto ? format.duration(minutes: 1440) :
            format.date(series.close, zone: .gmt, template: "d MMM")
        let period = format
        func clock(_ time: Date) -> String {
            period.time(time, zone: .gmt, twelveHour: period.english)
        }
        return VStack(spacing: 0) {
            HStack {
                note(series.code, 15, .white)
                Spacer()
                note(interval)
            }
            Spacer(minLength: 0)
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                value(format.number(series.price, digits: 2), 26)
                note("USD", 14)
                Spacer()
                note(delta, 17, tint)
            }
            Spacer(minLength: 0)
            trace(runs(series.ticks), tint).frame(height: 53)
            Spacer(minLength: 0)
            HStack {
                let template = "d MMM"
                if series.isCrypto {
                    note(format.date(start, zone: .gmt, template: template) + " · " + clock(start), 12)
                    Spacer(minLength: 2)
                    note(format.date(series.close, zone: .gmt, template: template) + " · " + clock(series.close), 12)
                } else {
                    note(clock(start), 12)
                    Spacer()
                    note(clock(series.close), 12)
                }
            }
        }
    }

    // A gap consumes horizontal space but has neither a stroke nor a fill.
    private func runs(_ ticks: [PriceSample]) -> [[CGPoint]] {
        let prices = ticks.map(\.price)
        guard let start = ticks.first?.date, let end = ticks.last?.date, end > start,
              let low = prices.min(), let high = prices.max() else { return [] }
        var groups: [[CGPoint]] = []
        var segment: Int?
        for tick in ticks {
            guard let date = tick.date else { continue }
            if segment != tick.segment {
                groups.append([])
                segment = tick.segment
            }
            let x = date.timeIntervalSince(start) / end.timeIntervalSince(start)
            let y = high > low ? (tick.price - low) / (high - low) : 0.5
            groups[groups.count - 1].append(CGPoint(x: x, y: y))
        }
        return groups
    }

    private func trace(_ groups: [[CGPoint]], _ tint: Color, dashed: Bool = false, traffic: Bool = false) -> some View {
        let emphasis = pulse
        return Canvas { context, size in
            let stroke = StrokeStyle(lineWidth: dashed ? 1.8 : 2.3, lineCap: .round,
                                     lineJoin: .round, dash: dashed ? [4, 4] : [])
            for (index, group) in groups.enumerated() {
                let points = group.map { point in
                    CGPoint(x: 4 + point.x * (size.width - 10), y: 6 + (1 - point.y) * (size.height - 12))
                }
                guard let first = points.first, let last = points.last else { continue }
                var line = Path()
                if traffic { line = NetworkTrace.path(points) }
                else { line.addLines(points) }
                if !dashed {
                    var fill = line
                    fill.addLine(to: CGPoint(x: last.x, y: size.height))
                    fill.addLine(to: CGPoint(x: first.x, y: size.height))
                    fill.closeSubpath()
                    context.fill(fill, with: .linearGradient(
                        Gradient(colors: [tint.opacity(0.24 + 0.09 * emphasis), tint.opacity(0)]),
                        startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
                }
                context.stroke(line, with: .color(tint), style: stroke)
                if index == groups.count - 1 {
                    let dot = CGRect(x: last.x - 3, y: last.y - 3, width: 6, height: 6)
                    let halo = -2 - emphasis * 2
                    context.fill(Path(ellipseIn: dot.insetBy(dx: halo, dy: halo)), with: .color(tint.opacity(0.19)))
                    context.fill(Path(ellipseIn: dot), with: .color(tint))
                }
            }
        }
    }

    private var length: some View {
        VStack(spacing: 0) {
            ruler(divisions: 10, subdivisions: 5, fraction: 1, tint: sky, inverted: false)
            Spacer(minLength: 0)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                value("1", 34)
                note("m", 20, .white)
                Spacer(minLength: 0)
                value("≈", 27, soft)
                Spacer(minLength: 0)
                value(format.number(1 / 0.3048, digits: 3), 34, mint)
                note("ft", 20, mint)
            }
            Spacer(minLength: 0)
            ruler(divisions: 3, subdivisions: 12, fraction: 3 * 0.3048, tint: mint, inverted: true)
        }.padding(.vertical, 5)
    }

    // The lower scale is in whole inches, including the partial final foot.
    private func ruler(divisions: Int, subdivisions: Int, fraction: CGFloat, tint: Color, inverted: Bool) -> some View {
        let emphasis = pulse
        return Canvas { context, size in
            let step = (size.width - 3) * fraction / CGFloat(divisions * subdivisions)
            guard step > 0 else { return }
            let count = Int((CGFloat(divisions * subdivisions) / fraction).rounded(.down))
            for i in 0...count {
                let major = i.isMultiple(of: subdivisions)
                let height: CGFloat = major ? 22 : 9
                let width: CGFloat = major ? 3 : 1.8
                let x = 1.5 + CGFloat(i) * step
                let y = inverted ? size.height - height : 0
                let tick = CGRect(x: x - width / 2, y: y, width: width, height: height)
                context.fill(Path(roundedRect: tick, cornerRadius: 1.5),
                             with: .color(tint.opacity(major ? 1 : 0.42 + 0.14 * emphasis)))
            }
        }.frame(height: 22)
    }

    private var matches: some View {
        VStack(spacing: 0) {
            HStack(spacing: 7) {
                Image(systemName: "soccerball").font(.system(size: 15)).foregroundStyle(mint)
                note(MatchExamples.day, 14)
                Spacer()
            }
            ForEach(MatchExamples.matches.indices, id: \.self) { index in
                let match = MatchExamples.matches[index]
                Spacer(minLength: 0)
                if index > 0 { rule; Spacer(minLength: 0) }
                HStack(spacing: 0) {
                    club(match.home, match.finished ? sky : lilac, home: true)
                    VStack(spacing: 1) {
                        value(MatchExamples.result(match), match.finished ? 23 : 18)
                        note(match.finished ? orbitText("Bitti", "Final") : orbitText("Sıradaki", "Next"),
                             12, match.finished ? mint : soft)
                    }.frame(width: 94)
                    club(match.away, match.finished ? gold : mint, home: false)
                }
            }
        }
    }

    private func club(_ name: String, _ tint: Color, home: Bool) -> some View {
        HStack(spacing: 6) {
            if !home { note(name, 16, .white) }
            Circle().fill(tint).frame(width: 9, height: 9)
                .shadow(color: tint.opacity(0.3 + pulse * 0.4), radius: 3 + pulse * 3)
            if home { note(name, 16, .white) }
        }.frame(maxWidth: .infinity, alignment: home ? .leading : .trailing)
    }

    private var quote: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Image(systemName: "quote.opening").font(.system(size: 27, weight: .bold))
                    .foregroundStyle(lilac)
                Spacer()
                Image(systemName: "sparkles").font(.system(size: 23)).foregroundStyle(lilac)
                    .scaleEffect(1 + 0.12 * pulse)
                    .shadow(color: lilac.opacity(0.4), radius: 8 + 4 * pulse)
            }
            Spacer(minLength: 4)
            Text(orbitText("Bugün neyi biraz daha iyi anlayabilirsin?", "What could you understand a little better today?"))
                .font(.system(size: 21, weight: .semibold, design: .serif))
                .lineLimit(3).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            note(orbitText("Orbit · Günlük soru", "Orbit · Daily question"), 13, lilac)
        }
    }
}
