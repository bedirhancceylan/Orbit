import SwiftUI

/// This is a native slider so DeskPanel can give it the initial click instead
/// of treating a scrub as a widget move. Only mouse-up commits to the player.
struct PlaybackSlider: NSViewRepresentable {
    let track: PersonalMusicTrack
    let value: Double
    let enabled: Bool
    @Binding var preview: Double?
    var tape=false
    let commit: (Double, PlaybackIdentity) -> Void

    func makeNSView(context: Context) -> PlaybackKnob {
        let view = PlaybackKnob(frame: CGRect(x: 0, y: 0, width: 128, height: 18))
        view.minValue = 0
        view.maxValue = 1
        view.target = view
        view.action = #selector(PlaybackKnob.changed)
        view.setAccessibilityLabel(orbitText("Parça konumu", "Playback position"))
        view.toolTip = orbitText("Tıkla veya sürükle · ← / → 5 saniye", "Click or drag · ← / → 5 seconds")
        return view
    }
    func updateNSView(_ view: PlaybackKnob, context: Context) {
        view.tape=tape
        view.isEnabled = enabled
        view.identity = track.identity
        view.valuePreview = $preview
        view.commit = commit
        if !view.scrubbing { view.doubleValue = value }
        view.needsDisplay = true
    }
}

final class PlaybackKnob: DeskSlider {
    var tape=false
    var identity: PlaybackIdentity? {
        didSet { if identity != oldValue { pressed = nil } }
    }
    var valuePreview: Binding<Double?>?
    var commit: ((Double, PlaybackIdentity) -> Void)?
    private var pressed: PlaybackIdentity?
    var scrubbing: Bool { pressed != nil }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        let radius: CGFloat = scrubbing ? 5 : 3.4
        let w = max(1, bounds.width - 10), x = 5 + w * doubleValue
        let bar = CGRect(x: 5, y: bounds.midY - 2, width: w, height: 4)
        NSColor.white.withAlphaComponent(0.28).setFill()
        NSBezierPath(roundedRect: bar, xRadius: 2, yRadius: 2).fill()
        let accent=tape ? NSColor(red:1,green:128/255,blue:114/255,alpha:1):NSColor(red:1,green:175/255,blue:145/255,alpha:1)
        accent.withAlphaComponent(isEnabled ? 1:0.6).setFill()
        NSBezierPath(roundedRect: CGRect(x: 5, y: bar.minY, width: max(0, x-5), height: 4),
                     xRadius: 2, yRadius: 2).fill()
        NSColor.white.withAlphaComponent(isEnabled ? 1:0.6).setFill()
        NSBezierPath(ovalIn: CGRect(x: x-radius, y: bounds.midY-radius, width: 2*radius, height: 2*radius)).fill()
    }

    static func fraction(x: CGFloat, width: CGFloat) -> Double {
        min(1, max(0, (x-5)/max(1,width-10)))
    }
    private func follow(_ event: NSEvent) {
        guard scrubbing, isEnabled else { return }
        let point = convert(event.locationInWindow, from: nil)
        doubleValue = Self.fraction(x: point.x, width: bounds.width)
        valuePreview?.wrappedValue = doubleValue
        needsDisplay = true
    }
    override func mouseDown(with event: NSEvent) {
        guard isEnabled else { return }
        window?.makeFirstResponder(self)
        pressed = identity
        follow(event)
    }
    override func mouseDragged(with event: NSEvent) { follow(event) }
    override func mouseUp(with event: NSEvent) {
        guard let pressed else { return }
        follow(event)
        self.pressed = nil
        let value = doubleValue
        valuePreview?.wrappedValue = nil
        needsDisplay = true
        if isEnabled, pressed == identity { commit?(value, pressed) }
    }
    override func keyDown(with event: NSEvent) {
        guard isEnabled, let duration = identity?.duration, duration > 0 else { return }
        switch event.keyCode {
        case 123,125: doubleValue = max(0, doubleValue-5/duration)
        case 124,126: doubleValue = min(1, doubleValue+5/duration)
        default: super.keyDown(with: event); return
        }
        changed()
    }
    override func scrollWheel(with event: NSEvent) { nextResponder?.scrollWheel(with: event) }
    @objc func changed() {
        guard isEnabled, let identity else { return }
        commit?(doubleValue, identity)
    }
}

struct PlaybackPosition: View {
    let track: PersonalMusicTrack
    @ObservedObject var player: PersonalMusicSession
    var example=false
    @State private var preview: Double?

    static func clock(_ value: Double) -> String {
        guard value.isFinite, (0...604800).contains(value) else { return "–:––" }
        let time = Int(value)
        return time >= 3600 ? String(format: "%d:%02d:%02d",time/3600,time/60%60,time%60)
                            : String(format: "%d:%02d",time/60,time%60)
    }
    @ViewBuilder private func position(at date: Date) -> some View {
        if let fraction = track.fraction(at: date), let duration = track.duration {
            VStack(spacing: -1) {
                if example {
                    CatalogTrackPosition(value:fraction).frame(height:18)
                } else {
                    PlaybackSlider(track: track, value: fraction, enabled: !player.pending,
                               preview: $preview) { value, identity in
                    player.seek(value, identity: identity)
                    }.frame(height: 18).padding(.horizontal,-5)
                }
                HStack(spacing: 2) {
                    if player.seekRejected {
                        Text(PersonalMusicIssue.seekRejected.title)
                            .foregroundStyle(.yellow).minimumScaleFactor(0.8)
                    } else {
                        Text(Self.clock((preview ?? fraction)*duration))
                        Spacer(minLength: 0)
                        Text(Self.clock(duration))
                    }
                }.font(.system(size: 10, weight: .medium, design: .rounded))
                    .monospacedDigit().opacity(preview == nil ? 0.77 : 1).frame(height: 11)
            }
        } else {
            HStack(spacing: 4) {
                Image(systemName: "waveform")
                Text(orbitText("Süre bilgisi yok","No duration"))
            }.font(.system(size: 10)).opacity(0.75).frame(height: 28)
        }
    }
    var body: some View {
        Group {
            if !example && track.playing && track.duration != nil && track.elapsed != nil {
                TimelineView(.periodic(from: .now, by: 1)) { context in position(at: context.date) }
            } else { position(at: .now) }
        }
        .onChange(of: track.identity) { _,_ in preview = nil }
    }
}
