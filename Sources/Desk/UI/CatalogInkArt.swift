import SwiftUI

/// The host supplies a single pulse for visible samples. Data, timestamps,
/// progress and selection stay fixed, including under Reduce Motion.
struct CatalogInkArt: View {
    let design: InkDesign
    @Environment(\.catalogPulse) private var pulse
    private typealias C = InkColor
    private var emphasis: Double { Double(pulse) }
    private static let cores = [0.64,0.34,0.20,0.51,0.35,0.62,0.50,0.39,0.69,0.22,0.58,0.12]
    private static let remaining = 876.0
    private static let length = 1500.0

    var body: some View {
        ZStack {
            C.black
            switch design {
            case .tasks: tasks
            case .study: study
            case .upcoming: upcoming
            case .today: today
            case .timer: timer
            case .battery: battery
            case .rain: rain
            case .music: music
            case .cpu: processor
            case .shuttle: shuttle
            case .limits: limits
            case .network: network
            case .shelf: shelf
            case .gap: GapCatalogArtwork()
            case .lens: lens
            case .overlap: overlap
            }
        }
        .frame(width: 320, height: 168)
        .foregroundStyle(C.white)
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    private func ring(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ color: Color) -> some View {
        Circle().stroke(color.opacity(0.22 + 0.74 * emphasis), lineWidth: 1 + pulse)
            .frame(width: 2*r, height: 2*r).position(x: x, y: y)
    }

    private func endpoint(_ x: CGFloat, _ y: CGFloat, _ color: Color) -> some View {
        ZStack {
            Circle().fill(color.opacity(0.08 + 0.40 * emphasis)).frame(width: 15, height: 15)
            Circle().fill(.white).frame(width: 5, height: 5)
                .overlay(Circle().stroke(color, lineWidth: 1 + pulse))
        }.position(x: x, y: y)
    }

    private func book(_ color:Color,_ done:Bool)->some View {
        Canvas{ctx,_ in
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
        }.frame(width:46,height:38).accessibilityHidden(true)
    }

    private var tasks: some View {
        let names = [orbitText("Raporu yaz", "Write report"), orbitText("Problem seti", "Problem set"),
                     orbitText("Notları düzenle", "Organize notes")]
        let courses = [orbitText("Fizik", "Physics"), orbitText("Matematik", "Mathematics"),
                       orbitText("Tamamlandı", "Completed")]
        let colors = [C.hex(0xc3b1ff), C.hex(0xffac70), C.hex(0xabcfd3)]
        return VStack(spacing: 0) {
            ForEach(0..<3, id: \.self) { index in
                if index > 0 { Rectangle().fill(.white.opacity(0.12)).frame(height: 1) }
                HStack(spacing: 9) {
                    book(colors[index], index == 2)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(names[index]).font(.system(size: 16, weight: .medium))
                            .strikethrough(index == 2).foregroundStyle(index == 2 ? C.gray : C.white)
                        Text(courses[index]).font(.system(size: 12)).foregroundStyle(C.gray)
                    }.lineLimit(1).minimumScaleFactor(0.78)
                    Spacer(minLength: 0)
                    Image(systemName: index == 2 ? "checkmark" : "play.fill")
                        .font(.system(size: 12, weight: .semibold)).foregroundStyle(colors[index])
                        .frame(width: 27, height: 27)
                        .background(colors[index].opacity(index == 2 ? 0 : 0.17), in: Circle())
                        .overlay {
                            if index == 0 {
                                Circle().stroke(C.violet.opacity(0.22 + 0.74 * emphasis), lineWidth: 1 + pulse)
                                    .frame(width: 30, height: 30)
                            }
                        }
                    Image(systemName: "ellipsis").font(.system(size: 13, weight: .semibold)).frame(width: 22)
                }.frame(height: 45)
            }
        }.frame(width: 284)
    }

    private static func bloomRect(_ p:Double)->CGRect {
        func smooth(_ value:Double)->Double {
            let u=min(1,max(0,value))
            return u*u*(3-2*u)
        }
        let bud=0.33+0.645*smooth(p/0.69)+0.025*p
        let radius=bud*(0.70+0.30*smooth((p-0.345)/0.324))
        let scale=(0.78+0.22*p)/radius
        return CGRect(x:230-73*scale,y:84-75*scale,width:146*scale,height:150*scale)
    }

