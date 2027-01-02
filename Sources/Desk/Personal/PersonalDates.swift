import SwiftUI

/// The day that somebody chose in the monthly calendar. It counts for the day of the choice. On the next one the
/// card follows today again, which may be in another month.
enum PersonalMonthChoice {
    private static let day = "pSelection", made = "pSelectionDay"

    /// A day keeps its name in every time zone. An instant does not.
    private static func text(_ date: Date, _ calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
    private static func date(_ raw: String, _ calendar: Calendar) -> Date? {
        // Earlier builds kept the instant at which the day began.
        if let stamp = ClockMath.timestamp(raw) { return Date(timeIntervalSince1970: stamp) }
        let parts = raw.split(separator: "-").compactMap { Int($0) }
        guard raw.utf8.count == 10, parts.count == 3,
              let date = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])),
              text(date, calendar) == raw else { return nil }
        return date
    }
    static func read(_ options: [String:String], today: Date, calendar: Calendar) -> Date? {
        guard let raw = options[day], (options[made] ?? text(today, calendar)) == text(today, calendar) else { return nil }
        return date(raw, calendar)
    }
    static func write(_ date: Date?, _ options: inout [String:String], today: Date, calendar: Calendar) {
        let now = text(today, calendar), chosen = date.map { text($0, calendar) }.flatMap { $0 == now ? nil : $0 }
        options[day] = chosen
        options[made] = chosen == nil ? nil : now
    }
    /// An old choice does not say when it was made, so it counts for the day on which it is found.
    static func renew(_ options: inout [String:String], today: Date, calendar: Calendar) -> Bool {
        guard options[day] != nil, options[made] == nil else { return false }
        write(read(options, today: today, calendar: calendar), &options, today: today, calendar: calendar)
        return true
    }
}

struct PersonalDateModel {
    let date: Date
    let target: Date
    let selection: Date
    let calendar: Calendar
    let midnight: DateInterval
    let dayReading: ClockDayReading
    let riverSun: (elevation: Double, angle: Double, night: Bool)?
    var progress: Double { dayReading.fraction }
    let sun: Double
    let arcSymbol: String
    let clock: DateComponents
    let twelve: Bool
    let heading: String
    let format: OrbitFormat
    var english: Bool { format.english }
    private let requestedZone: String

    init(tile: Tile, date: Date) {
        self.init(date: date, preview: tile.isPreview, options: tile.options,
                  place: tile.panel == .day && !tile.isPreview ? tile.desktop?.current.savedPlace : nil,
                  format: .current)
    }

    // Existing non-UI samples use Monday / 24 h, independent of the host.
    init(date: Date, preview: Bool, options: [String:String], place: ForecastPlace? = nil,
         english: Bool = true) {
        let fixed = OrbitFormat(choice: english ? .english : .turkish,
                                region: Locale(identifier: english ? "en_US" : "tr_TR"))
        self.init(date: date, preview: preview, options: options, place: place,
                  format: fixed, referenceDefaults: true)
    }

