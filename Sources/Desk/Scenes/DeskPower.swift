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
                let time=OrbitFormat.current.time(tick.date)
                let data=session.snapshot
                let battery=data?.power.first(where:{$0.symbol=="laptopcomputer"})
                let plugged=data?.externalPower ?? false
                ZStack(alignment:.bottom) {
                    ForecastDesk(external:plugged,clock:tick.date,battery:battery?.level,staticSteam:!animated)
                        .overlay { if animated { DeskSteamInteraction() } }
                    if tile.options["deskStrip"] == "1" {
                        strip(time,level:battery?.level,charging:battery?.charging == true,plugged:plugged).padding(.bottom,9)
                    }
                }
            }
            .modifier(DeskProjectionLayer(mirror:tile.deskMirror))
            .background {MeterVisibility(visible:$visible)}
            .onReceive(NotificationCenter.default.publisher(for:.NSProcessInfoPowerStateDidChange).receive(on:RunLoop.main)) { _ in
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

    /// The time and the charge below the desk. Only the digits that differ roll on.
    private func strip(_ time:String,level:Double?,charging:Bool,plugged:Bool)->some View {
        HStack(spacing:6) {
            RollingDigits(text:time,height:14,down:false,still:reduce)
            if let level {
                Image(systemName:charging ? "bolt.fill":plugged ? "powerplug.fill":MacPower.symbol(level))
                    .foregroundStyle(InkColor.hex(charging ? CardLook.accent:CardLook.quiet))
                RollingDigits(text:SystemText.percent(level),height:14,down:!charging,still:reduce)
            } else if plugged {
                Image(systemName:"powerplug.fill").foregroundStyle(InkColor.hex(CardLook.quiet))
            }
        }
        .font(.system(size:11,weight:.medium)).monospacedDigit().foregroundStyle(InkColor.hex(CardLook.text))
        .padding(.horizontal,10).frame(height:22)
        .background(.black.opacity(0.76),in:RoundedRectangle(cornerRadius:7,style:.continuous))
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
