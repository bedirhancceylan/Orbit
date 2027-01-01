import SwiftUI

extension SystemReadings.Power {
    var remainingLabel: String? {
        guard let minutes, minutes > 0 else { return nil }
        let time = OrbitFormat.current.duration(minutes: minutes)
        if charging { return orbitText("Dolmasına \(time)", "\(time) until full") }
        guard onBattery, !plugged else { return nil }
        return orbitText("\(time) kaldı", "\(time) left")
    }

    var thermalLabel: String? {
        guard let thermal else { return nil }
        switch thermal {
        case .nominal: return orbitText("Normal", "Nominal")
        case .fair: return orbitText("Orta", "Fair")
        case .serious: return orbitText("Yüksek", "Serious")
        case .critical: return orbitText("Kritik", "Critical")
        @unknown default: return nil
        }
    }

    var statusLabel: String {
        if charging { return orbitText("Şarj oluyor", "Charging") }
        if level == 1 { return orbitText("Dolu", "Full") }
        if plugged || adapterWatts != nil { return orbitText("Prize bağlı", "Plugged in") }
        if onBattery { return orbitText("Pilde", "On battery") }
        return "—"
    }
}

struct SensorBatteries: View {
    let data: MeterReadings
    @State private var page = 0
    @Environment(\.colorScheme) private var scheme
    private var p: SystemPalette { .init(scheme) }
    var body: some View {
        let rows = MeterSource.rows(data)
        let count = (rows.count + 2) / 3
        if rows.isEmpty {
            Text(data.powerSource?.hasBattery == false ? orbitText("Pil bulunamadı", "No battery found") : SystemText.unavailable)
                .font(.system(size: 13, weight: .medium))
        } else {
            Button {
                if count > 1 { page = (page + 1) % count }
            } label: {
                HStack(spacing: 4) {
                    let offset = max(0, min(page, count - 1)) * 3
                    ForEach(offset..<min(offset + 3, rows.count), id: \.self) { i in
                        let battery = rows[i]
                        let name = battery.name == "This Mac" && battery.symbol == "laptopcomputer" ?
                            orbitText("Bu Mac", "This Mac") : battery.name
                        VStack(spacing: 4) {
                            ZStack {
                                let tint = ChargeTint(level: battery.level ?? 1, power: battery.charging ? 1 : 0, light: scheme == .light)
                                SystemDial(value: battery.level, color: tint.line.color, stroke: 4)
                                    .id(battery.symbol + ":" + battery.name)
                                Image(systemName: battery.symbol).font(.system(size: 19, weight: .medium))
                            }.frame(width: 54, height: 54)
                                .overlay(alignment: .bottomTrailing) {
                                    if battery.charging {
                                        Image(systemName: "bolt.fill").font(.system(size: 11, weight: .bold))
                                            .foregroundStyle(p.onMint).frame(width: 17, height: 17)
                                            .background(p.mint, in: Circle())
                                            .accessibilityLabel(orbitText("Şarj oluyor", "Charging"))
                                    }
                                }
                            Text(SystemText.percent(battery.level)).font(.system(size: 16, weight: .semibold)).monospacedDigit()
                            Text(name).foregroundStyle(p.sub).font(.system(size: 12, weight: .medium))
                                .lineLimit(1).minimumScaleFactor(0.8).truncationMode(.middle)
                        }.frame(maxWidth: .infinity)
                            .accessibilityElement(children: .combine)
                            .help(name + " · " + SystemText.percent(battery.level))
                    }
                }.padding(.horizontal, 8).contentShape(Rectangle()).foregroundStyle(p.text)
            }.buttonStyle(.plain)
                .accessibilityHint(count > 1 ? orbitText("Sonraki aygıtlar", "Next devices") : "")
                .onChange(of: count) { _, n in page = min(page, max(0, n-1)) }
        }
    }
}

