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
    nonisolated static let graph: CGFloat = 45

    init(data: MeterReadings, interactive: Bool = false) {
        frame = data.traffic ?? .warming
        head = NetworkHeadline(status: frame.status, link: frame.link, address: data.localAddress, medium: data.addressMedium)
        self.interactive = interactive
    }

    /// Examples always show the same thirty seconds.
    private var shown: NetworkTrafficFrame { interactive && minute ? frame.extended : frame }
    private var colors: NetworkColors { .init(light: scheme == .light) }
    private var p: SystemPalette { .init(scheme) }

    var body: some View {
        let pair = NetworkRatePair(frame.last, bits: false)
        VStack(alignment: .leading, spacing: 0) {
            connection.frame(height: 16)
            address.frame(height: 32).padding(.top, 6)
            // Around the button, which comes and goes with the history. A card that is seen again does not arrive a second time.
            Arriving(ready: frame.status != .warming) { run in
                if interactive && frame.hasHistory {
                    Button { showing.toggle() } label: { traffic(pair, run).contentShape(Rectangle()) }
                        .buttonStyle(CardPress()).focused($reading).focusEffectDisabled()
                        .overlay {
                            RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(WorkInk.ice, lineWidth: 2)
                                .padding(.horizontal, -6).opacity(reading ? 1 : 0).allowsHitTesting(false)
                        }
                        .help(NetworkTrafficFace.hint(shown, bits: false, mirrored: false))
                        .accessibilityLabel(spoken(pair))
                        .accessibilityHint(orbitText("Son 30 veya 60 saniyenin ayrıntılarını göster", "Show details for the last 30 or 60 seconds"))
                        .popover(isPresented: $showing) { NetworkTrafficDetail(frame: shown, bits: false, minute: $minute) }
                        .onDisappear { showing = false }
                } else {
                    traffic(pair, run).accessibilityElement(children: .ignore).accessibilityLabel(spoken(pair))
                }
            }
        }
        // The card already leaves 16 points around its content.
        .padding(.horizontal, CardLook.inset - WidgetSize.inset).padding(.top, 1)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .contentShape(Rectangle()).onHover { over = $0 }
    }

    /// Without room for both, the name of the connection stays.
    private var connection: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                medium
                Spacer(minLength: 0)
                if let note = head.note { Text(verbatim: note).cardText(.note, p.faint, minimum: 1).fixedSize() }
            }
            medium
        }.frame(maxWidth: .infinity, alignment: .leading).help([head.name, head.note].compactMap(\.self).joined(separator: "\n"))
            .accessibilityElement(children: .combine)
    }
    private var medium: some View {
        HStack(spacing: 6) {
            Image(systemName: head.symbol).font(.system(size: 12, weight: .medium)).foregroundStyle(p.sub).accessibilityHidden(true)
            Text(verbatim: head.name).cardText(.label, p.sub)
        }
    }

    private var address: some View {
        HStack(spacing: 6) {
            Text(verbatim: head.value).cardText(head.quiet ? .title : .figure, p.text).workReading(head.value, numeric: false)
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

    private func traffic(_ pair: NetworkRatePair, _ run: Double) -> some View {
        let shown = self.shown
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                rate(pair.down, incoming: true)
                rate(pair.up, incoming: false)
            }.frame(height: 18)
            Group {
                if shown.hasHistory {
                    NetworkTraceView(shown: shown, colors: colors, mirrored: false, moving: interactive && !reduced && !still, grown: run > 0)
                } else { Color.clear }
            }.frame(height: Self.graph)
        }.padding(.top, 8)
    }

    /// The arrow has the colour of its line.
    private func rate(_ rate: MeterReadings.Rate, incoming: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Image(systemName: incoming ? "arrow.down" : "arrow.up").font(.system(size: 11, weight: .semibold)).foregroundStyle(incoming ? colors.down : colors.upMark)
            Text(verbatim: frame.last == nil ? "–" : rate.number).cardText(.title, p.text).workReading(rate.number)
            Text(verbatim: rate.unit).cardText(.note, p.sub)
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
