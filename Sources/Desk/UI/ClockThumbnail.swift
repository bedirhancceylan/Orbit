import SwiftUI

/// Fixed catalogue artwork. No subscriptions, controls, SceneKit or calendar access.
struct ClockThumbnail: View {
    let kind: Kind
    private var date: String { orbitText("28 Aralık Pazartesi", "Monday, 28 December") }
    private var city: String { orbitText("İstanbul", "Istanbul") }
    private var weekdays: [String] {
        orbitText("Pt Sa Ça Pe Cu Ct Pa", "Mo Tu We Th Fr Sa Su").components(separatedBy: " ")
    }

    var body: some View {
        Group {
            switch kind {
            case .clock:
                HStack(spacing: 16) {
                    dial(9, size: 128)
                    VStack(alignment: .leading, spacing: 9) {
                        HStack { Text(orbitText("53. HAFTA", "WEEK 53")); Spacer(); Image(systemName: "ellipsis.circle") }.opacity(0.72)
                        number("09:20:47", 37)
                        Text(date)
                        bar(0.39)
                    }
                }
            case .simpleClock:
                VStack(spacing: 2) {
                    Text(date).font(.system(size: 17, weight: .medium)).opacity(0.8)
                    Text("09:20").font(.system(size: 94, weight: .thin, design: .rounded)).monospacedDigit()
                }
            case .flip:
                VStack(spacing: 10) {
                    HStack { Text(date).bold(); Spacer(); Image(systemName: "ellipsis.circle") }
                    HStack(spacing: 7) {
                        ForEach(["09", "20", "47"], id: \.self) { pair in
                            ZStack {
                                RoundedRectangle(cornerRadius: 13).fill(LinearGradient(colors: [Color(white: 0.18), Color(white: 0.04)], startPoint: .top, endPoint: .bottom))
                                if pair == "47" { number(pair, 62).foregroundStyle(.tint) } else { number(pair, 62) }
                                Rectangle().fill(.black.opacity(0.65)).frame(height: 2)
                            }
                        }
                    }
                }
            case .calendar: calendar
            case .word: words
            case .world: world
            case .stopwatch: stopwatch
            case .pomodoro:
                HStack(spacing: 18) {
                    Circle().stroke(.tint, lineWidth: 5).frame(width: 126, height: 126).overlay { number("25:00", 32) }
                    VStack(alignment: .leading, spacing: 11) {
                        HStack { Text(orbitText("Odak", "Focus")).font(.title3.bold()); Spacer(); symbol("slider.horizontal.3") }
                        HStack(spacing: 7) {
                            ForEach(0..<4) { i in Capsule().fill(.tint).opacity(i == 0 ? 1 : 0.23) }
                        }.frame(height: 6)
                        HStack { symbol("play.fill"); symbol("arrow.counterclockwise"); Spacer(); symbol("forward.end.fill") }
                    }
                }
            case .countdown: countdown
            case .year:
                VStack(spacing: 15) {
                    ForEach(0..<4) { i in
                        let p = [99, 88, 6, 39][i]
                        HStack {
                            Text(orbitText(["Yıl", "Ay", "Hafta", "Gün"][i], ["Year", "Month", "Week", "Day"][i]))
                                .frame(width: 54, alignment: .leading)
                            bar(CGFloat(p)/100, height: 9)
                            Text(orbitText("%\(p)", "\(p)%")).frame(width: 54, alignment: .trailing)
                        }
                    }
                }
            case .day:
                VStack(spacing: 8) {
                    caption(date, "09:20")
                    ClockArc(fraction: 0.39, solar: false)
                    HStack { number(orbitText("%39", "39%"), 31); Spacer(); Text(orbitText("14 sa 40 dk kaldı", "14 h 40 min left")).opacity(0.78) }
                }
            case .breaks: breaks
            case .breathe, .water: wellness
            case .map: map
            case .moon: moon
            case .sun: sun
            case .stars: stars
            case .hourglass: hourglass
            default: EmptyView()
            }
        }
        .font(.system(size: 15, weight: .medium, design: .rounded))
        .lineLimit(1).minimumScaleFactor(0.7)
        .frame(width: 324, height: kind.tall ? 324 : 148)
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    private func caption(_ title: String, _ detail: String) -> some View {
        HStack { Text(title).bold(); Spacer(); Text(detail).opacity(0.76) }
    }

    private func number(_ value: String, _ size: CGFloat) -> some View {
        Text(value).font(.system(size: size, weight: .semibold, design: .rounded)).monospacedDigit()
    }

    private func symbol(_ name: String) -> some View {
        Image(systemName: name).font(.system(size: 13, weight: .semibold))
            .frame(width: 30, height: 30).background(.white.opacity(0.12), in: Circle())
    }

    private func bar(_ fraction: CGFloat, height: CGFloat = 6) -> some View {
        Capsule().fill(.white.opacity(0.16)).frame(height: height).overlay {
            GeometryReader { g in Capsule().fill(.tint).frame(width: g.size.width * fraction) }
        }
    }

    private func dial(_ hour: Int, size: CGFloat) -> some View {
        Canvas { context, frame in
            let r = frame.width / 2
            context.translateBy(x: r, y: r)
            func mark(_ angle: CGFloat, _ start: CGFloat, _ end: CGFloat, _ width: CGFloat, _ color: Color) {
                var p = Path()
                p.move(to: CGPoint(x: sin(angle)*r*start, y: -cos(angle)*r*start))
                p.addLine(to: CGPoint(x: sin(angle)*r*end, y: -cos(angle)*r*end))
                context.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round))
            }
            for i in 0..<60 where i % 5 == 0 || r > 30 {
                let major = i % 5 == 0
                mark(CGFloat(i) * .pi / 30, major ? 0.78 : 0.89, 0.94, major ? max(1.4, r*0.05) : 1, .white.opacity(major ? 0.85 : 0.35))
            }
            mark((CGFloat(hour) + 1/3) * .pi / 6, -0.05, 0.51, r*0.09, .white)
            mark(2 * .pi / 3, -0.1, 0.73, r*0.07, .white)
            if r > 30 { mark(47 * .pi / 30, -0.14, 0.89, 2, Accent.blue.color) }
        }.frame(width: size, height: size).background(.white.opacity(0.08), in: Circle())
            .overlay { Circle().fill(.tint).frame(width: 5, height: 5) }
    }

    private var calendar: some View {
        VStack(spacing: 8) {
            HStack {
                Text(orbitText("Aralık 2026", "December 2026")).font(.title2.bold())
                Spacer(); symbol("chevron.left"); Text(orbitText("Bugün", "Today")); symbol("chevron.right")
            }
            Grid(horizontalSpacing: 12, verticalSpacing: 5) {
                GridRow { ForEach(weekdays, id: \.self) { Text($0).font(.caption.bold()).opacity(0.65) } }
                ForEach(0..<5) { row in
                    GridRow {
                        ForEach(0..<7) { column in
                            let d = row * 7 + column
                            Text("\(d)").frame(width: 34, height: 34)
                                .background(Circle().fill(.tint).opacity(d == 28 ? 0.55 : 0))
                                .overlay(Circle().stroke(.tint, lineWidth: 2).opacity(d == 28 ? 1 : 0))
                                .opacity((1...31).contains(d) ? 1 : 0)
                        }
                    }
                }
            }
            HStack { Text(orbitText("28 Ara", "28 Dec")).bold(); Text(orbitText("Gün notu", "Day note")).opacity(0.6).padding(6).frame(maxWidth: .infinity, alignment: .leading).background(.black.opacity(0.18), in: RoundedRectangle(cornerRadius: 8)); symbol("calendar") }
        }
    }

    private var words: some View {
        let rows = ["IT IS TWENTY", "TEN FIVE HALF", "QUARTER MINUTES", "PAST TO", "ONE TWO THREE", "FOUR FIVE SIX", "SEVEN EIGHT", "NINE TEN", "ELEVEN TWELVE", "O’CLOCK"]
        return VStack(spacing: 7) {
            ForEach(rows, id: \.self) { row in
                HStack(spacing: 15) {
                    ForEach(row.components(separatedBy: " "), id: \.self) { word in
                        Text(word).kerning(3).font(.system(size: 17, weight: .heavy, design: .monospaced))
                            .opacity(["IT", "IS", "TWENTY", "MINUTES", "PAST", "NINE"].contains(word) ? 1 : 0.2)
                    }
                }
            }
            HStack { ForEach(0..<4) { _ in Circle().fill(.white.opacity(0.25)).frame(width: 6, height: 6) } }
        }
    }

    private var world: some View {
        VStack(spacing: 15) {
            HStack { Label(orbitText(kind.name, kind.english), systemImage: "globe").bold(); Spacer(); symbol("plus") }
            ForEach(0..<4) { i in
                HStack(spacing: 12) {
                    dial([9, 6, 1, 15][i], size: 48)
                    VStack(alignment: .leading) {
                        Text([city, orbitText("Londra", "London"), "New York", "Tokyo"][i]).bold()
                        Text([orbitText("Aynı saat", "Local time"), "−3:00", "−8:00", "+6:00"][i]).font(.callout).opacity(0.7)
                    }
                    Spacer(); number(["09:20", "06:20", "01:20", "15:20"][i], 23); symbol("minus")
                }
            }
        }
    }

    private var stopwatch: some View {
        VStack(spacing: 13) {
            HStack { Label(orbitText(kind.name, kind.english), systemImage: "stopwatch"); Spacer(); Text("CSV").opacity(0.7) }
            number("01:18.42", 55)
            HStack {
                symbol("pause.fill"); symbol("arrow.counterclockwise"); Spacer()
                Label(orbitText("Tur", "Lap"), systemImage: "flag.fill").padding(.vertical, 7).padding(.horizontal, 15).background(.white.opacity(0.14), in: Capsule())
            }
            Divider()
            ForEach(0..<4) { row in
                HStack {
                    Text([orbitText("TUR", "LAP"), "03", "02", "01"][row]); Spacer()
                    Text([orbitText("SÜRE", "SPLIT"), "00:24.21", "00:26.45", "00:25.61"][row])
                    Text([orbitText("TOPLAM", "TOTAL"), "01:16.27", "00:52.06", "00:25.61"][row]).frame(width: 110, alignment: .trailing)
                }.monospacedDigit().foregroundStyle([Color.white.opacity(0.7), .mint, .red, .white][row])
            }
        }
    }

    private var countdown: some View {
        VStack(spacing: 15) {
            HStack { caption(orbitText("Yeni yıl", "New Year"), orbitText("1 Oca 2027", "1 Jan 2027")); symbol("pencil") }
            HStack {
                ForEach(0..<4) { i in
                    VStack(spacing: 3) {
                        number(["03", "14", "39", "13"][i], 35)
                        Text(orbitText(["GÜN", "SAAT", "DAKİKA", "SANİYE"][i], ["DAYS", "HOURS", "MINUTES", "SECONDS"][i])).font(.caption.bold()).opacity(0.74)
                    }.frame(maxWidth: .infinity)
                }
            }
            bar(0.83)
        }
    }

    private var breaks: some View {
        VStack(spacing: 18) {
            HStack { Label("12:30", systemImage: "chair").font(.title2.bold()); Spacer(); symbol("pause.fill"); symbol("arrow.counterclockwise"); symbol("slider.horizontal.3") }
            ForEach(0..<2) { i in
                HStack {
                    Image(systemName: i == 0 ? "eye" : "figure.stand").frame(width: 24)
                    Text(i == 0 ? orbitText("Göz molası", "Eye break") : orbitText("Ayağa kalk", "Stand up")).frame(width: 88, alignment: .leading)
                    bar(i == 0 ? 0.625 : 0.25)
                    Text(i == 0 ? "07:30" : "37:30").monospacedDigit()
                }
            }
        }
    }

    private var wellness: some View {
        let water = kind == .water
        return HStack(spacing: 19) {
            if water {
                ZStack(alignment: .bottom) {
                    Color.white.opacity(0.08)
                    LinearGradient(colors: [.cyan, .blue], startPoint: .top, endPoint: .bottom).frame(height: 73)
                }.frame(width: 84, height: 117).clipShape(RoundedRectangle(cornerRadius: 18))
                    .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(.white.opacity(0.25), lineWidth: 2))
                    .overlay { Image(systemName: "plus").font(.title.bold()) }
            } else {
                Circle().stroke(.white.opacity(0.2), lineWidth: 2).frame(width: 110, height: 110)
                    .overlay { Circle().fill(.tint).scaleEffect(0.88).opacity(0.65); Image(systemName: "wind").font(.largeTitle) }
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    number(water ? "5 / 8" : orbitText("Kutu", "Box"), 22)
                    Spacer(); symbol(water ? "minus" : "play.fill"); symbol("slider.horizontal.3")
                }
                Text(water ? orbitText("Bardak · Son 7 gün", "Glasses · Last 7 days") : orbitText("Son 7 gün · 14 dk", "Last 7 days · 14 min")).font(.callout).opacity(0.75)
                HStack(alignment: .bottom, spacing: 6) {
                    ForEach(0..<7) { i in
                        VStack {
                            RoundedRectangle(cornerRadius: 4).fill(.tint).frame(height: CGFloat([12, 22, 15, 30, 26, 11, 19][i]))
                            Text(weekdays[(i+1)%7]).font(.caption)
                        }
                    }
                }
            }
        }
    }
}

