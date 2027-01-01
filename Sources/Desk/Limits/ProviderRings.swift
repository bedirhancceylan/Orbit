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
        let week=windows.firstIndex{$0.minutes==10080 && $0.scope==nil}.map{firstIndex+$0}
            ?? (unmeasured?.minutes == 10080 ? unmeasured?.index:nil)
        guard let week else{return nil}
        return presentation(at:date).first{$0.id==week}
    }
    /// The current session, or the shorter period of a provider without one.
    func session(at date:Date)->LimitWindowDisplay? {
        guard !isStale(at:date) else{return nil}
        let index=windows.firstIndex{$0.scope == .session}
            ?? windows.firstIndex{$0.scope==nil && ($0.minutes.map{$0<10080} ?? false)}
        guard let index else{return nil}
        return presentation(at:date).first{$0.id==firstIndex+index}
    }
    /// The card with bars has room for three meters. Keep the session and the
    /// week, then the model-specific limit that is closest to running out.
    /// Each keeps its place. A period that runs out turns red where it stands.
    func featured(at date:Date)->[LimitWindowDisplay] {
        let rows=presentation(at:date).sorted {$0.id<$1.id}
        guard rows.count>3 else{return rows}
        let named=Set(windows.indices.filter{if case .named = windows[$0].scope {return true};return false}.map{firstIndex+$0})
        let plain=rows.filter{!named.contains($0.id)}.prefix(3)
        let scoped=rows.filter{named.contains($0.id)}.sorted{($0.remaining ?? 100)<($1.remaining ?? 100)}.prefix(3-plain.count)
        let shown=Set((plain+scoped).map(\.id))
        return rows.filter{shown.contains($0.id)}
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

/// What one ring may show. A browser destination has no entry here and never
/// inherits a percentage, a failure or a reset of the other provider.
struct LimitRingData {
    var weekly: LimitWindowDisplay?
    var session: LimitWindowDisplay?
    var actionTitle: String?
    var retry: String?
    var measured: Date?
    var busy = false

    func current(at date: Date) -> Bool {
        guard actionTitle == nil else { return false }
        guard let measured else { return true }
        return LimitReading.holds(measured, at: date)
    }
}

struct PairedLimits: View {
    let providers: [LimitProvider]
    let data: [LimitProvider: LimitRingData]
    let live: Bool
    let select: (LimitProvider) -> Void
    var date: Date = .now
    var browserFailure: LimitProvider?
    var time: Double = 0.65
    /// The rings were on the card before. The way back to them is no second arrival.
    var returned = false
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var hovered: LimitProvider?

    private func weekly(_ provider: LimitProvider) -> LimitWindowDisplay? {
        guard provider.live, let entry = data[provider], entry.current(at: date) else { return nil }
        return entry.weekly
    }

    /// The shorter allowance of the same reading, on the last line under the ring.
    private func session(_ provider: LimitProvider) -> String? {
        guard provider.live, let entry = data[provider], entry.current(at: date) else { return nil }
        return Self.brief(entry.session)
    }
    static func brief(_ window: LimitWindowDisplay?) -> String? {
        guard let window, !window.refreshing, LimitWindowDisplay.left(window.remaining) != nil else { return nil }
        return window.label + " " + window.percentage
    }
    /// The rings stand 150 points apart.
    static let captionWidth: CGFloat = 148

    var rings: [QuotaRing] {
        LimitProvider.ringOrder(providers).map { provider in
            let value = weekly(provider)
            return QuotaRing(provider: provider, fraction: value.flatMap { LimitGauge.fraction($0) }, slot: 0,
                             name: "weekly", reset: value?.reset, busy: data[provider]?.busy == true)
        }
    }

    private func period(_ provider: LimitProvider) -> String {
        switch provider {
        case .codex, .claude: return orbitText("Hafta", "Week")
        case .cursor: return orbitText("Harcama", "Spending")
        case .copilot: return orbitText("Kredi", "Credits")
        }
    }

    private func action(_ provider: LimitProvider) -> String? {
        if browserFailure == provider { return orbitText("Tekrar dene", "Try again") }
        if provider.live { return data[provider]?.actionTitle }
        return orbitText("Web’de aç", "Open in browser")
    }

    private func reading(_ provider: LimitProvider) -> String {
        if let action = action(provider) {
            if browserFailure == provider { return orbitText("Tarayıcı açılamadı, ", "Couldn’t open browser, ") + action }
            return action
        }
        let value = weekly(provider)
        if value?.refreshing == true { return orbitText("Yenileniyor", "Refreshing") }
        let percentage = value?.percentage ?? "—"
        let amount = percentage == "—" ? orbitText("Ölçüm yok", "No reading") : percentage
        return [amount, value?.renewal, session(provider), data[provider]?.retry].compactMap { $0 }.joined(separator: ", ")
    }

    private func label(_ provider: LimitProvider) -> String {
        switch provider {
        case .codex: return orbitText("Chat (Codex) haftalık kalan hak", "Chat (Codex) weekly allowance remaining")
        case .claude: return orbitText("Claude haftalık kalan hak", "Claude weekly allowance remaining")
        default: return provider.name + ", " + period(provider)
        }
    }

    private func symbol(_ provider: LimitProvider, _ action: String) -> String {
        if browserFailure == provider { return "arrow.clockwise" }
        if !provider.live || action == LimitProvider.usageAction { return "arrow.up.right" }
        return action == LimitProvider.installAction ? "arrow.down.circle" : "person.crop.circle"
    }

    /// Middle and side of a vessel. It begins at the inset of the card, and the last line under it ends there.
    static let middle: CGFloat = 60, side: CGFloat = 80

    /// Under the name: which period it is and how long it lasts, or what there is to do. The pointer brings the moment of
    /// the reset and the share that is gone to the same two places, so nothing ever lies over the number.
    private func lines(_ provider: LimitProvider, over: Bool) -> [(text: String, color: Color?)] {
        let value = weekly(provider), entry = data[provider]
        if let action = action(provider) { return [(action, InkColor.mint)] }
        if over { return [value?.renewal.map { orbitText("Yenilenir ", "Resets ") + $0.replacingOccurrences(of: " · ", with: " ") }, QuotaDetail.used(value?.remaining)]
            .compactMap { $0 }.map { ($0, nil) } }
        let first: (String, Color?)
        if let retry = entry?.retry { first = (retry, InkColor.hex(CardLook.caution)) }
        else if value?.refreshing == true { first = (orbitText("Yenileniyor", "Refreshing"), nil) }
        else { first = ([period(provider), LimitClock.span(until: value?.reset, at: date)].compactMap { $0 }.joined(separator: " · "), nil) }
        return [first] + (session(provider).map { [($0, nil)] } ?? [])
    }

    /// Only the number stands in the vessel. It counts up with the first reading and rolls to every later one.
    private func number(_ provider: LimitProvider) -> some View {
        // Around all three, so a reading that was gone for a while does not count up again.
        Arriving(ready: action(provider) == nil && weekly(provider).flatMap { LimitGauge.fraction($0) } != nil) { run in
            if let action = action(provider) {
                Image(systemName: symbol(provider, action)).font(.system(size: 20, weight: .medium)).foregroundStyle(provider.ringTint)
            } else if let value = weekly(provider), let left = value.remaining, let level = LimitGauge.fraction(value) {
                CardNumber(run: returned ? 1 : run, value: left, unit: "%", unitFirst: !OrbitFormat.current.english, role: .figure,
                           color: QuotaPalette.alarm(level).map(InkColor.hex), quiet: InkColor.hex(CardLook.text).opacity(0.8)) { shown in
                    LimitWindowDisplay.percentage(shown == left ? left : shown.rounded()).filter { $0 != "%" && !$0.isWhitespace }
                }
            } else {
                Text("—").cardText(.figure, InkColor.hex(CardLook.faint))
            }
        }
    }

    @ViewBuilder private func content(_ provider: LimitProvider) -> some View {
        let value = weekly(provider), entry = data[provider]
        let over = hovered == provider && value?.remaining != nil && value?.refreshing != true && action(provider) == nil
        let rows = lines(provider, over: over)
        let help = [label(provider), reading(provider), entry?.measured.map { LimitClock.age($0, at: date) }]
            .compactMap { $0 }.joined(separator: " · ")
        QuotaButton(ring: Self.side + 6, top: Self.middle - Self.side / 2 - 3) { select(provider) } label: {
            ZStack {
                number(provider).frame(width: Self.side - 8).position(x: 66, y: Self.middle)
                Text(provider.ringName).cardText(.title).frame(width: Self.captionWidth).position(x: 66, y: 111)
                ForEach(rows.indices, id: \.self) { i in
                    Text(rows[i].text).cardText(.note, rows[i].color, minimum: 0.73).contentTransition(.number)
                        .frame(width: Self.captionWidth).position(x: 66, y: 127.5 + 16 * CGFloat(i))
                }
            }
            .frame(width: 132, height: 160).contentShape(Rectangle())
        }
        .onHover { inside in
            guard live else { return }
            withAnimation(CardLook.motion(.press, reduced: reduced)) {
                if inside { hovered = provider } else if hovered == provider { hovered = nil }
            }
        }
        .disabled(entry?.retry != nil)
        .accessibilityLabel(Text(verbatim: label(provider)))
        .accessibilityValue(Text(verbatim: reading(provider)))
        .accessibilityIdentifier("limits.ring." + provider.rawValue)
        .help(help)
    }

    var body: some View {
        let gauges = rings
        ZStack {
            InkColor.black
            QuotaWater(rings: gauges, y: Self.middle, time: time, live: live && !reduced, zoom: Self.side / 112, fills: !returned).equatable()
            ForEach(Array(gauges.enumerated()), id: \.element.provider) { index, gauge in
                content(gauge.provider)
                    .position(x: QuotaRing.center(index, count: providers.count), y: 80)
            }
        }
        .frame(width: 320, height: 168)
        .lineLimit(1).foregroundStyle(InkColor.white)
    }
}

/// Include both rings in the normal Tab loop, including on Macs where
/// Full Keyboard Access is off. Focus follows the circular hit target.
struct QuotaButton<Label: View>: View {
    /// The mark of the keyboard around the circle.
    var ring: CGFloat = 118, top: CGFloat = 7
    let action: () -> Void
    @ViewBuilder let label: () -> Label
    @FocusState private var focused: Bool
    /// Only the keyboard brings the ring. A panel gives its first control the focus by itself.
    @State private var marked = false

    var body: some View {
        Button(action: action, label: label)
            .buttonStyle(CardPress())
            .focusable(true, interactions: .edit)
            .focusEffectDisabled()
            .focused($focused)
            .keyboardMark($marked, focused: focused)
            .overlay(alignment: .top) {
                if marked {
                    Circle().stroke(InkColor.white, lineWidth: 1.5)
                        .frame(width: ring, height: ring).padding(.top, top)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .onKeyPress(keys: [.return, .space]) { _ in
                marked = true
                action()
                return .handled
            }
    }
}

extension LimitProvider {
    static func ringOrder(_ values: [LimitProvider]) -> [LimitProvider] {
        values == [.claude, .codex] ? [.codex, .claude] : values
    }
    /// Beside Claude it is the chat that people know. Codex is the program that reports it.
    var ringName: String { self == .codex ? "Chat" : name }

    var ringTint:Color {
        switch self {
        case .codex:return InkColor.hex(0xf58ca6)
        case .claude:return InkColor.hex(0xffae8b)
        case .cursor:return InkColor.hex(0xc5a7ff)
        case .copilot:return InkColor.mint
        }
    }
}
