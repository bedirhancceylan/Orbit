import SwiftUI

struct DeskPowerSettings:View {
    @ObservedObject var tile:Tile
    var body:some View {
        Toggle(orbitText("Saat ve pil bilgisi","Clock and battery"),isOn:Binding(get:{tile.options["deskStrip"] == "1"},set:{tile.options["deskStrip"] = $0 ? "1":"0"}))
        Toggle(orbitText("Kahve buharını canlandır","Animate coffee steam"),isOn:Binding(get:{tile.options["deskSteam"] != "0"},set:{tile.options["deskSteam"] = $0 ? "1":"0"}))
        Text(orbitText("Saat Mac’ten gelir. Adaptör yalnızca harici güç bağlıyken görünür. Aksesuarlar dekoratiftir.","The clock uses Mac time. The adapter appears on external power. Desk accessories are decorative."))
            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
        if !tile.isPreview { DeskMirrorSettings(mirror:tile.deskMirror) }
    }
}

struct DeskPowerFace:View {
    @ObservedObject var tile:Tile
    @ObservedObject var session:MeterSession
    @State private var client=UUID()
    @State private var visible=false
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var awake = true
    @State private var unlocked = true
    @State private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    private var animated:Bool {
        SceneMotion(visible:visible,awake:awake && unlocked,reduced:reduce,
                    lowPower:lowPower,paused:tile.motionPaused).canAnimate && tile.options["deskSteam"] != "0"
    }
    init(tile:Tile){self.tile=tile;session=tile.meterSession}
    var body:some View {
        if tile.isPreview { ForecastDesk() }
        else {
            TimelineView(.everyMinute) { tick in
                let time=tick.date.formatted(date:.omitted,time:.shortened)
                let data=session.snapshot
                let battery=data?.power.first(where:{$0.symbol=="laptopcomputer"})
                let plugged=data?.externalPower ?? false
                ZStack(alignment:.bottom) {
                    ForecastDesk(external:plugged,clock:tick.date,battery:battery?.level,staticSteam:!animated)
                        .overlay { if animated { DeskSteamInteraction() } }
                    if tile.options["deskStrip"] == "1" {
                        HStack(spacing:6){
                            Text(time)
                            if let power=battery?.level {
                                Image(systemName:battery?.charging == true ? "bolt.fill":plugged ? "powerplug.fill":"battery.75percent")
                                    .foregroundStyle(battery?.charging == true ? Metrics.green:.white)
                                Text(SystemText.percent(power))
                            } else if plugged {Image(systemName:"powerplug.fill")}
                        }.font(.system(size:12,weight:.semibold,design:.rounded)).monospacedDigit()
                        .padding(.horizontal,12).frame(height:22).background(.black.opacity(0.76),in:Capsule()).padding(.bottom,9)
                    }
                }
            }
            .modifier(DeskProjectionLayer(mirror:tile.deskMirror))
            .background {MeterVisibility(visible:$visible)}
            .onReceive(NotificationCenter.default.publisher(for:.NSProcessInfoPowerStateDidChange)) { _ in
                lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
            }
            .onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.screensDidSleepNotification)) { _ in awake = false }
            .onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.screensDidWakeNotification)) { _ in awake = true }
            .onChange(of:tile.options["deskSteam"], initial:true) { _,setting in
                tile.motionAvailable = setting != "0"
            }
            .onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.sessionDidResignActiveNotification)) { _ in unlocked = false }
            .onReceive(NSWorkspace.shared.notificationCenter.publisher(for:NSWorkspace.sessionDidBecomeActiveNotification)) { _ in unlocked = true }
            .onChange(of: visible && awake && unlocked, initial: true) { _, active in
                session.request(client, kind:.batteries, enabled:active, preview:false)
            }
            .onDisappear {session.request(client,kind:.batteries,enabled:false,preview:false)}
        }
    }
}

private struct DeskSteamInteraction:View {
    @State private var breeze = 0.0
    var body:some View {
        DeskSteam(breeze:breeze)
            .frame(width:252,height:252)
            .contentShape(Rectangle())
            .onContinuousHover { event in
                var next = 0.0
                if case .active(let point) = event, (154...238).contains(point.x), (47...153).contains(point.y) {
                    next = point.x < 195 ? 8 : -8
                }
                if next != breeze {
                    withAnimation(.easeOut(duration:0.55)) { breeze = next }
                }
            }
    }
}