    init(date: Date, preview: Bool, options: [String:String], place: ForecastPlace? = nil,
         format: OrbitFormat, referenceDefaults: Bool = false) {
        self.format = format
        var cal = Calendar(identifier: .gregorian)
        cal.locale = format.locale
        cal.firstWeekday = referenceDefaults ? 2 : format.firstWeekday
        let zone = options["pZone"] ?? ""
        requestedZone = zone
        cal.timeZone = TimeZone(identifier: zone) ?? (preview ? PersonalSamples.zone : .autoupdatingCurrent)
        calendar = cal
        let now = preview ? PersonalSamples.now : date
        self.date = now
        let override = options["12h"] ?? (referenceDefaults ? "0" : nil)
        twelve = format.usesTwelveHour(override)
        let reading = ClockDayReading(date: now, calendar: cal, twelveHour: override,
                                      town: ClockTowns.day(options).flatMap(ClockTowns.town))
        dayReading = reading
        if !preview, let place, place.isValid {
            let solar = ClockSun(now)
            let height = solar.elevation(place.latitude, place.longitude)
            let events = reading.daylight(place)
            let night = RiverLight.night(at: now, rise: events.rise, set: events.set, elevation: height)
            riverSun = (height, (place.longitude - solar.longitude) * ClockSun.degree, night)
        } else {
            riverSun = nil
        }
        midnight = cal.dateInterval(of: .day, for: now)!
        let reference = preview && cal.timeZone.secondsFromGMT(for: now) == 0
        if reference {
            sun = PersonalSamples.sunPosition
            arcSymbol = "sun.max.fill"
        } else if let place, place.isValid, !preview {
            // Use the UTC day of local solar noon, including either side of the date line.
            let sky = ClockSun(now.addingTimeInterval(place.longitude * 240))
            if let interval = sky.interval(place.latitude, place.longitude), interval.duration > 0, interval.contains(now) {
                sun = min(1, max(0, now.timeIntervalSince(interval.start) / interval.duration))
                arcSymbol = "sun.max.fill"
            } else {
                sun = reading.fraction
                arcSymbol = ClockSun(now).elevation(place.latitude, place.longitude) > 0 ? "sun.max.fill" : "moon.stars.fill"
            }
        } else {
            sun = reading.fraction
            arcSymbol = "clock.fill"
        }
        clock = cal.dateComponents([.hour, .minute, .second], from: now)
        func saved(_ key: String) -> Date? {
            guard let stamp = ClockMath.timestamp(options[key]) else { return nil }
            return Date(timeIntervalSince1970: stamp)
        }
        let end = saved("pTarget") ?? (preview ? PersonalSamples.target : cal.dateInterval(of: .year, for: now)!.end)
        target = end
        heading = Self.heading(options["pHeading"] ?? "", target: end, calendar: cal, english: format.english)
        selection = PersonalMonthChoice.read(options, today: now, calendar: cal) ?? now
    }

    /// A date without a name is only called New Year if it is one. The turn of the
    /// year may have been saved in another time zone.
    static func heading(_ typed: String, target: Date, calendar: Calendar, english: Bool) -> String {
        guard typed.isEmpty else { return typed }
        let turn = calendar.dateInterval(of: .year, for: target.addingTimeInterval(86400))?.start
        if let turn, abs(target.timeIntervalSince(turn)) <= 14 * 3600 { return english ? "New Year" : "Yılbaşı" }
        return english ? "Countdown" : "Geri sayım"
    }

    var remaining: [Int] {
        let total = max(0, Int(ceil(target.timeIntervalSince(date))))
        return [total / 86400, total / 3600 % 24, total / 60 % 60, total % 60]
    }
    var zoneLabel: String? {
        guard !requestedZone.isEmpty else { return nil }
        guard TimeZone(identifier: requestedZone) != nil else { return english ? "Local time" : "Yerel saat" }
        return dayReading.zoneName
    }
    var localTime: String { format.time(date, zone: calendar.timeZone, twelveHour: twelve) }
    var pickerLocale: Locale {
        var components = Locale.Components(languageCode: format.locale.language.languageCode,
                                           languageRegion: format.numberLocale.region)
        components.calendar = .gregorian
        components.firstDayOfWeek = format.numberLocale.firstDayOfWeek
        components.hourCycle = twelve ? .oneToTwelve : .zeroToTwentyThree
        return Locale(components: components)
    }
    var fullDate: String { format.date(date, zone: calendar.timeZone) }
    var weekDay: String { format.date(date, zone: calendar.timeZone, template: "EEEE") }
    var day: Int { calendar.component(.day, from: date) }
    var shortDate: String { format.date(date, zone: calendar.timeZone, template: "d MMM") }
    // Do not report the day complete before the next midnight.
    var percent: Int { dayReading.roundedPercent }
    var percentage: String { format.percent(Double(percent)) }

    // The possessive suffix follows the last *spoken* sound of the number.
    var daySuffix: String {
        if english { return "of the day has passed" }
        let ones = ["ı","i","si","ü","ü","i","sı","si","i","u"]
        let tens = ["ı","u","si","u","ı","si","ı","i","i","ı"]
        let ending = percent%10 == 0 ? tens[percent/10] : ones[percent%10]
        return "’\(ending) geçti"
    }
    var elapsedDay: String {
        english ? "\(percentage) \(daySuffix)" : "Günün \(percentage)\(daySuffix)"
    }

