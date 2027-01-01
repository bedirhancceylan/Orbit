import SwiftUI

/// How far the lid of the laptop is tilted, in radians.
enum MacLid {
    static let open = -0.24
    static let closed = 1.53
    static let range = -0.5...1.53

    static func isOpen(_ angle: Double) -> Bool { angle < (open + closed) / 2 }
    static func toggled(_ angle: Double) -> Double { isOpen(angle) ? closed : open }
}

/// The power of this Mac in words. What macOS does not tell stays away. It is
/// never guessed and never shown as zero.
struct MacPower: Equatable {
    enum Tone { case good, plain, low, quiet }
    var value = "—"
    var symbol: String?
    var state = ""
    var detail = ""
    /// Nil leaves the bar empty.
    var level: Double?
    var tone = Tone.quiet
    /// A Mac without a battery has a sentence instead of a level.
    var battery = true
    /// One sentence for VoiceOver.
    var spoken = ""

    /// The first reading takes a moment and needs no sign of its own.
    init() { spoken = orbitText("Pil durumu okunuyor", "Reading the battery") }

    init(_ power: SystemReadings.Power) {
        if power.hasBattery == false {
            value = orbitText("Prizde", "Plugged in")
            detail = orbitText("Bu Mac’te pil yok", "This Mac has no battery")
            tone = .plain
            battery = false
            spoken = value + ", " + detail
            return
        }
        guard let charge = power.level, (0...1).contains(charge) else {
            state = orbitText("Pil bilgisi alınamadı", "Battery unavailable")
            spoken = state
            return
        }
        let format = OrbitFormat.current, percent = Int((charge * 100).rounded())
        value = format.percent(Double(percent))
        level = charge
        tone = .plain
        var rest = ""
        if power.charging {
            symbol = "bolt.fill"
            state = orbitText("Şarj oluyor", "Charging")
            tone = .good
        } else if power.powered {
            symbol = "powerplug.fill"
            state = percent == 100 ? orbitText("Tam dolu", "Fully charged") : orbitText("Adaptöre bağlı", "On power adapter")
            if percent == 100 { tone = .good }
            if let watts = power.adapterWatts {
                detail = orbitText("\(watts) W adaptör", "\(watts) W adapter")
                rest = orbitText("\(watts) watt adaptör", "\(watts) watt adapter")
            }
        } else if power.mood > .calm {
            symbol = "battery.25percent"
            state = orbitText("Düşük pil", "Low battery")
            tone = .low
        } else if power.onBattery {
            symbol = Self.symbol(charge)
            state = orbitText("Pilde", "On battery")
        }
        if let left = power.remainingLabel, let minutes = power.minutes {
            detail = left
            let time = format.spoken(minutes: minutes)
            rest = power.charging ? orbitText("dolmasına \(time)", "\(time) until full") : orbitText("\(time) kaldı", "\(time) left")
        }
        spoken = [orbitText("Pil yüzde \(percent)", "Battery \(percent) percent"), state.lowercased(with: format.locale), rest]
            .filter { !$0.isEmpty }.joined(separator: ", ")
    }

    /// The sign of a battery that is not plugged in.
    static func symbol(_ level: Double) -> String {
        let percent = Int((min(1, max(0, level)) * 100).rounded())
        return percent > 87 ? "battery.100percent" : percent > 62 ? "battery.75percent" : percent > 37 ? "battery.50percent" : "battery.25percent"
    }

    /// The example of the catalog.
    static var example: MacPower {
        var power = SystemReadings.Power()
        power.hasBattery = true
        power.level = 0.74
        power.charging = true
        power.plugged = true
        power.minutes = 48
        return MacPower(power)
    }
}

/// The laptop above, the charge of this Mac below. A click on the picture closes
/// or opens the lid.
struct MacCard: View {
    @ObservedObject var tile: Tile
    let stage: IslandPresentation
    /// The card is in sight and the Mac is awake and unlocked.
    let live: Bool
    /// A fixed reading for pictures.
    var fixed: SystemReadings.Power?
    /// The pointer is on the card.
    @State var over = false
    @State private var angle = IslandPose.front
    @State private var lid = MacLid.open
    @State private var gliding = false
    @State private var reading: SystemReadings.Power?

