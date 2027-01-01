import SwiftUI
import Engine

struct Frost: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.blendingMode = .behindWindow
        view.material = .hudWindow
        view.state = .active
        return view
    }
    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

struct LegacyFace: View {
    @ObservedObject var tile: Tile
    var demo = false
    @Environment(\.catalogSampleTime) private var catalogSampleTime
    @ViewBuilder var inside: some View {
        switch tile.kind {
        case .timer: Dial(tile: tile)
        case .clock, .simpleClock, .calendar, .flip, .word, .world, .stopwatch, .pomodoro, .countdown, .year, .day, .breaks, .breathe, .water, .map, .moon, .sun, .stars:
            ClockTile(tile: tile, instant: tile.isPreview ? catalogSampleTime : nil)
        case .note, .quote, .photos, .apps, .shortcut, .home, .git, .reading, .clipboard, .dropZone, .folder, .trash, .calculator, .convert, .password, .toolbox, .dropTools, .terminal, .compare, .reminders, .music:
            WorkTile(tile: tile)
        case .battery, .energy, .system, .temperature, .devices, .cameraMic, .network, .disks, .ports, .timeMachine, .activity, .appTime, .speedTest, .audio, .servers:
            SystemTile(tile: tile)
        case .mac, .landscape, .hourglass, .concert: IslandTile(tile: tile)
        case .github, .pulls, .news: DevListTile(tile: tile)
        case .uptime: DevUptimeTile(tile: tile)
        case .web: DevWebTile(tile: tile)
        case .aiLimits: LimitsFace(tile:tile)
        case .revenue, .mirror: LocalTile(tile: tile)
        case .air, .pollen, .weather, .radar: PlaceTool(tile: tile)
        case .currencies, .stocks, .crypto: MoneySource(tile: tile)
        case .football: FootballTile(tile: tile)
        }
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: tile.cardRadius, style: .continuous)
        Group {
            let room=tile.kind.widgetSize.content
            if tile.kind == .music {
                // Scale the native stage and its AppKit seek target as one.
                inside.frame(width:324,height:148)
                    .scaleEffect((tile.size.width-26)/324)
                    .frame(width:tile.size.width,height:tile.size.height)
            } else {
                inside.frame(width:room.width,height:room.height).padding(WidgetSize.inset)
            }
        }
            .background { GlassFinish(style: tile.finish, demo: demo) }
            .overlay { GlassRim(style: tile.finish).allowsHitTesting(false) }
            .clipShape(shape)
            .shadow(color: tile.finish == .clear ? .black.opacity(0.65) : .clear, radius: 2, y: 1)
            .environment(\.colorScheme, tile.finish == .pearl ? .light : .dark)
            // Text without a colour of its own. Set here, so the catalog and the desktop cannot differ.
            .foregroundStyle(tile.finish == .pearl ? Color.black : Color.white)
            .tint(tile.tint)
            .workMotion(tile).environment(\.workWide, tile.kind.widgetSize == .wide)
    }
}
