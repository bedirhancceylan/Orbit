import AppKit

/// Compact immutable snapshots consumed by both live and example card renderers.
struct MeterReadings {
    struct Metric: Equatable {
        var name: String
        var number: Double?
        var detail: String
    }
    struct Battery: Equatable {
        var name: String
        var level: Double?
        var symbol: String
        var charging = false
    }
    struct Disk: Equatable {
        var name: String
        var available: String
        var used: Double
        var url: URL?
        var volumeID: String?
        var free: Int64?
        var total: Int64?
    }
    struct Device: Equatable {
        enum Glyph: Equatable { case plug, hub, display, disk, battery, usb }
        var name: String
        var details: String
        var icon: Glyph
    }
    struct Program: Equatable {
        var name: String
        var load: Double
    }
    struct Rate: Equatable {
        var number: String
        var unit: String
        static func transfer(_ bps: Double) -> Self {
            let units = ["B/s", "KB/s", "MB/s", "GB/s", "TB/s"]
            guard bps.isFinite, bps >= 0 else { return Rate(number:"–",unit:"B/s") }
            var scaled = bps
            var index = 0
            while scaled >= 1000 && index + 1 < units.count {
                scaled /= 1000
                index += 1
            }
            return Rate(number: String(format: scaled >= 10 || index == 0 ? "%.0f" : "%.1f", scaled), unit: units[index])
        }
    }
    var measuredAt: Date?
    var unavailable = false
    var internalBattery: SystemReadings.Power?
    var externalPower = false
    var system: [Metric] = []
    var power: [Battery] = []
    var disks: [Disk] = []
    var devices: [Device] = []
    var ports: [Bool]? = nil
    var cpu: Double? = nil
    var cores: [Double] = []
    var memory: String = "–"
    var pressure: String = ""
    var segments: [Double] = []
    var top: [Program] = []
    var cpuHistory: [Double] = []
    var down: [Double] = []
    var up: [Double] = []
    var traffic: NetworkTrafficFrame?
    var localAddress: String?
    var download = Rate(number: "–", unit: "MB/s")
    var upload = Rate(number: "–", unit: "KB/s")

    static func percent(_ value: Double?) -> String {
        guard let value, value.isFinite else { return "–" }
        return String(format: "%.0f", 100 * min(1, max(0, value)))
    }
    static func capacity(_ bytes: Int) -> String {
        if bytes >= 1_000_000_000_000 { return String(format: "%.2f TB", Double(bytes) / 1e12) }
        if bytes < 1_000_000_000 { return String(format: "%.0f MB", Double(bytes) / 1e6) }
        return String(format: "%.0f GB", Double(bytes) / 1e9)
    }
}

enum MeterExamples {
    static let focusMinutes = 47
    static let data = MeterReadings(
        system: [.init(name: "CPU", number: 0.46, detail: "46%"),
                 .init(name: "GPU", number: 0.22, detail: "22%"),
                 .init(name: "RAM", number: 0.61, detail: "10/16 GB"),
                 .init(name: "Disk", number: 0.42, detail: "309 GB free")],
        power: [.init(name: "This Mac", level: 0.87, symbol: "laptopcomputer", charging: true),
                .init(name: "AirPods Max", level: 0.72, symbol: "headphones"),
                .init(name: "Magic Mouse", level: 0.58, symbol: "computermouse.fill")],
        disks: [.init(name: "Macintosh HD", available: "412 GB", used: 0.58),
                .init(name: "Backup", available: "1.34 TB", used: 0.34)],
        devices: [.init(name: "Charger", details: "up to 60 W", icon: .plug),
                  .init(name: "Hub", details: "3 devices · 10 Gb/s", icon: .hub),
                  .init(name: "Display", details: "HDMI", icon: .display),
                  .init(name: "Projects", details: "1.24 TB free", icon: .disk)],
        ports: [false, true, true, false, true],
        cpu: 0.31,
        cores: [0.08,0.055,0.17,0.54,0.45,0.71,0.29,0.51,0.31,0.13,0.10,0.33],
        memory: "16.5 GB", pressure: "Normal",
        segments: [0.293,0.157,0.123],
        top: [.init(name: "Draft", load: 284), .init(name: "Sketch", load: 61), .init(name: "Read", load: 38)],
        cpuHistory: [0.34,0.37,0.42,0.47,0.41,0.32,0.24,0.07,0.10,0.22,0.29,0.33,0.40,0.38,0.42,
                     0.39,0.39,0.23,0.30,0.32,0.43,0.42,0.46,0.53,0.57,0.73,0.87,0.54,0.59,0.50,
                     0.66,0.74,0.78,0.75,0.55,0.49,0.59,0.59,0.43,0.40,0.36,0.25,0.18,0.27,0.23,
                     0.29,0.34,0.27,0.24,0.20,0.26,0.29,0.23,0.24,0.24,0.26,0.46,0.48,0.63,0.52],
        down: [0.63,0.60,0.63,0.76,0.91,0.96,0.77,0.43,0.32,0.24,0.22,0.37,0.59,0.72,0.68,0.50,
               0.45,0.56,0.70,0.72,0.74,0.93,1,0.96,0.92,0.77,0.61,0.64,0.68,0.65,0.51,0.26,0.18,0.07],
        up: [0.035,0.052,0.041,0.056,0.065,0.076,0.047,0.056,0.058,0.064,0.022,0.045,0.017,0.056,0.071,0.041,
             0.060,0.052,0.061,0.072,0.034,0.057,0.063,0.076,0.075,0.076,0.066,0.071,0.048,0.069,0.05,0.153,0.05,0.036],
        download: .init(number: "1.1", unit: "MB/s"),
        upload: .init(number: "490", unit: "KB/s")
    )
}

