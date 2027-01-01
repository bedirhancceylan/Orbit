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
    @Environment(\.accessibilityReduceMotion) private var reduced
    private var p: SystemPalette { .init(scheme) }
    var body: some View {
        let rows = MeterSource.rows(data), count = (rows.count + 2) / 3, shown = max(0, min(page, count - 1))
        Button {
            guard count > 1 else { return }
            withAnimation(NSApp?.currentEvent?.type == .keyDown ? nil : CardLook.motion(.change, reduced: reduced)) { page = (shown + 1) % count }
        } label: {
            Arriving(ready: !rows.isEmpty) { run in
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(orbitText("Piller", "Batteries")).cardText(.label, p.sub)
                        Spacer(minLength: 8)
                        if count > 1 { Text("\(shown + 1) / \(count)").cardText(.note, p.faint).accessibilityHidden(true) }
                    }
                    if rows.isEmpty {
                        Text(data.powerSource?.hasBattery == false ? orbitText("Pil bulunamadı", "No battery found") : SystemText.unavailable)
                            .cardText(.title, p.text).padding(.top, 6)
                    }
                    Spacer(minLength: 0)
                    HStack(alignment: .top, spacing: 16) {
                        ForEach(shown * 3..<shown * 3 + 3, id: \.self) { index in
                            Group {
                                if rows.indices.contains(index) { battery(rows[index], index % 3, run) } else { Color.clear.accessibilityHidden(true) }
                            }.frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }.fixedSize(horizontal: false, vertical: true).id(shown).transition(.opacity)
                }.cardInset(textBelow: true).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).contentShape(Rectangle())
            }
        }.buttonStyle(CardPress())
            .accessibilityHint(count > 1 ? orbitText("Sonraki aygıtlar", "Next devices") : "")
            .onChange(of: count) { _, n in page = min(page, max(0, n-1)) }
    }

    private func battery(_ battery: MeterReadings.Battery, _ index: Int, _ run: Double) -> some View {
        let name = battery.name == "This Mac" && battery.symbol == "laptopcomputer" ? orbitText("Bu Mac", "This Mac") : battery.name
        return VStack(alignment: .leading, spacing: 2) {
            ZStack {
                SystemDial(value: battery.level, color: p.charge(.of(battery.level, powered: battery.charging)), run: run, index: index, count: 3)
                    .id(battery.symbol + ":" + battery.name)
                Image(systemName: battery.symbol).font(.system(size: 19, weight: .medium)).foregroundStyle(p.text)
            }.frame(width: 56, height: 56).padding(.bottom, 6)
            HStack(spacing: 4) {
                Text(SystemText.percent(battery.level)).cardText(.title, p.text).readingChange(battery.level, numbers: true)
                if battery.charging {
                    Image(systemName: "bolt.fill").font(.system(size: 10, weight: .medium)).foregroundStyle(p.mint)
                        .accessibilityLabel(orbitText("Şarj oluyor", "Charging"))
                }
            }.frame(height: 18)
            Text(name).cardText(.note, p.sub).truncationMode(.middle).frame(height: 15)
        }.accessibilityElement(children: .combine).help(name + " · " + SystemText.percent(battery.level))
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
    @ViewBuilder private var face: some View {
        if ink {
            BatteryFace(source: source, live: live).frame(width: WidgetSize.width, height: WidgetSize.wide.height).background(p.background)
        } else { classic }
    }
    private var classic: some View {
        Arriving(ready: source.level != nil) { run in
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(orbitText("Bu Mac", "This Mac")).cardText(.label, p.sub).padding(.bottom, 6)
                    if let level = source.level {
                        CardNumber(run: run, value: level * 100, unit: "%", unitFirst: !OrbitFormat.current.english,
                                   color: mood >= .urgent ? p.charge(mood) : p.text, quiet: p.sub) { OrbitFormat.current.number($0) }
                            .accessibilityElement(children: .ignore).accessibilityLabel(SystemText.percent(level))
                    } else {
                        Text(source.hasBattery == false ? orbitText("Pil bulunamadı", "No battery found") : SystemText.unavailable).cardText(.title, p.text).frame(height: 44)
                    }
                    Spacer(minLength: 0)
                    if source.level != nil {
                        Text(mood.call ?? source.statusLabel).cardText(.label, mood >= .urgent ? p.charge(mood) : p.text)
                        if let time = source.remainingLabel { Text(time).cardText(.note, p.faint).padding(.top, 2) }
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
                column(source.level ?? 0, run).padding(.top, 3).padding(.bottom, CardLook.inset - WidgetSize.inset)
            }
        // The card already leaves 16 points around its content.
        }.padding(.horizontal, CardLook.inset - WidgetSize.inset).padding(.top, 1)
            .frame(width: WidgetSize.wide.content.width, height: WidgetSize.wide.content.height)
    }

    /// A standing battery. Its charge rises from the foot and has the colour of the words beside it.
    private func column(_ level: Double, _ run: Double) -> some View {
        VStack(spacing: 3) {
            Capsule().fill(p.plate).frame(width: 22, height: 5)
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous).fill(p.plate)
                ChargeColumn(level: level, run: run).fill(p.charge(mood)).clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous)).padding(5)
                    .animation(CardLook.travel(reduced: reduced), value: level)
                    .animation(CardLook.motion(.change, reduced: reduced), value: mood)
                if source.charging || BatteryFace.full(source.level) {
                    Image(systemName: source.charging ? "bolt.fill" : "checkmark").font(.system(size: 20, weight: .medium))
                        .foregroundStyle(level > 0.5 ? p.onMint : p.text)
                }
            }
        }.frame(width: 60).accessibilityHidden(true)
    }
    private struct ChargeColumn: Shape {
        var level: Double, run: Double
        var animatableData: AnimatablePair<Double, Double> {
            get { .init(level, run) }
            set { (level, run) = (newValue.first, newValue.second) }
        }
        func path(in rect: CGRect) -> Path {
            let height = rect.height * min(1, max(0, level)) * CardArrival.share(run)
            return Path(CGRect(x: rect.minX, y: rect.maxY - height, width: rect.width, height: height))
        }
    }
}

