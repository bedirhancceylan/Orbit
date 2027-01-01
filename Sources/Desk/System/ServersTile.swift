import SwiftUI

/// The ports on which programs of this account wait. Read only: the card never
/// connects to a port and never ends a process.
struct ServersTile: View {
    @ObservedObject var tile: Tile
    @State private var reading: ServerReading
    @State private var visible = false
    @State private var asked: Date?
    private static let interval: TimeInterval = 10

    init(tile: Tile) {
        self.tile = tile
        _reading = State(initialValue: tile.isPreview ? ServerReading(CardSamples.listeners) : ServerReading())
    }

    var body: some View {
        ServersFace(reading: reading, everything: Binding(get: { tile.options["serverScope"] == "all" }, set: { tile.options["serverScope"] = $0 ? "all" : nil }),
                    example: tile.isPreview, open: open)
            .disabled(tile.desktop?.writable == false).inert(tile)
            .background { if !tile.isPreview { MeterVisibility(visible: $visible) } }
            .task(id: visible) { await watch() }
    }

    /// The list is up to ten seconds old, so the port is asked for its program once more.
    private func open(_ server: LocalServer) {
        guard !tile.isPreview, let url = server.url else { return }
        Task {
            let rows = await Task.detached(priority: .userInitiated) { SystemReadings.ownListeners() }.value
            if ServerReading.holds(server, in: rows) { NSWorkspace.shared.open(url) } else { reading.take(rows) }
        }
    }

    /// A covered card reads nothing. It reads at once when it returns, but never
    /// sooner than ten seconds after the last reading.
    private func watch() async {
        guard visible, !tile.isPreview else { return }
        while !Task.isCancelled {
            let rest = asked.map { Self.interval - Date.now.timeIntervalSince($0) } ?? 0
            if rest > 0 { do { try await Task.sleep(for: .seconds(min(rest, Self.interval))) } catch { return } }
            asked = .now
            let rows = await Task.detached(priority: .utility) { SystemReadings.ownListeners() }.value
            reading.take(rows)
        }
    }
}

struct ServersFace: View {
    let reading: ServerReading
    /// False shows only the ports of development.
    @Binding var everything: Bool
    var example = false
    @State var page = 0
    var open: (LocalServer) -> Void = { _ in }
    private static let most = 3

