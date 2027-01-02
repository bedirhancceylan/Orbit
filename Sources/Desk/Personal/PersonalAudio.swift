import SwiftUI

extension Tile {
    var personalVolume:Binding<Double> {
        Binding(get: {
            min(100,max(0,Double(self.options["pVolume"] ?? "") ?? Double(PersonalSamples.audio.2)))
        },set: { self.options["pVolume"] = String(Int(min(100,max(0,$0)).rounded())) })
    }
}

extension View {
    /// Lays a panel out in the points of its card, where the shared sizes of text and distances mean what they say.
    /// The sheet of a panel is smaller and grows with everything on it.
    func inCardPoints(_ size: WidgetSize) -> some View {
        frame(width: size.size.width, height: size.size.height).scaleEffect(1 / WidgetSize.sheetZoom)
            .frame(width: size.sheet.width, height: size.sheet.height)
    }
}

/// What the Mac plays through, how loud it is, and a bar that changes it after a permission.
struct PersonalAudio: View {
    @ObservedObject var tile: Tile
    @ObservedObject private var session: PersonalOutputSession
    @State private var client = UUID()
    @State private var visible = false
    @Environment(\.accessibilityReduceMotion) private var reduced
    init(tile: Tile) { self.tile = tile; session = tile.outputSession }

    private func level(_ device: PersonalOutput?) -> Binding<Double> {
        if tile.isPreview { return tile.personalVolume }
        return Binding(get: { device?.level ?? 0 }, set: { value in
            guard tile.outputLive, let device else { return }
            session.move(value, from: device)
        })
    }

    private func hint(_ canAdjust: Bool, _ fixed: Bool) -> String {
        canAdjust ? orbitText("Mac çıkış sesi", "Mac output volume") :
            fixed ? orbitText("Bu aygıt ses ayarını desteklemiyor", "This output has no volume control") :
            orbitText("Kart ayarlarından ses denetimine izin ver", "Enable control in card settings")
    }

    @ViewBuilder private func readout(_ value: Int, volume: Binding<Double>, device: PersonalOutput?, run: Double) -> some View {
        let fixed = !tile.isPreview && device?.writable == nil, canAdjust = tile.isPreview || !fixed && session.authorized
        let hint = hint(canAdjust, fixed), quiet = device?.muted == true ? orbitText(", sessiz", ", muted") : ""
        HStack(alignment: .center, spacing: 8) {
            CardNumber(run: run, value: Double(value), unit: "%", unitFirst: !OrbitFormat.current.english) { OrbitFormat.current.number($0) }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(orbitText("Ses seviyesi", "Volume") + " " + OrbitFormat.current.percent(Double(value)) + quiet)
            if !canAdjust {
                Image(systemName: "lock.fill").font(.system(size: 12, weight: .medium)).foregroundStyle(InkColor.hex(CardLook.faint))
                    .accessibilityLabel(orbitText("Ses denetimi kilitli", "Volume control locked") + ". " + hint).help(hint)
            }
        }
        if fixed {
            // A bar that can never move gives no reason. The words need no pointer.
            Text(orbitText("Ses denetimi yok", "No volume control")).cardText(.note).frame(height: VolumeWay.knob).padding(.top, 10).help(hint)
        } else {
            VolumeBar(level: volume, live: !tile.isPreview, enabled: canAdjust, label: orbitText("Mac ses seviyesi", "Mac volume"),
                      owner: AnyHashable(device?.id), run: run, wheel: true)
                .padding(.top, 10).help(hint)
        }
    }

    var body: some View {
        let live = tile.outputLive, device = live ? session.output : nil, known = tile.isPreview || device != nil
        let volume = level(device), value = Int(volume.wrappedValue)
        let fallback = session.sampled ? orbitText("Çıkış yok", "No output") : orbitText("Okunuyor…", "Reading…")
        let name = tile.isPreview ? PersonalSamples.audio.0 : (live ? (device?.title ?? fallback) : orbitText("Ses çıkışı", "Audio output"))
        let transport = tile.isPreview ? PersonalSamples.audio.1 : (device?.transport ?? "Core Audio")
        let icon = known ? OutputGauge.Device(name: name, transport: transport) : .unavailable
        Arriving(ready: known) { run in
            HStack(spacing: 16) {
                OutputGauge(device: icon, percent: Double(value), run: run, muted: device?.muted == true)
                    .animation(VolumeWay.pace(after: NSApp?.currentEvent?.type, reduced: reduced), value: value)
                    // A card that is seen again shows its level at once. Only the first reading arrives.
                    .id(known)
                    .scaleEffect(120 / 88).frame(width: 120, height: 120)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: name).cardText(.title, minimum: 1).truncationMode(.middle).help(name)
                    Text(verbatim: device?.way ?? transport).cardText(.label)
                    Spacer(minLength: 0)
                    if !tile.isPreview && !live {
                        Button { tile.setOutputLive(true) } label: {
                            Text(orbitText("Bu Mac’i kullan", "Use this Mac")).cardText(.label, InkColor.hex(CardLook.onAccent)).padding(.horizontal, 14)
                                .frame(height: 36).background(InkColor.hex(CardLook.accent), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }.buttonStyle(CardPress())
                    } else if live && device?.level == nil {
                        Text(device == nil ? "–" : orbitText("Ses denetimi yok", "No volume control")).cardText(.label)
                    } else {
                        readout(value, volume: volume, device: device, run: run)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.cardInset()
        }
        .inCardPoints(.wide)
        .background { if live { MeterVisibility(visible: $visible) } }
        .onChange(of: live && visible, initial: true) { _, active in session.display(client, live: active) }
        .onDisappear { session.close(client) }
    }
}
