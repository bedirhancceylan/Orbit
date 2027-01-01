import SwiftUI

struct SensorSystem: View {
    let data: MeterReadings
    let compact: Bool
    @State var selected: String?
    @State var historical = false
    @State private var leading: String?
    @Environment(\.colorScheme) private var scheme
    private var p: SystemPalette { .init(scheme) }
    private var metrics: [MeterReadings.Metric] { data.system.filter { $0.name != "GPU" || $0.number != nil } }
    private var primary: MeterReadings.Metric? {
        guard metrics.contains(where: { $0.number != nil }) else { return nil }
        if let selected, let existing = metrics.first(where: { $0.name == selected }) { return existing }
        let leader = Self.leader(metrics, after: leading)
        return metrics.first { $0.name == leader }
    }
    /// The highest value stands in the large ring. Two that are nearly equal must
    /// not change places with every sample.
    static func leader(_ metrics: [MeterReadings.Metric], after current: String?) -> String? {
        guard let top = metrics.max(by: { ($0.number ?? -1) < ($1.number ?? -1) }), let best = top.number else { return nil }
        if let kept = metrics.first(where: { $0.name == current })?.number, best - kept < 0.05 { return current }
        return top.name
    }

    var body: some View {
        Group {
            if let primary {
                if compact && !historical { panel(primary) }
                else {
                    VStack(spacing: compact ? 3 : 7) {
                        HStack {
                            if compact && historical && primary.name == "Disk" {
                                Text(orbitText("Disk\nkullanımı", "Disk\nusage"))
                                    .font(.system(size: 12, weight: .bold)).lineLimit(2)
                            } else {
                                Text(historical ? title(primary.name) : orbitText("Kullanım", "Usage"))
                                    .font(.system(size: compact ? 14 : 16, weight: .bold))
                            }
                            Spacer()
                            SystemSegments(left: orbitText("Şimdi", "Now"), right: orbitText("Son dakika", "Last minute"),
                                           second: $historical).frame(width: compact ? 156 : 181)
                        }
                        if historical {
                            let count = data.observations.measured(primary.name)
                            HStack(alignment: .lastTextBaseline) {
                                Text(SystemText.percent(primary.number))
                                    .font(.system(size: compact ? 21 : 32, weight: .bold)).monospacedDigit()
                                Spacer()
                                if let time = data.measuredAt {
                                    Text(OrbitFormat.current.time(time, seconds: true))
                                        .font(.system(size: 12, weight: .medium)).foregroundStyle(p.sub)
                                }
                                Text(orbitText("· \(count) sn", "· \(count) s"))
                                    .font(.system(size: 13, weight: .medium)).foregroundStyle(p.sub)
                            }
                            SystemHistory(timeline: data.observations, key: primary.name, tint: p.resource(primary.name))
                                .id(primary.name)
                        } else {
                            HStack(spacing: 8) {
                                ForEach(metrics, id: \.name) { metric in
                                    Button { select(metric) } label: {
                                        VStack(spacing: 8) {
                                            dial(metric, size: 59)
                                            Text(metric.name == "Disk" ? orbitText("Disk", "Drive") : title(metric.name))
                                                .font(.system(size: 13, weight: .medium)).foregroundStyle(p.sub)
                                        }.frame(maxWidth: .infinity).contentShape(Rectangle())
                                    }
                                }
                            }.frame(maxHeight: .infinity)
                        }
                    }.padding(compact ? 10 : 2)
                }
            } else { Text(data.unavailable ? orbitText("Ölçüm alınamadı", "Readings unavailable") : SystemText.wait) }
        }.buttonStyle(.plain).foregroundStyle(p.text).lineLimit(1).minimumScaleFactor(0.8)
            .onChange(of: Self.leader(metrics, after: leading), initial: true) { _, name in leading = name }
            // Keep the chosen metric through fluctuating peaks. If its channel
            // disappears, return to the overview before displaying another trace.
            .onChange(of: historical) { _, enabled in
                if enabled { selected = primary?.name }
            }
            .onChange(of: metrics.map(\.name)) { _, names in
                if let selected, !names.contains(selected) {
                    self.selected = nil
                    historical = false
                }
            }
    }

