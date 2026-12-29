import SwiftUI
import AppKit

struct ClockTile: View {
    @ObservedObject var tile: Tile
    @State var showOptions = false
    @State var monthDelta = 0
    @State var selectedDay = Date.now
    @State var lastStep: Int?
    @State var reminder: String?
    @State var exportError: String?
    @State var breathStart: Date?
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    var body: some View {
        Group {
            switch tile.kind {
            case .clock: timeline(1) { analog($0) }
            case .simpleClock: timeline(60) { simple($0) }
            case .calendar: timeline(60) { month($0) }
            case .flip: timeline(1) { flip($0) }
            case .word: timeline(60) { words($0) }
            case .world: timeline(60) { world($0) }
            case .stopwatch: stopwatch()
            case .pomodoro: timeline(1) { pomodoro($0) }
            case .countdown: timeline(1) { countdown($0) }
            case .year: timeline(60) { progress($0) }
            case .day: timeline(60) { day($0) }
            case .breaks: timeline(1) { breaks($0) }
            case .breathe: timeline(breathStart != nil && !reduceMotion ? 1/20 : 1) { breathe($0) }
            case .water: timeline(60) { water($0) }
            case .map: timeline(60) { map($0) }
            case .moon: timeline(60) { moon($0) }
            case .sun: timeline(60) { sun($0) }
            case .stars: timeline(reduceMotion || int("pause", 0) == 1 ? 60 : 1/15) { stars($0) }
            default: EmptyView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .buttonStyle(.plain)
        .fontDesign(.rounded)
        .tint(tile.tint)
    }

    func timeline<Content: View>(_ interval: TimeInterval, @ViewBuilder content: @escaping (Date) -> Content) -> some View {
        let start = Date(timeIntervalSince1970: floor(Date.now.timeIntervalSince1970 / interval) * interval)
        return TimelineView(.periodic(from: start, by: interval)) { _ in content(Date.now) }
    }

    func int(_ key: String, _ fallback: Int) -> Int {
        // Count and interval options are non-negative. Bound them before
        // multiplying by 60 or combining seven daily totals.
        guard let value = Int(tile.options[key] ?? ""), (0...Int(Int32.max)).contains(value) else { return fallback }
        return value
    }

    func value(_ key: String, _ fallback: String) -> Binding<String> {
        Binding(get: { tile.options[key] ?? fallback }, set: { tile.options[key] = $0 })
    }

    func button(_ name: String, _ help: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name).font(.system(size: 13, weight: .semibold))
                .frame(width: 30, height: 30)
                .background(.primary.opacity(0.09), in: Circle())
        }.help(help).accessibilityLabel(help)
    }

    func stepper(_ key: String, _ title: String, _ fallback: Int, _ range: ClosedRange<Int>) -> some View {
        Stepper("\(title)   \(int(key, fallback))",
                value: Binding(get: { int(key, fallback) }, set: { tile.options[key] = String($0) }), in: range)
            .monospacedDigit()
    }