    private var study: some View {
        let progress = 1 - Self.remaining / Self.length
        return ZStack {
            Canvas { context, _ in
                InkArtwork.bloom(&context, in: Self.bloomRect(progress),
                                 time: 0.65 + 0.48 * emphasis, progress: progress)
            }
            Text(orbitText("Serbest odak", "Free focus"))
                .font(.system(size: 17, weight: .medium)).foregroundStyle(C.lime)
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(width: 138, alignment: .leading).position(x: 90, y: 31)
            Text("14:36").font(.system(size: 48, weight: .medium)).monospacedDigit()
                .tracking(-1.15).lineLimit(1).minimumScaleFactor(0.85)
                .frame(width: 142, alignment: .leading).position(x: 89, y: 77)
            Text(orbitText("Duraklat", "Pause"))
                .font(.system(size: 16, weight: .semibold)).foregroundStyle(C.black)
                .lineLimit(1).minimumScaleFactor(0.72).frame(width: 97, height: 34)
                .background(C.lime, in: Capsule()).position(x: 69, y: 129)
            Image(systemName: "ellipsis").font(.system(size: 15, weight: .semibold))
                .position(x: 137, y: 129)
        }
    }

    private var upcoming: some View {
        let time = OrbitFormat.current.time(Date(timeIntervalSince1970: 52200), zone: .gmt)
        let event = InkEvent(title: orbitText("Fizik dersi", "Physics"), stamp: time,
                             detail: orbitText("30 dk kaldı", "30 min left"), position: 0.5, page: 1, count: 3)
        let position = event.position ?? 0.5
        let gold = C.hex(0xffb861)
        return ZStack {
            Canvas { ctx,_ in
                let d=InkDrawing(ctx:ctx,time:0)
                func y(_ x:Double)->Double {70+43*pow((x-160)/136,2)}
                let marker=24+272*position
                for i in 0...4 {
                    var path=Path()
                    for x in stride(from:24.0,through:296,by:2) {
                        let p=CGPoint(x:x,y:y(x)+Double(i)*4.2)
                        if x==24 {path.move(to:p)} else {path.addLine(to:p)}
                    }
                    ctx.stroke(path,with:.color(gold.opacity(i==0 ? 0.66:0.2)),lineWidth:i==0 ? 2:1.4)
                }
                for i in 0...60 {
                    let x=24+Double(i)*272/60,h=i%5==0 ? 10.0:4
                    d.line(x,y(x)-3,x+(x-160)*h/220,y(x)-h-3,gold.opacity(x<=marker ? 1:0.35),i%5==0 ? 1.4:0.9)
                }
                d.dot(24,113,4,gold);d.dot(296,113,3,gold.opacity(0.5))
                let point=CGPoint(x:marker,y:y(marker))
                ctx.fill(Path(CGRect(x:0,y:0,width:320,height:138)),with:.radialGradient(Gradient(colors:[C.orange.opacity(0.68),.clear]),center:point,startRadius:1,endRadius:60))
                d.line(marker,point.y,marker,124,gold.opacity(0.4),1)
                d.dot(marker,point.y,16,gold.opacity(0.25))
                d.fill(.init(x:marker-11,y:point.y-11,width:22,height:22),11,d.gradient(point.y-11,point.y+11,[C.hex(0xffedaa),C.orange]))
            }
            VStack {
                HStack {
                    Text(event.title).font(.system(size:21,weight:.semibold))
                    Spacer()
                    Text(event.stamp).font(.system(size:17,weight:.medium)).foregroundStyle(gold)
                }
                Spacer()
                HStack {
                    Text(event.detail).foregroundStyle(gold)
                    Spacer()
                    if event.count>1 {Text("\(event.page) / \(event.count) →").foregroundStyle(C.gray)}
                    Spacer().frame(width:22)
                }.font(.system(size:15,weight:.medium))
            }.frame(width:278,height:130)
            Image(systemName: "plus.circle").foregroundStyle(C.gray).position(x: 294, y: 139)
        }.lineLimit(1).minimumScaleFactor(0.66)
            .overlay {
                // Same quadratic as the event view, ending at the fixed 30-minute marker.
                Canvas { ctx, _ in
                    guard pulse > 0 else { return }
                    var arc = Path()
                    arc.move(to: CGPoint(x: 24, y: 113))
                    arc.addQuadCurve(to: CGPoint(x: 160, y: 70), control: CGPoint(x: 92, y: 70))
                    ctx.stroke(arc.trimmedPath(from: 0, to: pulse), with: .color(C.gold.opacity(emphasis)),
                               style: .init(lineWidth: 2.5, lineCap: .round))
                }
            }
    }

