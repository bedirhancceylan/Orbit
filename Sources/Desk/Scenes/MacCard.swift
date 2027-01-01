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
                SceneHeader(title: tile.title, over: over, knobs: knobs)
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

/// The charge as a number, a state with the time that is left, and a bar.
struct MacCharge: View {
    let power: MacPower
    private var ink: Color {
        switch power.tone {
        case .good: return WorkInk.mint
        case .plain: return WorkInk.white
        case .low: return WorkInk.ember
        case .quiet: return WorkInk.gray
        }
    }
    /// A plain charge is a neutral measure.
    private var fill: Color { power.tone == .plain ? WorkInk.ice : ink }

    var body: some View {
        Group {
            if power.battery { charge } else { sentence }
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(power.spoken)
    }

    private var charge: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 0) {
                Text(verbatim: power.value).clockType(40, WorkInk.white, .semibold, minimum: 0.7).workReading(power.value)
                    .frame(width: 136, height: 46, alignment: .leading)
                VStack(alignment: .trailing, spacing: 2) {
                    HStack(spacing: 5) {
                        if let symbol = power.symbol { Image(systemName: symbol).font(.system(size: 13, weight: .semibold)) }
                        Text(verbatim: power.state).font(.system(size: 15, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                    }.foregroundStyle(ink).frame(height: 20)
                    Text(verbatim: power.detail).workType(13, WorkInk.gray, minimum: 0.85).monospacedDigit().workReading(power.detail).frame(height: 18)
                }.padding(.top, 2).frame(width: 152, alignment: .trailing).workChange(power.tone)
            }
            Spacer(minLength: 0)
            Capsule().fill(WorkInk.track)
                .overlay(alignment: .leading) {
                    if let level = power.level, level > 0 { Capsule().fill(fill).frame(width: CGFloat(max(8, 288 * level))) }
                }
                .frame(height: 8).clipShape(Capsule()).padding(.bottom, 8).workChange(power.level)
        }
    }

    private var sentence: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: power.value).clockType(28, WorkInk.white, .semibold, minimum: 1).frame(height: 34)
            Text(verbatim: power.detail).workType(13, WorkInk.gray)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