private extension ClockThumbnail {
    var sun: some View {
        VStack(spacing: 16) {
            caption(city, orbitText("Güneş", "Sun"))
            ClockArc(fraction: 0.37, solar: true).frame(height: 96)
            HStack {
                Label("06:30", systemImage: "sunrise.fill"); Spacer(); Label("20:45", systemImage: "sunset.fill")
            }.font(.title3.bold())
            Divider()
            caption(orbitText("Gündüz  14 sa 15 dk", "Daylight  14 h 15 min"), "+1′ 26″")
            Text(orbitText("ALTIN SAATLER", "GOLDEN HOURS")).font(.caption.bold()).opacity(0.7)
            HStack { Text("06:11 – 07:09"); Spacer(); Image(systemName: "sun.max.fill").foregroundStyle(.orange); Spacer(); Text("20:06 – 21:04") }
        }
    }

    var moon: some View {
        VStack(spacing: 16) {
            caption(city, orbitText("Ay takvimi", "Lunar calendar"))
            HStack(spacing: 18) {
                Canvas { context, _ in
                    let disk = Path(ellipseIn: CGRect(x: 1, y: 1, width: 112, height: 112))
                    context.fill(disk, with: .color(.indigo.opacity(0.28)))
                    var lit = Path()
                    lit.addArc(center: CGPoint(x: 57, y: 57), radius: 56, startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: false)
                    lit.addCurve(to: CGPoint(x: 57, y: 1), control1: CGPoint(x: 21, y: 113), control2: CGPoint(x: 21, y: 1))
                    context.fill(lit, with: .linearGradient(Gradient(colors: [.white, Color(red: 0.82, green: 0.79, blue: 0.67)]), startPoint: CGPoint(x: 110, y: 0), endPoint: CGPoint(x: 40, y: 110)))
                    context.clip(to: lit)
                    for i in 1...24 {
                        let size = CGFloat(i % 5 + 1) * 3
                        context.fill(Path(ellipseIn: CGRect(x: CGFloat(i*41 % 95)+13, y: CGFloat(i*23 % 109), width: size, height: size)), with: .color(.gray.opacity(0.16)))
                    }
                }.frame(width: 114, height: 114)
                VStack(alignment: .leading, spacing: 6) {
                    Text(orbitText("Büyüyen şişkin ay", "Waxing gibbous")).font(.title3.bold())
                    Text(orbitText("%74 aydınlık", "74% illuminated")).opacity(0.72)
                }
                Spacer(minLength: 0)
            }
            HStack { Label("14:21", systemImage: "moonrise.fill"); Spacer(); Label("03:14", systemImage: "moonset.fill") }.font(.title3.bold())
            Divider()
            caption(orbitText("Sonraki dolunay", "Next full moon"), orbitText("24 Aralık", "24 December"))
            caption(orbitText("Sonraki yeni ay", "Next new moon"), orbitText("7 Ocak", "7 January"))
        }
    }

