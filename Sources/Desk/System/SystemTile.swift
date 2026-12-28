import SwiftUI

struct SystemTile: View {
    @ObservedObject var tile: Tile

    var body: some View {
        Group {
            if tile.isPreview {
                preview
            } else {
                switch tile.kind {
                case .audio: SystemAudio()
                case .cameraMic: SystemPrivacy()
                case .system, .activity: SystemMachine(activity: tile.kind == .activity, tint: tile.tint)
                case .network: SystemNetwork(tint: tile.tint)
                case .battery, .energy, .temperature: SystemPower(kind: tile.kind, tint: tile.tint)
                case .ports, .devices, .servers, .disks: SystemLists(kind: tile.kind)
                case .timeMachine: SystemBackup()
                case .appTime: SystemAppTime(tile: tile)
                case .speedTest: SystemSpeed()
                default: EmptyView()
                }
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
            .tint(tile.tint).monospacedDigit()
    }

    private var description: (String, String) {
        switch tile.kind {
        case .audio: return ("Çıkışı veya mikrofonu seç, desteklenen aygıtların düzeyini ayarla.", "Core Audio")
        case .cameraMic: return ("Kamera ve ses girişinin kullanım süresini izle. Görüntü veya ses kaydı yapılmaz.", "Core Media IO · Core Audio")
        case .system: return ("CPU, bellek ve disk kullanımını izle. Desteklenen Mac’lerde GPU yükü de görünür.", "Mach · IOKit")
        case .activity: return ("Çekirdek yüklerini ve CPU veya RAM tüketimine göre ilk üç işlemi gör.", "Mach · ps")
        case .network: return ("Anlık indirme, yükleme ve yerel IP adresini gör. İnternete istek gönderilmez.", "Ağ arayüzü sayaçları")
        case .battery: return ("Şarj yüzdesi, döngü sayısı ve macOS’un kalan süre tahminini takip et.", "IOKit · güç kaynakları")
        case .energy: return ("Pil ile Mac arasındaki güç akışını izle. Adaptör ve priz tüketimi ayrıca ölçülmez.", "Pil gerilimi ve akımı")
        case .temperature: return ("Mac’in ısıl durumunu ve sensör paylaşılıyorsa pil sıcaklığını gör.", "ProcessInfo · IOKit")
        case .devices: return ("USB ve Bluetooth giriş aygıtlarını, paylaşılıyorsa şarjlarını gör.", "IOKit · HID")
        case .ports: return ("USB aygıtları, harici ekranlar ve adaptör kapasitesine göz at.", "IOKit · Core Graphics")
        case .servers: return ("Dinleyen TCP portlarına bak. Yerel bir sunucuyu tarayıcıda aç.", "lsof · yalnız bu Mac")
        case .disks: return ("Yerel birimlerde kalan alanı gör. Bir diski Finder’da açmak için tıkla.", "FileManager · yerel birimler")
        case .timeMachine: return ("Yedekleme durumunu ve macOS izin veriyorsa son yedek tarihini gör.", "tmutil · dakikada bir")
        case .appTime: return ("Başlattıktan sonra öndeki uygulamaların günlük sürelerini bu Mac’te tut.", "NSWorkspace · isteğe bağlı")
        case .speedTest: return ("Onay verdiğinde Apple’ın ağ testiyle indirme, yükleme ve gecikmeyi ölç.", "networkQuality · internet gerekir")
        default: return ("", "")
        }
    }

    private var preview: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: tile.kind.icon).font(.title2).foregroundStyle(tile.tint)
                    .frame(width: 40, height: 40).background(tile.tint.opacity(0.15), in: Circle())
                Text(tile.kind.name).font(.system(size: 18, weight: .semibold, design: .rounded))
            }
            Text(description.0).font(.system(size: 13)).fixedSize(horizontal: false, vertical: true)
            Label(description.1, systemImage: tile.kind == .speedTest ? "globe" : "macbook")
                .font(.caption).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 6)
    }
}

private typealias SR = SystemReadings

