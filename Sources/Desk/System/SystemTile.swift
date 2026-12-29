import SwiftUI

struct SystemTile: View {
    @ObservedObject var tile: Tile

    var body: some View {
        Group {
            if tile.isPreview {
                if tile.kind == .servers {
                    SystemThumbnail(kind: .servers)
                } else {
                    SensorTool(kind: tile.kind, data: SystemPreview.sample).allowsHitTesting(false)
                }
            } else {
                switch tile.kind {
                case .audio: SystemAudio()
                case .servers: SystemLists(kind: .servers)
                case .appTime: SystemAppTime(tile: tile)
                case .speedTest: SystemSpeed()
                default: LiveSystemTool(kind: tile.kind, session: tile.meterSession)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .tint(tile.tint)
    }
}

private struct LiveSystemTool: View {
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
        case .temperature, .energy, .battery: return .power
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
                SensorTool(kind: kind, data: value, refresh: session.refreshDevices)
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
    @State private var commonPorts = false
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Label(kind.name, systemImage: kind.icon).font(.headline)
                Spacer()
                if kind == .servers {
                    Button(commonPorts ? "Geliştirme" : "Tüm TCP") { commonPorts.toggle() }
                        .controlSize(.small).help("Sık kullanılan geliştirme portlarına filtrele")
                }
            }
                SystemSample(every: 10, read: {
                    SR.command("/usr/sbin/lsof", ["-nP", "-a", "-u", String(getuid()),
                                                 "-iTCP", "-sTCP:LISTEN", "-Fpcn"]).map(SR.listeners)
                }) { listeners, _ in
                    let rows = (listeners ?? []).filter { !commonPorts || isDevPort($0.port) }
                    if rows.isEmpty { Text("Görünen TCP dinleyicisi yok.").foregroundStyle(.secondary) }
                    ScrollView {
                        VStack(spacing: 8) {
                            ForEach(rows, id: \.self) { item in
                                HStack {
                                    Text(String(item.port)).font(.system(.body, design: .monospaced).bold())
                                        .foregroundStyle(.tint).frame(width: 52, alignment: .leading)
                                    Text(item.program)
                                    Spacer()
                                    Text(item.address).font(.caption).foregroundStyle(.secondary)
                                    if let url = item.url {
                                        Button { NSWorkspace.shared.open(url) } label: {
                                            Image(systemName: "arrow.up.right.square")
                                        }.buttonStyle(.plain).help("Tarayıcıda aç · " + url.absoluteString)
                                    }
                                }.help("PID \(item.pid)")
                            }
                        }.padding(.trailing, 5)
                    }
                }
        }.lineLimit(1).minimumScaleFactor(0.85).frame(maxWidth: .infinity, alignment: .leading)
    }
    private func isDevPort(_ port: Int) -> Bool {
        [80, 443, 3000, 3001, 3306, 4000, 4173, 4200, 5000, 5173, 5174, 5432, 6379, 8000,
         8080, 8081, 8443, 8888, 9000, 9229, 27017].contains(port)
    }
}
