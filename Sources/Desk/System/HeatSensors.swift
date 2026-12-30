import Foundation
import IOKit

enum HeatSource: String, CaseIterable, Sendable { case battery, cpu, gpu }

/// The working sensors of one component at one moment.
struct HeatGroup: Equatable, Sendable {
    let value: Double
    let warmest: Double
    let count: Int
    init?(_ values: [Double]) {
        guard let warmest = values.max() else { return nil }
        self.warmest = warmest
        value = values.reduce(0, +) / Double(values.count)
        count = values.count
    }
    init(value: Double, warmest: Double, count: Int) {
        self.value = value; self.warmest = warmest; self.count = count
    }
}

struct HeatFan: Equatable, Sendable {
    let rpm: Double
    let top: Double?
}

struct HeatReading: Equatable, Sendable {
    var cpu: HeatGroup?
    var gpu: HeatGroup?
    var battery: [Double] = []
    var fans: [HeatFan] = []
    /// Components that gave a real measurement since Orbit started. A graphics
    /// unit that powers down keeps its place instead of vanishing.
    var known: Set<HeatSource> = []

    static func key(_ source: HeatSource) -> String { "heat." + source.rawValue }
}

/// The System Management Controller answers fixed 80-byte messages. Orbit only
/// sends the three commands that read. It never writes a key, so it can not
/// change a fan or a limit, and no administrator rights are involved.
enum HeatMessage {
    static let length = 80
    enum Command: UInt8 { case read = 5, name = 8, describe = 9 }

    static func code(_ name: String) -> UInt32 { name.utf8.reduce(0) { $0 << 8 | UInt32($1) } }
    static func name(_ code: UInt32) -> String {
        String(decoding: [24, 16, 8, 0].map { UInt8(truncatingIfNeeded: code >> $0) }, as: UTF8.self)
    }
    static func request(_ command: Command, key: UInt32 = 0, index: UInt32 = 0, size: UInt32 = 0, type: UInt32 = 0) -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: length)
        put(key, at: 0, in: &bytes)
        put(size, at: 28, in: &bytes)
        put(type, at: 32, in: &bytes)
        bytes[42] = command.rawValue
        put(index, at: 44, in: &bytes)
        return bytes
    }
    static func put(_ value: UInt32, at offset: Int, in bytes: inout [UInt8]) {
        for i in 0..<4 { bytes[offset + i] = UInt8(truncatingIfNeeded: value >> (8 * i)) }
    }
    static func word(_ bytes: [UInt8], at offset: Int) -> UInt32 {
        (0..<4).reduce(0) { $0 | UInt32(bytes[offset + $1]) << (8 * $1) }
    }
    /// A reply is usable if it is complete and the controller found the key.
    static func valid(_ reply: [UInt8]) -> Bool { reply.count == length && reply[40] == 0 }

    static func number(_ type: String, _ bytes: [UInt8]) -> Double? {
        func big(_ count: Int) -> UInt32? {
            bytes.count == count ? bytes.reduce(0) { $0 << 8 | UInt32($1) } : nil
        }
        switch type {
        case "flt ":
            guard bytes.count == 4 else { return nil }
            let value = Double(Float(bitPattern: word(bytes, at: 0)))
            return value.isFinite ? value : nil
        case "sp78": return big(2).map { Double(Int16(truncatingIfNeeded: $0)) / 256 }
        case "fpe2": return big(2).map { Double($0) / 4 }
        case "ui8 ": return big(1).map(Double.init)
        case "ui16": return big(2).map(Double.init)
        case "ui32": return big(4).map(Double.init)
        default: return nil
        }
    }
}

/// Returns nil if the controller can not be reached at all.
protocol HeatPort: AnyObject { func send(_ request: [UInt8]) -> [UInt8]? }

final class HeatController: HeatPort {
    private var connection: io_connect_t = 0

