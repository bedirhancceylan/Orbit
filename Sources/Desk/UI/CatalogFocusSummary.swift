import SwiftUI

/// A fixed example for the detail panel. No Tile, player, scheduler, document
/// or connected device is initialized. The panel owns clipping and interaction.
struct CatalogFocusSummary: View {
    let entry: CatalogEntry

    static func supports(_ entry: CatalogEntry) -> Bool {
        switch entry {
        case .tool(.music), .tool(.concert), .tool(.map), .tool(.moon), .tool(.sun),
             .ink(.tasks), .ink(.study), .ink(.timer), .ink(.music),
             .ink(.shelf), .ink(.gap), .ink(.lens), .ink(.overlap):
            return true
        default: return false
        }
    }

    @Environment(\.catalogPulse) private var accent
    private typealias C = InkColor
    private let muted = C.hex(0xBBC2CF)
    private let mint = C.hex(0x7CF2C4)
    private let amber = C.hex(0xFFD779)
    private let rose = C.hex(0xFF839D)
    private var format: OrbitFormat { .current }

    var body: some View {
        GeometryReader { proxy in
            result(width: proxy.size.width - 40)
                .frame(width: proxy.size.width - 40, height: proxy.size.height - 30)
                .padding(.horizontal, 20).padding(.vertical, 15)
        }
        .foregroundStyle(Color.white)
        .background(C.hex(0x0A0C10))
        .environment(\.colorScheme, .dark)
    }

    @ViewBuilder private func result(width: CGFloat) -> some View {
        switch entry {
        case .tool(.music): music(width, vinyl: false)
        case .tool(.concert): stage
        case .tool(.map): map
        case .tool(.moon): moon
        case .tool(.sun): sun
        case .ink(.tasks): tasks
        case .ink(.study): countdown(width, study: true)
        case .ink(.timer): countdown(width, study: false)
        case .ink(.music): music(width, vinyl: true)
        case .ink(.shelf): shelf
        case .ink(.gap): gap
        case .ink(.lens): lens
        case .ink(.overlap): overlap
        default: EmptyView()
        }
    }

    // MARK: - Music

