import AudioToolbox
import CoreMediaIO
import SwiftUI

private enum DeskAudio {
    static let system = AudioObjectID(kAudioObjectSystemObject)
    static let global = kAudioObjectPropertyScopeGlobal

    static func address(_ key: UInt32, _ scope: UInt32 = global) -> AudioObjectPropertyAddress {
        .init(mSelector: key, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }
    static func ids(_ id: UInt32, _ key: UInt32, _ scope: UInt32 = global) -> [UInt32]? {
        var prop = address(key, scope), bytes: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(id, &prop, 0, nil, &bytes) == noErr,
              bytes % 4 == 0 else { return nil }
        if bytes == 0 { return [] }
        var ids = [UInt32](repeating: 0, count: Int(bytes) / 4)
        guard AudioObjectGetPropertyData(id, &prop, 0, nil, &bytes, &ids) == noErr else { return nil }
        return Array(ids.prefix(Int(bytes) / 4))
    }
    static func string(_ id: UInt32, _ key: UInt32) -> String? {
        var prop = address(key)
        var result: Unmanaged<CFString>?
        var bytes = UInt32(MemoryLayout.size(ofValue: result))
        guard AudioObjectGetPropertyData(id, &prop, 0, nil, &bytes, &result) == noErr else { return nil }
        return result?.takeRetainedValue() as String?
    }

    struct Endpoint: Identifiable {
        var id: UInt32
        var name: String
    }
    struct Channel {
        var input: Bool
        var devices: [Endpoint] = []
        var id: UInt32 = 0
        var volume: Float?
        var volumeKey: UInt32 = 0
        var scope: UInt32 { input ? kAudioObjectPropertyScopeInput : kAudioObjectPropertyScopeOutput }
        var selectionKey: UInt32 {
            input ? kAudioHardwarePropertyDefaultInputDevice : kAudioHardwarePropertyDefaultOutputDevice
        }
        static func read(input: Bool) -> Channel {
            var c = Channel(input: input)
            let all = DeskAudio.ids(system, kAudioHardwarePropertyDevices) ?? []
            for id in all where DeskAudio.ids(id, kAudioDevicePropertyStreams, c.scope)?.isEmpty == false {
                c.devices.append(Endpoint(id: id, name: string(id, kAudioObjectPropertyName) ?? "#\(id)"))
            }
            guard let selected = DeskAudio.ids(system, c.selectionKey)?.first, selected != 0 else { return c }
            c.id = selected
            for key in [kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyVolumeScalar] {
                var prop = address(key, c.scope)
                var settable = DarwinBoolean(false)
                var level: Float = 0, bytes: UInt32 = 4
                if AudioObjectIsPropertySettable(selected, &prop, &settable) == noErr && settable.boolValue
                    && AudioObjectGetPropertyData(selected, &prop, 0, nil, &bytes, &level) == noErr && level.isFinite {
                    c.volumeKey = key
                    c.volume = min(max(0, level), 1)
                    break
                }
            }
            return c
        }
        func select(_ device: UInt32) -> Bool {
            guard devices.contains(where: { $0.id == device }) else { return false }
            var prop = address(selectionKey), value = device
            return AudioObjectSetPropertyData(system, &prop, 0, nil, 4, &value) == noErr
        }
        func changeVolume(_ newVolume: Float) -> Bool {
            guard volume != nil, id != 0, volumeKey != 0, (0...1).contains(newVolume),
                  DeskAudio.ids(system, selectionKey)?.first == id else { return false }
            var prop = address(volumeKey, scope), value = newVolume
            return AudioObjectSetPropertyData(id, &prop, 0, nil, 4, &value) == noErr
        }
    }

    // Query running flags only. No AV capture session, device opening, or audio tap.
    static func inputs() -> [String]? {
        guard let all = ids(system, kAudioHardwarePropertyProcessObjectList) else { return nil }
        return all.compactMap { pid -> String? in
            guard ids(pid, kAudioProcessPropertyIsRunningInput)?.first == 1 else { return nil }
            let name = string(pid, kAudioProcessPropertyBundleID)?.split(separator: ".").last.map(String.init)
            return name ?? "Ses girişi etkin"
        }
    }
    static func cameraRunning() -> Bool? {
        let id = CMIOObjectID(kCMIOObjectSystemObject)
        var prop = CMIOObjectPropertyAddress(mSelector: UInt32(kCMIOHardwarePropertyDevices),
            mScope: UInt32(kCMIOObjectPropertyScopeGlobal), mElement: UInt32(kCMIOObjectPropertyElementMain))
        var bytes: UInt32 = 0, actual: UInt32 = 0
        guard CMIOObjectGetPropertyDataSize(id, &prop, 0, nil, &bytes) == noErr,
              bytes > 0, bytes % 4 == 0 else { return nil }
        var cameras = [UInt32](repeating: 0, count: Int(bytes) / 4)
        guard CMIOObjectGetPropertyData(id, &prop, 0, nil, bytes, &actual, &cameras) == noErr else { return nil }
        prop.mSelector = UInt32(kCMIODevicePropertyDeviceIsRunningSomewhere)
        var known = false
        for camera in cameras.prefix(Int(actual) / 4) {
            var running: UInt32 = 0
            if CMIOObjectGetPropertyData(camera, &prop, 0, nil, 4, &actual, &running) == noErr {
                known = true
                if running == 1 { return true }
            }
        }
        return known ? false : nil
    }
}

struct SystemAudio: View {
    @State private var output = DeskAudio.Channel(input: false)
    @State private var input = DeskAudio.Channel(input: true)
    @State private var dragging = false
    @State private var error = false
    var body: some View {
        VStack(spacing: 8) {
            channel($output)
            Divider()
            channel($input)
            if error { Text("Aygıt değişikliği kabul etmedi.").font(.caption).foregroundStyle(.orange) }
        }
        .task {
            while !Task.isCancelled {
                let values = await Task.detached {
                    (DeskAudio.Channel.read(input: false), DeskAudio.Channel.read(input: true))
                }.value
                if !dragging { output = values.0; input = values.1 }
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    private func channel(_ channel: Binding<DeskAudio.Channel>) -> some View {
        let c = channel.wrappedValue
        return HStack(spacing: 12) {
            Image(systemName: c.input ? "mic.fill" : "speaker.wave.2.fill")
                .font(.title2).foregroundStyle(.tint).frame(width: 26)
            VStack(alignment: .leading, spacing: 3) {
                Picker(c.input ? "Giriş" : "Çıkış", selection: Binding(get: { c.id }, set: { id in
                    error = !c.select(id)
                    if !error { channel.wrappedValue = DeskAudio.Channel.read(input: c.input) }
                })) {
                    if !c.devices.contains(where: { $0.id == c.id }) { Text("Seçili aygıt yok").tag(c.id) }
                    ForEach(c.devices) { device in Text(device.name).tag(device.id) }
                }.controlSize(.small)
                if let v = c.volume {
                    HStack {
                        WidgetSlider(value: Binding(get: { Double(channel.wrappedValue.volume ?? 0) }, set: { value in
                            error = !c.changeVolume(Float(value))
                            if !error { channel.wrappedValue.volume = Float(value) }
                        }), in: 0...1, onEditingChanged: { dragging = $0 })
                        .accessibilityLabel(c.input ? "Giriş düzeyi" : "Çıkış düzeyi")
                        Text(v.formatted(.percent.precision(.fractionLength(0)))).monospacedDigit()
                            .font(.caption).frame(width: 38, alignment: .trailing)
                    }
                } else { Text("Düzey denetimi yok").font(.caption).foregroundStyle(.secondary) }
            }
        }
    }
}

struct SystemPrivacy: View {
    @State private var camera: Bool?
    @State private var microphones: [String]?
    @State private var cameraStart: Date?
    @State private var micStart: Date?
    @State private var now = Date()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            sensor("video.fill", "Kamera", .green, camera, cameraStart, nil)
            sensor("mic.fill", "Ses girişi", .orange, microphones.map { !$0.isEmpty }, micStart,
                   microphones?.joined(separator: ", "))
            Text("Yalnızca macOS kullanım sinyalleri").font(.caption2).foregroundStyle(.secondary)
        }
        .task {
            while !Task.isCancelled {
                let current = await Task.detached { (DeskAudio.cameraRunning(), DeskAudio.inputs()) }.value
                now = Date()
                camera = current.0
                microphones = current.1
                cameraStart = camera == true ? cameraStart ?? now : nil
                micStart = microphones?.isEmpty == false ? micStart ?? now : nil
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }
    private func sensor(_ icon: String, _ title: String, _ color: Color, _ active: Bool?,
                        _ start: Date?, _ detail: String?) -> some View {
        HStack {
            Image(systemName: icon).font(.title3).frame(width: 40, height: 40)
                .background((active == true ? color : .secondary).opacity(0.2), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                if let detail, !detail.isEmpty {
                    Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer()
            if let start {
                let seconds = max(0, Int(now.timeIntervalSince(start)))
                Text(String(format: "%d:%02d", seconds / 60, seconds % 60)).monospacedDigit()
            } else {
                Text(active == nil ? "Bilinmiyor" : "Boşta").foregroundStyle(.secondary)
            }
            Circle().fill(active == true ? color : Color.secondary.opacity(0.4)).frame(width: 9)
        }
    }
}
