import SwiftUI

/// R19-08. Local examples only. No reminder, pasteboard, application or file queries.
struct CatalogWorkSummary: View {
    let entry: CatalogEntry

    static func supports(_ entry: CatalogEntry) -> Bool {
        switch entry {
        case .panel(.three), .tool(.reminders), .tool(.apps), .tool(.shortcut),
             .tool(.clipboard), .tool(.dropZone), .tool(.dropTools), .tool(.photos),
             .tool(.landscape): return true
        default: return false
        }
    }

    @Environment(\.catalogPulse) private var emphasis
    private let sub = Color.rgb(0xBBC2CF)
    private let mint = Color.rgb(0x7CF2C4)
    private let sky = Color.rgb(0x89D7FF)
    private let gold = Color.rgb(0xFFD779)
    private let lilac = Color.rgb(0xC3ABFF)
    private var format: OrbitFormat { .current }

    var body: some View {
        Group {
            switch entry {
            case .tool(.photos): photograph
            case .tool(.landscape): CatalogPersonalArt(entry: .tool(.landscape))
            default:
                content
                    .padding(.horizontal, 20)
                    .padding(.vertical, 15)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.rgb(0x0A0C10))
        .environment(\.colorScheme, .dark)
        .environment(\.catalogPulse, 0)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ViewBuilder private var content: some View {
        switch entry {
        case .panel(.three): tasks
        case .tool(.reminders): reminders
        case .tool(.apps): apps
        case .tool(.shortcut): shortcuts
        case .tool(.clipboard): history
        case .tool(.dropZone): shelf
        case .tool(.dropTools): resize
        default: EmptyView()
        }
    }

    private func label(_ text: String, _ size: CGFloat, _ tint: Color = .white,
                       _ weight: Font.Weight = .semibold) -> some View {
        Text(verbatim: text).font(.system(size: size, weight: weight))
            .monospacedDigit().foregroundStyle(tint).fixedSize()
    }

    private func instant(_ hour: Int, _ minute: Int = 0) -> Date {
        // Tuesday, December 29. The two reminders use the catalogue's UTC example date.
        Date(timeIntervalSince1970: 1_798_502_400 + Double(hour * 3600 + minute * 60))
    }

    private var separator: some View {
        Rectangle().fill(sub.opacity(0.18)).frame(height: 1)
    }

    private var tasks: some View {
        let rows = StudyBoard.example.rows
        let count = rows.filter { $0.finished != nil }.count
        return VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 17) {
                label("\(count) / \(rows.count)", 21, mint, .bold)
                HStack(spacing: 5) {
                    ForEach(rows) { row in
                        Capsule().fill(row.finished == nil ? Color.rgb(0x2B333D) : mint).frame(height: 6)
                    }
                }
            }
            ForEach(rows) { row in
                let complete = row.finished != nil
                HStack(spacing: 9) {
                    Group {
                        if complete {
                            Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(mint)
                        } else {
                            Capsule().fill(sub).frame(width: 9, height: 2)
                        }
                    }.frame(width: 14)
                    label(row.title, 18, complete ? sub : .white, complete ? .medium : .semibold)
                        .strikethrough(complete)
                }
            }
        }
    }