    var minutesLeft: Int { dayReading.remaining }
    var dayLeft: String {
        let h = minutesLeft/60, m = minutesLeft%60
        return english ? "\(h) h \(m) min left" : "\(h) sa \(m) dk kaldı"
    }
    var remainingText: String {
        format.duration(minutes: minutesLeft) + (english ? " left" : " kaldı")
    }
    var targetDay: String {
        format.date(target, zone: calendar.timeZone, template: "d MMM y")
    }
    var digital: String {
        let h = clock.hour ?? 0
        return String(format: "%02d:%02d", twelve ? ((h+11)%12)+1 : h, clock.minute ?? 0)
    }
    var meridiem: String {
        guard twelve else { return "" }
        let morning = (clock.hour ?? 0) < 12
        return english ? (morning ? "AM" : "PM") : (morning ? "ÖÖ" : "ÖS")
    }
    var title: String {
        format.date(selection, zone: calendar.timeZone, template: "MMMM y")
    }
    var columns: [String] {
        let names = calendar.shortStandaloneWeekdaySymbols
        let offset = calendar.firstWeekday - 1
        return Array(names.dropFirst(offset)) + Array(names.prefix(offset))
    }
    var first: Date { calendar.dateInterval(of: .month, for: selection)!.start }
    var firstColumn: Int { (calendar.component(.weekday, from: first) - calendar.firstWeekday + 7) % 7 }
    var weekendColumns: Set<Int> {
        var regional = calendar
        regional.locale = format.numberLocale
        let start = firstColumn
        return Set((0..<7).filter { column in
            guard let day = monthDay(1 + (column - start + 7) % 7) else { return false }
            return regional.isDateInWeekend(day)
        })
    }
    func dayLabel(_ n: Int) -> String {
        guard let day = monthDay(n) else { return "" }
        return format.date(day, zone: calendar.timeZone, template: "d MMMM y")
    }
    var days: Int { calendar.range(of: .day, in: .month, for: first)!.count }
    var selectedDay: Int { calendar.component(.day, from: selection) }
    var todayInMonth: Int? { calendar.isDate(selection, equalTo: date, toGranularity: .month) ? day : nil }
    func monthDay(_ n: Int) -> Date? {
        guard (1...days).contains(n) else { return nil }
        return calendar.date(byAdding: .day, value: n-1, to: first)
    }
}

/// Every full minute while the card can be seen. A covered card gets the moment at which it
/// was covered and no other one.
struct DayMinutes: TimelineSchedule, Equatable {
    let running: Bool

    func entries(from start: Date, mode: TimelineScheduleMode) -> AnySequence<Date> {
        guard running else { return AnySequence(CollectionOfOne(start)) }
        let minute = Date(timeIntervalSince1970: (start.timeIntervalSince1970 / 60).rounded(.down) * 60)
        return AnySequence(sequence(first: minute) { $0 + 60 })
    }
}

struct PersonalDates: View {
    @ObservedObject var tile: Tile
    let id: PanelID
    @State private var visible = false
    @State private var suspended = false
    /// The day card was seen once. From then on its river has layers.
    @State private var seen = false
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        Group {
            if id == .day && !tile.isPreview {
                // One view, seen or not. Another one for a covered card would record its river again.
                TimelineView(DayMinutes(running: visible && !suspended)) { time in
                    face(PersonalDateModel(tile: tile, date: time.date))
                }
                .onChange(of: visible && !suspended, initial: true) { _, running in if running { seen = true } }
            } else if tile.isPreview || !visible {
                face(PersonalDateModel(tile: tile, date: .now))
            } else {
                let step = id == .calendar ? 60.0 : 1.0
                let anchor = (Date.now.timeIntervalSince1970 / step).rounded(.down) * step
                TimelineView(.periodic(from: Date(timeIntervalSince1970: anchor), by: step)) { time in
                    face(PersonalDateModel(tile: tile, date: time.date))
                }
            }
        }
        .background {
            if !tile.isPreview {
                MeterVisibility(visible: $visible).accessibilityHidden(true)
                if id == .day {
                    Color.clear.onReceive(MeterPowerGate.shared.$suspended) { suspended = $0 }
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
            }
        }
        .onAppear {
            if !tile.isPreview && id == .countdown && ClockMath.timestamp(tile.options["pTarget"]) == nil {
                let target = PersonalDateModel(tile: tile, date: .now).target
                tile.options["pTarget"] = String(target.timeIntervalSince1970)
            }
            if !tile.isPreview && id == .calendar {
                var options = tile.options
                let date = PersonalDateModel(tile: tile, date: .now)
                if PersonalMonthChoice.renew(&options, today: date.date, calendar: date.calendar) { tile.options = options }
            }
        }
    }

