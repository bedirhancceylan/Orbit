import AppKit
import SwiftUI

/// Own the pointer sequence through DeskPanel's native slider routing.
/// The ribbon and thumb are rendered together in TapeDrawing.
final class TapeKnob: DeskSlider {
    var song: PlaybackIdentity? {
        didSet { if oldValue != song {pressed=nil} }
    }
    /// What the knob last said. Every frame brings a new position, but only a second or another language new words.
    private var spoken: [String]=[]
    private var pressed: PlaybackIdentity?
    var send: ((TapeTransport.Input,PlaybackIdentity)->Void)?
    override var acceptsFirstResponder: Bool {isEnabled}
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {true}

    func say(_ frame: TapeFrame) {
        let time=PlaybackPosition.clock(frame.seconds ?? 0)+" / "+PlaybackPosition.clock(frame.duration ?? 0)
        let name=orbitText("Parça konumu","Playback position")
        guard spoken != [name,time] else {return}
        spoken=[name,time]
        doubleValue=frame.position ?? 0
        setAccessibilityLabel(name)
        setAccessibilityValueDescription(time)
        toolTip=orbitText("Tıkla veya sürükle · ← / → 5 saniye","Click or drag · ← / → 5 seconds")
    }

    override func draw(_ dirtyRect: NSRect) {
        guard window?.firstResponder === self else {return}
        NSColor.keyboardFocusIndicatorColor.setStroke()
        let rim=NSBezierPath(roundedRect:bounds.insetBy(dx:1.5,dy:1.5),xRadius:8,yRadius:8)
        rim.lineWidth=2
        rim.stroke()
    }
    override func becomeFirstResponder() -> Bool {
        needsDisplay=true
        return super.becomeFirstResponder()
    }
    override func resignFirstResponder() -> Bool {
        needsDisplay=true
        cancelPress()
        return super.resignFirstResponder()
    }
    private func fraction(_ event:NSEvent) -> Double {
        PlaybackKnob.fraction(x:convert(event.locationInWindow,from:nil).x,width:bounds.width)
    }
    override func mouseDown(with event: NSEvent) {
        guard let song,isEnabled else {return}
        window?.makeFirstResponder(self)
        pressed=song
        send?(.press(fraction(event)),song)
    }
    override func mouseDragged(with event: NSEvent) {
        guard let pressed,pressed==song,isEnabled else {return}
        send?(.drag(fraction(event)),pressed)
    }
    override func mouseUp(with event: NSEvent) {
        guard let pressed else {return}
        self.pressed=nil
        guard song==pressed else {return}
        send?(isEnabled ? .release(fraction(event)):.cancel,pressed)
    }
    private func cancelPress() {
        guard let pressed else {return}
        self.pressed=nil
        send?(.cancel,pressed)
    }
    override func cancelOperation(_ sender: Any?) {cancelPress()}
    override func scrollWheel(with event:NSEvent) {nextResponder?.scrollWheel(with:event)}
    private func skip(_ seconds: Double) -> Bool {
        guard let song, let duration=song.duration,duration>0,isEnabled,pressed==nil else {return false}
        send?(.skip(seconds),song)
        return true
    }
    override func accessibilityPerformIncrement() -> Bool {skip(5)}
    override func accessibilityPerformDecrement() -> Bool {skip(-5)}
    override func keyDown(with event:NSEvent) {
        switch event.keyCode {
        case 123,125:_=skip(-5)
        case 124,126:_=skip(5)
        case 53 where pressed != nil:cancelPress()
        default:super.keyDown(with:event)
        }
    }
}

private struct TapeControl: NSViewRepresentable {
    let track: PersonalMusicTrack
    let frame: TapeFrame
    let enabled: Bool
    let input: (TapeTransport.Input,PlaybackIdentity)->Void

    func makeNSView(context: Context) -> TapeKnob {
        let view=TapeKnob(frame:.zero)
        view.focusRingType = .none
        view.minValue=0
        view.maxValue=1
        return view
    }
    func updateNSView(_ view:TapeKnob,context:Context) {
        view.send=input
        view.song=track.identity
        if view.isEnabled != enabled {view.isEnabled=enabled}
        view.say(frame)
    }
    static func dismantleNSView(_ view:TapeKnob,coordinator:()) {
        view.send=nil
        view.song=nil
    }
}