    var body: some View {
        ZStack(alignment: .topLeading) {
            picture.frame(width: 288, height: 178).padding(.top, 26)
            VStack(alignment: .leading, spacing: 0) {
                SceneHeader(title: tile.title, over: over, knobs: knobs).padding(.horizontal, CardLook.inset - WidgetSize.inset)
                Spacer(minLength: 0)
                MacCharge(power: power).frame(height: 76, alignment: .top)
            }
        }
        .sceneRoom($over)
        .task(id: live) {
            while live, !Task.isCancelled {
                let next = SystemReadings.power()
                reading = next
                guard stage.refreshPower(hasBattery: next.hasBattery) else { return }
                try? await Task.sleep(for: .seconds(30))
            }
        }
    }

    private var power: MacPower {
        if let known = fixed ?? reading { return MacPower(known) }
        return tile.isPreview ? .example : MacPower()
    }

    private var knobs: [SceneKnob] {
        guard stage.showsLid, over || !tile.isPreview else { return [] }
        let tilt = Binding(get: { lid }, set: { next in
            gliding = false
            lid = next
        })
        return [.turn($angle), .init(symbol: "laptopcomputer", label: orbitText("Kapak açısı", "Lid angle"), value: tilt, range: MacLid.range)]
    }

    private func toggleLid() {
        guard !tile.isPreview else { return }
        gliding = true
        lid = MacLid.toggled(lid)
    }

    @ViewBuilder private var picture: some View {
        let scene = SceneStage(tile: tile, stage: stage, pose: .init(angle: angle, lid: lid, gliding: gliding),
                               label: orbitText("Masada bir dizüstü bilgisayar", "A laptop on a desk"), angle: $angle)
        if stage.showsLid {
            let title = MacLid.isOpen(lid) ? orbitText("Kapağı kapat", "Close lid") : orbitText("Kapağı aç", "Open lid")
            scene.accessibilityHidden(true).overlay {
                Button(action: toggleLid) { Color.clear.contentShape(Rectangle()) }
                    .buttonStyle(.plain).help(title).accessibilityLabel(title)
                    .accessibilityAdjustableAction { angle = SceneTurn.turned(angle, by: $0 == .decrement ? -1 : 1) }
                    .workCommands(tile.isPreview ? [] : [WorkCommand(title, "laptopcomputer", action: toggleLid)])
            }
        } else {
            scene
        }
    }
}

/// The charge as a number, a state with the time that is left, and a bar. The number counts up and the bar grows once.
struct MacCharge: View {
    let power: MacPower
    @Environment(\.workStill) private var still
    /// The words stay quiet until the battery needs something.
    private var ink: Color { power.tone == .low ? WorkInk.gold : WorkInk.gray }

    var body: some View {
        Arriving(ready: power.level != nil || !power.battery) { run in
            if power.battery { charge(run) } else { sentence }
        }
        // The card already leaves 16 points around its content.
        .padding(.horizontal, CardLook.inset - WidgetSize.inset).padding(.bottom, CardLook.inset - WidgetSize.inset)
        .accessibilityElement(children: .ignore).accessibilityLabel(power.spoken)
    }

    @ViewBuilder private func number(_ run: Double) -> some View {
        if let level = power.level {
            CardNumber(run: run, value: (level * 100).rounded(), unit: "%", unitFirst: !OrbitFormat.current.english,
                       color: WorkInk.white, quiet: WorkInk.gray) { OrbitFormat.current.number($0) }
        } else { Text(verbatim: power.value).cardText(.hero, WorkInk.gray).frame(height: 44) }
    }
    private var state: some View {
        HStack(spacing: 5) {
            if let symbol = power.symbol { Image(systemName: symbol).font(.system(size: 12, weight: .medium)).foregroundStyle(ink) }
            Text(verbatim: power.state).cardText(.label, ink)
        }
    }
    private func charge(_ run: Double) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                number(run)
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 4) {
                    state
                    Text(verbatim: power.detail).cardText(.note, WorkInk.gray)
                }.padding(.top, 5).animation(CardLook.motion(.change, reduced: still), value: power.tone)
            }
            Spacer(minLength: 0)
            SystemBar(value: power.level, color: power.tone == .low ? WorkInk.gold : WorkInk.mint, height: 8, run: run)
        }
    }

    private var sentence: some View {
        VStack(alignment: .leading, spacing: 4) {
            Spacer(minLength: 0)
            Text(verbatim: power.value).cardText(.figure, WorkInk.white, minimum: 1)
            Text(verbatim: power.detail).cardText(.label, WorkInk.gray)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