    private var today: some View {
        // A fixed 14:00 UTC cursor within the synthetic 09:00–15:00 sample.
        let day = InkDay.sample
        let (start, end) = day.bounds
        let marker = 22 + 276 * day.now.timeIntervalSince(start) / end.timeIntervalSince(start)
        return CatalogDayPlot(day: day)
            .overlay { ring(marker, 83, 6, C.blue) }
    }

    private var timer: some View {
        // InkDrawing.dial uses the first N active ticks, starting at twelve.
        let tick = ceil(60 * Self.remaining / Self.length) - 1
        let angle = tick * 2 * .pi / 60 - .pi / 2
        return ZStack {
            Canvas { context, _ in
                InkDrawing(ctx: context, time: 0.65).dial(left: Self.remaining, fraction: Self.remaining/Self.length)
            }
            HStack(spacing: 7) {
                Image(systemName: "stopwatch")
                Text(OrbitFormat.current.minutes(25))
            }.foregroundStyle(C.orange).font(.system(size: 17, weight: .semibold))
                .frame(width: 134, alignment: .leading).position(x: 89, y: 31)
            Text("14:36").font(.system(size: 46, weight: .medium)).monospacedDigit()
                .tracking(-1.15).lineLimit(1).minimumScaleFactor(0.85)
                .frame(width: 137, alignment: .leading).position(x: 87, y: 77)
            Image(systemName: "pause.fill").foregroundStyle(C.black)
                .frame(width: 63, height: 36).background(C.orange, in: Capsule()).position(x: 52, y: 130)
            Image(systemName: "arrow.counterclockwise")
                .frame(width: 52, height: 36).background(C.hex(0x27282b), in: Capsule()).position(x: 118, y: 130)
            ring(232 + 58*cos(angle), 84 + 58*sin(angle), 11, C.orange)
        }.font(.system(size: 18, weight: .bold))
    }

    private var battery: some View {
        let level = 0.74
        let step = (320.0 - 2*19 + 2.8) / 20
        let bars = level * 20
        let x = 19 + floor(bars) * step + (bars - floor(bars)) * (step - 2.8)
        return ZStack {
            HStack {
                Text(OrbitFormat.current.percent(level * 100))
                    .font(.system(size: 41, weight: .bold)).monospacedDigit()
                Spacer(minLength: 5)
                HStack(spacing: 6) {
                    Image(systemName: "bolt.fill")
                    Text(orbitText("Şarj oluyor", "Charging"))
                }.font(.system(size: 14, weight: .semibold)).foregroundStyle(C.green)
            }.frame(width: 282).lineLimit(1).minimumScaleFactor(0.72).position(x: 160, y: 43)
            Canvas { ctx, _ in
                let gradient = Gradient(colors: [C.hex(0xacffda), C.hex(0x31bb83)])
                for i in 0..<20 {
                    let box = CGRect(x: 19 + Double(i)*step, y: 83, width: step-2.8, height: 66)
                    let shape = Path(roundedRect: box, cornerRadius: 3)
                    ctx.fill(shape, with: .color(C.hex(0x232832)))
                    let portion = min(1, max(0, bars-Double(i)))
                    if portion > 0 {
                        var paint = ctx
                        paint.clip(to: shape)
                        let fill = CGRect(x: box.minX, y: 83, width: box.width*portion, height: 66)
                        paint.fill(Path(fill), with: .linearGradient(gradient, startPoint: .init(x: 0, y: 83),
                                                                  endPoint: .init(x: 0, y: 149)))
                    }
                }
            }
            endpoint(x, 115, C.green)
        }
    }

