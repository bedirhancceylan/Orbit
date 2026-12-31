import SwiftUI

/// How this Mac is connected and its address there, with the traffic of the
/// last seconds below. The address leaves the card only with its copy button.
struct NetworkToolFace: View {
    let frame: NetworkTrafficFrame
    let head: NetworkHeadline
    /// Off for an example, which copies nothing and opens nothing.
    var interactive = false
    /// Forgets a copy when the card shows another address.
    @State private var copied: String?
    @State private var over = false
    @State private var showing = false
    @FocusState private var copying: Bool
    @FocusState private var reading: Bool
    @AppStorage("Orbit.Network.Minute") private var minute = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.workStill) private var still
    @Environment(\.accessibilityDifferentiateWithoutColor) private var apart
    nonisolated static let graph: CGFloat = 30

    init(data: MeterReadings, interactive: Bool = false) {
        frame = data.traffic ?? .warming
        head = NetworkHeadline(status: frame.status, link: frame.link, address: data.localAddress, medium: data.addressMedium)
        self.interactive = interactive
    }

    /// Examples always show the same thirty seconds.
    private var shown: NetworkTrafficFrame { interactive && minute ? frame.extended : frame }
    private var colors: NetworkColors { .init(light: scheme == .light) }

    var body: some View {
        let pair = NetworkRatePair(frame.last, bits: false)
        VStack(alignment: .leading, spacing: 0) {
            connection.frame(height: 18)
            address.frame(height: 38).padding(.top, 2)
            if interactive && frame.hasHistory {
                Button { showing.toggle() } label: { traffic(pair).contentShape(Rectangle()) }
                    .buttonStyle(ClockPressure()).focused($reading).focusEffectDisabled()
                    .overlay {
                        RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(WorkInk.ice, lineWidth: 2)
                            .padding(.horizontal, -6).opacity(reading ? 1 : 0).allowsHitTesting(false)
                    }
                    .help(orbitText("Ayrıntılar", "Details"))
                    .accessibilityLabel(spoken(pair))
                    .accessibilityHint(orbitText("Son 30 veya 60 saniyenin ayrıntılarını göster", "Show details for the last 30 or 60 seconds"))
                    .popover(isPresented: $showing) { NetworkTrafficDetail(frame: shown, bits: false, minute: $minute) }
                    .onDisappear { showing = false }
            } else {
                traffic(pair).accessibilityElement(children: .ignore).accessibilityLabel(spoken(pair))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .contentShape(Rectangle()).onHover { over = $0 }
    }

    /// Without room for both, the name of the connection stays.
    private var connection: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                medium
                Spacer(minLength: 0)
                if let note = head.note { Text(verbatim: note).workType(12, WorkInk.gray, minimum: 1).fixedSize() }
            }
            medium
        }.frame(maxWidth: .infinity, alignment: .leading).help([head.name, head.note].compactMap(\.self).joined(separator: "\n"))
            .accessibilityElement(children: .combine)
    }
    private var medium: some View {
        HStack(spacing: 6) {
            Image(systemName: head.symbol).font(.system(size: 13, weight: .semibold)).foregroundStyle(head.quiet ? WorkInk.gray : colors.down).accessibilityHidden(true)
            Text(verbatim: head.name).workType(13, WorkInk.white, .semibold)
        }
    }

    private var address: some View {
        HStack(spacing: 6) {
            Text(verbatim: head.value).clockType(28, head.quiet ? WorkInk.gray : WorkInk.white, minimum: 0.8).workReading(head.value, numeric: false)
                .frame(maxWidth: .infinity, alignment: .leading)
            if head.copies {
                let done = copied == head.value
                WorkButton(done ? orbitText("Kopyalandı", "Copied") : orbitText("Adresi kopyala", "Copy address"), symbol: done ? "checkmark" : "doc.on.doc",
                           iconOnly: true, size: .regular, action: copy)
                    .focused($copying)
                    // Never quite gone, so the keyboard and VoiceOver find it at rest.
                    .opacity(over || copying || done ? 1 : 0.01)
                    .animation(still || reduced ? nil : .easeOut(duration: 0.12), value: over || copying || done)
                    .disabled(!interactive).accessibilityHidden(!interactive)
            }
        }
        .task(id: copied) {
            guard copied != nil else { return }
            try? await Task.sleep(for: .seconds(1.2))
            if !Task.isCancelled { copied = nil }
        }
    }
    private func copy() {
        guard interactive, head.copies else { return }
        NSPasteboard.general.clearContents()
        guard NSPasteboard.general.setString(head.value, forType: .string) else { return }
        copied = head.value
        AccessibilityNotification.Announcement(orbitText("Kopyalandı", "Copied")).post()
    }

    private func traffic(_ pair: NetworkRatePair) -> some View {
        let shown = self.shown
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                rate(pair.down, incoming: true)
                rate(pair.up, incoming: false)
            }.frame(height: 22).padding(.top, 4)
            Group {
                if shown.hasHistory {
                    NetworkHistory(frame: shown, colors: colors, compact: true, cursor: shown.historyEdge, motion: NetworkPlotMotion(shown))
                        .id(shown.window)
                        .animation(shown.revealDuration(live: interactive, reduced: reduced || still).map { .linear(duration: $0) }, value: frame.now)
                } else { Color.clear }
            }.frame(height: Self.graph).padding(.top, 3)
            HStack {
                if shown.hasHistory {
                    Text(orbitText("\(Int(shown.window)) sn önce", "\(Int(shown.window)) s ago"))
                    Spacer(minLength: 6)
                    Text(orbitText("Şimdi", "Now"))
                }
            }.workType(11, WorkInk.gray).monospacedDigit().frame(maxWidth: .infinity).frame(height: 15).padding(.top, 2)
        }
    }

    /// The arrow has the colour of its line, so it is the legend of the curve too.
    private func rate(_ rate: MeterReadings.Rate, incoming: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Image(systemName: incoming ? "arrow.down" : "arrow.up").font(.system(size: 14, weight: .bold)).foregroundStyle(incoming ? colors.down : colors.up).padding(.trailing, 2)
            Text(verbatim: frame.last == nil ? "–" : rate.number).workType(17, WorkInk.white, .semibold).monospacedDigit().workReading(rate.number)
            Text(verbatim: rate.unit).workType(12, WorkInk.gray)
            if apart, !incoming {
                Path { path in
                    path.move(to: .init(x: 0, y: 3))
                    path.addLine(to: .init(x: 18, y: 3))
                }.stroke(colors.up, style: .init(lineWidth: 1.7, lineCap: .round, dash: [4, 3])).frame(width: 18, height: 6).padding(.leading, 4)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func spoken(_ pair: NetworkRatePair) -> String {
        guard frame.last != nil else {
            switch frame.status {
            case .disconnected: return orbitText("Etkin ağ yok", "No active network")
            case .unavailable: return orbitText("Ölçülemedi", "Reading unavailable")
            default: return orbitText("Ölçülüyor…", "Measuring…")
            }
        }
        return orbitText("Alınan", "Received") + " \(pair.down.number) \(pair.down.unit), " + orbitText("Gönderilen", "Sent") + " \(pair.up.number) \(pair.up.unit)"
    }
}
