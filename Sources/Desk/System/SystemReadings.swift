import AppKit
import IOKit
import IOKit.ps

// The samplers only read metadata. Call them from a background task on placed tiles.
enum SystemReadings {
    struct Ticks: Equatable {
        var user, system, nice, idle: UInt32
        func utilization(since old: Ticks) -> Double? {
            func valid(_ now: UInt32, _ prior: UInt32) -> Bool {
                now >= prior || (prior >= 0xffff0000 && now < 0x10000)
            }
            guard valid(user, old.user), valid(system, old.system), valid(nice, old.nice), valid(idle, old.idle)
                else { return nil }
            let busy = Double(user &- old.user) + Double(system &- old.system) + Double(nice &- old.nice)
            let total = busy + Double(idle &- old.idle)
            return total > 0 ? busy / total : nil
        }
    }

    static func cpu() -> [Ticks] {
        var cores: natural_t = 0
        var info: processor_info_array_t?
        var count: mach_msg_type_number_t = 0
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        guard host_processor_info(host, PROCESSOR_CPU_LOAD_INFO, &cores, &info, &count) == KERN_SUCCESS,
              let info else { return [] }
        defer {
            vm_deallocate(mach_task_self_, vm_address_t(UInt(bitPattern: info)),
                          vm_size_t(Int(count) * MemoryLayout<integer_t>.stride))
        }
        guard Int(count) >= Int(cores) * Int(CPU_STATE_MAX) else { return [] }
        return (0..<Int(cores)).map { core in
            func value(_ state: Int32) -> UInt32 {
                UInt32(bitPattern: info[core * Int(CPU_STATE_MAX) + Int(state)])
            }
            return Ticks(user: value(CPU_STATE_USER), system: value(CPU_STATE_SYSTEM),
                         nice: value(CPU_STATE_NICE), idle: value(CPU_STATE_IDLE))
        }
    }

    struct Machine {
        var ticks = [Ticks]()
        var memory: UInt64?
        var memoryFractions: [Double] = []
        var memoryTotal = ProcessInfo.processInfo.physicalMemory
        var gpu: Double?
        var disk: Disk?
        var processes: [Program] = []
    }