    func time(_ date: Date, zone: TimeZone = .autoupdatingCurrent, seconds: Bool = false) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = zone
        let parts = cal.dateComponents([.hour, .minute, .second], from: date)
        let h = parts.hour ?? 0, twelve = int("12h", 0) == 1
        let hour = twelve ? ((h+11) % 12) + 1 : h
        return String(format: "%02d:%02d", hour, parts.minute ?? 0)
            + (seconds ? String(format: ":%02d", parts.second ?? 0) : "")
            + (twelve ? (h < 12 ? " ÖÖ" : " ÖS") : "")
    }

    func dateLabel(_ date: Date, zone: TimeZone = .autoupdatingCurrent) -> String {
        var style = Date.FormatStyle().day().month(.wide).weekday(.wide).locale(ClockMath.tr)
        style.timeZone = zone
        return date.formatted(style)
    }

    var timeMenu: some View {
        Menu {
            Button(int("12h", 0) == 0 ? "12 saat" : "24 saat") { tile.options["12h"] = int("12h", 0) == 0 ? "1" : "0" }
            Button(int("seconds", 1) == 0 ? "Saniyeyi göster" : "Saniyeyi gizle") {
                tile.options["seconds"] = int("seconds", 1) == 0 ? "1" : "0"
            }
            if tile.kind == .clock {
                Button(int("dial", 1) == 1 ? "Yalnızca dijital" : "Kadranı göster") {
                    tile.options["dial"] = int("dial", 1) == 0 ? "1" : "0"
                }
            }
        } label: { Image(systemName: "ellipsis.circle").frame(width: 24, height: 24) }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("Saat biçimi")
    }

    func analog(_ now: Date) -> some View {
        HStack(spacing: 14) {
            if int("dial", 1) == 1 {
                ClockDial(date: now, accent: tile.tint, seconds: int("seconds", 1) == 1)
                    .frame(width: 128, height: 128)
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("\(Calendar.current.component(.weekOfYear, from: now)). HAFTA")
                        .font(.caption.weight(.bold)).foregroundStyle(.secondary)
                    Spacer()
                    timeMenu
                }
                Text(time(now, seconds: int("seconds", 1) == 1))
                    .font(.system(size: int("dial", 1) == 1 ? 37 : 53, weight: .medium, design: .rounded))
                    .monospacedDigit().lineLimit(1).minimumScaleFactor(0.58)
                Text(dateLabel(now)).font(.callout.weight(.medium)).lineLimit(1).minimumScaleFactor(0.8)
                ProgressView(value: ClockMath.progress(.day, now)).progressViewStyle(.linear)
            }
        }
    }

    func simple(_ now: Date) -> some View {
        let designs: [Font.Design] = [.rounded, .serif, .monospaced, .default]
        let weights: [Font.Weight] = [.ultraLight, .light, .medium, .heavy]
        let i = min(15, max(0, int("design", 0)))
        return Button {
            tile.options["design"] = String((i+1) % 16)
        } label: {
            VStack(spacing: 2) {
                Text(dateLabel(now)).font(.system(size: 17, weight: .medium, design: designs[i%4])).foregroundStyle(.secondary)
                Text(time(now)).font(.system(size: 94, weight: weights[i/4], design: designs[i%4])).monospacedDigit()
            }.frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle())
        }.help("Yazı biçimini değiştir")
    }

    func flip(_ now: Date) -> some View {
        let text = time(now, seconds: int("seconds", 1) == 1)
        let groups = text.components(separatedBy: " ")[0].components(separatedBy: ":")
        return VStack(spacing: 8) {
            HStack {
                Text(dateLabel(now)).font(.headline)
                if int("12h", 0) == 1 { Text(String(text.suffix(2))).foregroundStyle(.secondary) }
                Spacer()
                timeMenu
            }
            HStack(spacing: 7) {
                ForEach(groups.indices, id: \.self) { i in
                    ClockFlap(number: groups[i], ink: i == 2 ? tile.tint : .white, reduceMotion: reduceMotion)
                }
            }
        }
    }

    func month(_ now: Date) -> some View {
        var cal = Calendar(identifier: .gregorian)
        cal.firstWeekday = 2
        let first = cal.dateInterval(of: .month, for: now)?.start ?? now
        let start = cal.date(byAdding: .month, value: monthDelta, to: first) ?? first
        let count = cal.range(of: .day, in: .month, for: start)?.count ?? 30
        let leading = (cal.component(.weekday, from: start) + 5) % 7
        let key = ClockMath.dayKey(selectedDay)
        return VStack(spacing: 7) {
            HStack {
                Text(start.formatted(.dateTime.month(.wide).year().locale(ClockMath.tr))).font(.title2.bold())
                Spacer()
                button("chevron.left", "Önceki ay") { monthDelta -= 1 }
                Button("Bugün") { monthDelta = 0; selectedDay = now }
                button("chevron.right", "Sonraki ay") { monthDelta += 1 }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 7), spacing: 3) {
                ForEach(["Pt", "Sa", "Ça", "Pe", "Cu", "Ct", "Pa"], id: \.self) { Text($0).font(.caption.bold()).foregroundStyle(.secondary) }
                ForEach(0..<42, id: \.self) { index in
                    let day = index - leading
                    let date = cal.date(byAdding: .day, value: day, to: start) ?? start
                    let selected = cal.isDate(date, inSameDayAs: selectedDay)
                    let today = cal.isDate(date, inSameDayAs: now)
                    Button { selectedDay = date } label: {
                        Text("\(day+1)").font(.system(size: 14, weight: today ? .bold : .regular))
                            .frame(width: 29, height: 29)
                            .background(selected ? tile.tint.opacity(0.4) : .clear, in: Circle())
                            .overlay(Circle().stroke(today ? tile.tint : .clear, lineWidth: 1.5))
                            .overlay(alignment: .bottom) {
                                if !(tile.options[ClockMath.dayKey(date)] ?? "").isEmpty {
                                    Circle().fill(tile.tint).frame(width: 4, height: 4)
                                }
                            }
                    }.opacity((0..<count).contains(day) ? 1 : 0).disabled(!(0..<count).contains(day))
                }
            }
            HStack {
                Text(selectedDay.formatted(.dateTime.day().month(.abbreviated).locale(ClockMath.tr))).font(.callout.bold())
                TextField("Gün notu", text: value(key, "")).textFieldStyle(.roundedBorder).widgetInput()
                ClockAgenda(date: selectedDay, preview: tile.isPreview)
            }
        }.lineLimit(1)
    }

    func words(_ now: Date) -> some View {
        let hours = ["TWELVE", "ONE", "TWO", "THREE", "FOUR", "FIVE", "SIX", "SEVEN", "EIGHT", "NINE", "TEN", "ELEVEN"]
        let minute = Calendar.current.component(.minute, from: now)
        let m = minute / 5
        let h = (Calendar.current.component(.hour, from: now) + (m > 6 ? 1 : 0)) % 12
        let rows = [
            ["IT","IS","TWENTY"],
            ["TEN","FIVE","HALF"],
            ["QUARTER","MINUTES"],
            ["PAST","TO"],
            ["ONE","TWO","THREE"],
            ["FOUR","FIVE","SIX"],
            ["SEVEN","EIGHT"],
            ["NINE","TEN"],
            ["ELEVEN","TWELVE"],
            ["O’CLOCK"]
        ]
        let mins = [0,5,10,15,20,25,30,25,20,15,10,5][m]
        let phrase = ["IT", "IS", mins == 5 || mins == 25 ? "FIVE" : "", mins == 10 ? "TEN" : "",
                      mins == 15 ? "QUARTER" : "", mins == 30 ? "HALF" : "", mins >= 20 && mins < 30 ? "TWENTY" : "",
                      [5,10,20,25].contains(mins) ? "MINUTES" : "", m == 0 ? "" : (m > 6 ? "TO" : "PAST")]
        return VStack(spacing: 7) {
            ForEach(rows.indices, id: \.self) { row in
                HStack(spacing: 15) {
                    ForEach(rows[row], id: \.self) { word in
                        let lit = row < 4 ? phrase.contains(word) : (row == 9 ? m == 0 : hours[h] == word)
                        Text(word).kerning(3).font(.system(size: 17, weight: .heavy, design: .monospaced))
                            .foregroundStyle(lit ? .primary : Color.primary.opacity(0.16))
                            .animation(reduceMotion ? nil : .easeInOut(duration: 0.4), value: lit)
                    }
                }
            }
            HStack(spacing: 10) {
                ForEach(0..<4) { i in Circle().fill(i < minute % 5 ? tile.tint : Color.primary.opacity(0.16)).frame(width: 6, height: 6) }
            }.padding(.top, 4)
        }
    }

    func world(_ now: Date) -> some View {
        let cities = (tile.options["zones"] ?? "Europe/Istanbul,Europe/London,America/New_York,Asia/Tokyo")
            .components(separatedBy: ",").filter { TimeZone(identifier: $0) != nil }
        return VStack(spacing: 7) {
            HStack {
                Label("Dünya saati", systemImage: "globe").font(.headline)
                Spacer()
                Menu {
                    ForEach(["Africa", "America", "Asia", "Atlantic", "Australia", "Europe", "Indian", "Pacific"], id: \.self) { region in
                        Menu(region) {
                            ForEach(TimeZone.knownTimeZoneIdentifiers.filter { $0.hasPrefix(region + "/") }, id: \.self) { zone in
                                Button(zone.replacingOccurrences(of: "_", with: " ")) {
                                    tile.options["zones"] = (cities + [zone]).joined(separator: ",")
                                }.disabled(cities.contains(zone))
                            }
                        }
                    }
                } label: { Image(systemName: "plus.circle.fill").font(.title3) }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().disabled(cities.count >= 12)
            }
            ScrollView {
                VStack(spacing: 8) {
                    ForEach(cities, id: \.self) { code in
                        let zone = TimeZone(identifier: code) ?? .current
                        let difference = (zone.secondsFromGMT(for: now) - TimeZone.current.secondsFromGMT(for: now)) / 60
                        let delta = String(format: "%@%d:%02d", difference < 0 ? "−" : "+", abs(difference)/60, abs(difference)%60)
                        HStack(spacing: 10) {
                            ClockDial(date: now, accent: tile.tint, seconds: false, zone: zone).frame(width: 46, height: 46)
                            VStack(alignment: .leading) {
                                Text(String(code.split(separator: "/").last ?? "").replacingOccurrences(of: "_", with: " "))
                                    .font(.headline).lineLimit(1)
                                Text(difference == 0 ? "Aynı saat" : delta).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(time(now, zone: zone)).font(.title2.bold()).monospacedDigit()
                            button("minus", "Kaldır") { tile.options["zones"] = cities.filter { $0 != code }.joined(separator: ",") }
                                .disabled(cities.count == 1)
                        }.padding(.vertical, 4)
                    }
                }
            }
        }
    }
}