    private var processor: some View {
        let cores = Self.cores
        let core = 8
        let step = 152.0 / Double(cores.count)
        let x = 149 + step * (Double(core) + 0.39)
        let y = 92 - 72 * cores[core]
        let mean = cores.reduce(0,+) / Double(cores.count)
        return ZStack {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(orbitText("İşlemci yükü", "CPU load"))
                        .font(.system(size: 12, weight: .semibold)).foregroundStyle(C.violet)
                    Text(SystemText.percent(mean)).font(.system(size: 42, weight: .bold)).monospacedDigit()
                }.frame(width: 114, alignment: .leading)
                SensorCores(cores: cores, ink: true)
            }.frame(width: 282, height: 72).position(x: 160, y: 56)
            HStack {
                Text("RAM").foregroundStyle(C.gray)
                Spacer()
                Text(OrbitFormat.current.number(10, digits: 1) + " / 16 GB").monospacedDigit()
            }.font(.system(size: 14, weight: .semibold)).frame(width: 282).position(x: 160, y: 113)
            SystemBar(value: 10.0/16, color: C.violet, height: 10)
                .frame(width: 282, height: 10).position(x: 160, y: 139)
            endpoint(x, y, C.violet)
        }
    }

    private var rain: some View {
        // M107. Dashes are quantized at nine levels, never drawn for a dry hour.
        let amounts: [Double] = [0.3,0.9,1.3,2.1,3.2,2.4,1.6,0.9,0.2,0.2,0]
        let selected = 4
        let hour = 10 + selected
        let strength = min(1, max(0, (emphasis - 0.62) / 0.38))
        return ZStack {
            HStack(spacing: 9) {
                Image(systemName: "cloud.rain.fill").font(.system(size: 24)).foregroundStyle(C.blue)
                Text(RainWindow.amount(amounts[selected])).font(.system(size: 26, weight: .semibold))
                Spacer(minLength: 0)
                Text(OrbitFormat.current.time(Date(timeIntervalSince1970: Double(hour * 3600)), zone: .gmt))
                    .font(.system(size: 19, weight: .semibold)).foregroundStyle(C.blue)
            }.lineLimit(1).minimumScaleFactor(0.75).frame(width: 273).position(x: 160, y: 23)
            Text(RainWindow.summary(hours: amounts.indices.map { "\(10+$0):00" },
                                    amounts: amounts.map { Optional($0) }))
                .font(.system(size: 12, weight: .medium)).lineLimit(1).minimumScaleFactor(0.78)
                .frame(width: 280, alignment: .leading).position(x: 160, y: 47)
            Canvas { ctx, _ in
                let step = 286.0 / Double(amounts.count)
                for (i, amount) in amounts.enumerated() {
                    let x = 17 + step * (Double(i) + 0.5)
                    let count = Int(ceil(9 * amount / amounts[selected]))
                    let chosen = i == selected
                    if chosen {
                        let box = Path(roundedRect: CGRect(x: x-12, y: 57, width: 24, height: 79), cornerRadius: 7)
                        ctx.fill(box, with: .color(C.hex(0x10283f)))
                        ctx.stroke(box, with: .color(C.sky.opacity(0.09 + 0.81 * strength)), lineWidth: 1.5)
                    }
                    if count == 0 {
                        var baseline = Path()
                        baseline.move(to: CGPoint(x: x-6, y: 128))
                        baseline.addLine(to: CGPoint(x: x+6, y: 128))
                        ctx.stroke(baseline, with: .color(C.gray.opacity(0.57)), lineWidth: 1.6)
                    }
                    for j in 0..<count {
                        let rect = CGRect(x: x-8.7, y: 126 - Double(j)*7.3, width: 17.4, height: 4.7)
                        let dash = Path(roundedRect: rect, cornerRadius: 2.35)
                        let tint = chosen ? C.hex(0xa1dbff) : C.hex(0x3399f9)
                        ctx.fill(dash, with: .color(tint))
                        // Reveal an accent over the existing bars, never change their measured height.
                        let reveal = min(1, max(0, emphasis * 1.6 * Double(count) - Double(j)))
                        ctx.fill(dash, with: .color(.white.opacity(0.04 + 0.16 * Double(j+1)/Double(count) + 0.32 * reveal)))
                    }
                    if count < 8 && count > 0 {
                        let top = min(64.0 + Double(i*13 % 23), 119 - Double(count - 1)*7.3)
                        var drop = Path()
                        drop.move(to: CGPoint(x: x+1, y: top))
                        drop.addLine(to: CGPoint(x: x, y: top+3))
                        ctx.stroke(drop, with: .color(C.sky.opacity(0.72)), lineWidth: 1.9)
                    }
                }
            }
            ForEach(0..<6, id: \.self) { i in
                Text(RainWindow.tick("\(10+i*2):00")).font(.system(size: 13, weight: .medium))
                    .foregroundStyle(2*i == selected ? C.white : C.gray)
                    .position(x: 30 + CGFloat(i)*52, y: 148)
            }
        }
    }

    private var music: some View {
        let progress = 76.0 / 209
        return ZStack {
            Canvas { context, _ in
                InkArtwork.vinyl(&context, in: .init(x: 10, y: 16, width: 136, height: 136),
                                 time: 0.65 + 0.10 * emphasis, progress: progress, playing: true)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text("Sunlit").font(.system(size: 23, weight: .medium))
                Text("Mira West").font(.system(size: 15, weight: .medium)).foregroundStyle(C.gray)
            }.frame(width: 143, alignment: .leading).position(x: 231, y: 41)
            ZStack(alignment: .leading) {
                Capsule().fill(C.white.opacity(0.19))
                Capsule().fill(C.red).frame(width: 140 * progress)
                Circle().fill(C.white).frame(width: 7, height: 7).offset(x: 140 * progress - 3.5)
            }.frame(width: 140, height: 4).position(x: 230, y: 78)
            Text("1:16 / 3:29").font(.system(size: 12, weight: .medium)).monospacedDigit()
                .foregroundStyle(C.gray).position(x: 230, y: 96)
            HStack(spacing: 15) {
                Image(systemName: "backward.end.fill")
                Image(systemName: "pause.fill").foregroundStyle(C.black)
                    .frame(width: 36, height: 36).background(C.red, in: Circle())
                Image(systemName: "forward.end.fill")
            }.font(.system(size: 18, weight: .bold)).position(x: 230, y: 133)
        }
    }

    private var shuttle: some View {
        ZStack {
            Canvas { ctx, _ in
                InkDrawing(ctx: ctx, time: 0.65).shuttle(progress: 0.6)
                let d = InkDrawing(ctx: ctx, time: 0)
                d.line(24, 151, 296, 151, C.gold.opacity(0.24), 1.5)
                d.dot(24, 151, 3, C.gold)
                d.dot(296, 151, 3, C.gold)
                guard pulse > 0 else { return }
                d.line(24, 151, 24 + 272 * emphasis, 151, C.gold.opacity(emphasis), 2.4)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Kadıköy").font(.system(size: 17, weight: .semibold))
                Text(orbitText("Çıkışa 12 dk", "Leave in 12 min")).font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(C.gold)
            }.frame(width: 167, alignment: .leading).position(x: 105, y: 42)
            Text(orbitText("Tarifeye göre", "Scheduled")).font(.system(size: 14, weight: .semibold))
                .frame(width: 104, alignment: .trailing).position(x: 243, y: 25)
        }.lineLimit(1).minimumScaleFactor(0.67)
    }

    private func quota(_ percent: Double, _ title: String, _ tint: Color) -> some View {
        ZStack {
            GaugeRing(value: percent/100, color: tint, width: 7, track: tint.opacity(0.14))
            VStack(spacing: 0) {
                Text(OrbitFormat.current.percent(percent)).font(.system(size: 27, weight: .semibold))
                    .monospacedDigit()
                Text(orbitText("kaldı", "left")).font(.system(size: 13, weight: .medium)).foregroundStyle(C.gray)
            }
            Text(title).font(.system(size: 15, weight: .semibold)).foregroundStyle(tint).offset(y: 69)
        }.frame(width: 110, height: 110)
    }

    private var limits: some View {
        let angle = 2 * Double.pi * 0.68
        return ZStack {
            quota(68, orbitText("5 saat", "5 hours"), C.mint).position(x: 85, y: 72)
            quota(42, orbitText("7 gün", "7 days"), C.sky).position(x: 235, y: 72)
            endpoint(85 + 51.5 * sin(angle), 72 - 51.5 * cos(angle), C.mint)
        }
    }

    private var network: some View {
        // This branch renders only content and skips the optional detail control.
        NetworkTrafficFace(frame: .example, style: .ink, interactive: false)
            .overlay {
                // The label is outside the plot. Both series and their common baseline remain untouched.
                RoundedRectangle(cornerRadius: 7).stroke(C.mint.opacity(0.16 + 0.79 * emphasis), lineWidth: 1 + pulse)
                    .frame(width: 116, height: 22).position(x: 72, y: 27)
            }
    }

    private var shelf: some View {
        ZStack {
            CatalogPocket(lift: 2.5*pulse).position(x: 84, y: 84)
            HStack {
                Text("2 / 3").font(.system(size: 14, weight: .medium)).foregroundStyle(C.gray)
                Spacer()
                Image(systemName: "chevron.left")
                    .frame(width: 28, height: 28).background(C.hex(0x242529), in: Circle())
                Image(systemName: "chevron.right")
                    .frame(width: 28, height: 28).background(C.hex(0x242529), in: Circle())
            }.font(.system(size: 13, weight: .bold)).frame(width: 141).position(x: 231, y: 39)
            Text(orbitText("Zirve.heic", "Summit.heic")).font(.system(size: 19, weight: .semibold))
                .lineLimit(1).minimumScaleFactor(0.8).frame(width: 140, alignment: .leading).position(x: 231, y: 78)
            HStack(spacing: 5) {
                HStack(spacing: 5) {
                    Image(systemName: "eye").font(.system(size: 13, weight: .semibold))
                    Text(orbitText("Önizle", "Preview")).font(.system(size: 15, weight: .semibold))
                }.lineLimit(1).minimumScaleFactor(0.72)
                    .foregroundStyle(C.black).frame(width: 99, height: 34).background(C.blue, in: Capsule())
                Image(systemName: "ellipsis").frame(width: 34, height: 34)
                    .background(C.hex(0x242529), in: Circle())
            }.position(x: 230, y: 122)
        }
    }

    private static let moment = Date(timeIntervalSince1970: 1_798_554_600)
    private static let sharedDay = OverlapDay(pair: OverlapPair(), at: moment)
    private static let sharedSlot = sharedDay.firstSlot(length: 30, now: moment)

    private func city(_ city: OverlapCity, _ first: Bool, _ slot: DateInterval) -> some View {
        VStack(alignment: first ? .leading : .trailing, spacing: 1) {
            Text(city.title).font(.system(size: 13, weight: .semibold))
                .foregroundStyle(first ? C.hex(0xffd47f) : C.mint)
            Text(city.timeRange(slot)).font(.system(size: 19, weight: .semibold, design: .rounded))
                .minimumScaleFactor(0.55)
            Text(city.dayName(slot.start)).font(.system(size: 11, weight: .medium)).foregroundStyle(C.gray)
        }.lineLimit(1).monospacedDigit().frame(width: 119, alignment: first ? .leading : .trailing)
    }

    @ViewBuilder private var overlap: some View {
        if let slot = Self.sharedSlot {
            let pair = Self.sharedDay.pair
            ZStack {
                city(pair.left, true, slot).position(x: 80, y: 41)
                city(pair.right, false, slot).position(x: 240, y: 41)
                Image(systemName: "arrow.left.arrow.right").foregroundStyle(C.gray)
                    .frame(width: 30, height: 30).background(.white.opacity(0.07), in: Circle())
                    .position(x: 160, y: 40)
                CatalogSharedTrack(day: Self.sharedDay, date: slot.start, selection: slot, pulse: pulse)
                    .frame(width: 276, height: 46).position(x: 160, y: 97)
                HStack(spacing: 8) {
                    Image(systemName: "chevron.left")
                    Text(pair.left.dayName(slot.start))
                    Image(systemName: "chevron.right")
                    Spacer(minLength: 2)
                    Text(orbitText("Sonraki", "Next")).foregroundStyle(C.mint)
                        .frame(width: 91, height: 25).background(C.mint.opacity(0.12), in: Capsule())
                    Spacer(minLength: 2)
                    Text(orbitText("Şimdi", "Now"))
                    Image(systemName: "doc.on.doc")
                }.frame(width: 268).position(x: 160, y: 140)
            }.font(.system(size: 12, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.73)
        }
    }

    private var lens: some View {
        ZStack {
            CatalogLensSheet().position(x: 70, y: 84)
            VStack(alignment: .leading, spacing: 15) {
                Text(orbitText("Metin Merceği", "Text Lens")).foregroundStyle(C.hex(0xffafbb))
                    .font(.system(size: 15, weight: .semibold))
                Text(orbitText("47 kelime", "47 words")).font(.system(size: 26, weight: .semibold))
                HStack(spacing: 7) {
                    HStack(spacing: 5) {
                        Image(systemName: "doc.on.doc")
                        Text(orbitText("Kopyala", "Copy"))
                    }.foregroundStyle(C.black).frame(width: 114, height: 34)
                        .background(C.hex(0xffafbb), in: Capsule())
                    Image(systemName: "eye.fill").frame(width: 34, height: 34)
                        .background(C.hex(0x242529), in: Circle())
                }.font(.system(size: 15, weight: .semibold)).padding(.top, 12)
            }.lineLimit(1).minimumScaleFactor(0.74)
                .frame(width: 164, alignment: .leading).position(x: 218, y: 82)
        }.overlay {
            Text(orbitText("Not", "Note")).font(.system(size: 11.5, weight: .semibold, design: .serif))
                    .foregroundStyle(C.hex(0x542335))
                    .frame(width: 38, height: 16).background(C.gold.opacity(0.17 + 0.53 * emphasis), in: RoundedRectangle(cornerRadius: 3))
                    .background(C.hex(0xffd8ca), in: RoundedRectangle(cornerRadius: 3))
                    .overlay(RoundedRectangle(cornerRadius: 3).stroke(C.hex(0xd34b70).opacity(0.16 + 0.84 * emphasis), lineWidth: 1 + pulse))
                    .rotationEffect(.degrees(7)).position(x: 67, y: 77)
            }
    }
}