/// Follows the panel's own display. There is no active link while dragging,
/// paused, asleep, offscreen, in Reduce Motion, or waiting for a response.
struct TapeClock: NSViewRepresentable {
    /// Winding, starting and running out follow the display. The even turn of a playing tape is a motion
    /// without an end and takes the frames of a scene.
    let hurries: Bool
    let tick: (Date)->Void

    final class Host: NSView {
        private(set) var link: CADisplayLink?
        var hurries=true { didSet { if oldValue != hurries {if let link {pace(link)}} } }
        var tick: ((Date)->Void)?
        private final class WeakTarget: NSObject {
            weak var host: Host?
            @MainActor @objc func step(_ display: CADisplayLink) {
                guard let host, host.link === display, let tick=host.tick else {
                    display.invalidate()
                    return
                }
                tick(.now)
            }
        }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            disconnect()
            guard let window,tick != nil else {return}
            NotificationCenter.default.addObserver(self,selector:#selector(refresh),name:NSWindow.didChangeOcclusionStateNotification,object:window)
            refresh()
        }
        override func viewDidHide() {super.viewDidHide();stop()}
        override func viewDidUnhide() {super.viewDidUnhide();refresh()}

        // The panel can stay mounted while hidden. Stop on AppKit's notification,
        // before the visibility binding reaches SwiftUI and removes this view.
        @objc private func refresh() {
            guard tick != nil,window?.occlusionState.contains(.visible)==true,!isHiddenOrHasHiddenAncestor else {
                stop()
                return
            }
            guard link == nil else {return}
            let target=WeakTarget()
            target.host=self
            let display=displayLink(target:target,selector:#selector(WeakTarget.step))
            pace(display)
            link=display
            display.add(to:.main,forMode:.common)
        }
        private func pace(_ display: CADisplayLink) {
            let fps=Float(1/Cadence.interval(hurries ? 60:Cadence.scene))
            display.preferredFrameRateRange=CAFrameRateRange(minimum:min(15,fps),maximum:fps,preferred:fps)
        }
        private func stop() {link?.invalidate();link=nil}
        func disconnect() {
            NotificationCenter.default.removeObserver(self,name:NSWindow.didChangeOcclusionStateNotification,object:nil)
            stop()
        }
    }
    func makeNSView(context:Context) -> Host {
        let view=Host(frame:.zero)
        view.hurries=hurries
        view.tick=tick
        return view
    }
    func updateNSView(_ view:Host,context:Context) {view.hurries=hurries;view.tick=tick}
    static func dismantleNSView(_ view:Host,coordinator:()) {
        view.disconnect()
        view.tick=nil
    }
}

extension EnvironmentValues {
    // Local showcase playback uses the catalog render path. This override
    // is never consulted for connected or disconnected desktop controls.
    @Entry var tapeSample: TapeTransport? = nil
}

struct TapeDeck: View {
    let track: PersonalMusicTrack
    @ObservedObject var player: PersonalMusicSession
    let example: Bool
    let active: Bool
    let motionPaused: Bool
    /// The first song has come. Then the line draws itself up to its place, once.
    var arrived=true
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.colorScheme) private var scheme
    @Environment(\.catalogTurn) private var turn
    @Environment(\.catalogPulse) private var pulse
    @Environment(\.tapeSample) private var sample
    @State private var transport=TapeTransport()
    private struct Reading: Equatable {
        var track: PersonalMusicTrack
        var verifiedSeek: Double?
        var pending, rejected, active, reduced: Bool
    }

