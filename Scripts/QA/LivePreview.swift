import AppKit
import SwiftUI

/// One local-only product screenshot. A real meter supplies every displayed
/// reading. Filter device labels BEFORE rendering, never capture another app.
@main @MainActor struct LivePreview {
    enum Issue:Error { case missingSample,render }
    static func main() async throws {
        _=NSApplication.shared
        let client=UUID()
        let devices=Tile(PanelID.devices.record())
        let system=Tile(PanelID.system.record())
        let network=Tile(PanelID.network.record())
        let cpu=Tile(PanelID.cpu.record())
        let desk=Tile(PanelID.desk.record())
        let all:[Tile]=[devices,system,network,cpu,desk]
        devices.meterSession=MeterSession { source,kind in
            var sample=source.poll(kind)
            sample.devices=sample.devices.map {entry in
                var safe=entry
                switch safe.icon {
                case .disk:safe.name="Disk"
                case .usb:safe.name="USB"
                case .hub:safe.name="USB Hub"
                default:break
                }
                return safe
            }
            return sample
        }
        for tile in all {
            guard let panel=tile.panel else {throw Issue.missingSample}
            tile.meterSession.request(client,kind:panel == .desk ? .batteries:panel,enabled:true,preview:false)
        }
        defer {for tile in all {tile.meterSession.request(client,kind:.system,enabled:false,preview:false)}}
        // Let CPU and network deltas form a short series at their native rate.
        try await Task.sleep(for:.seconds(14))
        guard all.allSatisfy({$0.meterSession.snapshot?.measuredAt != nil}),
              system.meterSession.snapshot?.cpu != nil,
              (network.meterSession.snapshot?.down.count ?? 0)>3,
              (cpu.meterSession.snapshot?.cpuHistory.count ?? 0)>3 else { throw Issue.missingSample }
        let surface=ZStack {
            OrbitBackdrop(mode:2)
            HStack(spacing:16) {
                Card(tile:desk)
                VStack(spacing:16){Card(tile:system);Card(tile:network)}
                Card(tile:devices)
            }
        }.frame(width:852,height:316).environment(\.colorScheme,.dark)
        // ImageRenderer cannot render the AppKit visibility probes.
        // Rasterize a real NSHostingView, never the surrounding desktop.
        let frame=NSRect(x:0,y:0,width:852,height:316)
        let host=NSHostingView(rootView:surface)
        host.sizingOptions=[]
        let win=NSWindow(contentRect:frame,styleMask:.borderless,backing:.buffered,defer:false)
        win.isReleasedWhenClosed=false
        win.contentView=host
        win.center()
        win.orderFrontRegardless()
        defer {win.contentView=nil;win.close()}
        try await Task.sleep(for:.milliseconds(380))
        win.displayIfNeeded()
        host.layoutSubtreeIfNeeded()
        guard let rep=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:1704,pixelsHigh:632,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0) else {throw Issue.render}
        rep.size=frame.size
        host.cacheDisplay(in:frame,to:rep)
        guard let bytes=rep.representation(using:.png,properties:[:]) else{throw Issue.render}
        try bytes.write(to:URL(fileURLWithPath:".build/Review/Live-Mac.png"),options:.atomic)
        print("✓ Gerçek aygıt ve sistem ölçümleri · tanımlayıcı adlar gizlendi")
    }
}
