import SwiftUI

struct MeterSettings: View {
    @ObservedObject var tile: Tile
    let id: PanelID
    var body: some View {
        Label {
            if id == .caffeine {
                Text(orbitText("Elle başlatılır", "Manual start"))
            } else if tile.isPreview {
                Text(orbitText("Eklediğinde bu Mac’ten ölçülür", "Reads from this Mac when added"))
            } else {
                let interval = MeterSource.interval(for: id)
                Text(orbitText("Bu Mac · \(interval) sn aralıkla", "This Mac · every \(interval) s"))
            }
        } icon: {
            Image(systemName: id == .caffeine ? "cup.and.saucer" : "desktopcomputer")
                .foregroundStyle(.tint)
        }.font(.callout.weight(.medium))
        Text(explanation).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }

    private var explanation: String {
        switch id {
        case .activity:
            return orbitText("Çekirdek yükünü, yaklaşık bellek kullanımını ve en yoğun üç işlemin adını okur. Ok, Etkinlik Monitörü’nü açar.",
                             "Reads core load, estimated memory use and the three busiest process names. Click the arrow for Activity Monitor.")
        case .caffeine:
            return orbitText("Kartın üst düğmesinden süreyi seç. Başlatıp onayladığında Mac boşta uyumaz. Ekran uyuyabilir.",
                             "Choose a duration with the upper button. Start and confirm to prevent idle sleep. The display can sleep.")
        case .storage:
            return orbitText("Halka ve çubuklar doluluğu gösterir. Sayılar boş alanı gösterir. Diske tıklayarak Finder’da aç.",
                             "Rings and bars show space used. Numbers show free space. Click a volume to open it in Finder.")
        case .network:
            return orbitText("Yerel ağ arayüzlerinin sayaçlarını okur. İnternete istek göndermez.",
                             "Reads local network interface counters. No internet requests.")
        case .batteries:
            return orbitText("Dahili pil ve macOS’a pil yüzdesi bildiren HID aygıtları görünür. Diğer aygıtlar için karta tıkla.",
                             "Shows the internal battery and HID devices reporting a battery level to macOS. Click for the next page.")
        case .devices:
            return orbitText("Güç, USB, ekran ve bağlı yerel birimleri gösterir. Alttaki okla yenile. USB hızı bağlantı sınıfını gösterir.",
                             "Shows power, USB, displays and mounted local volumes. Click the refresh arrow to rescan. USB speeds indicate link class.")
        case .cpu:
            return orbitText("İşlemci yükünü çekirdek sayaçlarından hesaplar. En fazla 60 ölçüm bellekte tutulur.",
                             "Computes average load from per-core counters. Keeps up to 60 readings in memory.")
        default:
            return orbitText("CPU, GPU, bellek ve başlangıç diskini izler. macOS’un paylaşmadığı değerler çizgiyle gösterilir.",
                             "Tracks CPU, GPU, memory and startup volume. A dash means macOS did not supply a reading.")
        }
    }
}

struct MeterFace: View {
    @ObservedObject var tile: Tile
    let id: PanelID
    @ObservedObject private var session: MeterSession
    @State private var client = UUID()
    @State private var visible = false
    init(tile:Tile,id:PanelID) {
        self.tile = tile
        self.id = id
        session = tile.meterSession
    }

    private var sampled: Bool { session.snapshot != nil }

    // Legacy meterLive selected sample rendering. Only a preview may use it now.
    private var live: Bool { !tile.isPreview }
    private var data: MeterReadings { live ? (session.snapshot ?? MeterReadings()) : MeterExamples.data }

    var body: some View {
        Group {
            switch id {
            case .caffeine: MeterCoffee(tile: tile, live: live)
            case .system: MeterSystem(data: data)
            case .activity: MeterActivity(data: data)
            case .batteries: MeterBatteries(data: data, sampled: sampled)
            case .network: MeterNetwork(data: data)
            case .storage: MeterStorage(data: data, sampled: sampled)
            case .cpu: MeterCPU(data: data, live: live)
            case .devices: MeterDevices(data: data, sampled: sampled, refresh: { session.refreshDevices() })
            default: EmptyView()
            }
        }
        .buttonStyle(.plain)
        .background {
            if live && id != .caffeine { MeterVisibility(visible:$visible) }
        }
        .onChange(of: visible && live, initial:true) { _, next in
            session.request(client,kind:id,enabled:next,preview:tile.isPreview)
        }
        .onDisappear { session.request(client,kind:id,enabled:false,preview:tile.isPreview) }
        .id(tile.id)
    }
}

private struct MeterUnavailable: View {
    var sampled: Bool
    var description: String
    var body: some View {
        Text(sampled ? description : orbitText("Ölçülüyor…","Measuring…")).font(.system(size: 12, weight: .medium))
            .foregroundStyle(MeterInk.secondary).multilineTextAlignment(.center)
            .frame(width: 217)
    }
}