    private func title(_ key: String) -> String {
        switch key {
        case "Disk": return orbitText("Disk kullanımı", "Disk usage")
        case "CPU": return orbitText("İşlemci", "CPU")
        case "RAM": return SystemText.memory
        default: return key
        }
    }

    private func select(_ metric: MeterReadings.Metric) {
        selected = metric.name
        historical = true
    }

    private func dial(_ metric: MeterReadings.Metric, size: CGFloat) -> some View {
        ZStack {
            SystemDial(value: metric.number, color: p.resource(metric.name))
            VStack(spacing: 1) {
                Text(SystemText.percent(metric.number)).font(.system(size: compact ? (metric.name == "Disk" ? 18 : 22) : 15, weight: .bold))
                if compact {
                    if metric.name == "Disk" {
                        Text(orbitText("Disk\nkullanımı", "Disk\nusage")).lineLimit(2).multilineTextAlignment(.center)
                            .font(.system(size: 10, weight: .semibold)).foregroundStyle(p.sub)
                    } else {
                        Text(title(metric.name)).font(.system(size: 11, weight: .semibold)).foregroundStyle(p.sub)
                    }
                }
            }.monospacedDigit().frame(width: size - 12)
        }.frame(width: size, height: size)
    }

    private func panel(_ primary: MeterReadings.Metric) -> some View {
        HStack(spacing: 17) {
            Button { select(primary) } label: { dial(primary, size: 83) }
            VStack(spacing: 7) {
                let remaining = ["CPU", "RAM", "Disk", "GPU"].compactMap { key in
                    metrics.first { $0.name == key && key != primary.name }
                }
                ForEach(remaining, id: \.name) { item in
                    Button { select(item) } label: {
                        VStack(spacing: 4) {
                            HStack(spacing: 1) {
                                Text(title(item.name)).foregroundStyle(p.sub).minimumScaleFactor(0.76)
                                Spacer()
                                Text(SystemText.percent(item.number)).monospacedDigit()
                            }.font(.system(size: 12, weight: .semibold))
                            SystemBar(value: item.number, color: p.resource(item.name), height: 5)
                        }.contentShape(Rectangle())
                    }
                }
            }
        }.padding(.horizontal, 16)
    }
}

/// A row of bars without a name looks like the last seconds. These stand side by
/// side at one moment, one for each core.
enum CoreWords {
    static var cores: String { orbitText("Çekirdekler", "Cores") }
    static var now: String { orbitText("şu an", "now") }
    /// A sample that is held shows its own time, so it is no longer now.
    static func caption(held: Bool) -> String { held ? cores : cores + " · " + now }
}

struct SensorCores: View {
    let cores: [Double]
    var ink = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.cardIsLive) private var live
    @Environment(\.displayScale) private var density
    var body: some View {
        let p = SystemPalette(scheme)
        let colors = ink ? [InkColor.hex(0xE3D7FF), InkColor.hex(0x8454D5)] : [p.aqua, p.lilac]
        GeometryReader { proxy in
            if live {
                // Layers know where a pixel begins on a card of any size.
                ReadingBars(shares: cores, colors: colors, plate: p.plate, upright: true, duration: reduced ? nil : 0.20)
            } else {
                let size = proxy.size, far = CGPoint(x: size.width * density, y: size.height * density)
                let columns = ReadingColumns(cores.count, in: size, from: .zero, to: far)
                HStack(spacing: columns.step - columns.width) {
                    ForEach(cores.indices, id: \.self) { index in
                        ZStack(alignment: .bottom) {
                            RoundedRectangle(cornerRadius: min(4, columns.width / 3)).fill(p.plate)
                            RoundedRectangle(cornerRadius: min(4, columns.width / 3))
                                .fill(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
                                .frame(height: columns.length(cores[index]))
                        }.frame(width: columns.width, height: columns.height)
                    }
                }.offset(x: columns.first, y: columns.top)
            }
        }.animation(reduced || live ? nil : .brief(0.20), value: cores)
            .accessibilityHidden(true)
    }
}