extension SystemReadings.Power {
    /// An adapter answers the call, even before the charge begins to rise.
    var powered: Bool { charging || plugged || adapterWatts != nil }
    var mood: BatteryMood { hasBattery == false ? .calm : .of(level, powered: powered) }
}

struct SensorBattery: View {
    let source: SystemReadings.Power
    let ink: Bool
    /// False for examples and hidden cards. They never move by themselves.
    var live = false
    @State private var detail = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduced
    private var p: SystemPalette { .init(scheme) }
    private var mood: BatteryMood { source.mood }
    private var tint: ChargeTint { .init(level: source.level ?? 1, power: source.powered ? 1 : 0, light: scheme == .light) }
    private var status: some View {
        Text(mood.call ?? source.statusLabel).font(.system(size: 16, weight: .semibold))
            .foregroundStyle(tint.line.color).lineLimit(1).minimumScaleFactor(0.72)
    }

    var body: some View {
        Button { detail.toggle() } label: {
            face.contentShape(Rectangle())
        }.buttonStyle(CardPress())
            .accessibilityHint(orbitText("Pil ayrıntıları", "Battery details"))
            .popover(isPresented: $detail) {
                VStack(alignment: .leading, spacing: 14) {
                    Text(orbitText("Piller · Bu Mac", "Batteries · This Mac")).font(.headline)
                    HStack {
                        Text(source.statusLabel)
                        Spacer()
                        Text(SystemText.percent(source.level)).fontWeight(.bold).monospacedDigit()
                    }
                    if let time = source.remainingLabel { Text(time) }
                    if let cycles = source.cycles, cycles >= 0 {
                        HStack {
                            Text(orbitText("Döngü sayısı", "Cycle count"))
                            Spacer()
                            Text(String(cycles)).monospacedDigit()
                        }
                    }
                }.padding(17).frame(width: 252)
            }
            .disabled(source.level == nil && source.cycles == nil)
            .onChange(of: mood) { old, new in
                guard live, new > old, let call = new.call else { return }
                AccessibilityNotification.Announcement(call).post()
            }
    }
    private func percent(_ level: Double, _ size: CGFloat) -> some View {
        Text(SystemText.percent(level)).font(.system(size: size, weight: .bold)).monospacedDigit()
            .foregroundStyle(mood >= .urgent ? AnyShapeStyle(tint.line.color) : AnyShapeStyle(p.text))
            .contentTransition(reduced ? .identity : .number)
    }
    @ViewBuilder private var face: some View {
        if ink {
            BatteryFace(source: source, live: live).frame(width: WidgetSize.width, height: WidgetSize.wide.height).background(p.background)
        } else { classic }
    }
    private var classic: some View {
        Group {
            if let level = source.level {
                HStack(spacing: 22) {
                    battery(level).frame(width: 96, height: 124)
                    VStack(alignment: .leading, spacing: 8) {
                        Text(orbitText("Bu Mac", "This Mac")).font(.system(size: 12, weight: .semibold)).foregroundStyle(p.sub)
                        percent(level, 45)
                        status
                        if let time = source.remainingLabel {
                            Text(time)
                                .font(.system(size: 12)).foregroundStyle(p.sub)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }.padding(.horizontal, 5)
            } else {
                Text(source.hasBattery == false ? orbitText("Pil bulunamadı", "No battery found") : SystemText.unavailable)
                    .font(.system(size: 15, weight: .medium))
            }
        }.foregroundStyle(p.text).lineLimit(1).minimumScaleFactor(0.72)
            .frame(width: WidgetSize.wide.content.width, height: WidgetSize.wide.content.height)
    }

    private func battery(_ level: Double) -> some View {
        let cap = RoundedRectangle(cornerRadius: 4)
        let core = RoundedRectangle(cornerRadius: 12, style: .continuous)
        let body = RoundedRectangle(cornerRadius: 17, style: .continuous)
        return ZStack {
            cap.fill(InkColor.hex(0xA5BDD3)).frame(width: 31, height: 10).offset(y: -55)
            body.fill(LinearGradient(colors: [InkColor.hex(0x647088), InkColor.hex(0x192741)],
                                     startPoint: .leading, endPoint: .trailing)).frame(width: 69, height: 113)
            body.fill(InkColor.hex(0x13253A)).frame(width: 63, height: 107)
            ZStack(alignment: .bottom) {
                Color.clear
                LinearGradient(colors: [tint.top.color, tint.bottom.color],
                               startPoint: .top, endPoint: .bottom)
                    .frame(height: 98 * level)
                    .overlay(alignment: .top) { Color.white.opacity(0.47).frame(height: min(4, 98 * level)) }
                    .clipShape(core)
            }.frame(width: 54, height: 98).clipShape(core)
                .readingChange(level)
            if source.charging {
                Image(systemName: "bolt.fill").font(.system(size: 31, weight: .medium)).foregroundStyle(.white)
            } else if level == 1 {
                Image(systemName: "checkmark").font(.system(size: 26, weight: .semibold)).foregroundStyle(InkColor.hex(0x135546))
            }
            Capsule().fill(.white.opacity(0.12)).frame(width: 6, height: 89).offset(x: -23)
            Capsule().fill(.white.opacity(0.24)).frame(width: 2, height: 87).offset(x: 25)
        }.rotationEffect(.degrees(-8)).accessibilityHidden(true)
    }
}

struct SensorInputs: View {
    let data: MeterReadings
    @State private var selected: UInt64?
    @State private var page = 0
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let p = SystemPalette(scheme)
        let count = (data.peripherals.count + 1) / 2
        let first = max(0, min(page, count - 1)) * 2
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text(orbitText("Giriş aygıtları", "Input devices")).font(.system(size: 16, weight: .bold))
                Spacer()
                SystemPages(count: count, page: $page)
            }
            if count == 0 {
                Text(data.inputsUnavailable ? orbitText("Aygıtlar okunamadı", "Devices unavailable") :
                        orbitText("Aygıt bulunamadı", "No devices found")).foregroundStyle(p.sub)
            }
            ForEach(first..<min(first+2, data.peripherals.count), id: \.self) { i in
                let item = data.peripherals[i]
                let level = MeterSource.level(item.detail)
                Button {
                    selected = item.service
                } label: {
                    HStack(spacing: 14) {
                        let mouse = item.name.lowercased().contains("mouse") || item.icon == "computermouse"
                        Image(systemName: mouse ? "computermouse" : item.icon)
                            .font(.system(size: 26)).foregroundStyle(p.aqua).frame(width: 38)
                        VStack(spacing: 5) {
                            HStack {
                                Text(item.name).truncationMode(.middle).help(item.name)
                                Spacer(minLength: 3)
                                Text(SystemText.percent(level))
                            }.font(.system(size: 13, weight: .semibold))
                            if let level { SystemBar(value: level, color: p.mint) }
                        }
                    }.frame(height: 41).contentShape(Rectangle())
                }.buttonStyle(.plain)
                    .popover(isPresented: Binding(
                        get: { selected != nil && selected == item.service },
                        set: { if !$0 { selected = nil } }
                    )) {
                        VStack(alignment: .leading, spacing: 11) {
                            Text(item.name).font(.headline).lineLimit(3).fixedSize(horizontal: false, vertical: true)
                            Text(SystemText.percent(level)).font(.system(size: 28, weight: .semibold)).monospacedDigit()
                            if let level { SystemBar(value: level, color: p.mint) }
                        }.padding(16).frame(width: 230)
                    }
            }
            Spacer(minLength: 0)
        }.padding(3).foregroundStyle(p.text).lineLimit(1)
            .onChange(of: count) { _, n in page = min(page, max(0, n-1)) }
            .onChange(of: data.peripherals) { _, rows in
                if let selected, !rows.contains(where: { $0.service == selected }) { self.selected = nil }
            }
    }
}