private struct ClockDial: View {
    let date: Date
    let accent: Color
    let seconds: Bool
    var zone: TimeZone = .autoupdatingCurrent
    var body: some View {
        Canvas { context, size in
            let r = min(size.width,size.height) * 0.5
            context.translateBy(x: size.width/2, y: size.height/2)
            func point(_ fraction: Double, _ factor: Double) -> CGPoint {
                CGPoint(x: sin(fraction * 2 * .pi) * factor * r, y: -cos(fraction * 2 * .pi) * factor * r)
            }
            func line(_ fraction: Double, _ start: Double, _ end: Double, _ color: Color, _ width: Double) {
                var path = Path()
                path.move(to: point(fraction,start))
                path.addLine(to: point(fraction,end))
                context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round))
            }
            let disk = Path(ellipseIn: CGRect(x: -r, y: -r, width: 2*r, height: 2*r))
            context.fill(disk, with: .color(.primary.opacity(0.06)))
            for i in 0..<60 where i % 5 == 0 || r > 30 {
                let major = i % 5 == 0
                line(Double(i)/60, major ? 0.8 : 0.9, 0.93, .primary.opacity(major ? 0.75 : 0.3), major ? max(1, r*0.04) : 1)
            }
            var cal = Calendar.current
            cal.timeZone = zone
            let second = Double(cal.component(.second, from: date))/60
            let minute = (Double(cal.component(.minute, from: date)) + (seconds ? second : 0))/60
            let hour = (Double(cal.component(.hour, from: date)) + minute)/12
            line(hour, -0.05, 0.5, .primary, r*0.08)
            line(minute, -0.09, 0.73, .primary, r*0.06)
            if seconds { line(second, -0.15, 0.89, accent, 1.6) }
            context.fill(Path(ellipseIn: CGRect(x: -2.5,y: -2.5,width: 5,height: 5)), with: .color(accent))
        }
    }
}