    var map: some View {
        VStack(spacing: 16) {
            HStack { Label(orbitText("Dünya", "Earth"), systemImage: "globe.europe.africa").bold(); Spacer(); Text("UTC  06:20") }
            Canvas { context, _ in
                // A compact land mask keeps the gallery free of geographic calculations.
                let rows = [
                    "   #### #### ####         ##   ####",
                    " ########### ###       ### ############",
                    "#### ####### #        ##################",
                    "     ######          ### ##############",
                    "      ####           ##   ###########",
                    "       ###          #####  ######## #",
                    "        ##         #######  ##   ##",
                    "          ####      ######   #   # #",
                    "          #####      #####        ####",
                    "           #####      ###          ##",
                    "           ####       ### #      #####",
                    "            ##         ##       #######",
                    "            ##                    #   # #",
                    "            #"
                ]
                var light = Path(), dark = Path()
                for (y, row) in rows.enumerated() {
                    for (x, item) in row.enumerated() where item == "#" {
                        for j in 0..<2 {
                            for i in 0..<2 {
                                let dot = CGRect(x: CGFloat(x*8 + i*4), y: CGFloat(y*9 + j*4 + 13), width: 3, height: 3)
                                if x < 20 - y/3 { dark.addEllipse(in: dot) } else { light.addEllipse(in: dot) }
                            }
                        }
                    }
                }
                context.fill(dark, with: .color(.white.opacity(0.36)))
                context.fill(light, with: .color(Accent.blue.color))
                context.fill(Path(ellipseIn: CGRect(x: 191, y: 47, width: 8, height: 8)), with: .color(.orange))
            }.frame(height: 161).background(.black.opacity(0.16), in: RoundedRectangle(cornerRadius: 15))
            HStack { Text(city).bold(); Spacer(); Image(systemName: "sun.max.fill").foregroundStyle(.tint); number("09:20", 23) }
            HStack {
                ForEach(0..<3) { i in
                    VStack {
                        Text([orbitText("Londra", "London"), "New York", "Tokyo"][i]).font(.callout).opacity(0.7)
                        Text(["06:20", "01:20", "15:20"][i]).bold()
                    }.frame(maxWidth: .infinity)
                }
            }
        }
    }