// SwiftUI cancels the loop as the tile leaves the view hierarchy. Sampling never
// blocks the main thread, and asynchronous calls cannot overlap within a tile.
private struct SystemSample<Value: Sendable, Content: View>: View {
    let interval: Int
    let limit: Int
    let read: @Sendable () -> Value
    let content: (Value, [Value]) -> Content
    @State private var values = [Value]()
    init(every interval: Int, limit: Int = 1, read: @escaping @Sendable () -> Value,
         @ViewBuilder content: @escaping (Value, [Value]) -> Content) {
        self.interval = interval; self.limit = limit; self.read = read; self.content = content
    }
    var body: some View {
        Group {
            if let latest = values.last { content(latest, values) }
            else { ProgressView().controlSize(.small) }
        }.task {
            while !Task.isCancelled {
                let value = await Task.detached(priority: .utility, operation: read).value
                if Task.isCancelled { break }
                values = Array((values + [value]).suffix(limit))
                try? await Task.sleep(for: .seconds(interval))
            }
        }
    }
}

private func sysPercent(_ value: Double?) -> String {
    guard let value else { return "—" }
    return "%\(Int((value * 100).rounded()))"
}
private func sysSize<T: BinaryInteger>(_ value: T) -> String {
    ByteCountFormatter.string(fromByteCount: Int64(clamping: value), countStyle: .decimal)
}

private struct SystemRing: View {
    var value: Double?
    var color: Color
    var body: some View {
        ZStack {
            Circle().stroke(.primary.opacity(0.11), lineWidth: 4)
            Circle().trim(from: 0, to: min(1, max(0, value ?? 0)))
                .stroke(color, style: StrokeStyle(lineWidth: 4, lineCap: .round)).rotationEffect(.degrees(-90))
            Text(sysPercent(value)).font(.system(.headline, design: .rounded))
                .lineLimit(1).minimumScaleFactor(0.72).padding(5)
        }.aspectRatio(1, contentMode: .fit).padding(3)
    }
}

private struct SystemTrace: View {
    var series: [([Double?], Color)]
    var maximum: Double?
    var body: some View {
        Canvas { context, size in
            let high = max(1, maximum ?? series.flatMap { $0.0 }.compactMap { $0 }.max() ?? 1)
            for index in 0...2 {
                let y = size.height * CGFloat(index) / 2
                var grid = Path()
                grid.move(to: .init(x: 0, y: y)); grid.addLine(to: .init(x: size.width, y: y))
                context.stroke(grid, with: .color(.primary.opacity(0.09)), lineWidth: 1)
            }
            for (values, tint) in series {
                var path = Path(), active = false
                for (i, v) in values.enumerated() {
                    guard let v, v.isFinite else { active = false; continue }
                    let point = CGPoint(x: CGFloat(i) * size.width / CGFloat(max(1, values.count - 1)),
                                        y: (1 - min(1, max(0, v / high))) * size.height)
                    if active { path.addLine(to: point) }
                    else { path.move(to: point); active = true }
                }
                context.stroke(path, with: .color(tint), style: .init(lineWidth: 2, lineCap: .round, lineJoin: .round))
            }
        }.padding(.vertical, 2)
    }
}