    init?() {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("AppleSMC"), &iterator) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(iterator) }
        // Apple silicon lists several services. Sensor keys belong to one.
        var chosen: io_service_t = 0
        while case let service = IOIteratorNext(iterator), service != 0 {
            var name = [CChar](repeating: 0, count: 128)
            IORegistryEntryGetName(service, &name)
            if chosen == 0 || String(cString: name) == "AppleSMCKeysEndpoint" {
                if chosen != 0 { IOObjectRelease(chosen) }
                chosen = service
            } else { IOObjectRelease(service) }
        }
        guard chosen != 0 else { return nil }
        defer { IOObjectRelease(chosen) }
        guard IOServiceOpen(chosen, mach_task_self_, 0, &connection) == KERN_SUCCESS, connection != 0 else { return nil }
    }
    deinit { if connection != 0 { IOServiceClose(connection) } }

    func send(_ request: [UInt8]) -> [UInt8]? {
        var reply = [UInt8](repeating: 0, count: HeatMessage.length)
        var size = reply.count
        let status = IOConnectCallStructMethod(connection, 2, request, request.count, &reply, &size)
        return status == KERN_SUCCESS && size == HeatMessage.length ? reply : nil
    }
}

final class HeatSensors: @unchecked Sendable {
    static let shared = HeatSensors()

    struct Key: Equatable {
        let name: String
        let type: String
        let size: Int
    }
    private struct Layout {
        var keys: [HeatSource: [Key]] = [:]
        var fans: [(speed: Key, top: Key?)] = []
    }
    private let lock = NSLock()
    private let connect: () -> HeatPort?
    private let clock: () -> TimeInterval
    private let apple: Bool
    private var port: HeatPort?
    private var layout: Layout?
    private var known: Set<HeatSource> = []
    private var retry: TimeInterval = 0

    init(apple: Bool = HeatSensors.appleSilicon, clock: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
         connect: @escaping () -> HeatPort? = { HeatController() }) {
        self.apple = apple
        self.clock = clock
        self.connect = connect
    }

    static var appleSilicon: Bool {
        var value: Int32 = 0
        var size = MemoryLayout<Int32>.size
        return sysctlbyname("hw.optional.arm64", &value, &size, nil, 0) == 0 && value == 1
    }

    /// Runs on the sampling queue. The key list is read once per connection.
    func read() -> HeatReading? {
        lock.lock()
        defer { lock.unlock() }
        if port == nil {
            guard clock() >= retry else { return nil }
            // A virtual Mac has no controller. Ask again now and then in case
            // the service was only late after a wake.
            retry = clock() + 60
            port = connect()
            layout = nil
        }
        guard let port else { return nil }
        if layout == nil { layout = discover(port) }
        guard let layout, let reading = sample(layout, port) else {
            self.port = nil
            self.layout = nil
            return nil
        }
        return reading
    }

    private func sample(_ layout: Layout, _ port: HeatPort) -> HeatReading? {
        var result = HeatReading()
        var values: [HeatSource: [Double]] = [:]
        for (source, keys) in layout.keys {
            for key in keys {
                guard let reply = value(key, port) else { return nil }
                if let number = reply, Self.plausible(number, source, key.type, apple: apple) {
                    values[source, default: []].append(number)
                }
            }
        }
        for fan in layout.fans {
            guard let answer = value(fan.speed, port) else { return nil }
            guard let speed = answer, (0...20_000).contains(speed) else { continue }
            var top: Double?
            if let key = fan.top {
                guard let limit = value(key, port) else { return nil }
                top = limit.flatMap { (1...20_000).contains($0) ? $0 : nil }
            }
            result.fans.append(.init(rpm: speed, top: top))
        }
        result.cpu = HeatGroup(values[.cpu] ?? [])
        result.gpu = HeatGroup(values[.gpu] ?? [])
        result.battery = values[.battery] ?? []
        known.formUnion(values.keys)
        result.known = known
        return result
    }