    var stars: some View {
        Canvas { context, size in
            let field = Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 17)
            let gradient = Gradient(colors: [Color(red: 0.04, green: 0.06, blue: 0.15), .indigo.opacity(0.65), .blue.opacity(0.42)])
            context.clip(to: field)
            context.fill(field, with: .linearGradient(gradient, startPoint: .zero, endPoint: CGPoint(x: 90, y: size.height)))
            for i in 1...112 {
                let x = CGFloat(i*173 % 307) / 307 * size.width
                let y = (sin(CGFloat(i*i*73)) * 0.49 + 0.5) * size.height
                let r: CGFloat = i % 11 == 0 ? 1.9 : 1
                context.fill(Path(ellipseIn: CGRect(x: x-r, y: y-r, width: r*2, height: r*2)), with: .color(.white.opacity(0.65 + 0.35 * sin(Double(i)))))
                if i % 11 == 0 {
                    context.fill(Path(ellipseIn: CGRect(x: x-5, y: y-5, width: 10, height: 10)), with: .color(.white.opacity(0.14)))
                }
            }
            let start = CGPoint(x: 253, y: 21), end = CGPoint(x: 168, y: 65)
            var streak = Path()
            streak.move(to: start); streak.addLine(to: end)
            context.stroke(streak, with: .linearGradient(Gradient(colors: [.clear, .white]), startPoint: start, endPoint: end), lineWidth: 2)
        }
    }

    var hourglass: some View {
        VStack(spacing: 8) {
            HStack {
                Text(orbitText(kind.name, kind.english)).bold(); Spacer()
                bar(0.5).frame(width: 104).overlay { Circle().fill(.white).frame(width: 14, height: 14) }
            }
            Canvas { context, _ in
                let bronze = Gradient(colors: [.brown, .orange, .yellow.opacity(0.96), .brown])
                let sand = Color(red: 1, green: 0.82, blue: 0.48)
                func metal(_ rect: CGRect) {
                    context.fill(Path(roundedRect: rect, cornerRadius: rect.height > 30 ? 3 : 10), with: .linearGradient(bronze, startPoint: CGPoint(x: rect.minX, y: 0), endPoint: CGPoint(x: rect.maxX, y: 0)))
                }
                func cone(_ y: CGFloat, _ radius: CGFloat, _ apex: CGFloat, _ color: Color) {
                    var p = Path()
                    p.move(to: CGPoint(x: 162-radius, y: y))
                    p.addLine(to: CGPoint(x: 162+radius, y: y))
                    p.addLine(to: CGPoint(x: 162, y: apex))
                    p.closeSubpath()
                    context.fill(p, with: .color(color))
                    context.stroke(p, with: .color(.white.opacity(0.45)), lineWidth: 1.5)
                    context.fill(Path(ellipseIn: CGRect(x: 162-radius, y: y-6, width: radius*2, height: 12)), with: .color(color))
                }
                context.fill(Path(ellipseIn: CGRect(x: 63, y: 187, width: 198, height: 46)), with: .color(.brown))
                context.fill(Path(ellipseIn: CGRect(x: 63, y: 177, width: 198, height: 46)), with: .color(sand))
                metal(CGRect(x: 98, y: 183, width: 128, height: 22))
                for x in [103, 215] { metal(CGRect(x: CGFloat(x), y: 23, width: 6, height: 170)) }
                cone(30, 51, 110, .cyan.opacity(0.18))
                cone(187, 51, 110, .cyan.opacity(0.18))
                cone(52, 36, 110, sand)
                cone(187, 48, 151, sand)
                context.fill(Path(CGRect(x: 161, y: 108, width: 2, height: 46)), with: .color(sand))
                metal(CGRect(x: 98, y: 13, width: 128, height: 22))
                context.fill(Path(ellipseIn: CGRect(x: 98, y: 6, width: 128, height: 19)), with: .color(sand))
            }.frame(height: 236)
            HStack(spacing: 16) { Image(systemName: "play.fill"); number("5:00", 26); Image(systemName: "arrow.counterclockwise") }
        }
    }
}
