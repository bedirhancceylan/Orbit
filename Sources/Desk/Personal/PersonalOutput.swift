import AudioToolbox
import SwiftUI

/// Reads only the default output. It never opens a stream, addresses an input,
/// selects an endpoint, mutes or changes the system's sample rate.
struct PersonalOutput:Equatable {
    var id:AudioObjectID
    var title:String
    var transport:String
    var level:Double?
    var writable:AudioObjectPropertySelector?
    /// The mute key leaves the level as it is, so both are read.
    var muted = false
    var canUnmute = false
    /// Bluetooth · Muted
    var way:String { muted ? transport + " · " + orbitText("Sessiz","Muted") : transport }
    private static func property(_ key:UInt32,output:Bool = false) -> AudioObjectPropertyAddress {
        .init(mSelector:key,mScope:output ? kAudioObjectPropertyScopeOutput : kAudioObjectPropertyScopeGlobal,
              mElement:kAudioObjectPropertyElementMain)
    }
    private static func number(_ device:AudioObjectID,_ key:UInt32) -> UInt32? {
        var address = property(key), value:UInt32 = 0, size:UInt32 = 4
        guard AudioObjectGetPropertyData(device,&address,0,nil,&size,&value) == noErr,size == 4 else { return nil }
        return value
    }
    private static var selected:AudioObjectID? {
        number(AudioObjectID(kAudioObjectSystemObject),kAudioHardwarePropertyDefaultOutputDevice)
    }
    private static func connection(_ id:AudioObjectID) -> String {
        switch number(id,kAudioDevicePropertyTransportType) ?? 0 {
        case kAudioDeviceTransportTypeBluetooth,kAudioDeviceTransportTypeBluetoothLE: return "Bluetooth"
        case kAudioDeviceTransportTypeBuiltIn: return orbitText("Dahili","Built-in")
        case kAudioDeviceTransportTypeUSB: return "USB"
        case kAudioDeviceTransportTypeHDMI: return "HDMI"
        case kAudioDeviceTransportTypeAirPlay: return "AirPlay"
        default:return "Core Audio"
        }
    }
    static func current() -> PersonalOutput? {
        guard let id = selected,id != kAudioObjectUnknown else { return nil }
        var address = property(kAudioObjectPropertyName), name:Unmanaged<CFString>?
        var bytes = UInt32(MemoryLayout.size(ofValue:name))
        guard AudioObjectGetPropertyData(id,&address,0,nil,&bytes,&name) == noErr,
              let title = name?.takeRetainedValue() as String? else { return nil }
        var output = PersonalOutput(id:id,title:title,transport:connection(id))
        for key in [kAudioHardwareServiceDeviceProperty_VirtualMainVolume,kAudioDevicePropertyVolumeScalar] {
            var prop = property(key,output:true), changeable = DarwinBoolean(false)
            var value:Float = 0, count:UInt32 = 4
            guard AudioObjectHasProperty(id,&prop),
                  AudioObjectGetPropertyData(id,&prop,0,nil,&count,&value) == noErr,
                  count == 4,(0...1).contains(value) else { continue }
            output.level = (Double(value)*100).rounded()
            if AudioObjectIsPropertySettable(id,&prop,&changeable) == noErr && changeable.boolValue {
                output.writable = key
                break
            }
        }
        var prop = property(kAudioDevicePropertyMute,output:true), changeable = DarwinBoolean(false)
        var on:UInt32 = 0, count:UInt32 = 4
        if AudioObjectHasProperty(id,&prop),AudioObjectGetPropertyData(id,&prop,0,nil,&count,&on) == noErr,count == 4,on == 1 {
            output.muted = true
            output.canUnmute = AudioObjectIsPropertySettable(id,&prop,&changeable) == noErr && changeable.boolValue
        }
        return selected == id ? output : nil
    }
    fileprivate func setPercent(_ percent:Double,unmute:Bool) -> Bool {
        guard (0...100).contains(percent),let key = writable,Self.selected == id else { return false }
        var prop = Self.property(key,output:true), changeable = DarwinBoolean(false)
        guard AudioObjectIsPropertySettable(id,&prop,&changeable) == noErr,changeable.boolValue else { return false }
        var value = Float(percent / 100)
        guard AudioObjectSetPropertyData(id,&prop,0,nil,4,&value) == noErr else { return false }
        // The sound comes back at the new level, not at the old one. If that fails, the next reading says so.
        if unmute {
            var mute = Self.property(kAudioDevicePropertyMute,output:true), off:UInt32 = 0
            _ = AudioObjectSetPropertyData(id,&mute,0,nil,4,&off)
        }
        return true
    }
    func sameDevice(_ item:PersonalOutput?) -> Bool {
        id == item?.id && title == item?.title && transport == item?.transport && writable == item?.writable
    }
}

/// The reader runs at most once per tile. Write consent is intentionally
/// transient, bound to the displayed device and revoked on disconnection and
/// with the last view. A covered view only lets the reader rest.
@MainActor final class PersonalOutputSession:ObservableObject {
    @Published private(set) var output:PersonalOutput?
    @Published private(set) var authorized = false
    @Published private(set) var failed = false
    @Published private(set) var sampled = false
    /// The views that can be seen, and all that are open.
    private var clients = Set<UUID>(), views = Set<UUID>()
    private var reader:Task<Void,Never>?
    private var revision = 0
    private let read:@Sendable () -> PersonalOutput?
    private let write:(PersonalOutput,Double,Bool) -> Bool