    private var track: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("Sunlit").font(.system(size: 26, weight: .semibold))
            Text("Mira West").font(.system(size: 17, weight: .medium)).foregroundStyle(muted)
        }.lineLimit(1)
    }

    private func music(_ width: CGFloat, vinyl: Bool) -> some View {
        let edge = min(vinyl ? 136 : 124, width - 128)
        let progress = 76.0 / 209
        return HStack(spacing: 16) {
            if vinyl {
                Canvas { ctx, size in
                    InkArtwork.vinyl(&ctx, in: CGRect(origin: .zero, size: size),
                                     time: 0.65, progress: progress, playing: true)
                }.frame(width: edge, height: edge)
            } else {
                PlayerSleeve().frame(width: edge, height: edge)
                    .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
            }
            VStack(alignment: .leading, spacing: 0) {
                track
                GeometryReader { bounds in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.white.opacity(0.24))
                        Capsule().fill(vinyl ? C.red : C.hex(0xFFAF91))
                            .frame(width: bounds.size.width * progress)
                    }
                }.frame(height: 4).padding(.top, 18)
                HStack {
                    Text("1:16")
                    Spacer()
                    Text("3:29").foregroundStyle(muted)
                }.font(.system(size: 14, weight: .medium)).monospacedDigit().padding(.top, 6)
            }
        }
    }

    private var stage: some View {
        HStack(spacing: 13) {
            Canvas { ctx, size in
                let ratio = size.width / 182
                ctx.translateBy(x: size.width / 2 - 105 * ratio, y: size.height / 2 - 84 * ratio)
                ctx.scaleBy(x: ratio, y: ratio)
                SummarySpeakers(context: ctx).pair(0)
            }
            track.frame(width: 92, alignment: .leading)
        }
    }

    // MARK: - One local instant per scene

    private static let istanbul = ClockPlace("İstanbul", "Europe/Istanbul", 41.01, 28.98)
    private static let newYork = ClockPlace("New York", "America/New_York", 40.71, -74.01)
    // December 30, 2026, 05:39 in Istanbul. No dependency on the machine's zone.
    private static let citySample = Date(timeIntervalSince1970: 1_798_598_340)

    private func cityClock(_ city: ClockPlace, previous: Bool) -> some View {
        VStack(alignment: previous ? .trailing : .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(city.title).font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(previous ? rose : mint)
                if previous {
                    Text(orbitText("Önceki gün", "Previous day"))
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(muted)
                }
            }
            Text(format.time(Self.citySample, zone: city.zone))
                .font(.system(size: 19, weight: .semibold)).monospacedDigit()
        }.lineLimit(1)
    }

    private var map: some View {
        VStack(spacing: 5) {
            SummaryEarth(sky: ClockSun(Self.citySample),
                         places: [Self.istanbul, Self.newYork], accent: C.hex(0x65E7E1))
                .frame(height: 88)
                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
            HStack(spacing: 3) {
                cityClock(Self.istanbul, previous: false)
                Spacer(minLength: 1)
                cityClock(Self.newYork, previous: true)
            }
        }
    }

    // Keep the catalogue's waning gibbous view. The next new and full moons
    // share the illustration's reference day and Istanbul time zone.
    private static let lunarInstant = CatalogMoonExample.instant
    private static let phase = CatalogMoonExample.phase
    private static let upcomingNew = ClockMoon.next(0, after: lunarInstant)
    private static let upcomingFull = ClockMoon.next(0.5, after: lunarInstant)

    private func lunarEvent(_ title: String, _ instant: Date) -> some View {
        HStack {
            Text(title).foregroundStyle(muted)
            Spacer()
            Text(format.date(instant, zone: Self.istanbul.zone, template: "d MMMM"))
        }.font(.system(size: 14, weight: .medium)).lineLimit(1)
    }

    private var moon: some View {
        let light = CatalogMoonExample.illuminated
        return VStack(spacing: 9) {
            HStack(spacing: 15) {
                SummaryMoon(fraction: Self.phase, south: false)
                    .frame(width: 79, height: 79)
                VStack(alignment: .leading, spacing: 4) {
                    Text(Self.istanbul.title)
                        .font(.system(size: 15, weight: .semibold)).foregroundStyle(C.violet)
                    Text(orbitText("Küçülen şişkin ay", "Waning gibbous"))
                        .font(.system(size: 18, weight: .semibold))
                    Text(format.percent(light, digits: 1) + orbitText(" aydınlık", " illuminated"))
                        .font(.system(size: 14, weight: .medium)).foregroundStyle(muted)
                }.lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            }
            VStack(spacing: 5) {
                lunarEvent(orbitText("Yeni ay", "New moon"), Self.upcomingNew)
                lunarEvent(orbitText("Dolunay", "Full moon"), Self.upcomingFull)
            }
        }
    }

    private static let solar: (day: ClockSolarDisplay, dawn: DateInterval, dusk: DateInterval)? = {
        let city = istanbul
        guard let noon = city.calendar.date(bySettingHour: 12, minute: 0, second: 0, of: citySample) else { return nil }
        let sky = ClockSun(noon + city.lon * 240)
        guard let daylight = sky.interval(city.lat, city.lon),
              let high = sky.interval(city.lat, city.lon, altitude: 6),
              let low = sky.interval(city.lat, city.lon, altitude: -4) else { return nil }
        return (ClockSolarDisplay(daylight),
                DateInterval(start: ClockSolarDisplay.rounded(low.start), end: ClockSolarDisplay.rounded(high.start)),
                DateInterval(start: ClockSolarDisplay.rounded(high.end), end: ClockSolarDisplay.rounded(low.end)))
    }()

    @ViewBuilder private var sun: some View {
        if let values = Self.solar {
            let city = Self.istanbul
            let zone = OverlapPair().left
            VStack(spacing: 1) {
                HStack {
                    Text(city.title).font(.system(size: 18, weight: .semibold))
                    Spacer()
                    Text(format.duration(minutes: values.day.minutes)).foregroundStyle(amber)
                        .font(.system(size: 18, weight: .semibold))
                }
                ClockArc(fraction: 0.5, solar: true).frame(height: 52)
                HStack {
                    Text(format.time(values.day.start, zone: city.zone))
                    Spacer()
                    Text(format.time(values.day.end, zone: city.zone))
                }.font(.system(size: 19, weight: .semibold))
                Text(orbitText("Altın saatler", "Golden hours"))
                    .font(.system(size: 13, weight: .medium)).foregroundStyle(muted)
                HStack {
                    Text(zone.timeRange(values.dawn))
                    Spacer()
                    Text(zone.timeRange(values.dusk))
                }.font(.system(size: 14, weight: .medium)).foregroundStyle(amber)
            }.lineLimit(1).monospacedDigit()
        }
    }

    // MARK: - Work

    @ViewBuilder private var tasks: some View {
        if case let .tasks(items) = InkDesign.tasks.sample {
            let shades = [C.hex(0xC3B1FF), C.hex(0xFFAC70), C.hex(0xABCFD3)]
            let done = items.filter(\.done).count
            VStack(spacing: 3) {
                ForEach(items.indices, id: \.self) { id in
                    let task = items[id]
                    HStack(spacing: 11) {
                        book(shades[id % shades.count], task.done)
                        Text(task.title)
                            .font(.system(size: 18, weight: .medium))
                            .foregroundStyle(task.done ? muted : .white)
                            .strikethrough(task.done)
                        Spacer(minLength: 0)
                    }.frame(height: 31)
                }
                Rectangle().fill(.white.opacity(0.15)).frame(height: 1).padding(.vertical, 4)
                HStack(spacing: 5) {
                    Text(orbitText("Bir görevden odak başlatabilirsin.", "Start a session from a task."))
                        .font(.system(size: 12.5, weight: .medium)).foregroundStyle(muted)
                    Spacer(minLength: 0)
                    Text("\(done) / \(items.count)")
                        .font(.system(size: 15, weight: .semibold)).foregroundStyle(mint)
                }
            }.lineLimit(1)
        }
    }

    private func countdown(_ width: CGFloat, study: Bool) -> some View {
        let left = 876.0
        let total = 1500.0
        let fraction = left / total
        let diameter = min(136, width - 124)
        return HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 5) {
                if study {
                    Text(orbitText("Fizik", "Physics"))
                        .font(.system(size: 20, weight: .semibold)).foregroundStyle(C.lime)
                } else if !format.english {
                    Text("25 dakikadan").font(.system(size: 17, weight: .medium))
                        .foregroundStyle(C.orange)
                }
                Text("14:36").font(.system(size: 40, weight: .semibold)).tracking(-1.1).monospacedDigit()
                Text(study ? orbitText("kaldı", "left") : orbitText("kaldı", "left of 25 min"))
                    .font(.system(size: 17, weight: .medium)).foregroundStyle(!study && format.english ? C.orange : muted)
            }.lineLimit(1)
            Spacer(minLength: 0)
            Canvas { ctx, size in
                if study {
                    let progress = 1 - fraction
                    // CatalogInkArt normalizes the growing silhouette so that the
                    // edge of the still plant stays clear of the reading.
                    func smooth(_ value: Double) -> Double {
                        let t = min(1, max(0, value))
                        return t * t * (3 - 2 * t)
                    }
                    let bud = 0.33 + 0.645 * smooth(progress / 0.69) + 0.025 * progress
                    let radius = bud * (0.70 + 0.30 * smooth((progress - 0.345) / 0.324))
                    let scale = size.width / 136 * (0.78 + 0.22 * progress) / radius
                    let rect = CGRect(x: size.width / 2 - 73 * scale, y: size.height / 2 - 75 * scale,
                                      width: 146 * scale, height: 150 * scale)
                    InkArtwork.bloom(&ctx, in: rect, time: 0.65 + 0.48 * Double(accent), progress: progress)
                } else {
                    let scale = size.width / 138
                    ctx.translateBy(x: size.width / 2 - 232 * scale, y: size.height / 2 - 84 * scale)
                    ctx.scaleBy(x: scale, y: scale)
                    InkDrawing(ctx: ctx, time: 0.65).dial(left: left, fraction: fraction)
                }
            }.frame(width: diameter, height: diameter)
        }
    }

    private var shelf: some View {
        HStack(spacing: 10) {
            SummaryPocket().frame(width: 126)
            VStack(alignment: .leading, spacing: 5) {
                Text("2 / 3").font(.system(size: 17, weight: .semibold)).foregroundStyle(C.blue)
                Text(orbitText("Zirve.heic", "Summit.heic"))
                    .font(.system(size: 18, weight: .semibold)).lineLimit(1)
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var lens: some View {
        CatalogScanResult()
    }

    // MARK: - Time windows

    /// The first 25 minutes contain the selected session, the next five
    /// remain free, and the last two are reserved before the 14:32 class.
    private struct Window {
        static let zone = OverlapPair().left
        // December 29, 14:00 local sample, using the same day as the two cities below.
        static let start = Date(timeIntervalSince1970: 1_798_542_000)
        static let available = 30
        static let study = 25
        static let reserved = 2
        static let duration = available + reserved
        static let finish = start + Double(study * 60)
    }

    private var gap: some View {
        VStack(spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(orbitText("30 dk boş", "30 min free"))
                    .font(.system(size: 22, weight: .semibold))
                Spacer(minLength: 0)
                Text(orbitText("25 dk odak", "25 min focus"))
                    .font(.system(size: 18, weight: .semibold)).foregroundStyle(mint)
            }
            gapTrack
        }.monospacedDigit().lineLimit(1)
    }

    private var gapTrack: some View {
        GeometryReader { bounds in
            let unit = bounds.size.width / CGFloat(Window.duration)
            let end = CGFloat(Window.study) * unit
            let reserve = CGFloat(Window.available) * unit
            Canvas { ctx, size in
                let count = max(1, Int((end / 4.5).rounded()))
                let fill = Gradient(colors: [C.hex(0x4CCDE9), C.hex(0x60F0D1), C.hex(0xBBFFCE)])
                for i in 0..<count {
                    let u = (CGFloat(i) + 0.5) / CGFloat(count)
                    let half = OrbitGapRibbon.halfHeight(at: u, phase: 0.07 + Double(accent) * 0.38, ready: true) * 1.36
                    let bar = CGRect(x: u * end - 1.6, y: 24 - half, width: 3.2, height: 2 * half)
                    ctx.fill(Path(roundedRect: bar, cornerRadius: 1.6),
                             with: .linearGradient(fill, startPoint: .zero, endPoint: CGPoint(x: end, y: 0)))
                }
                let d = InkDrawing(ctx: ctx, time: 0)
                for i in Window.study..<Window.available {
                    d.dot(unit * (CGFloat(i) + 0.5), 24, 1.6, muted)
                }
                let tail = Path(roundedRect: CGRect(x: reserve, y: 12, width: size.width - reserve, height: 24), cornerRadius: 3)
                ctx.fill(tail, with: .color(amber.opacity(0.12)))
                ctx.clip(to: tail)
                let hatch = InkDrawing(ctx: ctx, time: 0)
                for i in -3...3 {
                    let x = reserve + CGFloat(i) * 5
                    hatch.line(x, 36, x + 12, 12, amber, 1.6)
                }
            }
            Text(Window.zone.time(Window.start))
                .font(.system(size: 13, weight: .medium)).foregroundStyle(muted)
                .offset(y: 54)
            Text(Window.zone.time(Window.finish))
                .font(.system(size: 13, weight: .semibold)).foregroundStyle(mint)
                .position(x: end, y: 62)
        }.frame(height: 72)
    }

    private static let instant = Date(timeIntervalSince1970: 1_798_554_600)
    private static let sharedDay = OverlapDay(pair: OverlapPair(), at: instant)
    private static let sharedSlot = sharedDay.firstSlot(length: 30, now: instant)

    private func sharedCity(_ city: OverlapCity, _ slot: DateInterval, tint: Color) -> some View {
        HStack {
            Text(city.title).font(.system(size: 16, weight: .semibold)).foregroundStyle(tint)
            Spacer(minLength: 3)
            Text(city.timeRange(slot)).font(.system(size: 19, weight: .semibold)).monospacedDigit()
        }.lineLimit(1)
    }

    @ViewBuilder private var overlap: some View {
        if let slot = Self.sharedSlot {
            VStack(spacing: 12) {
                sharedCity(Self.sharedDay.pair.left, slot, tint: amber)
                SummarySharedTrack(day: Self.sharedDay, date: slot.start, selection: slot)
                    .frame(height: 51)
                sharedCity(Self.sharedDay.pair.right, slot, tint: mint)
            }
        }
    }

    // Book illustration from CatalogInkArt. Only the artwork changes size.
    private func book(_ color:Color,_ done:Bool)->some View {
        Canvas{ctx,_ in
            ctx.scaleBy(x:0.8,y:0.8)
            ctx.translateBy(x:22,y:18)
            ctx.rotate(by:.degrees(done ? 3:-6))
            let d=InkDrawing(ctx:ctx,time:0)
            d.fill(.init(x:-21,y:-12,width:43,height:28),3,.color(color.opacity(0.65)))
            d.fill(.init(x:-20,y:9,width:41,height:6),2,.color(C.hex(0xeee4d2)))
            for y in [10.5,12.5,14.0] {d.line(-18,y,19,y-0.4,C.hex(0xb6a995),0.6)}
            d.fill(.init(x:-22,y:-15,width:42,height:25),3,.linearGradient(Gradient(colors:[color.mix(with:.white,by:0.4),color]),startPoint:.init(x:-21,y:0),endPoint:.init(x:6,y:0)))
            d.line(-19,-13,-19,8,.white.opacity(0.55),0.8)
            let x=12.0
            d.fill(.init(x:x,y:-3,width:4,height:21),0.6,.color(C.black.opacity(0.58)))
        }.frame(width:37,height:30).accessibilityHidden(true)
    }
}

// The sample speakers from CatalogPersonalArt, without transport controls.
private struct SummarySpeakers {
    var context:GraphicsContext
    func box(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ r:CGFloat,_ tint:Int) {
        context.fill(Path(roundedRect:.init(x:x,y:y,width:w,height:h),cornerRadius:r),with:.color(.rgb(tint)))
    }
    func oval(_ x:CGFloat,_ y:CGFloat,_ a:CGFloat,_ b:CGFloat,_ tint:Int) {
        context.fill(Path(ellipseIn:.init(x:x-a,y:y-b,width:2*a,height:2*b)),with:.color(.rgb(tint)))
    }
    func shape(_ points:[(CGFloat,CGFloat)],_ tint:Int){
        var path=Path()
        for (i,p) in points.enumerated() {
            if i==0 {path.move(to:.init(x:p.0,y:p.1))} else {path.addLine(to:.init(x:p.0,y:p.1))}
        }
        path.closeSubpath();context.fill(path,with:.color(.rgb(tint)))
    }
    func glow(_ x:CGFloat,_ y:CGFloat,_ radius:CGFloat,_ tone:Int,_ level:Double) {
        let center=CGPoint(x:x,y:y)
        context.fill(Path(ellipseIn:.init(x:x-radius,y:y-radius,width:2*radius,height:2*radius)),
                     with:.radialGradient(.init(colors:[Color.rgb(tone).opacity(level),.clear]),center:center,startRadius:0,endRadius:radius))
    }
    func pair(_ pulse:CGFloat) {
        let colors=[0x54e6de,0xb597ff]
        for i in 0...1 {glow(65+CGFloat(i)*79,78,85,colors[i],0.27+Double(pulse)*0.28)}
        shape([(15,129),(31,118),(196,118),(181,139)],0x3b4163)
        shape([(15,129),(181,139),(181,144),(15,135)],0x1e2036)
        for i in 0..<2 {
            let x=CGFloat(i)*79+57,y=CGFloat(i)*4+76
            let tone=colors[i]
            shape([(x-29,y-45),(x-17,y-53),(x+42,y-53),(x+29,y-45)],i==0 ? 0x315d74:0x545494)
            shape([(x+28,y-45),(x+42,y-53),(x+42,y+42),(x+28,y+51)],i==0 ? 0x183647:0x323469)
            box(x-29,y-46,59,97,4,0x58607c)
            box(x-28,y-45,57,95,4,0x101325)
            for j in 0...1 {
                let yy=y+(j==0 ? -24:16),r:CGFloat=j==0 ? 12:25
                oval(x,yy,r,r,0x38485e);oval(x,yy,r-1,r-1,0x161b31)
                oval(x,yy,r-3,r-3,j==0 ? 0xffb77a:tone)
                oval(x,yy,r-4.4,r-4.4,0x0b0e1e)
                oval(x,yy,r*0.72,r*0.72,0x282e46)
                oval(x,yy,r*0.35,r*0.35,0x101123)
                glow(x-3,yy-4,r*0.5,0x949fc3,0.39)
            }
            for dx:CGFloat in [-24,24]{for dy:CGFloat in [-40,44]{oval(x+dx,y+dy,0.95,0.95,0x8b97b0)}}
        }
    }
}

// ClockSky’s hand-sketched daylight map. Both cities use the same fixed instant.

private struct SummaryEarth: View {
    let sky: ClockSun
    let places: [ClockPlace]
    let accent: Color

    // Hand sketched continent outlines. The tile is a time display, not navigation data.
    private static let land: [(Int,Int)] = {
        let shapes: [[(Int,Int)]] = [
            [(-170,66),(-154,72),(-127,69),(-109,75),(-93,72),(-79,78),(-65,70),(-83,58),(-78,52),(-65,62),(-53,48),(-75,40),(-81,26),(-98,28),(-89,20),(-77,8),(-85,8),(-105,20),(-117,33),(-126,52),(-143,59),(-169,55)],
            [(-74,79),(-28,84),(-17,74),(-42,59),(-53,66)],
            [(-80,8),(-70,12),(-58,7),(-50,0),(-34,-6),(-48,-24),(-54,-31),(-68,-55),(-74,-48),(-74,-18),(-82,-5)],
            [(-17,15),(-8,35),(10,37),(35,31),(43,11),(51,12),(40,-4),(35,-23),(27,-34),(15,-34),(10,-4),(3,5),(-12,6)],
            [(44,-13),(50,-15),(46,-26),(43,-25)],
            [(-10,36),(-9,44),(2,49),(15,55),(6,61),(24,71),(43,67),(64,70),(91,77),(115,73),(143,72),(177,67),(166,55),(155,50),(145,57),(129,35),(119,21),(107,11),(101,3),(94,20),(86,23),(77,8),(68,23),(57,25),(46,13),(36,32),(24,37),(21,43),(16,39),(8,44),(2,42)],
            [(-8,50),(-6,58),(2,55),(0,50)], [(-24,64),(-17,67),(-14,64)],
            [(130,31),(140,41),(145,44),(140,35)],
            [(99,5),(107,-5),(122,-8),(120,6),(113,7),(109,0)],
            [(130,-2),(153,-5),(145,-10),(135,-7)],
            [(112,-22),(114,-35),(129,-31),(141,-39),(154,-30),(150,-16),(142,-11),(138,-18),(131,-12)],
            [(166,-47),(172,-39),(178,-36),(175,-44)]
        ]
        var path = Path()
        for polygon in shapes {
            for (i,p) in polygon.enumerated() {
                let xy = CGPoint(x:p.0, y:p.1)
                if i == 0 { path.move(to: xy) } else { path.addLine(to: xy) }
            }
            path.closeSubpath()
        }
        var dots: [(Int,Int)] = []
        for lat in stride(from:-80,through:80,by:4) {
            for lon in stride(from:-176,through:176,by:4) where path.contains(CGPoint(x:lon,y:lat)) {
                dots.append((lat,lon))
            }
        }
        return dots
    }()

    var body: some View {
        Canvas { context, size in
            func xy(_ lat: Double, _ lon: Double) -> CGPoint {
                CGPoint(x:(lon+180)/360*size.width, y:(90-lat)/180*size.height)
            }
            let poleY=sky.declination>=0 ? size.height:0
            let tangent=tan(sky.declination)
            var night=Path()
            night.move(to:CGPoint(x:0,y:poleY))
            for n in 0...720 {
                let lon=Double(n)*0.5-180
                let h=(lon-sky.longitude)*ClockSun.degree
                let angle=atan(-cos(h)/(tangent==0 ? 1e-12:tangent))
                night.addLine(to:xy(angle/ClockSun.degree,lon))
            }
            night.addLine(to:CGPoint(x:size.width,y:poleY))
            night.closeSubpath()
            context.fill(night,with:.color(Color.rgb(0x091021).opacity(0.78)))
            var dayDots=Path(),nightDots=Path()
            for (lat,lon) in Self.land {
                let p=xy(Double(lat),Double(lon))
                let area=CGRect(x:p.x-0.92,y:p.y-0.92,width:1.84,height:1.84)
                if sky.elevation(Double(lat),Double(lon))>0 {dayDots.addEllipse(in:area)}
                else {nightDots.addEllipse(in:area)}
            }
            context.fill(dayDots,with:.color(accent))
            context.fill(nightDots,with:.color(Color.rgb(0xa3add1).opacity(0.64)))
            let sun=xy(sky.declination/ClockSun.degree,sky.longitude)
            // Wrap the marker at the date line to keep both edge halves visible.
            for shift in [-size.width,0,size.width] {
                let c=CGPoint(x:sun.x+shift,y:sun.y)
                let disk=Path(ellipseIn:CGRect(x:c.x-5,y:c.y-5,width:10,height:10))
                context.fill(disk,with:.color(.rgb(0xffcf75)))
                context.stroke(disk,with:.color(.rgb(0x401905)),lineWidth:1)
                let halo=Path(ellipseIn:CGRect(x:c.x-17,y:c.y-17,width:34,height:34))
                context.fill(halo,with:.radialGradient(Gradient(colors:[Color.rgb(0xffcf75).opacity(0.5),.clear]),
                                                        center:c,startRadius:1,endRadius:17))
            }
            for (index,place) in places.enumerated() {
                let point=xy(place.lat,place.lon)
                let ink = index == 0 ? Color.rgb(0x7CF2C4) : Color.rgb(0xFF839D)
                let outer=Path(ellipseIn:CGRect(x:point.x-5,y:point.y-5,width:10,height:10))
                context.fill(outer,with:.color(.black))
                context.stroke(outer,with:.color(ink),lineWidth:1.5)
                context.fill(Path(ellipseIn:CGRect(x:point.x-2.5,y:point.y-2.5,width:5,height:5)),with:.color(ink))
            }
        }
    }
}

// The lunar phase diagram from ClockSky.
private struct SummaryMoon: View {
    let fraction: Double
    let south: Bool
    var body: some View {
        Canvas { context, size in
            let r = size.width / 2 - 1
            context.translateBy(x: size.width/2, y: size.height/2)
            if (fraction > 0.5) != south { context.scaleBy(x: -1, y: 1) }
            let disk = Path(ellipseIn: CGRect(x: -r,y: -r,width: 2*r,height: 2*r))
            context.fill(disk, with: .color(Color(red: 0.14,green: 0.16,blue: 0.26)))
            var lit = Path()
            lit.move(to: CGPoint(x: 0,y: -r))
            lit.addArc(center: .zero, radius: r, startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: false)
            for n in 0...60 {
                let a = Double(n) * .pi / 60
                lit.addLine(to: CGPoint(x: r * sin(a) * cos(fraction * 2 * .pi), y: r*cos(a)))
            }
            lit.closeSubpath()
            context.fill(lit, with: .linearGradient(Gradient(colors: [.white, Color(red:0.82,green:0.8,blue:0.68)]),
                                                    startPoint: CGPoint(x:r,y:-r),endPoint: CGPoint(x:0,y:r)))
            context.clip(to: lit)
            for i in 1...23 {
                let x = sin(Double(i*41)) * r, y = cos(Double(i*7)) * r
                let radius = Double(i%6+1) * 1.5
                context.fill(Path(ellipseIn: CGRect(x:x-radius,y:y-radius,width: 2*radius,height:2*radius)),with: .color(.gray.opacity(0.14)))
            }
        }.shadow(color: .white.opacity(0.18),radius: 8)
    }
}

// CatalogInkArt’s folder and fictional landscape without the action arrow.
private struct SummaryPocket: View {
    typealias C = InkColor
    private let plate = RoundedRectangle(cornerRadius: 10, style: .continuous)
    var body: some View {
        ZStack {
            Ellipse().fill(C.blue.opacity(0.13)).frame(width: 110,height: 84).blur(radius: 19).offset(y: 7)
            back.position(x: 71, y: 91)
            sheet(C.hex(0xff9677), symbol: "text.alignleft")
                .rotationEffect(.degrees(-16)).offset(x: -22, y: -3)
            sheet(C.hex(0xa1f9c5), symbol: "chart.bar.fill")
                .rotationEffect(.degrees(14)).offset(x: 22, y: -6)
            SummaryLandscape().frame(width: 74, height: 80)
                .clipShape(plate).overlay(plate.strokeBorder(.white.opacity(0.7), lineWidth: 2))
                .shadow(color: .black.opacity(0.33), radius: 4, x: -2, y: 0)
                // One transform keeps the short lift from snapping to whole pixels.
                .transformEffect(CGAffineTransform(translationX: 37, y: 40 - 14)
                    .rotated(by: -4 * .pi / 180).translatedBy(x: -37, y: -40))
            front.position(x: 71, y: 106)
        }.frame(width: 142, height: 146)
    }
    private func sheet(_ color:Color,symbol:String)->some View {
        VStack(spacing:6) {
            Image(systemName:symbol).font(.system(size:16,weight:.semibold))
            ForEach(0..<3,id:\.self){i in Capsule().frame(width:i==2 ? 21:34,height:2.5)}
        }.foregroundStyle(.black.opacity(0.33)).frame(width:62,height:72)
            .background(.linearGradient(colors:[color.mix(with:.white,by:0.38),color],startPoint:.top,endPoint:.bottom),in:plate)
            .overlay(plate.strokeBorder(.white.opacity(0.4)))
            .shadow(color:.black.opacity(0.36),radius:3)
    }
    private var back:some View {
        RoundedRectangle(cornerRadius:14,style:.continuous)
            .fill(.linearGradient(colors:[C.hex(0x4abaff),C.hex(0x0b3173)],startPoint:.top,endPoint:.bottom))
            .overlay(RoundedRectangle(cornerRadius:14,style:.continuous).strokeBorder(C.blue))
            .frame(width:117,height:77)
    }
    private var front:some View {
        Canvas {ctx,_ in
            var p=Path()
            p.move(to:CGPoint(x:0,y:10))
            p.addQuadCurve(to:CGPoint(x:10,y:0),control:CGPoint(x:0,y:0))
            p.addLine(to:CGPoint(x:43,y:0))
            p.addCurve(to:CGPoint(x:62,y:8),control1:CGPoint(x:54,y:0),control2:CGPoint(x:51,y:8))
            p.addLine(to:CGPoint(x:114,y:8))
            p.addQuadCurve(to:CGPoint(x:124,y:18),control:CGPoint(x:124,y:8))
            p.addLine(to:CGPoint(x:121,y:48))
            p.addQuadCurve(to:CGPoint(x:108,y:60),control:CGPoint(x:119,y:60))
            p.addLine(to:CGPoint(x:16,y:60))
            p.addQuadCurve(to:CGPoint(x:3,y:48),control:CGPoint(x:5,y:60))
            p.closeSubpath()
            let d=InkDrawing(ctx:ctx,time:0)
            d.ctx.fill(p,with:d.gradient(3,61,[C.hex(0x83daff),C.hex(0x359dff),C.hex(0x1552c6)]))
            var rib=d.ctx
            rib.clip(to:p)
            let detail=InkDrawing(ctx:rib,time:0)
            for x in stride(from:0.0,to:125,by:3.1) {
                detail.line(x,1,x+2,60,.white.opacity(0.12),0.75)
                detail.line(x+1,1,x+3,60,C.black.opacity(0.06),0.75)
            }
            d.ctx.stroke(p,with:d.gradient(1,57,[.white.opacity(0.85),C.hex(0x69c6ff)]),lineWidth:1.15)
        }.frame(width:124,height:61)
    }
}

// Original, fictional cover used exclusively by the catalogue.
private struct SummaryLandscape:View {
    typealias C=InkColor
    var body:some View {
        Canvas {ctx,size in
            let d=InkDrawing(ctx:ctx,time:0)
            d.fill(.init(origin:.zero,size:size),0,d.gradient(0,52,[C.hex(0x8869e3),C.hex(0xff91a1),C.hex(0xffbd70)]))
            d.dot(46,29,13,C.hex(0xffefb0))
            for step in 0...4 {
                d.line(29,31+Double(step)*2,63,31+Double(step)*2,C.hex(0xffb573),0.6)
            }
            let shades=[0xbc5987,0x843c78,0x4f306f,0x2d2151]
            for i in 0..<4 {
                let n=Double(i)
                var points:[(Double,Double)]=[(0,80)]
                for x in stride(from:0.0,through:76,by:2) {
                    let ridge=sin(x*0.088+1.4*n)*6+cos(x*0.17+n)*3
                    points.append((x,36+5*n+ridge+d.random(x+n)*3))
                }
                points.append((76,80))
                d.polygon(points,.color(C.hex(shades[i])))
            }
            d.dot(17,16,1,.white.opacity(0.96));d.dot(26,21,0.7,.white.opacity(0.7))
        }
    }
}

// CatalogInkArt’s optical scanner. No document is opened or read.
private struct SummaryScan: View {
    @Environment(\.catalogPulse) private var pulse
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var center: CGFloat { reduceMotion ? 83 : 83 - 35 * pulse }
    private let light=Color.rgb(0xff829d)
    var body:some View {
        ZStack {
            RoundedRectangle(cornerRadius:11)
                .fill(LinearGradient(colors:[Color.rgb(0xf66284),Color.rgb(0x803764),Color.rgb(0x310f39)],
                                     startPoint:.topLeading,endPoint:.bottomTrailing))
                .frame(width:76,height:95).rotationEffect(.degrees(-13)).offset(x:-3,y:3)
            RoundedRectangle(cornerRadius:10)
                .fill(LinearGradient(colors:[Color.rgb(0xfff9ed),Color.rgb(0xffd8ca),Color.rgb(0xcf637b)],
                                     startPoint:.topLeading,endPoint:.bottomTrailing))
                .overlay(alignment:.topLeading){
                    VStack(alignment:.leading,spacing:6){
                        HStack(alignment:.top,spacing:6){
                            Text("Aa").font(.system(size:21,weight:.bold,design:.serif)).tracking(-1)
                            VStack(alignment:.leading,spacing:4){
                                Capsule().frame(width:19,height:3)
                                Capsule().frame(width:16,height:3)
                            }.padding(.top,7)
                        }
                        ForEach(0..<6,id:\.self){index in
                            Capsule().frame(width:[53,49,36,53,46,31][index],height:3.3)
                        }
                    }.foregroundStyle(Color.rgb(0x542335)).padding(11)
                }
                .frame(width:77,height:104)
                .shadow(color:.black.opacity(0.34),radius:5,y:3).rotationEffect(.degrees(7)).offset(x:4)
            Canvas{ctx,size in
                for i in [0,1] { for j in [0,1] {
                    var corner=ctx
                    corner.translateBy(x:i==0 ? 3:109,y:j==0 ? 4:128)
                    corner.scaleBy(x:i==0 ? 1:-1,y:j==0 ? 1:-1)
                    var p=Path();p.move(to:CGPoint(x:0,y:15))
                    p.addLine(to:CGPoint(x:0,y:7))
                    p.addQuadCurve(to:CGPoint(x:7,y:0),control:CGPoint.zero)
                    p.addLine(to:CGPoint(x:15,y:0))
                    corner.stroke(p,with:.color(light),style:StrokeStyle(lineWidth:3,lineCap:.round))
                }}
            }
            ZStack {
                LinearGradient(colors:[.clear,light.opacity(0.68),.clear],startPoint:.top,endPoint:.bottom)
                    .frame(width:116,height:32)
                    .mask(LinearGradient(colors:[.clear,.white,.white,.white,.clear],startPoint:.leading,endPoint:.trailing))
                    .blendMode(.plusLighter)
                Capsule().fill(.white).frame(width:105,height:2)
                    .shadow(color:.red,radius:2).shadow(color:light,radius:6)

            }.position(x:56,y:center)
        }.frame(width:112,height:132)
    }
}

// Static working-hour intervals from CatalogInkArt.
private struct SummarySharedTrack: View {
    let day: OverlapDay
    let date: Date
    let selection: DateInterval

    var body: some View {
        Canvas { canvas, size in
            let n = day.minutes.count
            let width = size.width
            let axis = size.height / 2
            let start = max(0, min(n - 120, day.index(date) - 45))
            let stop = min(n, start + 120)
            let length = Double(stop - start)
            let mint = InkColor.mint
            func x(_ i: Int) -> CGFloat {
                CGFloat(i - start) / length * width
            }
            func bar(_ range: Range<Int>, _ y: CGFloat, _ height: CGFloat, _ color: Color) {
                let lo = max(start, range.lowerBound), hi = min(stop, range.upperBound)
                guard lo < hi else { return }
                let rect = CGRect(x: x(lo), y: y-height/2, width: x(hi)-x(lo), height: height)
                canvas.fill(Path(roundedRect: rect, cornerRadius: min(4, rect.width/2, height/2)), with: .color(color))
            }
            for upper in [true, false] {
                let y = axis + (upper ? -10.0 : 10.0)
                let tint = upper ? InkColor.hex(0xffd47f) : InkColor.hex(0x85eacc)
                bar(start..<stop, y, 12, .white.opacity(0.1))
                var begin: Int?
                for i in start...stop {
                    let open = i < stop && (upper ? day.minutes[i].left : day.minutes[i].right)
                    if open && begin == nil { begin = i }
                    if !open, let first = begin {
                        bar(first..<i, y, 12, tint.opacity(0.70))
                        begin = nil
                    }
                }
            }
            let step = 15
            for i in start..<stop where day.minutes[i].a % step == 0 {
                let r = day.minutes[i].a % (step * 3) == 0 ? 1.25 : 0.7
                let dot = CGRect(x: x(i)-r, y: axis-r, width: 2*r, height: 2*r)
                canvas.fill(Path(ellipseIn: dot), with: .color(.white.opacity(0.53)))
            }
            for slot in day.slots {
                bar(slot, axis, 3, mint.opacity(0.86))
            }
            let left = x(day.index(selection.start))
            let right = x(day.index(selection.start) + Int(selection.duration / 60))
            let box = CGRect(x: left, y: 2, width: right-left, height: size.height-4)
            let shape = Path(roundedRect: box, cornerRadius: min(5, box.width/2))
            canvas.fill(shape, with: .color(mint.opacity(0.25)))
            canvas.stroke(shape, with: .color(.white.opacity(0.78)), lineWidth: 1.5)
        }.accessibilityHidden(true)
    }
}

enum CatalogMoonExample {
    static let instant = Date(timeIntervalSince1970: 1_798_406_340)
    static let phase = ClockMoon(instant).phase
    static let illuminated = (1 - cos(2 * Double.pi * phase)) * 50
}

/// The text and page belong to a fixed OCR sample. No reminder is scheduled.
struct CatalogScanResult: View {
    var body: some View {
        HStack(spacing: 12) {
            SummaryScan()
            VStack(alignment: .leading, spacing: 6) {
                Text(orbitText("Tasarım taslağı", "Design draft"))
                    .font(.system(size: 16, weight: .semibold))
                Text(orbitText("1. sayfa", "Page 1"))
                    .font(.system(size: 13, weight: .medium)).foregroundStyle(Color.rgb(0xbbc2cf))
                Text(orbitText("47 kelime", "47 words"))
                    .font(.system(size: 23, weight: .semibold)).foregroundStyle(Color.rgb(0xff839d))
                    .padding(.vertical, 2)
                Text(orbitText("“Yarın 10.00”", "“Tomorrow 10 AM”"))
                    .font(.system(size: 14, weight: .medium))
            }.lineLimit(1).minimumScaleFactor(0.9).frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