private struct SystemMachine: View {
    let activity: Bool
    let tint: Color
    @State private var memorySort = false
    var body: some View {
        SystemSample(every: 2, limit: activity ? 2 : 31, read: { SR.machine(activity: activity) }) { sample, history in
            let readings = zip(history, history.dropFirst()).map { a, b in
                zip(a.ticks, b.ticks).compactMap { $1.utilization(since: $0) }
            }
            let averages: [Double?] = readings.map { $0.isEmpty ? nil : $0.reduce(0, +) / Double($0.count) }
            let cpu: Double? = averages.last ?? nil
            if activity {
                processes(sample, cpu: cpu, loads: readings.last ?? [])
            } else {
                let ram = sample.memory.map { Double($0) / Double(sample.memoryTotal) }
                VStack(spacing: 6) {
                    HStack(spacing: 16) {
                        meter("CPU", cpu, tint)
                        if let gpu = sample.gpu { meter("GPU", gpu, .purple) }
                        meter("RAM", ram, .mint)
                        meter("Disk", sample.disk?.fraction, .orange)
                    }.frame(height: 87)
                    HStack(spacing: 12) {
                        Text("CPU").font(.caption.bold()).foregroundStyle(tint)
                        SystemTrace(series: [(averages, tint)], maximum: 1)
                        if let memory = sample.memory {
                            Text(sysSize(memory) + "\nRAM").font(.caption2).multilineTextAlignment(.trailing)
                        }
                    }.frame(height: 32)
                }
            }
        }
    }
    private func meter(_ label: String, _ value: Double?, _ color: Color) -> some View {
        VStack(spacing: 5) {
            SystemRing(value: value, color: color)
            Text(label).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity)
    }
    private func processes(_ sample: SR.Machine, cpu: Double?, loads: [Double]) -> some View {
        let sorted = sample.processes.sorted { memorySort ? $0.bytes > $1.bytes : $0.cpu > $1.cpu }
        return VStack(spacing: 7) {
            HStack {
                Text("CPU " + sysPercent(cpu)).font(.headline)
                Spacer()
                Picker("Sırala", selection: $memorySort) {
                    Text("CPU").tag(false); Text("RAM").tag(true)
                }.labelsHidden().pickerStyle(.segmented).controlSize(.small).frame(width: 116)
            }
            HStack(spacing: 4) {
                ForEach(0..<sample.ticks.count, id: \.self) { i in
                    let value = i < loads.count ? loads[i] : 0
                    RoundedRectangle(cornerRadius: 3).fill(.primary.opacity(0.10))
                        .overlay(alignment: .bottom) {
                            RoundedRectangle(cornerRadius: 3).fill(value > 0.8 ? .orange : tint)
                                .frame(height: max(1, 32 * value))
                        }.help("Çekirdek \(i + 1) · " + sysPercent(i < loads.count ? loads[i] : nil))
                }
            }.frame(height: 32)
            if sorted.isEmpty { Text("İşlem listesi alınamadı").foregroundStyle(.secondary) }
            ForEach(Array(sorted.prefix(3).enumerated()), id: \.offset) { _, program in
                HStack {
                    Text(program.name).lineLimit(1)
                    Spacer()
                    Text(memorySort ? sysSize(program.bytes) : String(format: "%%%.1f", program.cpu))
                        .foregroundStyle(.secondary)
                }.font(.system(size: 12, weight: .medium))
            }
        }
    }
}

private struct SystemNetwork: View {
    var tint: Color
    var body: some View {
        SystemSample(every: 1, limit: 61, read: { SR.network() }) { sample, history in
            let rates = zip(history, history.dropFirst()).map { $1.rate(since: $0) }
            let current = rates.last ?? nil
            VStack(spacing: 10) {
                HStack {
                    Label(sample.ip ?? "Ağ trafiği", systemImage: "network").lineLimit(1)
                    Spacer()
                    Text(sample.interfaces.isEmpty ? "Bağlantı yok" : "\(rates.count) örnek")
                        .font(.caption).foregroundStyle(.secondary)
                }
                SystemTrace(series: [(rates.map { $0?.down }, tint), (rates.map { $0?.up }, .orange)])
                    .frame(height: 54)
                HStack {
                    speed(current?.down, icon: "arrow.down", color: tint)
                    Spacer()
                    speed(current?.up, icon: "arrow.up", color: .orange)
                }
            }
        }
    }
    private func speed(_ rate: Double?, icon: String, color: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon).foregroundStyle(color)
            Text(rate.map { sysSize(Int64($0)) + "/s" } ?? "—")
                .font(.system(size: 16, weight: .semibold, design: .rounded)).lineLimit(1).minimumScaleFactor(0.7)
        }
    }
}

