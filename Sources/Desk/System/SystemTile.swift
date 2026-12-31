import SwiftUI

struct SystemTile: View {
    @ObservedObject var tile: Tile

    var body: some View {
        Group {
            if tile.isPreview {
                if tile.kind == .servers {
                    SystemLists(kind: .servers, example: tile.showsExample).allowsHitTesting(false)
                } else {
                    SensorTool(kind: tile.kind, data: SystemPreview.sample).allowsHitTesting(false)
                }
            } else {
                switch tile.kind {
                case .audio: SystemAudio()
                case .servers: SystemLists(kind: .servers)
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
        .background(MeterVisibility(visible: $visible))
        .onChange(of: visible, initial: true) { _, on in session.observe(client, query: query, enabled: on) }
        .onDisappear { session.observe(client, query: query, enabled: false) }
    }
}

private typealias SR = SystemReadings

// SwiftUI cancels the loop as the tile leaves the view hierarchy. Sampling never
// blocks the main thread, and asynchronous calls cannot overlap within a tile.
private struct SystemSample<Value: Sendable, Content: View>: View {
    let interval: Int
    let limit: Int
    let read: @Sendable () -> Value
    let content: (Value, [Value]) -> Content
    @State private var values = [Value]()
    init(every interval: Int, limit: Int = 1, read: @escaping @Sendable () -> Value,
         @ViewBuilder content: @escaping (Value, [Value]) -> Content) {
        self.interval = interval; self.limit = limit; self.read = read; self.content = content
    }
    var body: some View {
        Group {
            if let latest = values.last { content(latest, values) }
            else { ProgressView().controlSize(.small) }
        }.task {
            while !Task.isCancelled {
                let value = await Task.detached(priority: .utility, operation: read).value
                if Task.isCancelled { break }
                values = Array((values + [value]).suffix(limit))
                try? await Task.sleep(for: .seconds(interval))
            }
        }
    }
}

private struct SystemLists: View {
    let kind: Kind
    var example = false
    @State private var commonPorts = false
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Label(kind.localizedToolName, systemImage: kind.icon)
                    .font(.system(size:17,weight:.semibold)).foregroundStyle(ClockInk.white)
                Spacer()
                if kind == .servers {
                    let scope=commonPorts ? orbitText("Geliştirme","Development"):orbitText("Tüm TCP","All TCP")
                    Button {commonPorts.toggle()} label:{
                        Text(scope).font(.system(size:13,weight:.semibold)).foregroundStyle(ClockInk.ice)
                            .padding(.horizontal,10).frame(minHeight:28)
                            .background(ClockInk.ice.opacity(0.12),in:Capsule()).contentShape(Capsule())
                    }.buttonStyle(ClockPressure())
                        .help(commonPorts ? orbitText("Tüm TCP","All TCP"):
                              orbitText("Sık kullanılan geliştirme portlarına filtrele","Filter to common development ports"))
                }
            }
            if example {
                serverRows(CardSamples.listeners)
            } else {
                SystemSample(every: 10, read: {
                    SR.command("/usr/sbin/lsof", ["-nP", "-a", "-u", String(getuid()),
                                                 "-iTCP", "-sTCP:LISTEN", "-Fpcn"]).map(SR.listeners)
                }) { listeners, _ in
                    serverRows(listeners)
                }
            }
        }.lineLimit(1).minimumScaleFactor(0.85).frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func serverRows(_ listeners:[SR.Listener]?)->some View {
        if let listeners {
            let rows=listeners.filter { !commonPorts || isDevPort($0.port) }
            if rows.isEmpty {
                Text(orbitText("Görünen TCP dinleyicisi yok.","No visible TCP listeners."))
                    .foregroundStyle(ClockInk.gray)
            } else {
                ScrollView {
                    VStack(spacing: 8) {
                        ForEach(rows, id: \.self) { item in
                            HStack {
                                Text(String(item.port)).font(.system(.body, design: .monospaced).bold())
                                    .foregroundStyle(ClockInk.ice).frame(width:52,alignment:.leading)
                                Text(item.program).foregroundStyle(ClockInk.white).truncationMode(.middle)
                                Spacer(minLength:1)
                                Text(item.address).font(.system(size:12,weight:.medium))
                                    .foregroundStyle(ClockInk.gray).truncationMode(.middle)
                                if let url = item.url {
                                    Button { NSWorkspace.shared.open(url) } label: {
                                        Image(systemName:"arrow.up.right.square")
                                            .foregroundStyle(ClockInk.ice)
                                            .frame(width:28,height:28).contentShape(Rectangle())
                                    }.buttonStyle(ClockPressure())
                                        .accessibilityLabel(orbitText("Tarayıcıda aç","Open in browser")+" · "+url.absoluteString)
                                        .help(orbitText("Tarayıcıda aç","Open in browser")+" · "+url.absoluteString)
                                }
                            }.help("PID \(item.pid)")
                        }
                    }.padding(.trailing, 5)
                }
            }
        } else {
            Text(SystemText.unavailable).foregroundStyle(ClockInk.ember)
        }
    }
    private func isDevPort(_ port: Int) -> Bool {
        [80, 443, 3000, 3001, 3306, 4000, 4173, 4200, 5000, 5173, 5174, 5432, 6379, 8000,
         8080, 8081, 8443, 8888, 9000, 9229, 27017].contains(port)
    }
}