    static func machine(activity: Bool, metrics: Bool = true) -> Machine {
        var result = Machine(ticks: cpu())
        var stats = vm_statistics64_data_t()
        let length = MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride
        var count = mach_msg_type_number_t(length)
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        let err = withUnsafeMutablePointer(to: &stats) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: length) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }
        if err == KERN_SUCCESS {
            let app = max(0, Int64(stats.internal_page_count) - Int64(stats.purgeable_count))
            let pages = [app, Int64(stats.wire_count), Int64(stats.compressor_page_count)]
            result.memory = UInt64(pages.reduce(0, +)) * UInt64(vm_kernel_page_size)
            if activity, result.memoryTotal > 0 {
                result.memoryFractions = pages.map { Double($0) * Double(vm_kernel_page_size) / Double(result.memoryTotal) }
            }
        }
        if activity {
            if let output = command("/bin/ps", ["-Aco", "pid=,%cpu=,rss=,comm="], deadline: 2) {
                result.processes = programs(output)
            }
        }
        if metrics {
            result.disk = disk(URL(fileURLWithPath: "/"))
            result.gpu = registry("IOAccelerator", ["PerformanceStatistics"]).compactMap { data -> Double? in
                let stats = data["PerformanceStatistics"] as? [String: Any]
                guard let percent = (stats?["Device Utilization %"] as? NSNumber)?.doubleValue,
                      (0...100).contains(percent) else { return nil }
                return percent / 100
            }.max()
        }
        return result
    }

    struct Program {
        var name: String
        var cpu: Double
        var bytes: Int64
    }
    static func programs(_ output: String) -> [Program] {
        output.split(separator: "\n").compactMap { line in
            let fields = line.split(maxSplits: 3, whereSeparator: \.isWhitespace)
            guard fields.count == 4, Int(fields[0]) != nil, let load = Double(fields[1]), load.isFinite, load >= 0,
                  let rss = Int64(fields[2]), rss >= 0, rss <= Int64.max / 1024 else { return nil }
            return Program(name: (String(fields[3]) as NSString).lastPathComponent, cpu: load, bytes: rss * 1024)
        }
    }

    struct Network {
        struct Counts {
            let received, sent: UInt64
            let index: UInt32
            let wide: Bool
            init(received: UInt32, sent: UInt32, index: UInt32 = 0) {
                self.received = UInt64(received)
                self.sent = UInt64(sent)
                self.index = index
                wide = false
            }
            init(inbound: UInt64, outbound: UInt64, index: UInt32) {
                received = inbound
                sent = outbound
                self.index = index
                wide = true
            }
            func delta(from old: Counts) -> (Double, Double)? {
                guard index == old.index, wide == old.wide else { return nil }
                func change(_ a: UInt64, _ b: UInt64) -> Double? {
                    if b >= a { return Double(b - a) }
                    // Some systems only supply 32-bit counters. Only the
                    // boundary case is considered a wrap. Any other decrease
                    // starts a new baseline instead of creating a 4 GiB spike.
                    guard !wide, a >= 0xffff_0000, b < 0x1_0000 else { return nil }
                    return Double(0x1_0000_0000 - a + b)
                }
                guard let down = change(old.received, received), let up = change(old.sent, sent)
                    else { return nil }
                return (down, up)
            }
        }
        var when: TimeInterval
        var interfaces: [String: Counts]
        var ip: String?
        /// The connection to which this address belongs.
        var ipMedium: NetworkLink.Medium?
        var uptime: TimeInterval?
        var failed = false
        var link: NetworkLink?

        func elapsed(since previous: Self) -> TimeInterval? {
            let wall = when - previous.when
            guard !failed, !previous.failed, wall >= 0.1, wall < 5 else { return nil }
            if let uptime, let last = previous.uptime {
                let dt = uptime - last
                guard dt >= 0.1, dt < 5, abs(dt - wall) < 0.35 else { return nil }
                return dt
            }
            return wall
        }

        func rate(since previous: Self) -> (down: Double, up: Double)? {
            guard let dt = elapsed(since: previous) else { return nil }
            var down = 0.0, up = 0.0, matches = 0
            for (name, current) in interfaces {
                guard let old = previous.interfaces[name] else { continue }
                guard let change = current.delta(from: old) else { return nil }
                down += change.0
                up += change.1
                matches += 1
            }
            return matches == 0 ? nil : (down / dt, up / dt)
        }
    }

    static func network(includeAddress: Bool = false) -> Network { Network.read(includeAddress: includeAddress) }

    struct Disk: Identifiable {
        var id: URL
        var name: String
        var free, total: Int
        var readOnly: Bool
        var volumeID: String?
        var fraction: Double { min(1, max(0, 1 - Double(free) / Double(total))) }
    }
    static func disk(_ url: URL) -> Disk? {
        guard let props = try? url.resourceValues(forKeys: [
            .volumeLocalizedNameKey, .volumeTotalCapacityKey, .volumeAvailableCapacityKey,
            .volumeIsReadOnlyKey, .volumeIsLocalKey, .volumeUUIDStringKey
        ]), props.volumeIsLocal == true, let total = props.volumeTotalCapacity, total > 0,
            let free = props.volumeAvailableCapacity else { return nil }
        return .init(id: url, name: props.volumeLocalizedName ?? url.lastPathComponent, free: free,
                     total: total, readOnly: props.volumeIsReadOnly == true, volumeID: props.volumeUUIDString)
    }
    static func volumes() -> [Disk] { volumeReadings() ?? [] }
    static func volumeReadings() -> [Disk]? {
        guard let urls = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: [.volumeIsLocalKey],
                                                        options: .skipHiddenVolumes) else { return nil }
        let volumes = urls.filter { (try? $0.resourceValues(forKeys: [.volumeIsLocalKey]).volumeIsLocal) == true }.compactMap(disk).sorted { $0.id.path < $1.id.path }
        return !urls.isEmpty && volumes.isEmpty ? nil : volumes
    }

    // Registry properties vary by model and OS. Never substitute missing telemetry with zero.
    static func registry(_ name: String, _ keys: [String]) -> [[String: Any]] { readRegistry(name, keys) ?? [] }
    static func readRegistry(_ name: String, _ keys: [String], identity: Bool = false) -> [[String: Any]]? {
        var iterator = io_iterator_t()
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(name), &iterator) == KERN_SUCCESS
            else { return nil }
        defer { IOObjectRelease(iterator) }
        var rows: [[String: Any]] = []
        while true {
            let service = IOIteratorNext(iterator)
            guard service != 0 else { break }
            defer { IOObjectRelease(service) }
            var values: [String: Any] = [:]
            for key in keys {
                values[key] = IORegistryEntryCreateCFProperty(service, key as CFString,
                                                               kCFAllocatorDefault, 0)?.takeRetainedValue()
            }
            if !values.isEmpty {
                var serviceID: UInt64 = 0
                if identity, IORegistryEntryGetRegistryEntryID(service, &serviceID) == KERN_SUCCESS {
                    values["_service"] = serviceID
                }
                rows.append(values)
            }
        }
        return rows
    }

    struct BatteryHeat: Equatable {
        enum Source: String { case battery, pack, sensor, virtual }
        let source: Source
        let values: [Double]
        var value: Double? { values.max() }
        var key: String { source == .battery ? "temperature" : "temperature." + source.rawValue }

        // Smart Battery exposes hundredths of a degree Celsius, including on
        // the newer per-pack entries. Never read boot history or system heat.
        static func degrees(_ value: Any?) -> Double? {
            guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else { return nil }
            let c = number.doubleValue / 100
            return c.isFinite && (-30...95).contains(c) ? c : nil
        }
        // macOS 27 no longer publishes the battery temperature with the power
        // source. The controller still measures it.
        static func resolve(_ raw: [String: Any], sensors: [Double] = [], packs: () -> [[String: Any]]) -> Self? {
            if let actual = degrees(raw["Temperature"]) { return Self(source:.battery, values:[actual]) }
            let nested = raw["BatteryData"] as? [String: Any]
            if let actual = degrees(nested?["Temperature"]) { return Self(source:.battery, values:[actual]) }
            let rows = packs().compactMap { $0["BatteryData"] as? [String: Any] }
            let actual = rows.compactMap { degrees($0["Temperature"]) }
            if !actual.isEmpty { return Self(source:.pack, values:actual) }
            if !sensors.isEmpty { return Self(source:.sensor, values:sensors) }
            let estimates = (rows + [nested ?? [:],raw]).compactMap { degrees($0["VirtualTemperature"]) }
            return estimates.isEmpty ? nil : Self(source:.virtual, values:estimates)
        }
    }

    struct Power {
        var level: Double?
        var charging = false, plugged = false
        var minutes: Int?
        var adapterWatts: Int?
        var netWatts: Double?
        var celsius: Double?
        var cycles: Int?
        var thermal: ProcessInfo.ThermalState?
        var hasBattery: Bool?
        var onBattery = false

        var heat: BatteryHeat?
        var temperatureKey: String { heat?.key ?? "temperature" }

        mutating func applyBattery(_ raw: [String: Any], sensors: [Double] = [], packs: () -> [[String: Any]] = { [] }) {
            netWatts = nil
            heat = hasBattery == false ? nil : BatteryHeat.resolve(raw, sensors:sensors, packs:packs)
            celsius = heat?.value
            cycles = (raw["CycleCount"] as? Int).flatMap { $0 >= 0 ? $0 : nil }
            // Hardware reports signed milliamps, sometimes in a 32 or 64-bit
            // unsigned container. Never reinterpret a large positive overflow
            // as a plausible current after truncation.
            guard let amp = (raw["InstantAmperage"] ?? raw["Amperage"]) as? NSNumber,
                  let voltage = raw["Voltage"] as? NSNumber, voltage.doubleValue > 0,
                  voltage.doubleValue.isFinite else { return }
            let integer = Int64(amp.int32Value)
            guard amp.int64Value == integer || (integer < 0 && amp.uint64Value == UInt64(amp.uint32Value)),
                  abs(integer) <= 100_000 else { return }
            let watts = Double(integer) * voltage.doubleValue / 1_000_000
            if abs(watts) <= 300 { netWatts = watts }
        }
    }
    static func power(includeAdapter: Bool = true, sensors: [Double] = []) -> Power {
        var p = Power()
        p.thermal = ProcessInfo.processInfo.thermalState
        if let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
           let sources = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] {
            p.hasBattery = false
            for source in sources {
                guard let values = IOPSGetPowerSourceDescription(blob, source)?.takeUnretainedValue()
                    as? [String: Any], values[kIOPSTypeKey] as? String == kIOPSInternalBatteryType else { continue }
                p.hasBattery = true
                p.onBattery = values[kIOPSPowerSourceStateKey] as? String == kIOPSBatteryPowerValue
                if let maxLevel = values[kIOPSMaxCapacityKey] as? Double, maxLevel > 0,
                   let current = values[kIOPSCurrentCapacityKey] as? Double, (0...maxLevel).contains(current) {
                    p.level = min(1, max(0, current / maxLevel))
                }
                p.charging = values[kIOPSIsChargingKey] as? Bool == true
                p.plugged = values[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
                let time = values[p.charging ? kIOPSTimeToFullChargeKey : kIOPSTimeToEmptyKey] as? Int
                if let time, time > 0 { p.minutes = time }
                break
            }
        }
        if includeAdapter { p.adapterWatts = adapterCapacity() }
        let raw = registry("AppleSmartBattery", ["Amperage", "InstantAmperage", "Voltage",
                                                "Temperature", "CycleCount", "BatteryInstalled"]).first ?? [:]
        // IOPS can be temporarily empty on wake. Use the battery's own
        // presence flag if it is available before interpreting that absence.
        if let installed = raw["BatteryInstalled"] as? Bool { p.hasBattery = installed }
        p.applyBattery(raw, sensors: sensors) { registry("AppleSmartBatteryPack", ["BatteryData"]) }
        return p
    }

    static func adapterCapacity() -> Int? {
        guard let adapter = IOPSCopyExternalPowerAdapterDetails()?.takeRetainedValue() as? [String: Any],
              let watts = adapter[kIOPSPowerAdapterWattsKey] as? Int, watts > 0 else { return nil }
        return watts
    }

    struct Accessory: Hashable {
        let name: String
        let detail: String
        let icon: String
        var service: UInt64?
    }
    static func devices() -> [Accessory] { inputReadings() ?? [] }
    static func inputReadings() -> [Accessory]? {
        let keys = ["Product", "BatteryPercent", "Transport", "Built-In", "PrimaryUsagePage", "PrimaryUsage"]
        let sources = ["IOHIDDevice", "AppleDeviceManagementHIDEventService", "IOHIDEventService"]
        let results = sources.compactMap { readRegistry($0, keys, identity: true) }
        guard results.count == sources.count else { return nil }
        return accessories(results)
    }


    /// Distinct same-name devices must not inherit each other's battery.
    /// Use one source family per name and rebuild every row from this poll.
    static func accessories(_ sources: [[[String: Any]]]) -> [Accessory] {
        var selected = [String: [Accessory]]()
        for source in sources {
            var groups = [String: [Accessory]]()
            for row in source {
                guard let name = row["Product"] as? String, !name.isEmpty,
                      row["Built-In"] as? Bool != true else { continue }
                let link = row["Transport"] as? String ?? ""
                guard ["Bluetooth", "USB", "Bluetooth Low Energy"].contains(link) || row["BatteryPercent"] != nil else { continue }
                var detail = link.isEmpty ? "HID" : link
                if let level = row["BatteryPercent"] as? Int, (0...100).contains(level) { detail += " · %\(level)" }
                groups[name, default: []].append(.init(name: name, detail: detail, icon: glyph(name, row),
                                                         service: row["_service"] as? UInt64))
            }
            for (name, devices) in groups {
                let existing = selected[name] ?? []
                let values = devices.filter { $0.detail.contains("%") }.count
                let prior = existing.filter { $0.detail.contains("%") }.count
                if existing.isEmpty || values > prior { selected[name] = devices }
            }
        }
        return selected.values.flatMap { $0 }.sorted {
            $0.name == $1.name ? ($0.service ?? 0) < ($1.service ?? 0) : $0.name < $1.name
        }
    }
    /// The name first, then what the device says about itself. A name like MX Master
    /// or a game controller is no keyboard.
    static func glyph(_ name: String, _ row: [String: Any]) -> String {
        let lower = name.lowercased()
        if lower.contains("mouse") || lower.contains("fare") { return "computermouse" }
        if lower.contains("trackpad") { return "rectangle.roundedbottom" }
        if lower.contains("keyboard") || lower.contains("klavye") { return "keyboard" }
        guard row["PrimaryUsagePage"] as? Int == 1 else { return "keyboard" }
        switch row["PrimaryUsage"] as? Int {
        case 1, 2: return "computermouse"
        case 4, 5: return "gamecontroller"
        default: return "keyboard"
        }
    }
    static func usbDevice(_ row: [String: Any]) -> Accessory {
        // USBSpeed names the negotiated speed class, not throughput. It counts like
        // tIOUSBHostConnectionSpeed. The older "Device Speed" has another order.
        let hub = row["bDeviceClass"] as? Int == 9
        let label = hub ? "USB Hub" : "USB"
        let title = (row["USB Product Name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let product = title.flatMap { $0.isEmpty ? nil : $0 } ?? label
        var detail = label
        if let index = row["USBSpeed"] as? Int {
            let speeds = [1: "12 Mb/s", 2: "1.5 Mb/s", 3: "480 Mb/s", 4: "5 Gb/s", 5: "10 Gb/s", 6: "20 Gb/s"]
            if let speed = speeds[index] { detail += " · " + speed }
        }
        return .init(name: product, detail: detail, icon: hub ? "externaldrive.connected.to.line.below" : "cable.connector", service: row["_service"] as? UInt64)
    }

    static func ports(includeBuiltIn: Bool = false) -> [Accessory] {
        connectionReadings(includeBuiltIn: includeBuiltIn, includePower: true) ?? []
    }
    static func connectionReadings(includeBuiltIn: Bool = false, includePower: Bool = false) -> [Accessory]? {
        var rows: [Accessory] = []
        let source = includePower && includeBuiltIn ? power() : Power(adapterWatts: includePower ? adapterCapacity() : nil)
        if let watts = source.adapterWatts {
            rows.append(.init(name: "Adaptör", detail: "\(watts) W kapasite", icon: "powerplug"))
        } else if source.plugged {
            rows.append(.init(name: "Adaptör", detail: "Harici güç", icon: "powerplug"))
        } else if includeBuiltIn, let level = source.level {
            rows.append(.init(name: "Bu Mac", detail: "Pil · %\(Int((level * 100).rounded()))", icon: "battery"))
        }
        var ids = [CGDirectDisplayID](repeating: 0, count: 32)
        var count: UInt32 = 0
        var builtIn: Accessory?
        guard CGGetOnlineDisplayList(UInt32(ids.count), &ids, &count) == .success else { return nil }
        for display in ids.prefix(Int(count)) {
            let size = "\(CGDisplayPixelsWide(display)) × \(CGDisplayPixelsHigh(display))"
            if CGDisplayIsBuiltin(display) != 0 {
                builtIn = .init(name: "Dahili ekran", detail: size, icon: "display", service: UInt64(display))
            } else {
                rows.append(.init(name: "Harici ekran", detail: size, icon: "display", service: UInt64(display)))
            }
        }
        guard let devices = readRegistry("IOUSBHostDevice", ["USB Product Name", "bDeviceClass", "USBSpeed", "Built-In"], identity: true) else { return nil }
        for row in devices {
            guard includeBuiltIn || row["Built-In"] as? Bool != true else { continue }
            rows.append(usbDevice(row))
        }
        if includeBuiltIn, let builtIn { rows.append(builtIn) }
        return rows
    }

    // Executables and arguments are constants. No shell, file paths, credentials or user input.
    // Some tools end with a code of their own when they find nothing. With an empty output that is an answer.
    static func command(_ path: String, _ arguments: [String], deadline: TimeInterval = 8, emptyStatus: Int32? = nil) -> String? {
        let task = Process(), pipe = Pipe()
        task.executableURL = URL(fileURLWithPath: path)
        task.arguments = arguments
        task.environment = ["LC_ALL": "C", "PATH": "/usr/bin:/bin:/usr/sbin:/sbin"]
        task.standardInput = FileHandle.nullDevice
        task.standardOutput = pipe
        task.standardError = FileHandle.nullDevice
        do { try task.run() } catch { return nil }
        let timeout = DispatchWorkItem { if task.isRunning { task.terminate() } }
        DispatchQueue.global().asyncAfter(deadline: .now() + deadline, execute: timeout)
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        timeout.cancel()
        let empty = task.terminationReason == .exit && task.terminationStatus == emptyStatus && data.isEmpty
        guard task.terminationStatus == 0 || empty else { return nil }
        return String(decoding: data, as: UTF8.self)
    }

    struct Listener: Hashable {
        var pid: Int
        var program: String
        var port: Int
        var address: String
        var url: URL? {
            guard ["127.0.0.1", "[::1]", "*"].contains(address) else { return nil }
            let scheme = [443, 8443].contains(port) ? "https" : "http"
            return URL(string: "\(scheme)://\(address == "*" ? "127.0.0.1" : address):\(port)/")
        }
    }
    /// The programs of this account that wait for a connection. lsof ends with 1 when there are none.
    static func ownListeners() -> [Listener]? {
        command("/usr/sbin/lsof", ["-nP", "-a", "-u", String(getuid()), "-iTCP", "-sTCP:LISTEN", "-Fpcn"], emptyStatus: 1).map(listeners)
    }
    static func listeners(_ output: String) -> [Listener] {
        var pid: Int?, program = ""
        var rows = Set<Listener>()
        for line in output.split(separator: "\n") {
            switch line.first {
            case "p": pid = Int(line.dropFirst()); program = ""
            case "c": program = String(line.dropFirst())
            case "n":
                guard let pid, !program.isEmpty, let split = line.lastIndex(of: ":"),
                      let port = Int(line[line.index(after: split)...]), (1...65535).contains(port) else { continue }
                rows.insert(.init(pid: pid, program: program, port: port, address: String(line[..<split].dropFirst())))
            default: break
            }
        }
        return rows.sorted { ($0.port, $0.pid, $0.address) < ($1.port, $1.pid, $1.address) }
    }

    struct Backup {
        var running: Bool?
        var phase: String?
        var percent: Double?
        /// True when macOS says that no disk was ever chosen. Nil when it does not say.
        var unset: Bool?
        var last: Date?
    }
    static func backup() -> Backup {
        // Never pass -m (would cause a mount) or escalate on denied access.
        var result = backup(status: command("/usr/bin/tmutil", ["status"]),
                            timestamp: command("/usr/bin/tmutil", ["latestbackup", "-t"]))
        // Only a missing date needs a reason. This lists the chosen disks and does not look for them.
        if result.last == nil, result.running != true {
            result.unset = unset(command("/usr/bin/tmutil", ["destinationinfo", "-X"]))
        }
        return result
    }
    /// Without a chosen disk macOS 26 answers with an empty dictionary. Anything else it does not name counts as unknown.
    static func unset(_ output: String?) -> Bool? {
        guard let data = output?.data(using: .utf8),
              let dict = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else { return nil }
        if dict.isEmpty { return true }
        return (dict["Destinations"] as? [Any]).map(\.isEmpty)
    }
    static func backup(status: String?, timestamp: String?) -> Backup {
        var result = Backup()
        if let output = status,
           let start = output.firstIndex(of: "{"),
           let data = String(output[start...]).data(using: .utf8),
           let dict = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] {
            result.running = (dict["Running"] as? NSString)?.boolValue ?? dict["Running"] as? Bool
            // Current macOS releases nest the copied fraction under Progress.
            let progress = dict["Progress"] as? [String: Any]
            if result.running == true, let raw = progress?["Percent"] ?? dict["Percent"],
               let fraction = Double(String(describing: raw)), (0...1).contains(fraction) { result.percent = fraction }
        }
        if let date = timestamp {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "yyyy-MM-dd-HHmmss"
            result.last = formatter.date(from: date.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return result
    }

    struct Speed {
        let down, up: Double
        let latency: Double?
        static func parse(_ json: String) -> Self? {
            // JSON booleans also bridge to NSNumber. Neither a failure flag
            // nor a missing field is a completed measurement.
            func number(_ value: Any?) -> Double? {
                guard let raw = value as? NSNumber, CFGetTypeID(raw) != CFBooleanGetTypeID(),
                      raw.doubleValue.isFinite, raw.doubleValue >= 0 else { return nil }
                return raw.doubleValue
            }
            guard let dict = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any],
                  let down = number(dict["dl_throughput"]), let up = number(dict["ul_throughput"]) else { return nil }
            let latency = number(dict["base_rtt"])
            return Speed(down: down / 1e6, up: up / 1e6, latency: latency)
        }
    }
}