    private func input(_ event:TapeTransport.Input, _ identity:PlaybackIdentity) {
        guard active, !example, player.track?.identity == identity else {return}
        if let seek=transport.input(event,identity:identity,at:.now) {
            player.seek(seek.fraction,identity:seek.identity)
        }
    }
    var body: some View {
        let reduced=reduce || motionPaused
        // The reels follow what is certain, the controls follow the player.
        let track=example ? self.track:player.shown ?? self.track
        let same=transport.track?.identity == track.identity
        let frame=example ? (sample?.frame ?? TapeFrame.sample(track,turn:reduced ? 0:turn))
                          : (same ? transport.frame:TapeFrame.sample(track))
        let reading=Reading(track:track,verifiedSeek:player.verifiedSeek,pending:player.pending,rejected:player.seekRejected,
                            active:active,reduced:reduced)
        let flowing=example ? (sample?.needsFrames ?? (pulse>0)) : transport.needsFrames
        ZStack {
            ZStack {
                TapeDrawing(frame:frame,flowing:!reduced && (flowing || frame.holding),rush:example ? 0:transport.rush,
                            taut:track.playing || frame.holding,reach:arrived || reduced ? 1:0)
                if !example && track.target(fraction:0) != nil {
                    TapeControl(track:track,frame:frame,enabled:active && !player.pending && transport.awaiting == nil,input:input)
                        .frame(width:TapeGeometry.end-TapeGeometry.start+10,height:23)
                        .position(x:162,y:TapeGeometry.rail)
                }
            }.tapeSheet()
            times(frame,rejected:!example && player.seekRejected,note:example ? nil:player.link.note)
                .position(x:WidgetSize.width/2,y:TapeLabelLayout.times)
        }
        .frame(width:WidgetSize.width,height:WidgetSize.wide.height)
        .background {
            if active && !example && !reduced && transport.needsFrames {
                TapeClock(hurries:transport.hurries) {date in transport.step(at:date)}
                    .frame(width:1,height:1).allowsHitTesting(false).accessibilityHidden(true)
            }
        }
        // Hiding freezes player.shown and adds a reconnecting notice. Neither
        // the spring in the ribbon nor the notice should animate out of sight.
        .transaction { change in
            if (!example && !active) || reduced {
                change.animation=nil
                change.disablesAnimations=true
            }
        }
        .onChange(of:reading,initial:true) { _, next in
            if !example {
                transport.observe(next.track,pending:next.pending,rejected:next.rejected,verifiedSeek:next.verifiedSeek,
                                  visible:next.active,reduced:next.reduced,at:.now)
            }
        }
        .task(id:transport.needsSeconds) {
            guard !example else {return}
            while transport.needsSeconds && !Task.isCancelled {
                do {try await Task.sleep(for:.seconds(1))} catch {return}
                transport.step(at:.now)
            }
        }
    }

    /// The two ends of the line in numbers, and between them what the line has to say.
    private func times(_ frame: TapeFrame, rejected: Bool, note: String?) -> some View {
        let quiet=TapeLabelLayout.quiet(scheme), notice=rejected ? PersonalMusicIssue.seekRejected.title:note
        return HStack(spacing:CardLook.steps[1]) {
            Text(frame.seconds.map(PlaybackPosition.clock) ?? "–:––").cardText(.note,quiet)
                .accessibilityLabel(orbitText("Geçen süre","Elapsed"))
                .accessibilityValue(frame.seconds.map(PlaybackPosition.clock) ?? orbitText("Bilinmiyor","Unknown"))
            Spacer(minLength:0)
            if let notice {
                Text(notice).cardText(.note,scheme == .light ? Color.rgb(0x8a4b00):InkColor.hex(CardLook.caution)).help(notice)
                    .transition(.opacity)
                Spacer(minLength:0)
            }
            if let duration=frame.duration {
                Text(PlaybackPosition.clock(duration)).cardText(.note,quiet)
                    .accessibilityLabel(orbitText("Toplam süre","Duration"))
                    .accessibilityValue(PlaybackPosition.clock(duration))
            }
        }
        .frame(width:WidgetSize.width-2*CardLook.inset,height:16)
        .animation(CardLook.motion(.change,reduced:reduce || motionPaused),value:notice)
    }
}

extension View {
    /// The sheet of the deck on its card. The drawing and the native target for a drag are scaled as one.
    func tapeSheet() -> some View {
        frame(width:TapeLabelLayout.sheet.width,height:TapeLabelLayout.sheet.height).scaleEffect(TapeLabelLayout.zoom)
            .position(x:WidgetSize.width/2,y:TapeLabelLayout.height(TapeLabelLayout.sheet.height/2))
    }
}