private struct SystemPower: View {
    let kind: Kind
    let tint: Color
    var body: some View {
        SystemSample(every: kind == .battery ? 30 : 5, limit: kind == .battery ? 1 : 721,
                     read: { SR.power() }) { power, samples in
            if kind == .battery {
                HStack(spacing: 18) {
                    SystemRing(value: power.level, color: power.level ?? 1 < 0.2 ? .orange : tint)
                        .frame(width: 112)
                    VStack(alignment: .leading, spacing: 6) {
                        Label(power.level == nil ? "Pil bulunamadı" :
                              power.charging ? "Şarj oluyor" : power.plugged ? "Prizde" : "Pilde",
                              systemImage: power.charging ? "bolt.fill" : "laptopcomputer").font(.headline)
                        if let time = power.minutes {
                            Text("\(time / 60) sa \(time % 60) dk kaldı").font(.subheadline)
                        }
                        if let watts = power.adapterWatts { Text("Adaptör · \(watts) W") }
                        if let count = power.cycles { Text("\(count) döngü").foregroundStyle(.secondary) }
                    }.lineLimit(1).minimumScaleFactor(0.8).frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                let isEnergy = kind == .energy
                let values = samples.map { isEnergy ? $0.netWatts.map(abs) : $0.celsius }
                let value = values.last ?? nil
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Label(kind.name, systemImage: kind.icon).font(.headline)
                        Spacer()
                        Text(isEnergy ? direction(power.netWatts) : thermal(power.thermal))
                            .font(.caption.weight(.medium)).foregroundStyle(.secondary)
                    }
                    HStack(spacing: 15) {
                        if let value {
                            Text(String(format: "%.1f", value) + (isEnergy ? " W" : " °C"))
                                .font(.system(size: 29, weight: .semibold, design: .rounded))
                            SystemTrace(series: [(values, tint)], maximum: isEnergy ? nil : 60)
                                .frame(height: 52)
                        } else {
                            Text("Sensör verisi yok").font(.title3).foregroundStyle(.secondary)
                        }
                    }.frame(height: 64)
                    Text(isEnergy ? "Pilin net gücü · 5 sn aralıklarla" : "Isıl durum macOS tarafından bildiriliyor")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }
    private func direction(_ watts: Double?) -> String {
        guard let watts else { return "" }
        if watts == 0 { return "Dengede" }
        return watts > 0 ? "Pile giren" : "Pilden çıkan"
    }
    private func thermal(_ state: ProcessInfo.ThermalState) -> String {
        switch state {
        case .nominal: return "Normal"
        case .fair: return "Ilık"
        case .serious: return "Yüksek"
        case .critical: return "Kritik"
        @unknown default: return "Bilinmiyor"
        }
    }
}

private struct SystemLists: View {
    let kind: Kind
    @State private var commonPorts = false
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Label(kind.name, systemImage: kind.icon).font(.headline)
                Spacer()
                if kind == .servers {
                    Button(commonPorts ? "Geliştirme" : "Tüm TCP") { commonPorts.toggle() }
                        .controlSize(.small).help("Sık kullanılan geliştirme portlarına filtrele")
                }
            }
            switch kind {
            case .disks:
                SystemSample(every: 20, read: { SR.volumes() }) { volumes, _ in
                    if volumes.isEmpty { Text("Yerel birim bulunamadı.") }
                    ScrollView {
                        VStack(spacing: 11) {
                            ForEach(volumes) { disk in
                                Button { NSWorkspace.shared.open(disk.id) } label: {
                                    VStack(spacing: 3) {
                                        HStack {
                                            Text(disk.name).fontWeight(.medium)
                                            Spacer()
                                            Text(sysSize(disk.free) + " boş · " + sysSize(disk.total))
                                                .font(.caption).foregroundStyle(.secondary)
                                        }
                                        ProgressView(value: disk.fraction).tint(disk.readOnly ? .gray :
                                            disk.fraction > 0.9 ? .red : disk.fraction > 0.75 ? .orange : .mint)
                                    }.contentShape(Rectangle())
                                }.buttonStyle(.plain).help("Finder’da aç")
                            }
                        }.padding(.trailing, 4)
                    }
                }
            case .servers:
                SystemSample(every: 10, read: {
                    SR.command("/usr/sbin/lsof", ["-nP", "-a", "-u", String(getuid()),
                                                 "-iTCP", "-sTCP:LISTEN", "-Fpcn"]).map(SR.listeners)
                }) { listeners, _ in
                    let rows = (listeners ?? []).filter { !commonPorts || isDevPort($0.port) }
                    if rows.isEmpty { Text("Görünen TCP dinleyicisi yok.").foregroundStyle(.secondary) }
                    ScrollView {
                        VStack(spacing: 8) {
                            ForEach(rows, id: \.self) { item in
                                HStack {
                                    Text(String(item.port)).font(.system(.body, design: .monospaced).bold())
                                        .foregroundStyle(.tint).frame(width: 52, alignment: .leading)
                                    Text(item.program)
                                    Spacer()
                                    Text(item.address).font(.caption).foregroundStyle(.secondary)
                                    if let url = item.url {
                                        Button { NSWorkspace.shared.open(url) } label: {
                                            Image(systemName: "arrow.up.right.square")
                                        }.buttonStyle(.plain).help("Tarayıcıda aç · " + url.absoluteString)
                                    }
                                }.help("PID \(item.pid)")
                            }
                        }.padding(.trailing, 5)
                    }
                }
            default:
                SystemSample(every: 12, read: { kind == .devices ? SR.devices() : SR.ports() }) { items, _ in
                    if items.isEmpty { Text("Desteklenen aygıt bağlı değil.").foregroundStyle(.secondary) }
                    ScrollView {
                        VStack(spacing: 9) {
                            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                                HStack {
                                    Image(systemName: item.icon).foregroundStyle(.tint).frame(width: 25)
                                    Text(item.name).help(item.name)
                                    Spacer()
                                    Text(item.detail).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }.padding(.trailing, 4)
                    }
                }
            }
        }.lineLimit(1).minimumScaleFactor(0.85).frame(maxWidth: .infinity, alignment: .leading)
    }
    private func isDevPort(_ port: Int) -> Bool {
        [80, 443, 3000, 3001, 3306, 4000, 4173, 4200, 5000, 5173, 5174, 5432, 6379, 8000,
         8080, 8081, 8443, 8888, 9000, 9229, 27017].contains(port)
    }
}