private struct ClockFlap: View {
    let number: String
    let ink: Color
    let reduceMotion: Bool
    @State private var previous = ""
    @State private var progress: Double = 1

    private func face(_ text: String) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 13)
                .fill(.linearGradient(colors: [Color(white: 0.16), Color(white: 0.04)], startPoint: .top, endPoint: .bottom))
            Text(text).font(.system(size: 62, weight: .bold, design: .rounded)).monospacedDigit().foregroundStyle(ink)
        }
    }

    private func half(_ text: String, top: Bool) -> some View {
        face(text).mask {
            GeometryReader { proxy in
                Rectangle().frame(height: proxy.size.height / 2).offset(y: top ? 0 : proxy.size.height / 2)
            }
        }
    }

    var body: some View {
        ZStack {
            half(number, top: true)
            half(previous.isEmpty ? number : previous, top: false)
            half(previous.isEmpty ? number : previous, top: true)
                .rotation3DEffect(.degrees(-90 * progress), axis: (x: 1, y: 0, z: 0))
                .animation(reduceMotion ? nil : .easeIn(duration: 0.14), value: progress)
            half(number, top: false)
                .rotation3DEffect(.degrees(90 * (1-progress)), axis: (x: 1, y: 0, z: 0))
                .animation(reduceMotion ? nil : .easeOut(duration: 0.16).delay(0.14), value: progress)
            Rectangle().fill(.black.opacity(0.65)).frame(height: 2)
        }.onChange(of: number) { old, _ in
            guard !reduceMotion else { return }
            var instant = Transaction(animation: nil)
            instant.disablesAnimations = true
            withTransaction(instant) {
                previous = old
                progress = 0
            }
            DispatchQueue.main.async { progress = 1 }
        }.accessibilityElement(children: .ignore).accessibilityLabel(number)
    }
}