/// The charge in the row of a device. Its digits roll down while the device is used and up while it charges.
private struct InputCharge: View {
    let level: Double?
    let color: Color
    @State private var way = CardNumber.Way()
    @Environment(\.accessibilityReduceMotion) private var reduced
    var body: some View {
        RollingDigits(text: SystemText.percent(level), height: 15, down: way.falls(level ?? 0), still: reduced).cardText(.title, color).fixedSize()
    }
}

/// The batteries of the keyboard, the mouse and everything else under the hand.
struct SensorInputs: View {
    let data: MeterReadings
    @State private var selected: UInt64?
    @State private var page = 0
    @State private var way = PageWay()
    /// The row under the pointer.
    @State private var over: String?
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduced
    private var p: SystemPalette { .init(scheme) }
    private var count: Int { (data.peripherals.count + 1) / 2 }
    private var first: Int { max(0, min(page, count - 1)) * 2 }

    /// What makes a row the same device. Its charge changes.
    nonisolated static func key(_ item: SystemReadings.Accessory) -> String {
        [item.name, item.icon, item.service.map { String($0) } ?? ""].joined(separator: " ")
    }
    /// What is known about a device that does not tell its charge, like a keyboard on a cable.
    nonisolated static func silent(_ detail: String) -> String {
        let link = detail.hasPrefix("Bluetooth") ? "Bluetooth · " : detail.hasPrefix("USB") ? "USB · " : ""
        return link + orbitText("Pil bilgisi yok", "No battery reading")
    }