private struct SystemBackup: View {
    var body: some View {
        SystemSample(every: 60, read: { SR.backup() }) { value, _ in
            VStack(alignment: .leading, spacing: 9) {
                Label("Time Machine", systemImage: "clock.arrow.circlepath").font(.headline)
                HStack {
                    Text(value.running == true ? "Yedekleniyor" : value.running == false ? "Beklemede" : "Durum okunamadı")
                        .font(.system(size: 22, weight: .semibold, design: .rounded))
                    Spacer()
                    if let name = value.destination { Text(name).lineLimit(1).font(.caption) }
                }
                if value.running == true {
                    if let percent = value.percent, percent.isFinite, (0...1).contains(percent) {
                        ProgressView(value: percent)
                    } else if let phase = value.phase { Text(phase).lineLimit(1).font(.caption) }
                }
                if let last = value.last {
                    Text("Son yedek · " + last.formatted(date: .abbreviated, time: .shortened))
                } else { Text("Son yedek tarihi paylaşılamıyor.").foregroundStyle(.secondary) }
            }
        }
    }
}

private struct SystemAppTime: View {
    @ObservedObject var tile: Tile
    @State private var durations: [String: Double] = [:]
    @State private var idle = false
    @State private var day: Date?
    private var enabled: Bool { tile.options["usageEnabled"] == "1" }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(enabled ? (idle ? "Boşta" : "Bugün") : "Uygulama süresi", systemImage: "hourglass")
                    .font(.headline)
                Spacer()
                if enabled {
                    Text(duration(durations.values.reduce(0, +))).font(.caption.bold())
                    Button("Durdur ve sil") {
                        durations = [:]
                        tile.options.removeValue(forKey: "usageTimes")
                        tile.options.removeValue(forKey: "usageEnabled")
                    }.controlSize(.small)
                }
            }
            if enabled {
                if durations.isEmpty { Text("İlk ölçüm 5 saniye içinde…").foregroundStyle(.secondary) }
                ScrollView {
                    VStack(spacing: 8) {
                        ForEach(durations.sorted { $0.value > $1.value }, id: \.key) { name, seconds in
                            HStack {
                                Text(name).lineLimit(1)
                                Spacer()
                                ProgressView(value: seconds / max(1, durations.values.max() ?? 1)).frame(width: 76)
                                Text(duration(seconds)).font(.caption).frame(width: 64, alignment: .trailing)
                            }
                        }
                    }.padding(.trailing, 5)
                }
            } else {
                Text("Öndeki uygulamaların adını ve günlük sürelerini bu Mac’te saklar. 5 dakika boşta kalınca durur.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Button("İzlemeyi başlat") { tile.options["usageEnabled"] = "1" }.buttonStyle(.bordered)
            }
        }.task(id: enabled) {
            guard enabled else { return }
            day = Calendar.current.startOfDay(for: Date())
            if let raw = tile.options["usageTimes"] {
                if let stored = try? JSONDecoder().decode(DayLog.self, from: Data(raw.utf8)), stored.date == day {
                    durations = stored.values
                } else {
                    durations = [:]
                    tile.options.removeValue(forKey: "usageTimes")
                }
            }
            var previous = Date()
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(5))
                if Task.isCancelled || !enabled { break }
                let now = Date(), delta = now.timeIntervalSince(previous)
                previous = now
                let today = Calendar.current.startOfDay(for: now)
                if day != today {
                    durations = [:]; day = today
                    tile.options.removeValue(forKey: "usageTimes")
                }
                idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState,
                    eventType: .init(rawValue: UInt32.max) ?? .keyDown) > 300
                guard !idle, (0...10).contains(delta),
                      let name = NSWorkspace.shared.frontmostApplication?.localizedName else { continue }
                durations[name, default: 0] += min(delta, now.timeIntervalSince(today))
                if let data = try? JSONEncoder().encode(DayLog(date: today, values: durations)) {
                    tile.options["usageTimes"] = String(decoding: data, as: UTF8.self)
                }
            }
        }
    }
    private struct DayLog: Codable { var date: Date; var values: [String: Double] }
    private func duration(_ value: TimeInterval) -> String {
        let n = Int(max(0, value))
        if n < 60 { return "\(n) sn" }
        if n < 3600 { return "\(n / 60) dk" }
        return "\(n / 3600) sa \(n % 3600) dk"
    }
}

