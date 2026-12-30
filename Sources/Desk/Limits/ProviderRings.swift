import SwiftUI

extension Tile {
    var alternateLimit:LimitProvider? {
        get {
            guard let raw=options["limitsSecond"], let other=LimitProvider(rawValue:raw), other != limitProvider else{return nil}
            return other
        }
        set { options["limitsSecond"] = newValue == limitProvider ? nil:newValue?.rawValue }
    }
    var ringProviders:[LimitProvider] {
        guard let other=alternateLimit else{return [limitProvider]}
        return LimitProvider.ringOrder([limitProvider,other])
    }
    func chooseFirstLimit(_ value:LimitProvider) {
        let second=alternateLimit
        let previous=limitProvider
        limitProvider=value
        alternateLimit = second == value ? previous:second
    }
}

extension LimitReading {
    func weekly(at date:Date)->LimitWindowDisplay? {
        guard !isStale(at:date) else{return nil}
        let week=windows.firstIndex{$0.minutes==10080}.map{firstIndex+$0}
            ?? (unmeasured?.minutes == 10080 ? unmeasured?.index:nil)
        guard let week else{return nil}
        return presentation(at:date).first{$0.id==week}
    }
}

struct RingSelection:View {
    @ObservedObject var tile:Tile
    var body:some View {
        Picker(orbitText("Sağlayıcı","Provider"),selection:Binding(get:{tile.limitProvider},set:tile.chooseFirstLimit)) {
            ForEach(LimitProvider.allCases) { Text($0.name).tag($0) }
        }
        Picker(orbitText("İkinci sağlayıcı","Second provider"),selection:$tile.alternateLimit) {
            Text(orbitText("Yok","None")).tag(nil as LimitProvider?)
            ForEach(LimitProvider.allCases.filter{$0 != tile.limitProvider}) { Text($0.name).tag(Optional($0)) }
        }
    }
}

/// A browser destination never inherits the other provider's percentage.
struct PairedLimits: View {
    let providers: [LimitProvider]
    let weekly: LimitWindowDisplay?
    let actionTitle: String?
    let live: Bool
    let select: (LimitProvider) -> Void
    var date: Date = .now
    var retry: String?
    var measured: Date?
    var browserFailure: LimitProvider?
    var time: Double = 0.65
    @Environment(\.accessibilityReduceMotion) private var reduced

    private var value: LimitWindowDisplay? {
        guard actionTitle == nil, let weekly else { return nil }
        if let measured, date < measured || date.timeIntervalSince(measured) >= 900 { return nil }
        return weekly
    }

    var rings: [QuotaRing] {
        let fraction = value.flatMap { LimitGauge.fraction($0) }
        return LimitProvider.ringOrder(providers).map { provider in
            QuotaRing(provider: provider, fraction: fraction, slot: 0, name: "weekly", reset: value?.reset)
        }
    }

    private func period(_ provider: LimitProvider) -> String {
        switch provider {
        case .codex, .claude: return orbitText("Haftalık", "Weekly")
        case .cursor: return orbitText("Harcama", "Spending")
        case .copilot: return orbitText("Kredi", "Credits")
        }
    }

    private func action(_ provider: LimitProvider) -> String? {
        if browserFailure == provider { return orbitText("Tekrar dene", "Try again") }
        if provider == .codex { return actionTitle }
        return orbitText("Web’de aç", "Open in browser")
    }

    private func reading(_ provider: LimitProvider) -> String {
        if let action = action(provider) {
            if browserFailure == provider { return orbitText("Tarayıcı açılamadı, ", "Couldn’t open browser, ") + action }
            return action
        }
        if value?.refreshing == true { return orbitText("Yenileniyor", "Refreshing") }
        let percentage = value?.percentage ?? "—"
        let amount = percentage == "—" ? orbitText("Ölçüm yok", "No reading") : percentage
        return [amount, value?.renewal, retry].compactMap { $0 }.joined(separator: ", ")
    }