    var body: some View {
        Arriving(ready: true) { run in
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Text(orbitText("Giriş aygıtları", "Input devices")).cardText(.title, p.text)
                    Spacer(minLength: 0)
                    SystemPages(count: count, page: Binding(get: { page }, set: { turn($0) }))
                }.frame(height: 20).padding(.top, -2)
                if data.peripherals.isEmpty {
                    Text(data.inputsUnavailable ? orbitText("Aygıtlar okunamadı", "Devices unavailable") : orbitText("Aygıt bulunamadı", "No devices found"))
                        .cardText(.label, p.sub).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 14)
                }
                Spacer(minLength: 0)
                // The first row keeps its place on a page with one row.
                ZStack(alignment: .top) {
                    list(run).id(first).transition(PagePassage(way: way))
                }.frame(height: data.peripherals.isEmpty ? 0 : 96, alignment: .top)
            }
        // The card already leaves 16 points around its content.
        }.padding(.horizontal, CardLook.inset - WidgetSize.inset).padding(.top, 1).padding(.bottom, CardLook.inset - WidgetSize.inset)
            .foregroundStyle(p.text).buttonStyle(CardPress())
            .onChange(of: count) { _, n in page = min(page, max(0, n-1)) }
            .onChange(of: data.peripherals) { _, rows in
                if let selected, !rows.contains(where: { $0.service == selected }) { self.selected = nil }
            }
    }

    /// The next page comes from the side of its dot.
    private func turn(_ next: Int) {
        way.side = next < page ? -1 : 1
        withTransaction(PagePassage.change(still: reduced, after: NSApp?.currentEvent?.type)) { page = next }
    }

    /// A device that connects slides in and the others make room. One that leaves closes its gap.
    private func list(_ run: Double) -> some View {
        let all = data.peripherals, keys = RowKeys.unique(all.map(Self.key)), last = min(first + 2, all.count)
        let shown = Array(Array(zip(keys, all))[first..<last])
        return VStack(spacing: 16) {
            ForEach(Array(shown.enumerated()), id: \.element.0) { index, row in
                device(row.1, row.0, run).modifier(RowWave(run: run, index: index, count: shown.count))
                    .transition(.offset(x: PagePassage.room).combined(with: .opacity))
            }
        }.animation(CardLook.travel(reduced: reduced), value: keys)
    }

    private func device(_ item: SystemReadings.Accessory, _ key: String, _ run: Double) -> some View {
        let level = MeterSource.level(item.detail), raised = over == key && item.service != nil
        return Button { selected = item.service } label: {
            Group {
                // The only device has the whole card for its number.
                if let level, data.peripherals.count == 1 { lead(item, level, run, raised) } else { line(item, level, run, raised) }
            }.contentShape(Rectangle())
        }.disabled(item.service == nil)
            .onHover { inside in
                if inside { over = key } else if over == key { over = nil }
            }
            .animation(CardLook.motion(.press, reduced: reduced), value: raised)
            .popover(isPresented: Binding(
                get: { selected != nil && selected == item.service },
                set: { if !$0 { selected = nil } }
            )) { details(item, level) }
    }

    private func lead(_ item: SystemReadings.Accessory, _ level: Double, _ run: Double, _ raised: Bool) -> some View {
        HStack(spacing: 16) {
            plate(item, side: 96, size: 38, raised)
            VStack(alignment: .leading, spacing: 0) {
                Text(item.name).cardText(.label, p.sub).truncationMode(.middle).help(item.name)
                CardNumber(run: run, value: level * 100, unit: "%", unitFirst: !OrbitFormat.current.english, color: number(level), quiet: p.sub) {
                    OrbitFormat.current.number($0)
                }.accessibilityElement(children: .ignore).accessibilityLabel(SystemText.percent(level)).padding(.top, 6)
                Spacer(minLength: 0)
                SystemBar(value: level, color: charge(level), height: 8, run: run)
            }
        }.frame(height: 96)
    }

    private func line(_ item: SystemReadings.Accessory, _ level: Double?, _ run: Double, _ raised: Bool) -> some View {
        HStack(spacing: 12) {
            plate(item, side: 40, size: 18, raised)
            VStack(spacing: 7) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(item.name).cardText(.label, p.sub).truncationMode(.middle).help(item.name)
                    Spacer(minLength: 0)
                    if level != nil { InputCharge(level: level, color: number(level)) }
                }
                if let level { SystemBar(value: level, color: charge(level), height: 6, run: run) }
                else { Text(Self.silent(item.detail)).cardText(.note, p.faint).frame(maxWidth: .infinity, alignment: .leading) }
            }
        }.frame(height: 40)
    }

    private func plate(_ item: SystemReadings.Accessory, side: CGFloat, size: CGFloat, _ raised: Bool) -> some View {
        let mouse = item.name.lowercased().contains("mouse") || item.icon == "computermouse"
        return Image(systemName: mouse ? "computermouse" : item.icon).font(.system(size: size, weight: .medium)).foregroundStyle(p.text)
            .frame(width: side, height: side).background(raised ? p.line : p.plate, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func details(_ item: SystemReadings.Accessory, _ level: Double?) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(item.name).font(CardLook.Role.title.font).lineLimit(3).fixedSize(horizontal: false, vertical: true)
            if let level {
                Text(SystemText.percent(level)).cardText(.figure, number(level))
                SystemBar(value: level, color: charge(level), height: 8)
            } else { Text(Self.silent(item.detail)).cardText(.label, p.sub) }
        }.padding(16).frame(width: 230)
    }

    /// The same colours as on the card of all batteries: amber and red only when somebody has to charge.
    private func charge(_ level: Double) -> Color { p.charge(.of(level, powered: false)) }
    private func number(_ level: Double?) -> Color {
        let mood = BatteryMood.of(level, powered: false)
        return mood >= .urgent ? p.charge(mood) : p.text
    }
}

/// The power that flows into the battery or out of it, and its last minute.
struct SensorEnergy: View {
    let source: SystemReadings.Power
    var timeline = SensorTimeline()
    @State var historical = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduced

