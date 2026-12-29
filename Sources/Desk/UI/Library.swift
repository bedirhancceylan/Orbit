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
    @ViewBuilder var inside: some View {
        switch tile.kind {
        case .timer: Dial(tile: tile)
        case .clock, .simpleClock, .calendar, .flip, .word, .world, .stopwatch, .pomodoro, .countdown, .year, .day, .breaks, .breathe, .water, .map, .moon, .sun, .stars:
            ClockTile(tile: tile)
        case .note, .quote, .photos, .apps, .shortcut, .home, .git, .reading, .clipboard, .dropZone, .folder, .trash, .calculator, .convert, .password, .toolbox, .dropTools, .terminal, .compare, .reminders, .music:
            WorkTile(tile: tile)
        case .battery, .energy, .system, .temperature, .devices, .cameraMic, .network, .disks, .ports, .timeMachine, .activity, .appTime, .speedTest, .audio, .servers:
            SystemTile(tile: tile)
        case .mac, .landscape, .hourglass, .concert: IslandTile(tile: tile)
        case .github, .pulls, .uptime, .web, .news: DevSourceTile(tile: tile)
        case .aiLimits: LimitsFace(tile:tile)
        case .revenue, .mirror: LocalTile(tile: tile)
        default:
            if tile.isPreview {
                let scale=min((tile.size.width-28)/320,(tile.size.height-28)/168)
                CatalogWeatherArt(entry:.tool(tile.kind))
                    .environment(\.colorScheme,.dark)
                    .foregroundStyle(.white)
                    .background(Color.rgb(0x090b10))
                    .clipShape(RoundedRectangle(cornerRadius:22,style:.continuous))
                    .scaleEffect(scale).frame(width:320*scale,height:168*scale)
                    .allowsHitTesting(false).accessibilityHidden(true)
            } else {SourceTile(tile:tile)}
        }
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 29, style: .continuous)
        inside
            .frame(width: tile.size.width - 28, height: tile.size.height - 28)
            .padding(14)
            .background { GlassFinish(style: tile.finish, demo: demo) }
            .clipShape(shape)
            .overlay { GlassRim(style: tile.finish).allowsHitTesting(false) }

            .shadow(color: tile.finish == .clear ? .black.opacity(0.65) : .clear, radius: 2, y: 1)
            .environment(\.colorScheme, tile.finish == .pearl ? .light : .dark)
            .tint(tile.tint)
    }
}