    var body: some View {
        let shown = everything ? reading.servers : reading.servers.filter(\.development)
        let pages = (shown.count + Self.most - 1) / Self.most, current = min(page, max(0, pages - 1))
        VStack(alignment: .leading, spacing: 0) {
            WorkHeader(orbitText("Yerel sunucular", "Local servers"),
                       hint: orbitText("Yerel sunucular", "Local servers") + "\n" + orbitText("Yalnız senin hesabının programları · 10 sn’de bir", "Only programs of your account · every 10 s")) {
                SystemSegments([orbitText("Geliştirme", "Dev ports"), orbitText("Tümü", "All")], selection: Binding(get: { everything ? 1 : 0 }, set: { everything = $0 == 1 }))
                    .frame(width: 150)
            }
            ZStack(alignment: .topLeading) {
                if shown.isEmpty { message } else {
                    columns(Array(shown.dropFirst(current * Self.most).prefix(Self.most)), of: shown.count).id(current).transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading).frame(height: 76).padding(.top, 8)
            .workChange(shown.map(\.id)).workChange(current)
            HStack(spacing: 8) {
                Text(verbatim: note(reading.servers.count - shown.count)).workType(11, WorkInk.gray).monospacedDigit()
                Spacer(minLength: 0)
                WorkPager(page: $page, count: pages)
            }.frame(height: 20)
        }
    }

    /// Nothing is left out in silence.
    private func note(_ hidden: Int) -> String {
        if example { return WorkAge(example: true).text() }
        return hidden > 0 ? orbitText("Tümü’nde \(hidden) bağlantı noktası daha var", "\(hidden) more under All") : ""
    }

    @ViewBuilder private var message: some View {
        switch reading.state {
        case .waiting:
            Text(orbitText("Aranıyor…", "Looking…")).workType(20, WorkInk.gray, .semibold).frame(maxHeight: .infinity)
        case .known:
            explain(orbitText("Çalışan sunucu yok", "No servers running"), orbitText("Bir geliştirme sunucusu başlattığında burada görünür.", "Start a development server and it appears here."))
        case .failed:
            explain(orbitText("Sunucular okunamadı", "Couldn’t read servers"), orbitText("Birazdan yeniden denenir.", "Trying again shortly."), WorkInk.ember)
        }
    }
    private func explain(_ title: String, _ text: String, _ color: Color = WorkInk.white) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: title).workType(20, color, .semibold)
            Text(verbatim: text).font(.system(size: 13, weight: .medium)).lineSpacing(1.5).foregroundStyle(WorkInk.gray).lineLimit(2)
        }.frame(maxHeight: .infinity).accessibilityElement(children: .combine)
    }

    /// One server takes the whole width, two share it, more stand in thirds.
    @ViewBuilder private func columns(_ servers: [LocalServer], of count: Int) -> some View {
        if count == 1, let server = servers.first {
            HStack(spacing: 12) {
                ServerColumn(server: server, size: 40, opens: false, open: open)
                if server.browsable, let url = server.url {
                    WorkButton(orbitText("Aç", "Open"), WorkInk.ice, symbol: "arrow.up.right", size: .regular, hint: Self.hint(url)) { open(server) }
                }
            }
        } else {
            let slots = min(count, Self.most), gap: CGFloat = slots == 2 ? 16 : 12
            let width = (288 - gap * CGFloat(slots - 1)) / CGFloat(slots)
            HStack(spacing: gap) {
                ForEach(servers) { server in
                    ServerColumn(server: server, size: slots == 2 ? 34 : 28, opens: server.browsable, open: open).frame(width: width)
                        .overlay(alignment: .leading) {
                            if server.id != servers.first?.id { Rectangle().fill(WorkInk.track).frame(width: 1).offset(x: -gap / 2) }
                        }.transition(.opacity)
                }
            }
        }
    }

    static func hint(_ url: URL) -> String { orbitText("Tarayıcıda aç", "Open in browser") + " · " + url.absoluteString }
}

/// The port is the answer, so it is the largest. The name and who can reach it stand below.
private struct ServerColumn: View {
    let server: LocalServer
    let size: CGFloat
    /// The whole column opens the browser.
    let opens: Bool
    let open: (LocalServer) -> Void
    @State private var over = false
    @FocusState private var focused: Bool
    @State private var ring = false

    var body: some View {
        if opens, let url = server.url {
            // The fill leaves four points of air around the words. The words keep their place.
            Button { open(server) } label: { words.padding(.vertical, 4).contentShape(Rectangle()) }
                .buttonStyle(ClockPressure()).focused($focused).focusEffectDisabled().keyboardMark($ring, focused: focused)
                .accessibilityLabel(server.spoken)
                .workHover($over, inset: 4)
                .overlay {
                    RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(WorkInk.ice, lineWidth: 2)
                        .padding(.horizontal, -4).opacity(ring ? 1 : 0).allowsHitTesting(false)
                }
                .padding(.vertical, -4)
                .help(ServersFace.hint(url) + "\n" + server.detail)
        } else {
            words.accessibilityElement(children: .ignore).accessibilityLabel(server.spoken).help(server.detail)
        }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: String(server.port)).clockType(size, minimum: 28 / size)
                // Only a narrow column may shrink the port, never the height of its line.
                .fixedSize(horizontal: false, vertical: true).frame(height: 38)
            HStack(spacing: 4) {
                Text(verbatim: server.program).workType(15, WorkInk.white, .semibold, minimum: 1)
                // Tells which port has a page. Without it only the pointer would find out.
                if opens {
                    Image(systemName: "arrow.up.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(over || ring ? WorkInk.white : WorkInk.gray)
                }
            }.frame(height: 18)
            Text(verbatim: server.reach).workType(12, server.shared ? WorkInk.gold : WorkInk.gray, minimum: 0.92).frame(height: 16)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