    /// With its sign, because the direction is half of the reading.
    static func amount(_ watts: Double) -> String {
        let sign = watts < 0 ? "−" : watts > 0 ? "+" : ""
        return sign + (abs(watts) < 0.1 && watts != 0 ? "<" + OrbitFormat.current.number(0.1, digits: 1) : SystemText.one(abs(watts)))
    }
    static func direction(_ watts: Double) -> String {
        watts < 0 ? orbitText("Pilden alınan güç", "Power from battery") :
            watts > 0 ? orbitText("Pile giden güç", "Power into battery") : orbitText("Pil kullanılmıyor", "Battery idle")
    }
    /// The same scale on both sides of zero, in steps of 50 watts.
    static func bound(_ watts: Double, _ peak: Double = 0) -> Double { max(50, ceil(max(peak, abs(watts)) / 50) * 50) }

    private var watts: Double? { source.netWatts.flatMap { $0.isFinite ? $0 : nil } }
    private func show(_ history: Bool) {
        withAnimation(NSApp?.currentEvent?.type == .keyDown ? nil : CardLook.motion(.change, reduced: reduced)) { historical = history }
    }

    var body: some View {
        let p = SystemPalette(scheme)
        // Temperatures share these readings and keep five minutes of them.
        let timeline = self.timeline.recent(60)
        Arriving(ready: watts != nil) { run in
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(orbitText("Pil gücü", "Battery power")).cardText(.label, p.sub)
                    if let watts {
                        CardNumber(run: run, value: watts, unit: "W", color: p.text, quiet: p.sub) { Self.amount($0) }
                            .accessibilityElement(children: .ignore).accessibilityLabel(Self.amount(watts) + " W")
                    } else {
                        Text(source.hasBattery == false ? orbitText("Bu Mac’te pil yok", "This Mac has no battery") : orbitText("Pil gücü ölçülemedi", "Battery power unavailable"))
                            .cardText(.title, p.text).frame(height: 44)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
                    .overlay(alignment: .topTrailing) {
                        if let watts {
                            VStack(alignment: .trailing, spacing: 9) {
                                CardSegments(options: [false, true], selection: historical,
                                             title: { $0 ? orbitText("Son dakika", "Last minute") : orbitText("Şimdi", "Now") }) { show($0) }
                                Text(Self.direction(watts)).cardText(.note, p.sub)
                            }.padding(.top, 3)
                        }
                    }
                if let watts {
                    // Into the battery is the good way. Out of it is neither good nor bad.
                    let tint = watts > 0 ? p.mint : p.lilac
                    if historical {
                        let bound = Self.bound(watts, timeline.points.compactMap { $0.values["watts"].map(abs) }.max() ?? 0)
                        VStack(spacing: 4) {
                            HeatTrace(timeline: timeline, key: "watts", mark: tint, run: run, band: .init(low: -bound, high: bound), zero: 0, pace: 0.18)
                            HStack {
                                if let span = SystemTrend.span(timeline, "watts") { Text(span).cardText(.note, p.faint) }
                                Spacer(minLength: 8)
                                Text("−\(Int(bound)) – +\(Int(bound)) W").cardText(.note, p.faint)
                            }.frame(height: 15)
                        }.padding(.top, 8).transition(.opacity)
                    } else {
                        let bound = Self.bound(watts)
                        VStack(spacing: 8) {
                            ZStack {
                                Capsule().fill(p.plate)
                                PowerBar(share: watts / bound, run: run).fill(tint).clipShape(Capsule()).animation(reduced ? nil : .brief(0.18), value: watts)
                                Rectangle().fill(p.text).frame(width: 1, height: 16)
                            }.frame(height: 8)
                            HStack {
                                Text("−\(Int(bound)) W")
                                Spacer()
                                Text("0")
                                Spacer()
                                Text("+\(Int(bound)) W")
                            }.cardText(.note, p.faint).frame(height: 15)
                        }.frame(maxHeight: .infinity, alignment: .bottom).transition(.opacity)
                    }
                } else { Spacer(minLength: 0) }
            // The card already leaves 16 points around its content.
            }.padding(.horizontal, CardLook.inset - WidgetSize.inset).padding(.top, 1)
        }.foregroundStyle(p.text).frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// Grows from the middle to the side of its direction.
    private struct PowerBar: Shape {
        var share: Double, run: Double
        var animatableData: AnimatablePair<Double, Double> {
            get { .init(share, run) }
            set { (share, run) = (newValue.first, newValue.second) }
        }
        func path(in rect: CGRect) -> Path {
            let way = rect.width / 2 * min(1, max(-1, share)) * CardArrival.share(run)
            return Path(CGRect(x: rect.midX + min(0, way), y: rect.minY, width: abs(way), height: rect.height))
        }
    }
}
