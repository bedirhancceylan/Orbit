import SwiftUI

struct MeterSettings: View {
    @ObservedObject var tile: Tile
    let id: PanelID
    var body: some View {
        Label {
            if id == .caffeine {
                Text(orbitText("Elle başlatılır", "Manual start"))
            } else if tile.isPreview {
                Text(orbitText("Eklediğinde bu Mac’ten ölçülür", "Reads from this Mac when added"))
            } else {
                let interval = MeterSource.interval(for: id)
                Text(orbitText("Bu Mac · \(interval) sn aralıkla", "This Mac · every \(interval) s"))
            }
        } icon: {
            Image(systemName: id == .caffeine ? "cup.and.saucer" : "desktopcomputer")
                .foregroundStyle(.tint)
        }.font(.callout.weight(.medium))
        Text(explanation).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }

    private var explanation: String {
        switch id {
        case .activity:
            return orbitText("CPU veya belleğe göre sırala. Bir satıra tıklayarak o anki ölçümü incele.",
                             "Sort by CPU or memory. Click a row to inspect that sample.") + " " + ProcessSample.scale + "."
        case .caffeine:
            return orbitText("Süreyi seç ve Başlat’a bas. Onayladığında Mac boşta uyumaz. Ekran yine uyuyabilir. Kartı kapatırsan oturum durur.",
                             "Choose a duration and press Start. Confirm to prevent idle sleep. The display may still sleep. Closing the card stops this session.")
        case .storage:
            return orbitText("Çubuklar ve sayılar boş alanı gösterir. Bir diski seçip Finder’da aç.",
                             "Bars and labels show free space. Select a drive to open it in Finder.")
        case .network:
            return orbitText("Ortadaki çizginin üstü indirmeyi, altı yüklemeyi gösterir. Son 30 ya da 60 saniye bu Mac’te ölçülür.",
                             "Downloads stand above the middle line and uploads below it, over the last 30 or 60 seconds on this Mac.")
        case .batteries:
            return orbitText("Pili olan aygıtlar arasında ilerlemek için karta tıkla.",
                             "Click the card to see more devices with batteries.")
        case .devices:
            return orbitText("Son bağlanan aygıtlar ilk sayfada görünür. Listeyi okla yenile.",
                             "Newly connected devices appear on the first page. Use the arrow to refresh.")
        case .cpu:
            return orbitText("Son dakikayı görmek için grafiği incele. Bir anı dondurmak için tıkla.",
                             "The graph shows the last minute. Click to freeze a sample.")
        default:
            return orbitText("CPU, GPU, bellek ve başlangıç diskini izler. macOS’un paylaşmadığı değerler çizgiyle gösterilir.",
                             "Tracks CPU, GPU, memory and startup volume. A dash means macOS did not supply a reading.")
        }
    }
}

struct MeterFace: View {
    @ObservedObject var tile: Tile
    let id: PanelID
    @ObservedObject private var session: MeterSession
    @State private var client = UUID()
    @State private var visible = false
    /// A hidden card gives its readings back, and its face goes with them.
    @State private var arrival = ArrivalMemory()
    init(tile:Tile,id:PanelID) {
        self.tile = tile
        self.id = id
        session = tile.meterSession
    }

    // Legacy meterLive selected sample rendering. Only a preview may use it now.
    private var live: Bool { !tile.isPreview }
    private var data: MeterReadings? { live ? session.snapshot : SystemPreview.sample }
    private var refresh: (() -> Void)? {
        guard live else { return nil }
        return { session.refreshDevices() }
    }

    var body: some View {
        Group {
            switch id {
            case .caffeine: MeterCoffee(tile: tile, live: live)
            case .network:
                NetworkTrafficFace(frame: data?.traffic ?? .warming, style: .bytes, interactive: live)
            default:
                if let data {
                    SensorPanel(id: id, data: data, refresh: refresh)
                        .allowsHitTesting(live)
                } else {
                    Text(SystemText.wait).font(.system(size: 15, weight: .medium))
                }
            }
        }
        .buttonStyle(.plain).environment(\.arrivalMemory, arrival)
        .background {
            if live && id != .caffeine { MeterVisibility(visible:$visible) }
        }
        .onChange(of: visible && live, initial:true) { _, next in
            session.request(client,kind:id,enabled:next,preview:tile.isPreview)
        }
        .onDisappear { session.request(client,kind:id,enabled:false,preview:tile.isPreview) }
        .id(tile.id as UUID)
    }
}