private struct SystemSpeed: View {
    @State private var confirm = false
    @State private var process: Process?
    @State private var result: SR.Speed?
    @State private var status = "Yalnızca sen başlattığında ölçer."
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Hız testi", systemImage: "speedometer").font(.headline)
                Spacer()
                if process != nil {
                    Button("Durdur") { stop() }
                } else if confirm {
                    Button("Vazgeç") { confirm = false }
                    Button("Ağ testini başlat") { run() }.buttonStyle(.borderedProminent)
                } else {
                    Button("Ölç…") { confirm = true }
                }
            }.controlSize(.small)
            if confirm {
                Text("networkQuality, Apple sunucularına test verisi gönderir ve indirir. Yüzlerce MB internet kotası kullanabilir.")
                    .fixedSize(horizontal: false, vertical: true).font(.callout)
            } else {
                if process != nil { ProgressView().controlSize(.small) }
                else if let result {
                    HStack(spacing: 15) {
                        metric("↓ Mb/sn", result.down); metric("↑ Mb/sn", result.up)
                        if let latency = result.latency { metric("Gecikme · ms", latency) }
                    }
                }
                Text(status).font(.caption).foregroundStyle(.secondary)
            }
        }.onDisappear { stop() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in stop() }
    }
    private func metric(_ label: String, _ value: Double) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(String(format: "%.1f", value)).font(.system(size: 20, weight: .semibold, design: .rounded))
            Text(label).font(.caption).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    private func run() {
        guard confirm, process == nil else { return }
        confirm = false
        let task = Process(), pipe = Pipe()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/networkQuality")
        task.arguments = ["-c"]
        task.standardInput = FileHandle.nullDevice
        task.standardOutput = pipe
        task.standardError = FileHandle.nullDevice
        do { try task.run() } catch { status = "networkQuality başlatılamadı."; return }
        process = task
        status = "Ölçüm sürüyor…"
        result = nil
        Task {
            let value = await Task.detached {
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                task.waitUntilExit()
                return task.terminationStatus == 0 ? SR.Speed.parse(String(decoding: data, as: UTF8.self)) : nil
            }.value
            guard task === process else { return }
            process = nil; result = value
            status = value == nil ? "Ölçüm başarısız. Bağlantıyı kontrol et." :
                "Son ölçüm · " + Date().formatted(date: .abbreviated, time: .shortened)
        }
    }
    private func stop() {
        guard let task = process else { return }
        if task.isRunning { task.terminate() }
        process = nil; status = "Ölçüm durduruldu."
    }
}
