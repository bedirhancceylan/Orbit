import SwiftUI

extension Tile {
    var personalVolume:Binding<Double> {
        Binding(get: {
            min(100,max(0,Double(self.options["pVolume"] ?? "") ?? Double(PersonalSamples.audio.2)))
        },set: { self.options["pVolume"] = String(Int(min(100,max(0,$0)).rounded())) })
    }
}

struct PersonalAudio:View {
    @ObservedObject var tile:Tile
    @ObservedObject private var session:PersonalOutputSession
    @State private var client = UUID()
    @State private var visible = false
    init(tile:Tile) { self.tile = tile; session = tile.outputSession }

    private func level(_ device:PersonalOutput?) -> Binding<Double> {
        if tile.isPreview {return tile.personalVolume}
        return Binding(get:{ device?.level ?? 0 },set:{ value in
            guard tile.outputLive,let device else { return }
            session.move(value,from:device)
        })
    }

    @Environment(\.accessibilityReduceMotion) private var reduced

    private func readout(_ value: Int, volume: Binding<Double>, canAdjust: Bool, fixed: Bool) -> some View {
        let number = orbitText("%\(value)", "\(value)%")
        let hint = canAdjust ? orbitText("Mac çıkış sesi", "Mac output volume") :
            fixed ? orbitText("Bu aygıt ses ayarını desteklemiyor", "This output has no volume control") :
            orbitText("Kart ayarlarından ses denetimine izin ver", "Enable control in card settings")
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Text(verbatim: number)
                    .font(.system(size: 23, weight: .semibold, design: .rounded)).monospacedDigit()
                    .contentTransition(reduced ? .identity : .numericText(value: Double(value)))
                    .accessibilityLabel(orbitText("Ses seviyesi", "Volume") + " " + number)
                if !canAdjust && !tile.isPreview {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .accessibilityLabel(orbitText("Ses denetimi kilitli", "Volume control locked") + ". " + hint)
                        .help(hint)
                }
            }.frame(height: 27)
            if tile.isPreview {
                // ImageRenderer does not draw AppKit views. A static gauge keeps
                // the preview independent of the system output and its controls.
                GeometryReader { view in
                    let travel = max(0, view.size.width - 12)
                    let x = travel * Double(value) / 100
                    ZStack(alignment: .leading) {
                        Capsule().fill(.white.opacity(0.29)).frame(width: travel, height: 3.6).offset(x: 6)
                        Capsule().fill(Color.rgb(0xffa9bf)).frame(width: x, height: 3.6).offset(x: 6)
                        Circle().fill(.white).frame(width: 12, height: 12).offset(x: x)
                    }
                    .frame(height: 24)
                }.frame(width: 126, height: 24).accessibilityHidden(true)
            } else if fixed {
                // A slider that can never move gives no reason. The words need no pointer.
                Text(orbitText("Ses denetimi yok", "No volume control"))
                    .font(.system(size: 12, weight: .medium)).opacity(0.83).frame(height: 24).help(hint)
            } else {
                PersonalSlider(value: volume, live: true, enabled: canAdjust)
                    .frame(width: 126, height: 24).help(hint)
            }
        }
    }

    var body: some View {
        let live = tile.outputLive
        let device = live ? session.output : nil
        let volume = level(device)
        let value = Int(volume.wrappedValue)
        let canAdjust = live && device?.writable != nil && session.authorized
        let fallback = session.sampled ? orbitText("Çıkış yok", "No output") : orbitText("Okunuyor…", "Reading…")
        let name = tile.isPreview ? PersonalSamples.audio.0 :
            (live ? (device?.title ?? fallback) : orbitText("Ses çıkışı", "Audio output"))
        let transport = tile.isPreview ? PersonalSamples.audio.1 : (device?.transport ?? "Core Audio")
        let icon = tile.isPreview || device != nil
            ? OutputGauge.Device(name: name, transport: transport) : .unavailable
        return HStack(spacing: 11) {
            OutputGauge(device: icon, percent: Double(value))
                .animation(reduced || canAdjust ? nil : .easeOut(duration: 0.17), value: value)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: name).font(.system(size: 15.5, weight: .semibold))
                    .lineLimit(1).truncationMode(.middle).help(name)
                Text(verbatim: transport).font(.system(size: 12.5, weight: .medium)).opacity(0.8)
                if !tile.isPreview && !live {
                    Button { tile.setOutputLive(true) } label: {
                        Text(orbitText("Bu Mac’i kullan", "Use this Mac"))
                            .font(.system(size: 12, weight: .semibold)).padding(.horizontal, 11)
                            .frame(height: 27).foregroundStyle(Color.rgb(0x251426))
                            .background(Color.rgb(0xffc1df), in: Capsule())
                    }
                    .buttonStyle(UtilityButtonStyle()).padding(.top, 6)
                } else if live && device?.level == nil {
                    Text(device == nil ? "–" : orbitText("Ses denetimi yok", "No volume control"))
                        .font(.system(size: 12, weight: .medium)).opacity(0.83)
                        .lineLimit(2).padding(.top, 6)
                } else {
                    readout(value, volume: volume, canAdjust: canAdjust, fixed: live && device?.writable == nil).padding(.top, 3)
                }
            }.frame(width: 128, alignment: .leading)
        }
        .frame(width:WidgetSize.wide.sheet.width,height:WidgetSize.wide.sheet.height)
        .background { if live { MeterVisibility(visible: $visible) } }
        .onChange(of: live && visible, initial: true) { _, active in session.display(client, live: active) }
        .onDisappear { session.display(client, live: false) }
    }
}