    @ViewBuilder private func face(_ date: PersonalDateModel) -> some View {
        switch id {
        case .countdown:
            PersonalCountdownFace(date: date, reduced: reduced || tile.isPreview)
        case .clock:
            PersonalTimeFace(date: date, reduced: reduced || tile.isPreview)
        case .day:
            PersonalDayPanel(tile: tile, date: date, reduced: reduced || tile.isPreview, seen: seen && !tile.isPreview, paused: !visible || suspended)
        case .calendar:
            PersonalMonthFace(date: date, reduced: reduced || tile.isPreview) { value in
                guard !tile.isPreview else { return }
                PersonalMonthChoice.write(value, &tile.options, today: .now, calendar: date.calendar)
            }
        default:
            EmptyView()
        }
    }

}

private struct PersonalMonthFace: View {
    let date: PersonalDateModel
    let reduced: Bool
    let select: (Date) -> Void
    private let lilac = Color.rgb(0xc4b3ff)
    private let today = Color.rgb(0x76e5ed)

    private func command(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 12, weight: .semibold))
                .frame(width: 26, height: 26).contentShape(Rectangle())
        }
        .buttonStyle(.plain).help(label).accessibilityLabel(label)
    }
    /// The name of the month is the way back to today.
    private var heading: some View {
        Button { select(.now) } label: {
            HStack(spacing: 6) {
                Text(date.title).font(.system(size: 17, weight: .bold)).minimumScaleFactor(0.78)
                // Nothing in another month says where today is.
                if date.todayInMonth == nil { Image(systemName: "arrow.uturn.backward").font(.system(size: 11, weight: .semibold)) }
            }.frame(maxWidth: .infinity, alignment: .leading).frame(height: 26).contentShape(Rectangle())
        }
        .buttonStyle(.plain).help(orbitText("Bugüne dön","Back to today"))
        .accessibilityLabel(date.title + ", " + orbitText("bugüne dön","back to today")).accessibilityAddTraits(.isHeader)
    }

    var body: some View {
        let columns = date.columns
        let weekend = date.weekendColumns
        let selected = date.selectedDay, current = date.todayInMonth
        let start = date.firstColumn, count = date.days
        let rows = (start + count + 6) / 7
        let step = 166.0 / CGFloat(rows)
        ZStack(alignment: .topLeading) {
            HStack(spacing: 1) {
                heading
                command("chevron.left", orbitText("Önceki ay","Previous month")) {
                    if let previous = date.calendar.date(byAdding: .month, value: -1, to: date.selection) { select(previous) }
                }
                command("chevron.right", orbitText("Sonraki ay","Next month")) {
                    if let next = date.calendar.date(byAdding: .month, value: 1, to: date.selection) { select(next) }
                }
            }.frame(width: 222).position(x: 127, y: 26)
            ForEach(0..<7, id: \.self) { column in
                Text(columns[column])
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(weekend.contains(column) ? lilac : .white.opacity(0.78))
                    .position(x: 30 + CGFloat(column)*32, y: 56)
                    .accessibilityHidden(true)
            }
            ForEach(1..<(count+1), id: \.self) { n in
                let slot = start+n-1
                let chosen = n == selected, isToday = n == current
                Button {
                    if let value = date.monthDay(n) { select(value) }
                } label: {
                    Text(date.format.number(Double(n)))
                        .font(.system(size: 14, weight: chosen || isToday ? .bold : .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(chosen ? .black : isToday ? today : weekend.contains(slot % 7) ? lilac : .white)
                        .frame(width: 31, height: min(step, 31))
                        .background {
                            if chosen {
                                Circle().fill(LinearGradient(colors: [today, lilac], startPoint: .topLeading, endPoint: .bottomTrailing))
                                    .frame(width: 26, height: 26)
                            } else if isToday {
                                Circle().strokeBorder(today, lineWidth: 1.4).frame(width: 25, height: 25)
                            }
                        }.contentShape(Rectangle())
                }.buttonStyle(.plain)
                .accessibilityLabel(date.dayLabel(n) + (isToday ? orbitText(", bugün",", today") : ""))
                .accessibilityAddTraits(chosen ? .isSelected : [])
                .position(x: 30 + CGFloat(slot%7)*32, y: 70 + (CGFloat(slot/7)+0.5)*step)
            }
        }
        .frame(width: 252, height: 252)
        .animation(reduced ? nil : .easeInOut(duration: 0.16), value: date.selection)
    }
}
