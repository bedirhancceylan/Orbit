import SwiftUI
import IOKit.pwr_mgt

/// This session deliberately has no persistent "active" flag. Quitting cannot
/// cause a power assertion to be silently re-created on next launch.
final class MeterWake: ObservableObject {
    @Published private(set) var end: Date?
    @Published private(set) var total: TimeInterval = 0
    @Published var failure = false
    private var timeout: Timer?
    private var token: IOPMAssertionID?

    private var clients = Set<UUID>()
    private var mode: Bool?
    @Published private(set) var instant = Date()
    private var pulse: Timer?
    func attach(_ id:UUID,live:Bool,example:Bool,preview:Bool) {
        guard !preview else { return }
        clients.insert(id)
        if mode != live {
            stop()
            mode = live
            if !live && example { begin(minutes:MeterExamples.focusMinutes,live:false,sample:true) }
        }
    }
    func detach(_ id:UUID) {
        clients.remove(id)
        if clients.isEmpty { stop(); mode = nil }
    }

    func begin(minutes: Int, live: Bool, sample: Bool = false) {
        guard !clients.isEmpty, mode == live else { return }
        stop()
        failure = false
        let duration = TimeInterval(60 * max(1,min(720,minutes)))
        if live {
            var id = IOPMAssertionID(0)
            let rc = IOPMAssertionCreateWithDescription(kIOPMAssertionTypePreventUserIdleSystemSleep as CFString,
                "Caffeine" as CFString, nil, nil, nil, duration, kIOPMAssertionTimeoutActionTurnOff as CFString, &id)
            guard rc == kIOReturnSuccess else { failure = true; return }
            token = id
        }
        total = sample ? 3600 : duration
        instant = Date()
        end = instant.addingTimeInterval(duration)
        let pulse = Timer(timeInterval:5,repeats:true) { [weak self] _ in
            guard let self, let end = self.end else { return }
            self.instant = Date()
            if self.instant >= end { self.stop() }
        }
        pulse.tolerance = 0.3
        RunLoop.main.add(pulse,forMode:.common)
        self.pulse = pulse
        let timer = Timer(timeInterval: duration, repeats: false) { [weak self] _ in self?.stop() }
        RunLoop.main.add(timer, forMode: .common)
        timeout = timer
    }

    func stop() {
        pulse?.invalidate()
        timeout?.invalidate()
        timeout = nil
        if let token { IOPMAssertionRelease(token) }
        self.token = nil
        end = nil
    }

    deinit {
        pulse?.invalidate()
        timeout?.invalidate()
        if let token { IOPMAssertionRelease(token) }
    }
}

struct MeterCoffee: View {
    @ObservedObject var tile: Tile
    var live: Bool
    @ObservedObject private var wake: MeterWake
    @State private var client = UUID()
    init(tile:Tile,live:Bool) {
        self.tile = tile
        self.live = live
        wake = tile.wakeSession
    }
    @State private var duration = false
    @State private var confirm = false
    @State private var entry = "60"
    private var minutes: Int { max(1, min(720, Int(tile.options["coffeeMinutes"] ?? "") ?? 60)) }
    private var active: Bool { tile.isPreview || wake.end != nil }

    var body: some View {
        ZStack {
            Group {
                let remaining = wake.end.map { max(0, $0.timeIntervalSince(wake.instant)) }
                let count = tile.isPreview ? MeterExamples.focusMinutes : remaining.map { Int(ceil($0 / 60)) } ?? minutes
                let fraction = tile.isPreview ? Double(MeterExamples.focusMinutes) / 60 : (remaining ?? 0) / max(1, wake.total)
                VStack(spacing: 7) {
                    GaugeRing(value: fraction, color: Color.rgb(0x2E96F7), width: 4.2)
                        .frame(width: 61, height: 61)
                        .overlay {
                            Image(systemName: "cup.and.saucer.fill").font(.system(size: 23))
                                .foregroundStyle(Color.rgb(0x329BF9)).offset(y: 1.5)
                            Canvas { context, _ in
                                for x: CGFloat in [8, 13, 18] {
                                    var p = Path()
                                    p.move(to: CGPoint(x: x, y: 8))
                                    p.addCurve(to: CGPoint(x: x - 0.5,y: x == 13 ? 0 : 2),
                                               control1: CGPoint(x: x - 2,y: 5), control2: CGPoint(x: x + 2,y: 5))
                                    context.stroke(p, with: .color(MeterInk.blue.opacity(0.85)), style: StrokeStyle(lineWidth: 0.9,lineCap: .round))
                                }
                            }.frame(width: 26,height: 9).offset(y: -14)
                        }
                    Text("\(count) min").font(.system(size: 15.5, weight: .medium, design: .rounded)).monospacedDigit()
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(live ? "Uyanık tutma" : "Örnek oturum")
                .accessibilityValue("\(count) dakika")
            }
            .position(x: 60, y: 59)
            VStack(spacing: 9) {
                Button {
                    entry = String(minutes)
                    duration = true
                } label: {
                    circle("circle.lefthalf.filled")
                }
                .accessibilityLabel("Oturum süresi").help("Oturum süresi")
                .popover(isPresented: $duration) { editor }
                Button {
                    if active { wake.stop() }
                    else if live { confirm = true }
                    else { wake.begin(minutes: minutes, live: false) }
                } label: {
                    circle(active ? "bolt.slash.fill" : "play.fill")
                }
                .help(active ? "Oturumu durdur" : live ? "Mac’i uyanık tut…" : "Örnek oturumu başlat")
                .accessibilityLabel(active ? "Oturumu durdur" : "Oturumu başlat")
            }.position(x: 166, y: 59)
        }.frame(width: 252,height: 118)
        .alert("Mac uyanık tutulsun mu?", isPresented: $confirm) {
            Button("Başlat") { if live && !tile.isPreview { wake.begin(minutes: minutes, live: true) } }
            Button("Vazgeç", role: .cancel) {}
        } message: {
            Text("\(minutes) dakika boyunca boşta sistem uykusu önlenir. Ekran yine uyuyabilir.")
        }
        .alert("Uyanık tutma başlatılamadı.", isPresented: $wake.failure) {
            Button("Tamam", role: .cancel) {}
        }
        .onChange(of:live,initial:true) { _, live in
            wake.attach(client,live:live,example:tile.options["coffeeMinutes"] == nil,preview:tile.isPreview)
        }
        .onDisappear { wake.detach(client) }
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Oturum süresi").font(.headline)
            HStack {
                TextField("1–720", text: $entry).frame(width: 60)
                    .onSubmit { save() }
                Text("dakika")
            }
            HStack {
                ForEach([15,30,60,120],id:\.self) { m in Button("\(m)") { entry = String(m) } }
            }
            Button(active ? "Durdur ve kaydet" : "Kaydet") { save() }
                .disabled(!(1...720).contains(Int(entry) ?? 0))
        }.padding(14).buttonStyle(.bordered)
    }

    private func save() {
        guard let count = Int(entry), (1...720).contains(count) else { return }
        wake.stop()
        tile.options["coffeeMinutes"] = String(count)
        duration = false
    }

    private func circle(_ symbol: String) -> some View {
        Image(systemName: symbol).font(.system(size: 16, weight: .medium))
            .foregroundStyle(.white.opacity(0.86))
            .frame(width: 34, height: 34).background(.white.opacity(0.095), in: Circle())
            .overlay(Circle().strokeBorder(.white.opacity(0.145),lineWidth: 0.8)).contentShape(Circle())
    }
}