/// Only direct control events can write through the binding. Rendering a fresh
/// Core Audio snapshot updates the slider without triggering its action.
private struct PersonalSlider: NSViewRepresentable {
    @Binding var value:Double
    var live:Bool
    var enabled:Bool
    func makeNSView(context:Context) -> PersonalKnob {
        let slider = PersonalKnob(frame:.init(x:0,y:0,width:96,height:24))
        slider.minValue = 0; slider.maxValue = 100

        slider.target = slider; slider.action = #selector(PersonalKnob.changed)
        return slider
    }
    func updateNSView(_ view:PersonalKnob, context:Context) {
        view.isEnabled = enabled
        view.live = live
        view.setAccessibilityLabel(live ? orbitText("Mac ses seviyesi","Mac volume") : orbitText("Örnek ses seviyesi","Sample volume"))
        view.binding = enabled ? $value : nil
        view.doubleValue = value
        view.needsDisplay = true
    }
}

private final class PersonalKnob:DeskSlider {
    var binding:Binding<Double>?
    var live = false
    override var acceptsFirstResponder:Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func draw(_ dirtyRect:NSRect) {
        let w = max(1,bounds.width - 12), center = 6 + w*doubleValue/100
        let track = CGRect(x:6,y:bounds.midY-1.8,width:w,height:3.6)
        NSColor.white.withAlphaComponent(0.29).setFill()
        NSBezierPath(roundedRect:track,xRadius:1.8,yRadius:1.8).fill()
        NSColor(srgbRed:1,green:0.66,blue:0.75,alpha:0.95).setFill()
        NSBezierPath(roundedRect:.init(x:6,y:track.minY,width:max(0,center-6),height:track.height),xRadius:1.8,yRadius:1.8).fill()
        NSColor.white.setFill()
        NSBezierPath(ovalIn:CGRect(x:center-6,y:bounds.midY-6,width:12,height:12)).fill()
    }
    @objc func changed() {
        guard isEnabled else { return }
        binding?.wrappedValue = doubleValue
        needsDisplay = true
    }
    func move(_ value:Double) {
        guard isEnabled,value.isFinite else { return }
        doubleValue = min(100,max(0,value.rounded()))
        changed()
    }
    private func follow(_ event:NSEvent) {
        let point = convert(event.locationInWindow,from:nil)
        move((point.x-6)/max(1,bounds.width-12)*100)
    }
    override func mouseDown(with event:NSEvent) { window?.makeFirstResponder(self); follow(event) }
    override func mouseDragged(with event:NSEvent) { follow(event) }
    override func scrollWheel(with event:NSEvent) {
        if live && (window?.firstResponder !== self || !event.momentumPhase.isEmpty) { nextResponder?.scrollWheel(with:event); return }
        let delta = event.scrollingDeltaY != 0 ? event.scrollingDeltaY : event.scrollingDeltaX
        if delta != 0 { move(doubleValue + (delta > 0 ? 1 : -1)*max(1,min(6,abs(delta)))) }
    }
    override func keyDown(with event:NSEvent) {
        switch event.keyCode {
        case 123,125: move(doubleValue-1)
        case 124,126: move(doubleValue+1)
        default: super.keyDown(with:event)
        }
    }
}
