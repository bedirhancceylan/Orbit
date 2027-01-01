import SwiftUI

struct PersonalTimeFace: View {
    let date: PersonalDateModel
    let reduced: Bool

    // Keep the smaller period marker in its localized position (ÖS 2:05 / 2:05 PM).
    private var displayClock: AttributedString {
        var text = AttributedString(date.localTime)
        if date.twelve, let marker = text.range(of: date.meridiem) {
            text[marker].font = Font.system(size: 11, weight: .bold)
        }
        return text
    }

    var body: some View {
        let city = date.zoneLabel
        HStack(spacing: 13) {
            PersonalTick(date: date, reduced: reduced)
                .id(date.calendar.timeZone.secondsFromGMT(for: date.date))
                .frame(width: 96, height: 96)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(city ?? date.weekDay).font(.system(size: 13, weight: .semibold))
                    .lineLimit(1).minimumScaleFactor(0.78).foregroundStyle(Color.rgb(0x97e8fa))
                Text(displayClock).font(.system(size: 32, weight: .bold, design: .rounded))
                    .lineLimit(1).monospacedDigit().minimumScaleFactor(0.78)
                Text(city == nil ? date.shortDate : date.format.date(date.date, zone: date.calendar.timeZone, template: "EEE d MMM"))
                    .font(.system(size: 13.5, weight: .medium)).opacity(0.85)
                    .lineLimit(1).minimumScaleFactor(0.78)
            }
            .frame(width: 116, height: 93, alignment: .leading)
        }
        .frame(width:WidgetSize.wide.sheet.width,height:WidgetSize.wide.sheet.height)
        .accessibilityElement(children: .combine)
    }
}

/// The periodic clock already suspends when hidden. Only smooth adjacent
/// seconds. On wake, clock corrections or a UTC offset change, snap to now.
struct PersonalTick: View {
    let date: PersonalDateModel
    let reduced: Bool
    static func advances(from old: TimeInterval?, to new: TimeInterval) -> Bool {
        guard let old, old.isFinite, new.isFinite else { return false }
        return new - old == 1
    }

    var body: some View {
        let now = floor(date.date.timeIntervalSinceReferenceDate)
        ZStack {
            PersonalPlate()
            if reduced { PersonalDial(parts: date.clock) } else { PersonalHands(parts: date.clock, second: now) }
        }
    }
}

/// Everything of the dial that never moves. It is painted once.
private struct PersonalPlate: View {
    var body: some View {
        Canvas { context, size in
            let c = size.width/2
            let plate = Path(ellipseIn: CGRect(origin: .zero, size: size).insetBy(dx: 1, dy: 1))
            let depth = Gradient(colors: [Color.rgb(0x2b3d5c), .rgb(0x141c34), .rgb(0x0e1120)])
            context.fill(plate, with: .radialGradient(depth, center: CGPoint(x: c-16, y: c-14),
                                                       startRadius: 1, endRadius: 68))
            context.stroke(plate, with: .color(.white.opacity(0.19)), lineWidth: 1.1)
            for i in 0..<60 {
                let major = i.isMultiple(of: 5), angle = 2 * .pi * Double(i)/60
                let tint: Color = i == 0 ? PersonalHands.amber : major ? .white : .white.opacity(0.52)
                func end(_ radius: CGFloat) -> CGPoint { CGPoint(x: c + sin(angle)*radius, y: c - cos(angle)*radius) }
                var mark = Path()
                mark.move(to: end(major ? 35 : 39.5))
                mark.addLine(to: end(42))
                context.stroke(mark, with: .color(tint), style: StrokeStyle(lineWidth: major ? 2.3 : 0.85, lineCap: .round))
            }
        }
    }
}

/// The hands at one whole second, for a clock that does not move between two of them.
private struct PersonalDial: View {
    let parts: DateComponents