    /// The outer optional is the connection, the inner one is the key.
    private func value(_ key: Key, _ port: HeatPort) -> Double?? {
        guard let reply = port.send(HeatMessage.request(.read, key: HeatMessage.code(key.name), size: UInt32(key.size),
                                                        type: HeatMessage.code(key.type))) else { return nil }
        guard HeatMessage.valid(reply) else { return .some(nil) }
        return .some(HeatMessage.number(key.type, Array(reply[48..<(48 + key.size)])))
    }

    private func describe(_ name: String, _ port: HeatPort) -> Key? {
        guard let reply = port.send(HeatMessage.request(.describe, key: HeatMessage.code(name))), HeatMessage.valid(reply) else { return nil }
        let size = Int(HeatMessage.word(reply, at: 28))
        return (1...32).contains(size) ? Key(name: name, type: HeatMessage.name(HeatMessage.word(reply, at: 32)), size: size) : nil
    }

    private func discover(_ port: HeatPort) -> Layout? {
        guard let counter = describe("#KEY", port), case let total?? = value(counter, port), (1...20_000).contains(total) else { return nil }
        var names: [String] = []
        for index in 0..<UInt32(total) {
            guard let reply = port.send(HeatMessage.request(.name, index: index)) else { return nil }
            guard HeatMessage.valid(reply) else { continue }
            let name = HeatMessage.name(HeatMessage.word(reply, at: 0))
            if name.hasPrefix("T") || name.hasPrefix("F") { names.append(name) }
        }
        var layout = Layout()
        for source in HeatSource.allCases {
            var groups: [Int: [Key]] = [:]
            for name in names {
                guard let rank = Self.rank(name, source, apple: apple), let key = describe(name, port) else { continue }
                groups[rank, default: []].append(key)
            }
            // Mixing a core with a sensor beside the processor would give a
            // number that means neither. Use the closest group that works.
            let ordered = groups.sorted { $0.key < $1.key }.map(\.value)
            layout.keys[source] = ordered.first { keys in
                keys.contains { key in
                    guard let reply = value(key, port), let number = reply else { return false }
                    return Self.plausible(number, source, key.type, apple: apple)
                }
            } ?? ordered.first
        }
        for index in 0..<10 where names.contains("F\(index)Ac") {
            if let speed = describe("F\(index)Ac", port) { layout.fans.append((speed, describe("F\(index)Mx", port))) }
        }
        return layout
    }

    /// Lower ranks sit closer to the chip. The same letters mean different
    /// parts on Intel, where Tp is the power supply.
    static func rank(_ name: String, _ source: HeatSource, apple: Bool) -> Int? {
        let c = Array(name)
        guard c.count == 4, c[0] == "T" else { return nil }
        let digit = c[2].isASCII && c[2].isHexDigit
        switch source {
        case .battery: return c[1] == "B" && c[2].isASCII && c[2].isNumber && c[3] == "T" ? 0 : nil
        case .cpu:
            if apple { return c[1] == "p" || c[1] == "e" ? 0 : nil }
            guard c[1] == "C" else { return nil }
            if digit, c[3] == "c" || c[3] == "C" { return name == "TCGC" ? nil : 0 }
            if name == "TCAD" || digit && ["D", "E", "F"].contains(c[3]) { return 1 }
            return digit && c[3] == "P" ? 2 : nil
        case .gpu:
            if apple { return c[1] == "g" ? 0 : nil }
            if name == "TGDD" || c[1] == "G" && digit && c[3] == "D" { return 0 }
            if name == "TCGC" { return 1 }
            return c[1] == "G" && digit && c[3] == "P" ? 2 : nil
        }
    }

    /// Unused slots answer with small fixed numbers. Apple silicon also pins
    /// sleeping cores to exactly 40. Neither is a measurement.
    static func plausible(_ value: Double, _ source: HeatSource, _ type: String, apple: Bool) -> Bool {
        if source == .battery { return value != 0 && (-30...95).contains(value) }
        if apple, type == "flt ", value == 40 { return false }
        return value > 15 && value <= 130
    }
}