    private var reminders: some View {
        let names = [orbitText("Kitabı iade et", "Return book"), orbitText("Çiçekleri sula", "Water plants")]
        let dates = [instant(16), instant(18, 30)]
        return VStack(alignment: .leading, spacing: 11) {
            label(format.date(instant(0), zone: .gmt, template: "EEEE d MMMM"), 17, sub)
            separator
            ForEach(0..<2, id: \.self) { i in
                HStack(spacing: 9) {
                    Image(systemName: i == 0 ? "book.closed.fill" : "leaf.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(i == 0 ? lilac : mint).frame(width: 24)
                    label(names[i], 18)
                    Spacer(minLength: 0)
                    label(format.time(dates[i], zone: .gmt), 19, gold, .bold)
                }.frame(height: 31)
            }
        }
    }

    private var apps: some View {
        let names = [orbitText("Çizim", "Sketch"), orbitText("Kamera", "Camera"), orbitText("Ses", "Audio")]
        return HStack(spacing: 9) {
            ForEach(names.indices, id: \.self) { i in
                VStack(spacing: 13) {
                    WorkAppIcon(index: i).frame(width: 69, height: 69)
                    label(names[i], 18)
                }.frame(maxWidth: .infinity)
            }
        }
    }

    private var shortcuts: some View {
        let names = [orbitText("Odak", "Focus"), orbitText("Akşam", "Evening"),
                     orbitText("Not al", "Note"), orbitText("Sunum", "Present")]
        let hues = [mint, lilac, Color.rgb(0xFFB484), sky]
        return VStack(spacing: 15) {
            ForEach(0..<2, id: \.self) { row in
                if row == 1 { separator }
                HStack(spacing: 12) {
                    ForEach(0..<2, id: \.self) { column in
                        let i = row * 2 + column
                        HStack(spacing: 8) {
                            WorkLayers(tint: hues[i], spread: i == 0 ? emphasis : 0)
                                .frame(width: 34, height: 44)
                            label(names[i], 18)
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
    }

    private var history: some View {
        HStack(spacing: 10) {
            UtilityArtwork(kind: .clipboard, side: 65)
            VStack(alignment: .leading, spacing: 11) {
                label(orbitText("Tasarım taslağı", "Design draft"), 18)
                separator
                label("example.org", 18)
                separator
                label(orbitText("Yarın ", "Tomorrow ") + format.time(instant(10), zone: .gmt), 18)
            }
        }
    }

    private var shelf: some View {
        let names = [orbitText("Taslak.pdf", "Draft.pdf"), orbitText("Deney.csv", "Data.csv"),
                     orbitText("Kıyı.jpg", "Coast.jpg")]
        let colors = [Color.rgb(0xFF839D), mint, lilac]
        return HStack(spacing: 11) {
            VStack(alignment: .leading, spacing: 16) {
                ForEach(names.indices, id: \.self) { i in
                    HStack(spacing: 10) {
                        Capsule().fill(colors[i]).frame(width: 3, height: 17)
                        label(names[i], 18)
                    }
                }
            }
            Spacer(minLength: 0)
            ZStack {
                RoundedRectangle(cornerRadius: 10).fill(Color.rgb(0x243C66))
                    .frame(width: 102, height: 62).offset(y: 12)
                UtilityArtwork(kind: .image, side: 63).rotationEffect(.degrees(13)).offset(x: 26, y: -8)
                WorkSpreadsheet().frame(width: 53, height: 54).offset(x: 1, y: -3)
                UtilityArtwork(kind: .pdf, side: 55).rotationEffect(.degrees(-12)).offset(x: -30, y: -18)
                RoundedRectangle(cornerRadius: 9)
                    .fill(LinearGradient(colors: [.rgb(0x99E6FD), .rgb(0x4BADF6), .rgb(0x3765C9)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 109, height: 39)
                    .overlay(RoundedRectangle(cornerRadius: 9).stroke(.white.opacity(0.28), lineWidth: 1))
                    .overlay(Capsule().fill(Color.rgb(0x183C6B)).frame(width: 32, height: 5))
                    .offset(y: 28)
            }.frame(width: 114, height: 116)
        }
    }

    private var resize: some View {
        VStack(spacing: 13) {
            HStack(spacing: 0) {
                WorkCoast().frame(width: 104, height: 78).frame(width: 107)
                Spacer(minLength: 0)
                VStack(spacing: 6) {
                    Image(systemName: "arrow.right").font(.system(size: 20, weight: .medium))
                    label(format.percent(50), 18, sky, .bold)
                }.foregroundStyle(sky)
                Spacer(minLength: 0)
                WorkCoast().frame(width: 52, height: 39).frame(width: 107)
            }
            HStack(spacing: 0) {
                label("2400 × 1800", 18, sub).frame(width: 107)
                Spacer(minLength: 1)
                label("1200 × 900", 18, mint).frame(width: 107)
            }
        }
    }

    private var photograph: some View {
        ZStack(alignment: .topTrailing) {
            WorkLake()
            label("3 / 12", 19, .white, .bold).padding(.top, 16).padding(.trailing, 22)
        }
    }
}

private struct WorkAppIcon: View {
    let index: Int
    private let colors = [[0x86D5FF, 0x3154BD], [0xFFDB97, 0xFB5666], [0xD69DFF, 0x5334B6]]
    var body: some View {
        ZStack {
            let shape = RoundedRectangle(cornerRadius: 17, style: .continuous)
            shape.fill(LinearGradient(colors: colors[index].map { Color.rgb($0) }, startPoint: .top, endPoint: .bottom))
                .overlay(shape.strokeBorder(.white.opacity(0.24), lineWidth: 1))
            switch index {
            case 0:
                Canvas { c, _ in
                    c.translateBy(x: 45, y: 8)
                    c.rotate(by: .degrees(35))
                    let coat = Gradient(colors: [Color.rgb(0x9FADCE), .white, Color.rgb(0xD6DCF8)])
                    c.fill(Path(roundedRect: .init(x: 0, y: 0, width: 15, height: 41), cornerRadius: 2),
                           with: .linearGradient(coat, startPoint: .zero, endPoint: .init(x: 15, y: 0)))
                    c.fill(Path(roundedRect: .init(x: 0, y: 0, width: 15, height: 6), cornerRadius: 2),
                           with: .color(.rgb(0xFF666A)))
                    var tip = Path()
                    tip.addLines([.init(x: 0, y: 41), .init(x: 15, y: 41), .init(x: 7.5, y: 56)])
                    c.fill(tip, with: .color(.rgb(0xFFD88E)))
                    c.clip(to: Path(CGRect(x: 0, y: 49, width: 15, height: 8)))
                    c.fill(tip, with: .color(.rgb(0x182030)))
                }
            case 1:
                ZStack {
                    RoundedRectangle(cornerRadius: 4).fill(Color.rgb(0x303044)).frame(width: 13, height: 11).offset(x: -14, y: -15)
                    RoundedRectangle(cornerRadius: 8).fill(Color.rgb(0x303044)).frame(width: 51, height: 33)
                    Circle().fill(RadialGradient(colors: [.rgb(0xBDEFFF), .rgb(0x364668), .rgb(0x111530)],
                                                 center: .init(x: 0.32, y: 0.3), startRadius: 0, endRadius: 18))
                        .frame(width: 25, height: 25).overlay(Circle().stroke(Color.rgb(0x90ACCA), lineWidth: 2.4))
                    Circle().fill(.white).frame(width: 4, height: 4).offset(x: -4, y: -4)
                    Circle().fill(Color.rgb(0xFFEB93)).frame(width: 4, height: 4).offset(x: 19, y: -10)
                }
            default:
                HStack(spacing: 3) {
                    ForEach([CGFloat(14), 27, 43, 22, 31, 17, 11], id: \.self) { height in
                        Capsule().fill(.white).frame(width: 4, height: height)
                    }
                }
            }
        }
    }
}

private struct WorkLayers: View {
    let tint: Color
    let spread: CGFloat
    var body: some View {
        Canvas { c, _ in
            for layer in 0..<3 {
                // Separate the three layers around a fixed centre. No launch
                // control is shown until a real shortcut can be run.
                let y = 22 + CGFloat(1 - layer) * (8 + 4.5 * spread)
                var rhombus = Path()
                rhombus.addLines([.init(x: 1, y: y), .init(x: 17, y: y - 8),
                                  .init(x: 33, y: y), .init(x: 17, y: y + 8)])
                rhombus.closeSubpath()
                c.fill(rhombus, with: .linearGradient(Gradient(colors: [.white, tint, tint.opacity(0.62)]),
                                                       startPoint: .init(x: 15, y: y - 8), endPoint: .init(x: 17, y: y + 8)))
                c.stroke(rhombus, with: .color(.rgb(0x0A0C10)), style: .init(lineWidth: 0.8, lineJoin: .round))
            }
        }
    }
}

private struct WorkSpreadsheet: View {
    var body: some View {
        Canvas { c, size in
            c.scaleBy(x: size.width / 43, y: size.height / 39)
            var page = Path()
            page.addLines([.init(x: 8, y: 2), .init(x: 26, y: 2), .init(x: 35, y: 11),
                           .init(x: 35, y: 37), .init(x: 8, y: 37)])
            c.fill(page, with: .linearGradient(Gradient(colors: [.white, .rgb(0xA1E4CC)]),
                                               startPoint: .init(x: 8, y: 3), endPoint: .init(x: 35, y: 37)))
            var fold = Path()
            fold.addLines([.init(x: 26, y: 2), .init(x: 26, y: 11), .init(x: 35, y: 11)])
            c.fill(fold, with: .color(.rgb(0x65BDA2)))
            for row in 0..<4 {
                for column in 0..<3 {
                    let rect = CGRect(x: 12 + column * 7, y: 14 + row * 5, width: 6, height: 4)
                    c.fill(Path(rect), with: .color(.rgb(row == 0 ? 0x137B65 : 0x52B799)))
                }
            }
        }
    }
}

private struct WorkCoast: View {
    var body: some View {
        Canvas { c, size in
            c.scaleBy(x: size.width / 120, y: size.height / 90)
            let sky = Gradient(colors: [.rgb(0x32317C), .rgb(0xBA668E), .rgb(0xFFDB97)])
            c.fill(Path(CGRect(x: 0, y: 0, width: 120, height: 90)),
                   with: .linearGradient(sky, startPoint: .zero, endPoint: .init(x: 0, y: 61)))
            c.fill(Path(ellipseIn: CGRect(x: 65, y: 26, width: 33, height: 33)), with: .color(.rgb(0xFFF3B8)))
            func peaks(_ points: [(Int, Int)], _ color: Int) {
                var p = Path()
                p.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
                c.fill(p, with: .color(.rgb(color)))
            }
            peaks([(0, 25), (17, 38), (28, 24), (50, 46), (65, 32), (87, 54), (120, 29), (120, 90), (0, 90)], 0x69588C)
            peaks([(0, 31), (21, 47), (32, 39), (58, 60), (81, 58), (120, 34), (120, 90), (0, 90)], 0x3D3B77)
            let water = Gradient(colors: [.rgb(0xF4B4AA), .rgb(0xA9B5DA), .rgb(0x326184)])
            c.fill(Path(CGRect(x: 0, y: 62, width: 120, height: 28)),
                   with: .linearGradient(water, startPoint: .init(x: 0, y: 61), endPoint: .init(x: 0, y: 90)))
            peaks([(0, 47), (43, 65), (29, 68), (63, 90), (0, 90)], 0x161F41)
            peaks([(120, 44), (91, 62), (103, 67), (79, 90), (120, 90)], 0x161F41)
            for i in 0..<8 {
                let rect = CGRect(x: 72 + i % 3 * 3, y: 63 + i * 3, width: 12 - i, height: 1)
                c.fill(Path(rect), with: .color(.white.opacity(0.56)))
            }
        }.clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

/// The original sailboat composition, redrawn at the available width so the
/// gallery counter can remain native text at both sizes, without two badges.
private struct WorkLake: View {
    var body: some View {
        Canvas { c, size in
            c.translateBy(x: (size.width - 320) / 2, y: 0)
            let sky = Gradient(colors: [.rgb(0x071433), .rgb(0x213E71), .rgb(0x885F93), .rgb(0xE496A2), .rgb(0xFFE1A6)])
            c.fill(Path(CGRect(x: 0, y: 0, width: 320, height: 110)),
                   with: .linearGradient(sky, startPoint: .zero, endPoint: .init(x: 0, y: 110)))
            for i in 0..<82 {
                let x = (17 + Double(i * i) * 13.57).truncatingRemainder(dividingBy: 320)
                let y = abs(sin(Double(i) * 1.35)) * 44
                let r = i.isMultiple(of: 9) ? 1.6 : 1.0
                let star = Path(ellipseIn: CGRect(x: x, y: y, width: r, height: r))
                c.fill(star, with: .color(.white.opacity(0.32 + Double(i % 5) * 0.12)))
            }
            let glow = Gradient(colors: [Color.rgb(0xFFD7A2).opacity(0.85), .clear])
            c.fill(Path(CGRect(x: 0, y: 0, width: 320, height: 110)),
                   with: .radialGradient(glow, center: .init(x: 157, y: 70), startRadius: 2, endRadius: 75))
            c.fill(Path(ellipseIn: CGRect(x: 139, y: 46, width: 36, height: 36)), with: .color(.rgb(0xFFF2CE)))
            mountains(c)
            let water = Gradient(colors: [.rgb(0xDA96A0), .rgb(0x515F93), .rgb(0x22405F), .rgb(0x091932)])
            let surface = Path(CGRect(x: 0, y: 108, width: 320, height: 60))
            c.fill(surface, with: .linearGradient(water, startPoint: .init(x: 0, y: 108), endPoint: .init(x: 0, y: 168)))
            var mirror = c
            mirror.clip(to: surface)
            mirror.translateBy(x: 0, y: 202)
            mirror.scaleBy(x: 1, y: -0.87)
            mountains(mirror)
            c.fill(surface, with: .color(.rgb(0x0A0C10).opacity(0.35)))
            for i in 0..<160 {
                let x = (Double(i) * 93.51).truncatingRemainder(dividingBy: 320)
                let y = 109 + (Double(i) * 7.45).truncatingRemainder(dividingBy: 59)
                c.fill(Path(CGRect(x: x, y: y, width: 4 + Double(i % 17), height: 0.7)), with: .color(.white.opacity(0.13)))
            }
            for i in 0..<32 {
                let n = Double(i)
                let rect = CGRect(x: 151 + sin(n * 2.7) * 6 - n * 0.2, y: 109 + n * 1.23,
                                  width: 6 + abs(cos(n)) * 18, height: 0.46 + n * 0.024)
                c.fill(Path(rect), with: .color(.rgb(0xFFE1B0).opacity(0.89 - n * 0.019)))
            }
            shape(c, [(160, 92), (160, 121), (142, 121)], 0xFFF3DF)
            shape(c, [(162, 100), (162, 121), (173, 121)], 0xEAA685)
            c.fill(Path(CGRect(x: 160, y: 91, width: 1.5, height: 34)), with: .color(.rgb(0x182338)))
            shape(c, [(139, 123), (176, 122), (171, 128), (145, 128)], 0x09152A)
            let shade = Gradient(colors: [Color.rgb(0x071121).opacity(0.85), .clear])
            c.fill(Path(CGRect(x: 165, y: 0, width: 155, height: 84)),
                   with: .radialGradient(shade, center: .init(x: 274, y: 17), startRadius: 18, endRadius: 66))
        }
    }

    private func shape(_ c: GraphicsContext, _ points: [(CGFloat, CGFloat)], _ color: Int) {
        var p = Path()
        p.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
        c.fill(p, with: .color(.rgb(color)))
    }

    private func mountains(_ c: GraphicsContext) {
        shape(c, [(0, 46), (33, 61), (61, 40), (85, 59), (137, 76), (168, 70), (186, 77),
                  (213, 63), (259, 72), (297, 49), (320, 62), (320, 108), (0, 108)], 0x776F9C)
        shape(c, [(23, 69), (61, 40), (85, 59), (134, 79), (74, 60), (60, 49), (52, 59), (43, 55)], 0xF9CED8)
        shape(c, [(0, 48), (48, 68), (76, 55), (118, 87), (143, 78), (179, 88), (230, 65),
                  (260, 45), (276, 53), (301, 46), (320, 54), (320, 108), (0, 108)], 0x43557F)
        shape(c, [(203, 82), (260, 45), (262, 52), (274, 58), (257, 55), (237, 73),
                  (242, 62), (214, 79), (231, 65)], 0xB8BEDB)
        shape(c, [(0, 60), (70, 84), (122, 101), (181, 101), (255, 87), (320, 58), (320, 108), (0, 108)], 0x233854)
        for i in 0..<2 {
            var side = c
            if i == 1 {
                side.translateBy(x: 320, y: 0)
                side.scaleBy(x: -1, y: 1)
            }
            var pines = Path()
            for j in 0..<53 {
                let x = CGFloat(j) * 2.15
                let y = 79 + x * 0.25
                let height = (0.9 - x / 150) * (10 + 16 * abs(cos(x * 1.3)))
                pines.move(to: .init(x: x - 3, y: y))
                pines.addLine(to: .init(x: x, y: y - height))
                pines.addLine(to: .init(x: x + 3, y: y))
                pines.closeSubpath()
            }
            side.fill(pines, with: .color(.rgb(0x0E2335)))
            shape(side, [(0, 72), (111, 105), (130, 108), (0, 108)], 0x0E2335)
        }
    }
}