/// Per-instance, bounded sampling histories. No sampling in fixture or gallery mode.
struct MeterSource {
    private typealias SR = SystemReadings
    private var ticks = [SR.Ticks]()
    private var traffic = NetworkTrafficSampler()
    private var history = [Double]()

    static func interval(for id: PanelID) -> Int {
        switch id {
        case .cpu, .network: return 1
        case .system: return 2
        case .activity: return 3
        case .batteries: return 30
        default: return 10
        }
    }

    mutating func resumeTraffic(_ previous: NetworkTrafficFrame) {
        traffic = NetworkTrafficSampler(keeping: previous)
    }

    mutating func network(_ value: SystemReadings.Network) -> MeterReadings {
        let frame = traffic.consume(value)
        var result = MeterReadings()
        result.localAddress = value.ip
        result.traffic = frame
        result.unavailable = frame.status == .disconnected || frame.status == .unavailable
        if let latest = frame.last {
            // Compatibility values for existing consumers. All three faces
            // plot frame.samples directly against frame.ceiling.
            let peak = max(1.0 / 125_000, frame.samples.map(\.peak).max() ?? 0)
            result.down = frame.samples.map { $0.down / peak }
            result.up = frame.samples.map { $0.up / peak }
            result.download = .transfer(latest.down * 125_000)
            result.upload = .transfer(latest.up * 125_000)
        }
        return result
    }

    mutating func processor(_ current: [SystemReadings.Ticks]) -> MeterReadings {
        var result = MeterReadings()
        defer { ticks = current }
        result.unavailable = current.isEmpty
        guard current.count == ticks.count, !current.isEmpty else { history.removeAll(); return result }
        let loads = zip(current, ticks).compactMap { $0.utilization(since: $1) }
        guard !loads.isEmpty else { result.unavailable = true; history.removeAll(); return result }
        let ratio = loads.reduce(0, +) / Double(loads.count)
        result.cpu = ratio
        result.cores = loads
        if history.count == 60 { history.removeFirst() }
        history.append(ratio)
        result.cpuHistory = history
        return result
    }

    static func busiest(_ values: [SystemReadings.Program]) -> [MeterReadings.Program] {
        // Keep a stable top three in O(n) time without sorting every process.
        var top = [MeterReadings.Program]()
        top.reserveCapacity(4)
        for item in values where item.cpu.isFinite && item.cpu >= 0 {
            let index = top.firstIndex { $0.load < item.cpu } ?? top.count
            guard index < 3 else { continue }
            top.insert(.init(name: item.name, load: item.cpu), at: index)
            if top.count > 3 { top.removeLast() }
        }
        return top
    }