enum ClockInk {
    static var locale:Locale {OrbitFormat.current.locale}
    private static func ink(_ dark:Int,_ light:Int)->Color {
        Color(nsColor:NSColor(name:nil){appearance in
            let n=appearance.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua ? dark:light
            return NSColor(srgbRed:CGFloat(n>>16)/255,green:CGFloat(n>>8&255)/255,blue:CGFloat(n&255)/255,alpha:1)
        })
    }
    static let black=ink(0x090b10,0xffffff),white=ink(0xf7f9fc,0x151920),gray=ink(0xbbc2cf,0x505969)
    static let plate=ink(0x20232a,0xebedf1),track=ink(0x343844,0xc6cad2),mint=ink(0x91f5d2,0x096b58)
    static let ember=ink(0xff8661,0xbd431f),gold=ink(0xffce74,0x996010),ice=ink(0x65e7e1,0x006d72)
    static let violet=ink(0xc0a8ff,0x6b42b9),lime=ink(0xc3ef78,0x486d09),pink=ink(0xff96be,0xb23a70)
    static func percent(_ value:Double)->String {
        let tenths=min(999,Int((min(1,max(0,value))*1000).rounded()))
        return OrbitFormat.current.percent(Double(tenths)/10,digits:tenths%10==0 ? 0:1)
    }
    static func duration(_ minutes:Int)->String {
        OrbitFormat.current.duration(minutes:minutes)
    }
}

struct ClockPressure:ButtonStyle {
    @Environment(\.accessibilityReduceMotion) var reduced
    @Environment(\.isEnabled) var enabled
    func makeBody(configuration:Configuration)->some View {
        configuration.label.opacity(!enabled ? 0.42:configuration.isPressed ? 0.74:1)
            .scaleEffect(configuration.isPressed && !reduced ? 0.94:1)
            .animation(reduced ? nil:.easeOut(duration:0.09),value:configuration.isPressed)
    }
}