    var body: some View {
        Canvas { context, size in
            let c = size.width/2
            let center = CGPoint(x: c,y: c)
            let seconds = Double(parts.second ?? 0)
            let minutes = Double(parts.minute ?? 0) + seconds/60
            let hours = Double(parts.hour ?? 0)*5 + minutes/12
            let mint = PersonalHands.mint
            let amber = PersonalHands.amber
            var orbit = Path()
            orbit.addArc(center: center, radius: c-1.5, startAngle: .degrees(-90),
                         endAngle: .degrees(seconds*6-90), clockwise: false)
            context.stroke(orbit, with: .linearGradient(Gradient(colors: [PersonalHands.violet,mint]),
                                                         startPoint: .zero, endPoint: CGPoint(x: c*2, y: c*2)),
                           style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
            func end(_ mark: Double, _ radius: CGFloat) -> CGPoint {
                let angle = 2 * .pi * mark/60
                return CGPoint(x: c + sin(angle)*radius, y: c - cos(angle)*radius)
            }
            func line(_ a: CGPoint, _ b: CGPoint, _ color: Color, _ width: CGFloat) {
                var path = Path()
                path.move(to: a)
                path.addLine(to: b)
                context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round))
            }
            line(center, end(hours,23), .white, 4.25)
            line(center, end(minutes,34), mint, 2.8)
            line(end(seconds,-8), end(seconds,37), amber, 1.35)
            context.fill(Path(ellipseIn: CGRect(x: c-4,y: c-4,width: 8,height: 8)), with: .color(amber))
            context.fill(Path(ellipseIn: CGRect(x: c-1.8,y: c-1.8,width: 3.6,height: 3.6)), with: .color(.black))
        }
    }
}

struct PersonalCountdownFace: View {
    let date: PersonalDateModel
    let reduced: Bool
    private let colors = [Color.rgb(0xd0acff), Color.rgb(0x7fdef6), Color.rgb(0xffbc77)]

    private func units(_ values: [Int]) -> [String] {
        if !date.english { return ["gün","saat","dakika","saniye"] }
        return zip(values, ["day","hour","minute","second"]).map { n, unit in n == 1 ? unit : unit+"s" }
    }

    var body: some View {
        let counts = date.remaining
        let names = units(counts)
        let finished = date.date >= date.target
        HStack(spacing: 18) {
            ZStack {
                // The outer, middle and inner tracks show the hours, minutes
                // and seconds respectively. No start date is fabricated.
                ForEach(0..<3, id: \.self) { i in
                    let edge = 124.0-13*Double(i)
                    let fraction = Double(counts[i+1]) / (i == 0 ? 24.0 : 60.0)
                    Circle().stroke(colors[i].opacity(0.17), lineWidth: 4.4)
                        .frame(width: edge, height: edge)
                    Circle().trim(from: 0, to: finished ? 1 : fraction)
                        .stroke(colors[i], style: StrokeStyle(lineWidth: 4.4, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .frame(width: edge, height: edge)
                        .animation(reduced || counts[i+1] == (i == 0 ? 23 : 59) ? nil : .easeOut(duration: 0.19),
                                   value: counts[i+1])
                }
                if finished {
                    Image(systemName: "checkmark").font(.system(size: 32, weight: .bold)).foregroundStyle(colors[1])
                } else {
                    VStack(spacing: -2) {
                        Text(String(counts[0])).monospacedDigit()
                            .font(.system(size: 36, weight: .bold, design: .rounded))
                            .minimumScaleFactor(0.39).frame(width: 78)
                        Text(names[0]).font(.system(size: 13, weight: .medium)).opacity(0.85)
                    }
                }
            }
            .frame(width: 128, height: 128)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(finished ? orbitText("Süre doldu","Countdown complete") : "\(counts[0]) \(names[0])")
            VStack(alignment: .leading, spacing: 5) {
                Text(date.heading)
                    .font(.system(size: 17, weight: .semibold))
                    .lineLimit(1).minimumScaleFactor(0.75).help(date.heading)
                VStack(spacing: 1) {
                    ForEach(0..<3, id: \.self) { i in
                        HStack(spacing: 6) {
                            Circle().fill(colors[i]).frame(width: 6, height: 6)
                            Text(names[i+1]).font(.system(size: 13.5, weight: .medium)).opacity(0.85)
                            Spacer(minLength: 0)
                            RollingDigits(text: String(format: "%02d",counts[i+1]), height: 24, still: reduced)
                                .font(.system(size: 20, weight: .semibold, design: .rounded)).monospacedDigit()
                        }
                        .frame(height: 26)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(counts[i+1]) \(names[i+1])")
                    }
                }
                Text(date.targetDay).font(.system(size: 13, weight: .medium))
                    .lineLimit(1).minimumScaleFactor(0.8).opacity(0.85)
            }
        }
        .padding(.horizontal, 20)
        .frame(width: WidgetSize.width, height: WidgetSize.wide.height)
    }
}