private struct CatalogDayPlot: View {
    typealias C=InkColor
    let day:InkDay
    private func total(_ seconds:Int,_ size:CGFloat)->Text {
        let number=Font.system(size:size,weight:.semibold).monospacedDigit(),unit=Font.system(size:size*0.58,weight:.medium)
        if seconds<60 {return Text("\(seconds)").font(number)+Text(orbitText(" sn"," sec")).font(unit)}
        var result=Text("")
        if seconds>=3600 {result=Text("\(seconds/3600)").font(number)+Text(orbitText(" sa "," h ")).font(unit)}
        return result+Text("\(seconds/60%60)").font(number)+Text(orbitText(" dk"," min")).font(unit)
    }
    var body:some View {
            VStack(spacing:0) {
                HStack(alignment:.top){
                    VStack(alignment:.leading,spacing:1){
                        Text(orbitText("Net ders","Study time")).foregroundStyle(C.blue)
                        total(day.seconds,27)
                    }
                    Spacer(minLength:4)
                    VStack(alignment:.trailing,spacing:3){
                        Text(orbitText("Tüm sayaçlar","All timers"))
                        total(day.counters,22)
                    }.foregroundStyle(C.hex(0xd2cddd))
                }.font(.system(size:14,weight:.medium)).lineLimit(1).minimumScaleFactor(0.62)
                Spacer()
                chart.overlay {
                    if day.spans.isEmpty {
                        Text(orbitText("Henüz çalışma yok","No study sessions yet")).foregroundStyle(C.gray).font(.system(size:14)).offset(y:-12)
                    }
                }
            }.frame(width:276,height:131)
    }
    private var chart:some View {
        let (start,end)=day.bounds,interval=end.timeIntervalSince(start)
        let zone=day.calendar.timeZone
        return VStack(spacing:7){
            Canvas {ctx,_ in
                let d=InkDrawing(ctx:ctx,time:0)
                func x(_ date:Date)->Double {276*date.timeIntervalSince(start)/interval}
                for i in 0...69 {d.dot(Double(i)*4,45,1,C.gray.opacity(0.33))}
                for (i,span) in day.spans.enumerated() {
                    let color=[C.blue,C.violet,C.mint][i%3]
                    let w=x(span.end)-x(span.start),h=min(43,12+span.seconds/60)
                    let box=CGRect(x:x(span.start),y:45-h,width:w,height:h)
                    d.fill(box,min(7,w/3),d.gradient(box.minY,45,[color,color.opacity(0.35)]))
                    for u in stride(from:box.minX+4,to:box.maxX-2,by:5) {d.line(u,box.minY+2,u,44,C.white.opacity(0.38),0.8)}
                }
                guard !day.spans.isEmpty else{return}
                let cursor=x(day.now)
                d.line(cursor,5,cursor,49,C.white.opacity(0.7),1)
                d.dot(cursor,5,3,C.white)
            }.frame(height:50)
            HStack {
                Text(CampusClock.format(start,"HH:mm",zone:zone));Spacer()
                Text(CampusClock.format(start+interval/2,"HH:mm",zone:zone));Spacer()
                Text(CampusClock.format(end,"HH:mm",zone:zone))
            }.foregroundStyle(C.gray).font(.system(size:12)).monospacedDigit()
        }
    }
}


