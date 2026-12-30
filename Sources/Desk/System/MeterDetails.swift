import SwiftUI

/// Explicit fictional measurements. This code never starts a worker or
/// accesses the current user's devices, file system, foreground app or IP.
enum SystemPreview {
    static var sample: MeterReadings {
        var value = MeterReadings()
        value.cpu = 0.76
        value.cores = [0.68,0.80,0.56,0.88,0.76,0.64,0.80,0.86,0.91,0.73,0.72,0.77]
        value.memoryUsed = 10_522_669_875
        value.memoryTotal = 17_179_869_184
        value.system = [
            .init(name: "CPU", number: 0.76, detail: ""),
            .init(name: "GPU", number: 0.41, detail: ""),
            .init(name: "RAM", number: 0.6125, detail: ""),
            .init(name: "Disk", number: 0.691, detail: "")
        ]
        let series = [0.27,0.32,0.25,0.37,0.44,0.48,0.42,0.62,0.75,0.65,0.55,0.42,0.45,0.38,
                      0.46,0.56,0.54,0.63,0.69,0.74,0.70,0.66,0.54,0.36,0.42,0.63,0.78,0.71,0.63,0.68,0.76]
        for (i, load) in series.enumerated() {
            value.observations.append(["CPU": load, "temperature": 24.8 + 10 * load,
                                       HeatReading.key(.cpu): 41 + 24 * load, HeatReading.key(.gpu): 37 + 14 * load,
                                       "watts": 100 * load - 54.5, "GPU": 0.41, "RAM": 0.6125, "Disk": 0.691],
                                      at: Double(i * 2))
        }
        value.top = [.init(name: "Draft", load: 82, bytes: 850_000_000),
                     .init(name: "Sketch", load: 48, bytes: 1_500_000_000),
                     .init(name: "Read", load: 19, bytes: 410_000_000)]
        value.topMemory = value.top.sorted { $0.bytes > $1.bytes }
        value.powerSource = .init(level: 0.87, charging: true, plugged: true, minutes: 18, adapterWatts: 65,
                                  netWatts: 21.5, celsius: 32.4, cycles: 89, thermal: .nominal)
        value.internalBattery = value.powerSource
        value.heat = .init(cpu: .init(value: 59.2, warmest: 66.8, count: 12), gpu: .init(value: 47.6, warmest: 49.1, count: 8),
                           battery: [32.4], fans: [.init(rpm: 1840, top: 5780)], known: [.battery, .cpu, .gpu])
        value.power = [.init(name: "This Mac", level: 0.87, symbol: "laptopcomputer", charging: true),
                       .init(name: orbitText("Kulaklık", "Headphones"), level: 0.72, symbol: "headphones"),
                       .init(name: orbitText("Fare", "Mouse"), level: 0.58, symbol: "computermouse")]
        value.peripherals = [.init(name: orbitText("Klavye", "Keyboard"), detail: "%82", icon: "keyboard"),
                             .init(name: orbitText("Fare", "Mouse"), detail: "%58", icon: "computermouse")]
        value.connections = [.init(name: orbitText("Harici SSD", "External SSD"), details: "USB · 10 Gb/s", icon: .disk),
                             .init(name: orbitText("Ekran", "Display"), details: "2560 × 1440", icon: .display),
                             .init(name: orbitText("USB çoğaltıcı", "USB Hub"), details: "USB Hub · 5 Gb/s", icon: .hub)]
        value.devices = value.connections +
            [.init(name: orbitText("Klavye", "Keyboard"), details: "USB", icon: .usb),
             .init(name: orbitText("Fare", "Mouse"), details: "USB", icon: .usb)]
        value.connections[0] = .init(name: "Adaptör", details: "65 W kapasite", icon: .plug)
        value.disks = [.init(name: orbitText("Yerel disk", "Local drive"), available: "", used: 0.691,
                             volumeID: "first", free: 309_000_000_000, total: 1_000_000_000_000),
                       .init(name: orbitText("Arşiv", "Archive"), available: "", used: 0.665,
                             volumeID: "second", free: 1_340_000_000_000, total: 4_000_000_000_000)]
        value.traffic = .example
        value.localAddress = "192.0.2.18"
        value.privacy = .init(camera: .init(active: false), microphone: .init(active: true, seconds: 134))
        let date = Calendar(identifier: .gregorian).date(from: .init(year: 2026, month: 12, day: 29, hour: 14, minute: 32))
        value.measuredAt = date
        value.backup = .init(running: true, percent: 0.63, last: date)
        return value
    }
}

struct SensorPanel: View {
    let id: PanelID
    let data: MeterReadings
    var refresh: (() -> Void)?
    var body: some View {
        switch id {
        case .system: SensorSystem(data: data, compact: true)
        case .activity: SensorActivity(data: data, compact: true)
        case .batteries: SensorBatteries(data: data)
        case .storage: SensorStorage(data: data, compact: true)
        case .cpu: SensorCPU(data: data, ink: false)
        case .devices: SensorDevices(data: data, compact: true, refresh: refresh)
        default: EmptyView()
        }
    }
}

struct SensorTool: View {
    let kind: Kind
    let data: MeterReadings
    var heat: Binding<String> = .constant("")
    var refresh: (() -> Void)?
    var body: some View {
        Group {
            switch kind {
            case .network:
                VStack(spacing: 4) {
                    Label(data.localAddress ?? orbitText("Ağ etkinliği", "Network Activity"), systemImage: "network")
                        .font(.system(size: 13, weight: .medium)).lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    NetworkTrafficFace(frame: data.traffic ?? .warming, style: .tool, interactive: refresh != nil)
                }
            case .system: SensorSystem(data: data, compact: false)
            case .activity: SensorActivity(data: data, compact: false)
            case .battery: SensorBattery(source: data.powerSource ?? .init(), ink: false)
            case .devices: SensorInputs(data: data)
            case .energy: SensorEnergy(source: data.powerSource ?? .init(), timeline: data.observations)
            case .temperature: SensorTemperature(data: data, choice: heat, refresh: refresh)
            case .cameraMic: SensorPrivacyFace(privacy: data.privacy ?? .init())
            case .disks: SensorStorage(data: data, compact: false)
            case .ports: SensorDevices(data: data, compact: false, refresh: refresh)
            case .timeMachine: SensorBackup(backup: data.backup ?? .init())
            case .appTime: SensorUsageFace(day: CardSamples.usage, tracking: true)
            case .speedTest: SensorSpeedFace(state: .complete(CardSamples.speed, .now))
            case .audio: SensorAudioPreview()
            default: EmptyView()
            }
        }
        .frame(width: WidgetSize.wide.content.width, height: WidgetSize.wide.content.height)
    }
}

struct SensorInk: View {
    let battery: Bool
    let data: MeterReadings
    var live = false
    var body: some View {
        Group {
            if battery { SensorBattery(source: data.powerSource ?? .init(), ink: true, live: live) }
            else { SensorCPU(data: data, ink: true) }
        }
        .environment(\.colorScheme, .dark)
        .frame(width: WidgetSize.width, height: WidgetSize.wide.height)
    }
}
