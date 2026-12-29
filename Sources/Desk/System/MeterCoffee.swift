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
    static let cup = NSImage(data:Data(#"""
<svg xmlns="http://www.w3.org/2000/svg" width="72" height="72" viewBox="0 0 144 144" fill="none" role="img" aria-label="Latte">
 <defs>
  <linearGradient id="china" x1="21" y1="75" x2="106" y2="64" gradientUnits="userSpaceOnUse">
   <stop stop-color="#0D5166"/><stop offset=".18" stop-color="#28AABE"/><stop offset=".41" stop-color="#A6FAE9"/><stop offset=".61" stop-color="#54D7D5"/><stop offset=".84" stop-color="#147794"/><stop offset="1" stop-color="#073752"/>
  </linearGradient>
  <linearGradient id="saucer" x1="7" y1="109" x2="128" y2="115" gradientUnits="userSpaceOnUse">
   <stop stop-color="#22425B"/><stop offset=".26" stop-color="#6CEAE6"/><stop offset=".6" stop-color="#0C768F"/><stop offset="1" stop-color="#092640"/>
  </linearGradient>
  <linearGradient id="lip" x1="33" y1="51" x2="97" y2="81" gradientUnits="userSpaceOnUse">
   <stop stop-color="#BEFEFE"/><stop offset=".43" stop-color="#FBFFFD"/><stop offset=".9" stop-color="#8AF4F5"/>
  </linearGradient>
  <linearGradient id="handle" x1="110" y1="56" x2="118" y2="91" gradientUnits="userSpaceOnUse">
   <stop stop-color="#B9FFED"/><stop offset=".38" stop-color="#45CADF"/><stop offset=".83" stop-color="#0B5874"/><stop offset="1" stop-color="#68D1C8"/>
  </linearGradient>
  <radialGradient id="coffee" cx=".5" cy=".5" r=".5">
   <stop stop-color="#EBB075"/><stop offset=".68" stop-color="#DE8541"/><stop offset=".93" stop-color="#97471D"/><stop offset="1" stop-color="#622A14"/>
  </radialGradient>
  <radialGradient id="pool" cx=".46" cy=".46" r=".62">
   <stop offset=".44" stop-color="#04384D"/><stop offset=".65" stop-color="#127B93"/><stop offset=".9" stop-color="#53CED5"/><stop offset="1" stop-color="#9FEFE8"/>
  </radialGradient>
  <radialGradient id="shadow">
   <stop stop-color="#001323" stop-opacity=".8"/><stop offset="1" stop-color="#001323" stop-opacity="0"/>
  </radialGradient>
  <linearGradient id="spark" x1="0" y1="46" x2="0" y2="0" gradientUnits="userSpaceOnUse">
   <stop stop-color="#FFF6DC" stop-opacity="0"/><stop offset=".32" stop-color="#FCEAC6"/><stop offset=".77" stop-color="#D5F6FE" stop-opacity=".75"/><stop offset="1" stop-color="#A9E2EF" stop-opacity="0"/>
  </linearGradient>
  <linearGradient id="glaze" x1="67" y1="65" x2="67" y2="121" gradientUnits="userSpaceOnUse">
   <stop stop-color="#F0FFFF" stop-opacity=".33"/><stop offset=".36" stop-color="#14A6CD" stop-opacity=".05"/><stop offset="1" stop-color="#021D39" stop-opacity=".68"/>
  </linearGradient>
 </defs>
 <ellipse cx="69" cy="117" rx="68" ry="22" fill="url(#shadow)"/>
 <path d="M5 102c2 40 117 40 124 0Z" fill="url(#saucer)"/>
 <ellipse cx="67" cy="102" rx="62" ry="22" fill="url(#pool)" stroke="#8CEAEA" stroke-width="1.3"/>
 <ellipse cx="66" cy="104" rx="49" ry="15" fill="url(#shadow)"/>
 <path d="M11 98c8-10 34-12 52-13M22 115c7 3 21 6 34 6" stroke="#D2FFFF" stroke-linecap="round" stroke-width="1.3"/>
 <path d="M104 66c35-21 42 17 5 26l-12 3" stroke="#062639" stroke-width="12"/>
 <path d="M104 64c35-21 42 17 5 26l-12 3" stroke="url(#handle)" stroke-width="10"/>
 <path d="M111 59c14-7 25-4 24 9" stroke="#E3FFFF" stroke-linecap="round" stroke-width="1.6"/>
 <path id="bowl" d="M17 56c1 30 9 43 28 53 8 5 35 6 46-1 17-11 22-29 23-52Z" fill="url(#china)"/>
 <path d="M17 56c1 30 9 43 28 53 8 5 35 6 46-1 17-11 22-29 23-52Z" fill="url(#glaze)"/>
 <path d="M31 71c2 13 6 20 15 27-5-9-7-16-7-25Z" fill="#F4FFFF" opacity=".45"/>
 <path d="M23 68c4 20 10 26 14 29" stroke="#87E8F2" stroke-width="1.2" stroke-linecap="round" opacity=".68"/>
 <ellipse cx="65.5" cy="56" rx="49" ry="18" fill="url(#lip)"/>
 <ellipse cx="65.5" cy="56.5" rx="44.7" ry="15.3" fill="#8A4828"/>
 <ellipse cx="65.5" cy="57.5" rx="43.5" ry="13.9" fill="url(#coffee)"/>
 <path d="M26 55c7-10 38-13 66-7M31 63c14 7 54 7 67-1" stroke="#FFD796" stroke-width="1.7" stroke-linecap="round" opacity=".86"/>
 <path d="M65 66C55 62 36 60 38 54c1-2 11-5 15-4-17 4-6 8 9 11-10-4-15-9-4-10 5-.7 7 2 7 2s4-4 12-2c7 2 1 6-9 10 13-3 22-7 10-11 24 4 10 10-13 16Z" fill="#FFF2C6"/>
 <path d="M39 41c9-11-12-13 1-28M64 45C81 26 43 25 71 3M87 38c12-13-7-13 3-24" stroke="url(#spark)" stroke-width="4" stroke-linecap="round"/>
</svg>
"""#.utf8))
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
