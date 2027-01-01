import SwiftUI

struct SystemTile: View {
    @ObservedObject var tile: Tile
    @Environment(\.catalogSampleTime) private var sampleTime
    /// The grid has no fixed moment. One is kept, so that an example stands still.
    @State private var opened = Date.now

    var body: some View {
        Group {
            if tile.kind == .servers {
                ServersTile(tile: tile)
            } else if tile.isPreview {
                SensorTool(kind: tile.kind, data: SystemPreview.sample(at: sampleTime ?? opened)).allowsHitTesting(false)
            } else {
                switch tile.kind {
                case .audio: SystemAudio()
                case .appTime: SystemAppTime(tile: tile)
                case .speedTest: SystemSpeed()
                default: LiveSystemTool(tile: tile, kind: tile.kind, session: tile.meterSession)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .tint(tile.tint)
    }
}

private struct LiveSystemTool: View {
    let tile: Tile
    let kind: Kind
    @ObservedObject var session: MeterSession
    @State private var client = UUID()
    @State private var visible = false
    /// A hidden card gives its readings back, and its face goes with them.
    @State private var arrival = ArrivalMemory()
    private var query: MeterQuery? {
        switch kind {
        case .system: return .system
        case .activity: return .activity
        case .network: return .address
        case .devices: return .batteries
        case .temperature: return .heat
        case .energy, .battery: return .power
        case .disks: return .storage
        case .ports: return .ports
        case .cameraMic: return .privacy
        case .timeMachine: return .backup
        default: return nil
        }
    }

    var body: some View {
        ZStack {
            Color.clear
            if let value = session.snapshot {
                SensorTool(kind: kind, data: value, heat: .init(get: { tile.options["heatSource"] ?? "" },
                                                               set: { tile.options["heatSource"] = $0 }),
                           refresh: session.refreshDevices)
            } else { Text(SystemText.wait).font(.system(size: 15, weight: .medium)) }
        }
        .environment(\.arrivalMemory, arrival)
        .background(MeterVisibility(visible: $visible))
        .onChange(of: visible, initial: true) { _, on in session.observe(client, query: query, enabled: on) }
        .onDisappear { session.observe(client, query: query, enabled: false) }
    }
}