struct SensorCPU: View {
    let data: MeterReadings
    let ink: Bool
    @State var held: MeterReadings?
    @Environment(\.colorScheme) private var scheme
    private var p: SystemPalette { .init(scheme) }

    @State private var processes = false
    private enum Control: Hashable { case resume, load }
    @FocusState private var focused: Control?
    private var action: String { held == nil ? orbitText("Ölçümü incele", "Inspect sample") : SystemText.resume }
    private func toggle() { held = held == nil ? data : nil }
    private func headline(_ value: MeterReadings, size: CGFloat) -> some View {
        Text(SystemText.percent(value.cpu)).font(.system(size: size, weight: .bold))
            .monospacedDigit().lineLimit(1).minimumScaleFactor(0.68)
    }
    private func named(_ cores: [Double], held: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            SensorCores(cores: cores, ink: true)
            if !cores.isEmpty {
                Text(CoreWords.caption(held: held)).font(.system(size: 12, weight: .medium))
                    .foregroundStyle(p.sub).lineLimit(1).fixedSize()
            }
        }
    }
    private func resume(_ stamp: Date) -> some View {
        HStack {
            Text(OrbitFormat.current.time(stamp)).font(.system(size: 15, weight: .bold))
            Spacer()
            Text(SystemText.resume).font(.system(size: 13, weight: .bold))
                .foregroundStyle(p.onMint).frame(width: 98, height: 26).background(p.mint, in: Capsule())
        }
    }
    var body: some View {
        let value = held ?? data
        Group {
            if ink {
                VStack(spacing: held == nil ? 13 : 8) {
                    if let stamp = held?.measuredAt {
                        Button(action: toggle) { resume(stamp).contentShape(Rectangle()) }.focused($focused, equals: .resume)
                    }
                    HStack(spacing: 16) {
                        Button(action: toggle) {
                            VStack(alignment: .leading, spacing: held == nil ? 8 : 2) {
                                Text(orbitText("İşlemci yükü", "CPU load")).font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(p.lilac)
                                headline(value, size: held == nil ? 42 : 27)
                            }.frame(width: 114, alignment: .leading).contentShape(Rectangle())
                        }.accessibilityHint(action).disabled(value.cpu == nil).focused($focused, equals: .load)
                        if value.cpu == nil {
                            Text(value.unavailable ? SystemText.unavailable : SystemText.wait)
                                .font(.system(size: 13, weight: .medium)).foregroundStyle(p.sub)
                                .frame(maxWidth: .infinity)
                        } else if held == nil {
                            Button { processes = true } label: {
                                named(value.cores, held: false).contentShape(Rectangle())
                            }.accessibilityLabel(CoreWords.cores).accessibilityHint(SystemText.processes)
                                .popover(isPresented: $processes) { SensorProcesses() }
                        } else { named(value.cores, held: true) }
                    }.frame(height: held == nil ? 72 : 46)
                    HStack {
                        Text(SystemText.memory).foregroundStyle(p.sub)
                        Spacer()
                        Text(SystemText.memory(value))
                    }.font(.system(size: 14, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                    SystemBar(value: value.system.first(where: { $0.name == "RAM" })?.number, color: p.lilac, height: 10)
                }.padding(.horizontal, 19)
            } else if value.cpu != nil {
                Button(action: toggle) {
                    VStack(spacing: 4) {
                        HStack(spacing: 6) {
                            if let stamp = held?.measuredAt {
                                Text(OrbitFormat.current.time(stamp))
                                    .font(.system(size: 14, weight: .bold)).monospacedDigit()
                                Text(SystemText.resume).font(.system(size: 12, weight: .bold))
                                    .padding(.horizontal, 9).frame(height: 26)
                                    .foregroundStyle(p.onMint).background(p.mint, in: Capsule())
                            } else {
                                Text(orbitText("İşlemci yükü", "CPU load")).font(.system(size: 15, weight: .bold))
                            }
                            Spacer(minLength: 0)
                            headline(value, size: 22).foregroundStyle(p.aqua)
                        }
                        SystemHistory(timeline: value.observations, key: "CPU", tint: p.aqua)
                        HStack {
                            let span = value.observations.measured("CPU")
                            Text(SystemText.duration(Double(span)))
                            Spacer()
                            let peak = value.observations.points.compactMap { $0.values["CPU"] }.max()
                            Text(orbitText("Tepe", "Peak") + " " + SystemText.percent(peak))
                        }.font(.system(size: 12, weight: .medium)).monospacedDigit().foregroundStyle(p.sub)
                    }.padding(.horizontal, 15).padding(.vertical, 11)
                        .lineLimit(1).minimumScaleFactor(0.85).contentShape(Rectangle())
                }.accessibilityHint(action)
            } else { Text(data.unavailable ? SystemText.unavailable : SystemText.wait) }
        }.foregroundStyle(p.text).buttonStyle(.plain)
            // The line that goes on with the reading goes away. The load below it holds the next one.
            .keyboardPass($focused, when: held == nil) { $0 == .resume && held == nil ? .load : nil }
            .frame(width: ink ? WidgetSize.width : WidgetSize.sheetWidth,
                   height: ink ? WidgetSize.wide.height : WidgetSize.wide.sheet.height)
            .background(ink ? p.background : Color.clear)
    }
}

/// Process names are requested only while the dedicated detail is visible.
/// Plain CPU tiles never subscribe to them.
private struct SensorProcesses: View {
    @StateObject private var session = MeterSession()
    @State private var client = UUID()
    @State private var visible = false
    var body: some View {
        Group {
            if let reading = session.snapshot { SensorActivity(data: reading, compact: false) }
            else { Text(SystemText.wait) }
        }.frame(width: WidgetSize.wide.content.width, height: WidgetSize.wide.content.height).padding(WidgetSize.inset)
            .background(MeterVisibility(visible: $visible))
            .onChange(of: visible, initial: true) { _, active in
                session.observe(client, query: .activity, enabled: active)
            }
            .onDisappear { session.observe(client, query: .activity, enabled: false) }
    }
}

struct ProcessSample: Equatable {
    let program: MeterReadings.Program
    let memory: Bool
    let time: Date
    var value: String { memory ? SystemText.bytes(program.bytes) : OrbitFormat.current.percent(program.load) }
    /// The load of the Mac above ends at 100 percent, the load of one process does not.
    static var scale: String { orbitText("%100 bir çekirdeğin tamamıdır", "100% is one full core") }
}

struct SystemProgramIcon: View {
    let name: String
    let side: CGFloat
    private var appearance: (String, Color, Color) {
        switch name {
        case "Draft": return ("doc.text", InkColor.hex(0x70DAF5), InkColor.hex(0x335BC6))
        case "Sketch": return ("diamond", InkColor.hex(0xFFCF77), InkColor.hex(0xEB603A))
        case "Read": return ("book.closed", InkColor.hex(0xD7A6FF), InkColor.hex(0x8053D6))
        default: return ("app.dashed", InkColor.hex(0x7D90AB), InkColor.hex(0x405476))
        }
    }
    var body: some View {
        let (symbol, top, bottom) = appearance
        Group {
            if symbol == "app.dashed" { Text(String(name.prefix(1)).uppercased()) }
            else { Image(systemName: symbol) }
        }.font(.system(size: side * 0.56, weight: .medium)).foregroundStyle(.white)
            .frame(width: side, height: side)
            .background(LinearGradient(colors: [top, bottom], startPoint: .top, endPoint: .bottom),
                        in: RoundedRectangle(cornerRadius: side * 0.27, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// The programs that work hardest. The square card also says how hard the Mac itself works.
struct SensorActivity: View {
    let data: MeterReadings
    let compact: Bool
    @State var memory = false
    @State var selected: ProcessSample?
    @State private var pointed = false
    @State private var anchored: [ProcessSample]?
    @FocusState private var focused: Int?
    @Environment(\.colorScheme) private var scheme
    private var p: SystemPalette { .init(scheme) }
    var body: some View {
        Group {
            if compact { square }
            else if let selected { detail(selected) }
            else {
                VStack(spacing: 4) {
                    HStack {
                        Text(SystemText.processes).font(.system(size: 16, weight: .bold))
                        Spacer()
                        SystemSegments(left: "CPU", right: "RAM", second: $memory).frame(width: 121)
                    }
                    if !data.cores.isEmpty {
                        HStack(spacing: 10) {
                            Text(CoreWords.caption(held: false)).font(.system(size: 12, weight: .medium)).foregroundStyle(p.sub)
                                .fixedSize().accessibilityHidden(true)
                            SensorCores(cores: data.cores)
                        }.frame(height: 25)
                    }
                    processRows
                    Spacer(minLength: 0)
                }
            }
        }.buttonStyle(.plain).lineLimit(1).minimumScaleFactor(0.82)
            .padding(compact ? WidgetSize.inset : 2).foregroundStyle(p.text)
    }

    /// The load leads, memory has one line, and the switch stands beside the list that it sorts.
    /// A process that is looked at takes the place of the list. Nothing above it moves.
    private var square: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(orbitText("İşlemci yükü", "CPU load")).font(.system(size: 13, weight: .semibold)).foregroundStyle(p.sub).frame(height: 18)
                    Text(SystemText.percent(data.cpu)).clockType(46, p.aqua, .bold, minimum: 0.6).workReading(SystemText.percent(data.cpu)).frame(height: 50)
                }.frame(width: 128, alignment: .leading).accessibilityElement(children: .combine)
                if !data.cores.isEmpty {
                    VStack(alignment: .leading, spacing: 5) {
                        SensorCores(cores: data.cores).frame(height: 48)
                        Text(CoreWords.caption(held: false)).font(.system(size: 12, weight: .medium)).foregroundStyle(p.sub)
                    }.padding(.top, 2).accessibilityHidden(true)
                }
            }.frame(height: 72, alignment: .top)
            HStack(alignment: .firstTextBaseline) {
                Text(SystemText.memory).font(.system(size: 14, weight: .semibold))
                Spacer()
                Text(SystemText.memory(data)).font(.system(size: 13, weight: .medium)).monospacedDigit().foregroundStyle(p.sub)
            }.frame(height: 20).padding(.top, 14).accessibilityElement(children: .combine)
            SystemBar(value: data.system.first(where: { $0.name == "RAM" })?.number, color: p.lilac, height: 6).padding(.top, 4)
            HStack(spacing: 8) {
                Button {
                    if let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.ActivityMonitor") {
                        NSWorkspace.shared.open(app)
                    }
                } label: {
                    HStack(spacing: 5) {
                        Text(SystemText.processes).font(.system(size: 15, weight: .semibold))
                        Image(systemName: "arrow.up.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(p.sub)
                    }.frame(height: 24).contentShape(Rectangle())
                }.accessibilityHint(orbitText("Etkinlik Monitörü’nü açar", "Opens Activity Monitor")).help(orbitText("Etkinlik Monitörü", "Activity Monitor"))
                Spacer(minLength: 0)
                if selected == nil {
                    CardSwitch(names: ["CPU", "RAM"], chosen: Binding(get: { memory ? 1 : 0 }, set: { memory = $0 == 1 })).frame(width: 120)
                } else { close }
            }.frame(height: 26).padding(.top, 24)
            Group {
                if let selected { sample(selected) } else { processRows }
            }.padding(.top, 12)
            Spacer(minLength: 0)
        }.frame(width: WidgetSize.square.content.width, height: WidgetSize.square.content.height)
    }
    private var close: some View {
        Button { selected = nil } label: {
            Image(systemName: "xmark").font(.system(size: 13, weight: .bold))
                .frame(width: 26, height: 26).background(p.plate, in: Circle())
        }.accessibilityLabel(orbitText("Kapat", "Close")).help(orbitText("Kapat", "Close"))
    }
    private func stamp(_ sample: ProcessSample) -> String {
        let date = OrbitFormat.current.time(sample.time)
        return orbitText("Son ölçüm \(date)", "Sample at \(date)")
    }
    private func sample(_ sample: ProcessSample) -> some View {
        HStack(alignment: .top, spacing: 12) {
            SystemProgramIcon(name: sample.program.name, side: 44)
            VStack(alignment: .leading, spacing: 3) {
                Text(sample.program.name).font(.system(size: 16, weight: .bold)).truncationMode(.middle).help(sample.program.name)
                Text(stamp(sample)).font(.system(size: 12)).foregroundStyle(p.sub)
                if !sample.memory { Text(ProcessSample.scale).font(.system(size: 12)).foregroundStyle(p.sub) }
            }
            Spacer(minLength: 0)
            Text(sample.value).font(.system(size: 22, weight: .bold)).monospacedDigit().foregroundStyle(p.aqua).layoutPriority(1)
        }
    }

    /// Hover and keyboard focus must keep the sample that was offered.
    /// Rows are snapshots. A change in rank must never retarget a click.
    private var processRows: some View {
        let current = (memory ? data.topMemory : data.top).map {
            ProcessSample(program: $0, memory: memory, time: data.measuredAt ?? .distantPast)
        }
        let rows = (!current.isEmpty && anchored?.first?.memory == memory) ? anchored ?? current : current
        return VStack(spacing: compact ? 11 : 2) {
            if rows.isEmpty {
                Text(orbitText("İşlemler gösterilemiyor", "Processes unavailable"))
                    .font(.system(size: 13)).foregroundStyle(p.sub)
            }
            ForEach(rows.indices, id: \.self) { i in
                let sample = rows[i]
                Button {
                    if sample.time != .distantPast { selected = sample }
                } label: {
                    HStack(spacing: 9) {
                        SystemProgramIcon(name: sample.program.name, side: compact ? 24 : 22)
                        Text(sample.program.name).truncationMode(.tail)
                        Spacer(minLength: 5)
                        Text(sample.value).monospacedDigit().layoutPriority(1)
                    }.font(.system(size: compact ? 15 : 14, weight: .medium)).frame(height: 24)
                        .contentShape(Rectangle())
                }.focused($focused, equals: i).help(sample.program.name + " · " + sample.value + (memory ? "" : " · " + ProcessSample.scale))
            }
        }
        .onHover { pointed = $0 }
        .onChange(of: pointed || focused != nil) { _, holding in
            anchored = holding && !current.isEmpty ? current : nil
        }
        .onChange(of: memory) { _, _ in anchored = nil }
        .onChange(of: current.isEmpty) { _, empty in if empty { anchored = nil } }
        .onDisappear { anchored = nil; pointed = false }
    }

    private func detail(_ sample: ProcessSample) -> some View {
        VStack(spacing: 14) {
            HStack {
                Text(SystemText.processes).font(.system(size: 16, weight: .bold))
                Spacer()
                close
            }
            Spacer(minLength: 0)
            HStack(spacing: 16) {
                SystemProgramIcon(name: sample.program.name, side: 58)
                VStack(alignment: .leading, spacing: 8) {
                    Text(sample.program.name).font(.system(size: 20, weight: .bold)).help(sample.program.name)
                    Text(stamp(sample)).font(.system(size: 13)).foregroundStyle(p.sub)
                }
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 7) {
                    Text(sample.value).font(.system(size: 24, weight: .semibold)).foregroundStyle(p.aqua)
                    Text(sample.memory ? "RAM" : "CPU").font(.system(size: 13)).foregroundStyle(p.sub)
                }.layoutPriority(1)
            }
            Spacer(minLength: 0)
        }
    }
}