    static func volume(_ disk:SystemReadings.Disk) -> MeterReadings.Disk? {
        guard disk.total > 0, disk.free >= 0, disk.free <= disk.total else { return nil }
        return .init(name:disk.name,available:MeterReadings.capacity(disk.free),used:disk.fraction,url:disk.id)
    }
    static func level(_ detail:String) -> Double? {
        guard let symbol = detail.lastIndex(of:"%"),
              let pct = Double(detail[detail.index(after:symbol)...]),
              (0...100).contains(pct) else { return nil }
        return pct/100
    }

    static func batteries(_ mac: SystemReadings.Power, accessories: [SystemReadings.Accessory]) -> MeterReadings {
        var result = MeterReadings()
        result.externalPower = mac.plugged || mac.adapterWatts != nil
        if let level = mac.level, (0...1).contains(level) {
            result.internalBattery = mac
            result.power.append(.init(name: "This Mac", level: level, symbol: "laptopcomputer", charging: mac.charging))
        }
        for entry in accessories {
            guard let level = Self.level(entry.detail) else { continue }
            let lower = entry.name.lowercased()
            let glyph = lower.contains("mouse") ? "computermouse.fill" :
                (lower.contains("pods") || lower.contains("head")) ? "headphones" :
                lower.contains("trackpad") ? "rectangle.roundedbottom" : "keyboard"
            result.power.append(.init(name: entry.name, level: level, symbol: glyph))
        }
        return result
    }

    static func devices(_ connections: [SystemReadings.Accessory], volumes: [SystemReadings.Disk]) -> [MeterReadings.Device] {
        var entries = connections.map { connection -> MeterReadings.Device in
            let glyph: MeterReadings.Device.Glyph
            switch connection.icon {
            case "powerplug": glyph = .plug
            case "battery": glyph = .battery
            case "display": glyph = .display
            case "cable.connector": glyph = .usb
            default: glyph = .hub
            }
            return .init(name: connection.name, details: connection.detail, icon: glyph)
        }
        // Mounted volumes (including disk images) are volumes, not physical ports.
        // Show attached local volumes first, then the startup volume.
        for disk in volumes where disk.id.path.hasPrefix("/Volumes/") {
            guard let valid = Self.volume(disk) else { continue }
            entries.append(.init(name: valid.name, details: valid.available + " free", icon: .disk))
        }
        if let startup = volumes.first(where: { $0.id.path == "/" }), let valid = Self.volume(startup) {
            entries.append(.init(name: valid.name, details: valid.available + " free", icon: .disk))
        }
        return entries
    }

    mutating func poll(_ id: PanelID) -> MeterReadings {
        var result = MeterReadings()
        switch id {
        case .network:
            return network(SR.network())
        case .cpu:
            return processor(SR.cpu())
        case .activity, .system:
            let sample = SR.machine(activity: id == .activity)
            result = processor(sample.ticks)
            let ratio = sample.memoryTotal > 0 ? sample.memory.map { Double($0) / Double(sample.memoryTotal) } : nil
            if id == .system {
                let used = sample.memory.map { String(format: "%.0f/%.0f GB", Double($0) / 1_073_741_824, Double(sample.memoryTotal) / 1_073_741_824) }
                let disk = sample.disk.flatMap(Self.volume)
                func pct(_ n: Double?) -> String { n.map { MeterReadings.percent($0) + "%" } ?? "–" }
                result.system = [
                    .init(name: "CPU", number: result.cpu, detail: pct(result.cpu)),
                    .init(name: "GPU", number: sample.gpu, detail: pct(sample.gpu)),
                    .init(name: "RAM", number: ratio, detail: used ?? "–"),
                    .init(name: "Disk", number: disk?.used, detail: disk.map { $0.available + " free" } ?? "–")
                ]
            } else {
                result.top = Self.busiest(sample.processes)
                if let available = sample.memory {
                    result.memory = String(format: "%.1f GB", Double(available) / 1_073_741_824)
                    result.pressure = MeterReadings.percent(ratio) + "% used"
                }
                result.segments = sample.memoryFractions
            }
        case .batteries:
            return Self.batteries(SR.power(), accessories: SR.devices())
        case .storage:
            result.disks = SR.volumes().compactMap(Self.volume)
        case .devices:
            result.devices = Self.devices(SR.ports(includeBuiltIn: true), volumes: SR.volumes())
        default: break
        }
        return result
    }
}