/// The front sheet is the only layer that lifts. No URLs or thumbnails.
private struct CatalogPocket: View {
    typealias C = InkColor
    let lift: CGFloat
    private let plate = RoundedRectangle(cornerRadius: 10, style: .continuous)
    var body: some View {
        ZStack {
            Ellipse().fill(C.blue.opacity(0.13)).frame(width: 110,height: 84).blur(radius: 19).offset(y: 7)
            back.position(x: 71, y: 91)
            sheet(C.hex(0xff9677), symbol: "text.alignleft")
                .rotationEffect(.degrees(-16)).offset(x: -22, y: -3)
            sheet(C.hex(0xa1f9c5), symbol: "chart.bar.fill")
                .rotationEffect(.degrees(14)).offset(x: 22, y: -6)
            CatalogLandscape().frame(width: 74, height: 80)
                .clipShape(plate).overlay(plate.strokeBorder(.white.opacity(0.7), lineWidth: 2))
                .shadow(color: .black.opacity(0.33), radius: 4, x: -2, y: 0)
                // One transform keeps the short lift from snapping to whole pixels.
                .transformEffect(CGAffineTransform(translationX: 37, y: 40 - 14 - lift)
                    .rotated(by: -4 * .pi / 180).translatedBy(x: -37, y: -40))
            front.position(x: 71, y: 106)
            Image(systemName: "arrow.up.right").font(.system(size: 17, weight: .bold))
                .foregroundStyle(.white.opacity(0.9)).position(x: 71, y: 109)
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
private struct CatalogLandscape:View {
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



private struct CatalogLensSheet: View {
    private let center: CGFloat = 83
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
                Circle().fill(.white).frame(width:5).offset(x:-51)
            }.position(x:56,y:center)
        }.frame(width:112,height:132)
    }
}

private struct CatalogSharedTrack: View {
    let day: OverlapDay
    let date: Date
    let selection: DateInterval
    let pulse: CGFloat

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
            canvas.fill(shape, with: .color(mint.opacity(0.20 + 0.24 * Double(pulse))))
            canvas.stroke(shape, with: .color(.white.opacity(0.73 + 0.27 * Double(pulse))), lineWidth: 1.5 + pulse)
        }.accessibilityHidden(true)
    }
}