    @ViewBuilder private func content(_ provider: LimitProvider) -> some View {
        let tint = provider.ringTint
        let codex = provider == .codex
        let caption = period(provider)
        let name = codex ? "Chat" : provider.name
        let label = codex ? orbitText("Codex haftalık kalan hak", "Codex weekly allowance remaining") : name + ", " + caption
        let help = [label, reading(provider), codex ? measured.map { LimitClock.age($0, at: date) } : nil]
            .compactMap { $0 }.joined(separator: " · ")
        QuotaButton { select(provider) } label: {
            ZStack {
                if codex { QuotaLegibility(heading: true).position(x: 66, y: 66) }
                Text(caption).font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(codex ? InkColor.hex(0xFFADC3) : tint).frame(width: 78).position(x: 66, y: 35)
                if let action = action(provider) {
                    let web = !codex || actionTitle == LimitProvider.usageAction
                    let symbol = browserFailure == provider ? "arrow.clockwise" : web ? "arrow.up.right" : "person.crop.circle"
                    Image(systemName: symbol).font(.system(size: 23, weight: .semibold))
                        .foregroundStyle(tint).position(x: 66, y: 63)
                    Text(action).font(.system(size: 12, weight: .semibold))
                        .frame(width: 88).position(x: 66, y: 86)
                } else if value?.refreshing == true {
                    Text(orbitText("Yenileniyor", "Refreshing")).font(.system(size: 14, weight: .semibold))
                        .frame(width: 94).position(x: 66, y: 68)
                } else {
                    let clock = LimitClock.remaining(until: value?.reset, at: date)
                    Text(value?.percentage ?? "—").font(.system(size: 29, weight: .bold, design: .rounded))
                        .minimumScaleFactor(0.42).frame(width: 94).position(x: 66, y: 59)
                    if let text = retry ?? clock {
                        Text(text).font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(retry == nil ? InkColor.white : InkColor.hex(0xFFEDD8))
                            .frame(width: 88).position(x: 66, y: 88)
                    }
                }
                Text(name).font(.system(size: 15, weight: .bold)).position(x: 66, y: 143)
            }
            .frame(width: 132, height: 160)
            .monospacedDigit().contentShape(Rectangle())
        }
        .disabled(codex && retry != nil)
        .accessibilityLabel(Text(verbatim: label))
        .accessibilityValue(Text(verbatim: reading(provider)))
        .accessibilityIdentifier("limits.ring." + provider.rawValue)
        .help(help)
    }

    var body: some View {
        let gauges = rings
        ZStack {
            InkColor.black
            QuotaWater(rings: gauges, y: 66, time: time, live: live && !reduced).equatable()
            ForEach(Array(gauges.enumerated()), id: \.element.provider) { index, gauge in
                content(gauge.provider)
                    .position(x: QuotaRing.center(index, count: providers.count), y: 80)
            }
        }
        .frame(width: 320, height: 168)
        .lineLimit(1).minimumScaleFactor(0.73).foregroundStyle(InkColor.white)
    }
}

/// Include both rings in the normal Tab loop, including on Macs where
/// Full Keyboard Access is off. Focus follows the circular hit target.
struct QuotaButton<Label: View>: View {
    let action: () -> Void
    @ViewBuilder let label: () -> Label
    @FocusState private var focused: Bool

    var body: some View {
        Button(action: action, label: label)
            .buttonStyle(RingPressStyle())
            .focusable(true, interactions: .edit)
            .focusEffectDisabled()
            .focused($focused)
            .overlay(alignment: .top) {
                if focused {
                    Circle().stroke(InkColor.white, lineWidth: 1.5)
                        .frame(width: 118, height: 118).padding(.top, 7)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .onKeyPress(keys: [.return, .space]) { _ in
                action()
                return .handled
            }
    }
}

private struct RingPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduced

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.78 : 1)
            .scaleEffect(configuration.isPressed && !reduced ? 0.97 : 1)
            .animation(reduced ? nil : .easeOut(duration: 0.13), value: configuration.isPressed)
    }
}

extension LimitProvider {
    static func ringOrder(_ values: [LimitProvider]) -> [LimitProvider] {
        values == [.claude, .codex] ? [.codex, .claude] : values
    }

    var ringTint:Color {
        switch self {
        case .codex:return InkColor.hex(0xf58ca6)
        case .claude:return InkColor.hex(0xffae8b)
        case .cursor:return InkColor.hex(0xc5a7ff)
        case .copilot:return InkColor.mint
        }
    }
}