    init(read:@escaping @Sendable () -> PersonalOutput? = { PersonalOutput.current() },
         write:@escaping (PersonalOutput,Double,Bool) -> Bool = { $0.setPercent($1,unmute:$2) }) {
        self.read = read
        self.write = write
    }
    func display(_ client:UUID,live:Bool) {
        views.insert(client)
        if live { clients.insert(client) } else { clients.remove(client) }
        guard !clients.isEmpty else {
            reader?.cancel()
            reader = nil
            return
        }
        guard reader == nil else { return }
        let read = read
        reader = Task { [weak self] in
            while !Task.isCancelled {
                let token = self?.revision
                let next = await Task.detached(priority:.utility) { read() }.value
                guard !Task.isCancelled else { return }
                if self?.revision == token { self?.accept(next) }
                do { try await Task.sleep(for:.seconds(2)) } catch { return }
            }
        }
    }
    func close(_ client:UUID) {
        display(client,live:false)
        views.remove(client)
        guard views.isEmpty else { return }
        if authorized { authorized = false }
        if failed { failed = false }
        if output != nil { output = nil }
        if sampled { sampled = false }
    }
    private func accept(_ next:PersonalOutput?) {
        if output?.sameDevice(next) != true, authorized { authorized = false }
        if output != next { output = next }
        if !sampled { sampled = true }
    }
    func consent(_ device:PersonalOutput?) {
        authorized = !clients.isEmpty && device?.writable != nil && device?.sameDevice(output) == true
        failed = false
    }
    func move(_ value:Double, from device:PersonalOutput) {
        guard authorized,!clients.isEmpty,device.sameDevice(output),(0...100).contains(value) else { return }
        revision &+= 1
        let unmute = value > 0 && output?.muted == true && output?.canUnmute == true
        guard write(device,value,unmute) else {
            authorized = false
            failed = true
            return
        }
        output?.level = value.rounded()
        if unmute { output?.muted = false }
    }
    deinit { reader?.cancel() }
}

extension Tile {
    // Respect an explicit opt-out from earlier builds. Reading the current
    // output does not give the slider permission to change system volume.
    var outputLive:Bool { !isPreview && options["pOutputLive"] != "0" }
    @MainActor func setOutputLive(_ value:Bool) {
        guard !isPreview else {return}
        outputSession.consent(nil)
        options["pOutputLive"] = value ? "1" : "0"
    }
}

struct PersonalOutputSettings:View {
    @ObservedObject var tile:Tile
    @ObservedObject private var session:PersonalOutputSession
    @State private var client = UUID()
    @State private var visible = false
    @State private var pending:PersonalOutput?
    @State private var confirm = false
    init(tile:Tile) { self.tile = tile; session = tile.outputSession }
    var body:some View {
        Toggle(orbitText("Mac’in ses çıkışını göster","Show Mac audio output"),isOn:Binding(
            get:{ tile.outputLive },
            set:{ tile.setOutputLive($0) }))
            .disabled(tile.isPreview)
            .background { if !tile.isPreview { MeterVisibility(visible:$visible) } }
            .onChange(of:visible && tile.outputLive,initial:true) { _,active in session.display(client,live:active) }
            .onDisappear { session.close(client) }
        if !tile.outputLive {
            Text(orbitText("Masaüstündeki kart varsayılan çıkışı okur. Ses düzeyini değiştirmek için ayrıca izin vermen gerekir.",
                           "The desktop card reads the default output. Changing volume requires separate approval."))
                .font(.callout).fixedSize(horizontal:false,vertical:true)
        } else if let output = session.output {
            Text(output.title).font(.headline).lineLimit(2)
            if output.writable == nil {
                Text(orbitText("Bu aygıt ses ayarını desteklemiyor.","Volume control unavailable for this output."))
            } else {
                Button(session.authorized ? orbitText("Ses denetimini kapat","Disable volume control") :
                    orbitText("Ses denetimine izin ver…","Allow volume control…")) {
                    if session.authorized { session.consent(nil) }
                    else { pending = output; confirm = true }
                }
                .alert(orbitText("Mac’in sesi değiştirilebilsin mi?","Allow changes to Mac volume?"),isPresented:$confirm) {
                    Button(orbitText("İzin ver","Allow")) { if tile.outputLive { session.consent(pending) } }
                    Button(orbitText("Vazgeç","Cancel"),role:.cancel) {}
                } message: {
                    Text((pending?.title ?? "") + " · " + orbitText("Yalnızca bu oturumda kartın sürgüsünü kullandığında ses değişir.","Volume changes only when you use the card slider during this session."))
                }
                Text(orbitText("Aygıt değiştiğinde denetim kapanır.","Control locks when the output changes.")).font(.caption)
                if session.failed { Text(orbitText("Aygıt değişikliği kabul etmedi.","The device rejected the change.")).foregroundStyle(.orange) }
            }
        } else {
            Text(session.sampled ? orbitText("Çıkış bulunamadı.","No output found.") : orbitText("Okunuyor…","Reading…"))
        }
    }
}