private struct MeterSystem: View {
    var data: MeterReadings
    let colors = [MeterInk.cyan, MeterInk.lilac, MeterInk.mint, MeterInk.amber]
    var body: some View {
        ZStack {
            HStack(spacing: 6) {
                Image(systemName: "cpu").font(.system(size: 13))
                Text("System").font(.system(size: 14, weight: .semibold))
            }
            .frame(width: 190, alignment: .leading).position(x: 108, y: 22)
            ForEach(0..<min(4, data.system.count), id: \.self) { index in
                cell(data.system[index], color: colors[index])
                    .position(x: 70 + CGFloat(index % 2) * 116, y: 55 + CGFloat(index / 2) * 42)
            }
        }.frame(width: 252, height: 118)
    }

    func cell(_ item: MeterReadings.Metric, color: Color) -> some View {
        HStack(spacing: 6) {
            GaugeRing(value: item.number ?? 0, color: color, width: 3.6)
                .frame(width: 40, height: 40)
                .overlay {
                    Text(MeterReadings.percent(item.number)).font(.system(size: 12, weight: .semibold, design: .rounded)).monospacedDigit()
                }
            VStack(alignment: .leading, spacing: 1) {
                Text(item.name).font(.system(size: 12.8, weight: .medium))
                Text(data.measuredAt == nil ? item.detail : item.detail.replacingOccurrences(of:" free",with:orbitText(" boş"," free"))).font(.system(size: 10.5)).minimumScaleFactor(0.8).foregroundStyle(MeterInk.secondary)
                    .monospacedDigit().lineLimit(1)
            }
        }.frame(width: 112, alignment: .leading).accessibilityElement(children: .combine)
    }
}

private struct MeterCPU: View {
    var data: MeterReadings
    let live: Bool
    var body: some View {
        ZStack {
            Text("CPU").font(.system(size: 11, weight: .semibold)).tracking(1.2)
                .foregroundStyle(MeterInk.secondary).position(x: 28, y: 24)
            if live, let cpu = data.cpu {
                Text(MeterReadings.percent(cpu) + "%").font(.system(size: 12, weight: .semibold, design: .rounded))
                    .monospacedDigit().foregroundStyle(MeterInk.cyan).position(x: 75, y: 24)
            }
            Image(systemName: "scope").font(.system(size: 12)).opacity(0.38)
                .position(x: 233, y: 24)
            if !data.cpuHistory.isEmpty {
                Spark(values: data.cpuHistory, color: MeterInk.cyan.opacity(0.9), width: 2.25, area: 0.18)
                    .frame(width: 226, height: 63)
                    .position(x: 126, y: 68)
            } else {
                Text(data.unavailable ? orbitText("CPU verisi alınamadı","CPU unavailable") : orbitText("Ölçülüyor…","Measuring…")).font(.caption)
            }
        }.frame(width: 252, height: 118)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("İşlemci geçmişi")
            .accessibilityValue(MeterReadings.percent(data.cpuHistory.last) + "%")
    }
}

private struct MeterBatteries: View {
    var data: MeterReadings
    var sampled: Bool
    @State private var page = 0
    var body: some View {
        let n = max(1, (data.power.count + 2) / 3)
        let visible = Array(data.power.dropFirst((page % n) * 3).prefix(3))
        Group {
            if visible.isEmpty {
                MeterUnavailable(sampled: sampled, description: orbitText("Pil yüzdesi bildiren aygıt yok","No battery readings available"))
            } else {
                HStack(spacing: visible.count == 2 ? 26 : 0) {
                    ForEach(visible.indices, id: \.self) { index in
                        gauge(visible[index])
                    }
                    if data.power.count == 1, let battery = data.internalBattery {
                        batterySummary(battery)
                    }
                }
                .ifMeterPaging(n > 1) { page = (page + 1) % n }
            }
        }.frame(width: 252, height: 118)
    }
    private func batterySummary(_ reading: SystemReadings.Power) -> some View {
        let state = reading.charging ? orbitText("Şarj oluyor", "Charging") :
            reading.plugged ? orbitText("Prizde","Plugged in") : orbitText("Pilde","On battery")
        return VStack(alignment: .leading, spacing: 6) {
            Text(state).font(.system(size: 15, weight:.semibold, design:.rounded))
            if let minutes = reading.minutes, reading.charging || !reading.plugged {
                let duration = "\(minutes / 60) " + orbitText("sa","h") + " \(minutes % 60) " + orbitText("dk","m")
                Text((reading.charging ? orbitText("Doluma ", "Full in ") : orbitText("Kalan ", "Left ")) + duration)
            }
            if let watts = reading.adapterWatts {
                Text(orbitText("Adaptör","Power adapter") + " · \(watts) W")
            }
            if let cycles = reading.cycles, cycles >= 0 {
                Text(orbitText("Döngü", "Cycles") + " · \(cycles)").foregroundStyle(MeterInk.secondary)
            }
        }.font(.system(size: 12, weight: .medium)).monospacedDigit()
            .frame(width: 138, alignment: .leading).lineLimit(1).minimumScaleFactor(0.82)
            .padding(.leading, 13).accessibilityElement(children: .combine)
    }
    private func gauge(_ item: MeterReadings.Battery) -> some View {
        ZStack {
            GaugeRing(value: item.level ?? 0, color: MeterInk.green, width: 5.7, track: .white.opacity(0.13), cap: .butt)
                .frame(width: 63, height: 63)
                .overlay {
                    Image(systemName: item.symbol)
                        .font(.system(size: item.symbol == "laptopcomputer" ? 20 : 21, weight: .medium))
                        .foregroundStyle(Color.rgb(0xE4E4F3))
                }
                .overlay {
                    if item.charging {
                        Image(systemName: "bolt.fill").font(.system(size: 9.6)).foregroundStyle(MeterInk.green).offset(y: 16)
                    }
                }.position(x: 38.5, y: 40)
            Text(item.level == nil ? "–" : MeterReadings.percent(item.level) + "%")
                .font(.system(size: 15.3, weight: .regular, design: .rounded)).monospacedDigit()
                .position(x: 38.5, y: 82)
            Text(sampled && item.symbol == "laptopcomputer" ? orbitText("Bu Mac","This Mac") : item.name).font(.system(size: 11.1, weight: .regular))
                .foregroundStyle(MeterInk.secondary).lineLimit(1).frame(width: 80)
                .position(x: 38.5, y: 102)
        }.frame(width: 77, height: 118).accessibilityElement(children: .combine)
    }
}