struct SensorEnergy: View {
    let source: SystemReadings.Power
    var timeline = SensorTimeline()
    @State var historical = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduced
    var body: some View {
        let p = SystemPalette(scheme)
        // Temperatures share these readings and keep five minutes of them.
        let timeline = self.timeline.recent(60)
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(orbitText("Pil gücü", "Battery power")).font(.system(size: 16, weight: .bold))
                Spacer(minLength: 3)
                if source.netWatts != nil {
                    SystemSegments(left: orbitText("Şimdi", "Now"), right: orbitText("Son dakika", "Last minute"),
                                   second: $historical).frame(width: 158)
                }
            }
            if let watts = source.netWatts, watts.isFinite {
                let peak = historical ? timeline.points.compactMap { $0.values["watts"].map(abs) }.max() ?? 0 : 0
                let bound = max(50, ceil(max(peak, abs(watts)) / 50) * 50)
                let tint = watts < 0 ? p.warm : p.mint
                // At zero nothing flows, which is no success either.
                let tone = watts == 0 ? p.sub : tint
                let direction = watts < 0 ? orbitText("Pilden alınan güç", "Power from battery") :
                    watts > 0 ? orbitText("Pile giden güç", "Power into battery") : orbitText("Pil kullanılmıyor", "Battery idle")
                let sign = watts < 0 ? "−" : watts > 0 ? "+" : ""
                let amount = abs(watts) < 0.1 && watts != 0 ? "<" + OrbitFormat.current.number(0.1, digits: 1) :
                    SystemText.one(abs(watts))
                HStack {
                    Text("\(sign)\(amount) W").font(.system(size: 31, weight: .bold)).monospacedDigit()
                    Spacer(minLength: 4)
                    Text(direction).font(.system(size: 14, weight: .medium)).foregroundStyle(tone)
                }
                if historical {
                    HStack(spacing: 4) {
                        VStack(alignment: .trailing, spacing: 0) {
                            Text("+\(Int(bound))")
                            Spacer(minLength: 0)
                            Text("0 W")
                            Spacer(minLength: 0)
                            Text("−\(Int(bound))")
                        }.font(.system(size: 11, weight: .medium)).foregroundStyle(p.sub)
                        SystemHistory(timeline: timeline, key: "watts", tint: tint, scale: bound, centered: true)
                    }.frame(height: 49)
                } else {
                    GeometryReader { proxy in
                        let w = proxy.size.width / 2
                        let value = watts / bound * w
                        ZStack {
                            Capsule().fill(p.plate).frame(height: 12)
                            Capsule().fill(tint).frame(width: abs(value), height: 12).offset(x: value / 2)
                            Capsule().fill(p.text).frame(width: 2)
                        }
                    }.frame(height: 23).animation(reduced ? nil : .easeOut(duration: 0.16), value: watts)
                    HStack {
                        Text("−\(Int(bound)) W")
                        Spacer()
                        Text("0 W")
                        Spacer()
                        Text("+\(Int(bound)) W")
                    }.font(.system(size: 12, weight: .semibold)).foregroundStyle(p.sub)
                }
            } else if source.hasBattery == false {
                Text(orbitText("Bu Mac’te pil yok", "This Mac has no battery")).font(.system(size: 17, weight: .semibold)).frame(height: 24).padding(.top, 14)
            } else {
                HStack(spacing: 6) {
                    Image(systemName: "bolt.slash").font(.system(size: 15, weight: .semibold)).accessibilityHidden(true)
                    Text(orbitText("Pil gücü ölçülemedi", "Battery power unavailable")).font(.system(size: 17, weight: .semibold))
                }.foregroundStyle(p.sub).frame(height: 24).padding(.top, 14)
            }
            Spacer(minLength: 0)
        }.lineLimit(1).minimumScaleFactor(0.72).foregroundStyle(p.text).padding(3)
    }
}