private extension View {
    @ViewBuilder func ifMeterPaging(_ paging: Bool, next: @escaping () -> Void) -> some View {
        if paging { Button(action: next) { self }.help("Diğer aygıtları göster") }
        else { self }
    }
}

private struct MeterNetwork: View {
    var data: MeterReadings
    var body: some View {
        ZStack {
            rate(data.download, symbol: "arrow.down", color: MeterInk.mint)
                .position(x: 69, y: 47)
            rate(data.upload, symbol: "arrow.up", color: MeterInk.blue)
                .position(x: 69, y: 74)
            ZStack {
                if data.down.isEmpty {
                    Text(data.unavailable ? orbitText("Arayüz yok", "No interface") : orbitText("Ölçülüyor…","Measuring…"))
                        .font(.caption).foregroundStyle(MeterInk.secondary)
                }
                Spark(values: data.down, color: MeterInk.mint, width: 1.6, dot: true, area: 0.14)
                Spark(values: data.up, color: MeterInk.blue, width: 1.35, dot: true, dash: [5, 2])
            }.frame(width: 102, height: 74).position(x: 190, y: 57)
        }.frame(width: 252, height: 118)
    }
    private func rate(_ rate: MeterReadings.Rate, symbol: String, color: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Image(systemName: symbol).font(.system(size: 15.5, weight: .bold)).foregroundStyle(color)
            Text(rate.number).font(.system(size: 20.5, weight: .regular, design: .rounded)).monospacedDigit()
            Text(rate.unit).font(.system(size: 10.6)).foregroundStyle(MeterInk.secondary)
        }.lineLimit(1).frame(width: 116, alignment: .leading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(symbol == "arrow.down" ? "İndirme" : "Yükleme")
            .accessibilityValue(rate.number + " " + rate.unit)
    }
}

private struct MeterStorage: View {
    var data: MeterReadings
    var sampled: Bool
    @State private var page = 0
    var body: some View {
        let n = max(1, (data.disks.count + 1) / 2)
        let visible = Array(data.disks.dropFirst((page % n) * 2).prefix(2))
        ZStack {
            if let disk = visible.first {
                GaugeRing(value: disk.used, color: MeterInk.mint, width: 2.8)
                    .frame(width: 74, height: 74)
                    .overlay {
                        VStack(spacing: 2) {
                            Text(disk.available).font(.system(size: 13.5, weight: .medium, design: .rounded)).monospacedDigit()
                            Text(disk.url == nil ? "free" : orbitText("boş","free")).font(.system(size: 10.8)).foregroundStyle(MeterInk.secondary)
                        }
                    }
                    .contentShape(Circle())
                    .ifMeterPaging(n > 1) { page = (page + 1) % n }
                    .position(x: 49, y: 59)
                VStack(spacing: 11) {
                    ForEach(visible.indices, id: \.self) { index in
                        let d = visible[index]
                        if let url = d.url {
                            Button { NSWorkspace.shared.open(url) } label: { row(d) }.help("Finder’da aç")
                        } else { row(d) }
                    }
                }
                .frame(width: 141)
                .position(x: 169, y: 59)
            } else {
                MeterUnavailable(sampled: sampled, description: orbitText("Yerel disk bilgisi alınamadı","No local storage readings"))
            }
        }.frame(width: 252, height: 118)
    }
    private func row(_ disk: MeterReadings.Disk) -> some View {
        VStack(spacing: 5) {
            HStack(spacing: 4) {
                Text(disk.name).font(.system(size: 12.4, weight: .medium)).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 0)
                Text(disk.available).font(.system(size: 11.3)).monospacedDigit().fixedSize().foregroundStyle(MeterInk.secondary)
            }
            MeterStack(fractions: [disk.used], colors: [MeterInk.mint]).frame(height: 3.9)
        }.accessibilityElement(children: .combine)
    }
}
