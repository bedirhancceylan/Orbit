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

    var body:some View {
        let live = tile.outputLive
        let device = live ? session.output : nil
        let volume = level(device)
        let value = Int(volume.wrappedValue)
        let canAdjust = live && device?.writable != nil && session.authorized
        let fallback = session.sampled ? orbitText("Çıkış yok","No output") : orbitText("Okunuyor…","Reading…")
        return ZStack {
            if tile.isPreview || device?.title.localizedCaseInsensitiveContains("AirPods") == true {
                HStack(spacing:0) {
                    PersonalBud()
                    PersonalBud().scaleEffect(x:-1,y:1)
                }.frame(width:56,height:46).position(x:44,y:63).accessibilityHidden(true)
            } else {
                Image(systemName:device?.symbol ?? "speaker.slash.fill")
                    .font(.system(size:35,weight:.medium))
                    .foregroundStyle(LinearGradient(colors:[.white,.rgb(0xffadcb)],startPoint:.top,endPoint:.bottom))
                    .position(x:44,y:60).accessibilityHidden(true)
            }
            Text(tile.isPreview ? PersonalSamples.audio.0 : (live ? (device?.title ?? fallback) : orbitText("Ses çıkışı","Audio output"))).font(.system(size:15.3,weight:.semibold))
                .lineLimit(1).truncationMode(.middle)
                .frame(width:155,alignment:.leading).position(x:161.5,y:38)
            Text(tile.isPreview ? PersonalSamples.audio.1 : (device?.transport ?? "Core Audio")).font(.system(size:12.8)).opacity(0.74)
                .frame(width:155,alignment:.leading).position(x:161.5,y:55)
            if !tile.isPreview && !live {
                Button(orbitText("Bu Mac’i kullan","Use this Mac")) {tile.setOutputLive(true)}
                    .font(.system(size:12,weight:.semibold)).padding(.horizontal,12)
                    .frame(height:25).background(.white.opacity(0.16),in:Capsule())
                    .frame(width:155,alignment:.leading).position(x:161.5,y:82)
            } else if live && device?.level == nil {
                Text(device == nil ? "–" : orbitText("Ses denetimi yok","No volume control"))
                    .font(.system(size:11.8)).opacity(0.8).frame(width:155,alignment:.leading).position(x:161.5,y:77)
            } else {
                Image(systemName:live && !canAdjust ? "lock.fill" : (value == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill"))
                    .font(.system(size:11)).position(x:91,y:77)
                PersonalSlider(value:volume,live:live,enabled:canAdjust)
                    .frame(width:96,height:24).position(x:152,y:77)
                    .help(live ? (canAdjust ? orbitText("Mac çıkış sesi","Mac output volume") :
                        orbitText("Kart ayarlarından ses denetimine izin ver","Enable control in card settings")) :
                        orbitText("Örnek ses · Sistem sesi değişmez","Sample volume · System volume stays unchanged"))
                Text("\(value)%").monospacedDigit().font(.system(size:11.7,weight:.medium))
                    .frame(width:42,alignment:.leading).position(x:225,y:77)
            }
        }.frame(width:252,height:118)
        .background { if live { MeterVisibility(visible:$visible) } }
        .onChange(of:live && visible,initial:true) { _,active in session.display(client,live:active) }
        .onDisappear { session.display(client,live:false) }
    }
}

private extension PersonalOutput {
    var symbol:String {
        if transport == "HDMI" {return "display"}
        if transport == "AirPlay" {return "airplayaudio"}
        if title.localizedCaseInsensitiveContains("headphone") || title.localizedCaseInsensitiveContains("headset") ||
           title.localizedCaseInsensitiveContains("kulaklık") || title.localizedCaseInsensitiveContains("beats") {
            return "headphones"
        }
        return "hifispeaker.2.fill"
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

private struct PersonalBud:View {
    var body:some View {
        Canvas { ctx,size in
            let pale = Color.rgb(0xffdee0), rose = Color.rgb(0xec8ca3), blush = Color.rgb(0xffb9c3)
            func oval(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat) -> Path {
                Path(ellipseIn:.init(x:x,y:y,width:w,height:h))
            }
            let stem = Path(roundedRect: CGRect(x:14.6,y:13,width:8.3,height:30),cornerRadius:4.1)
            ctx.fill(stem,with:.linearGradient(Gradient(colors:[rose,pale,blush,rose]),startPoint:.init(x:14.6,y:0),endPoint:.init(x:23,y:0)))
            ctx.fill(oval(14.7,38.5,8,5),with:.color(pale))
            ctx.fill(oval(16,40,5.4,2),with:.color(.gray.opacity(0.57)))
            ctx.fill(oval(0.5,8.3,9,11.5),with:.linearGradient(Gradient(colors:[.white,blush]),startPoint:.init(x:0,y:8),endPoint:.init(x:8,y:19)))
            ctx.fill(oval(2.2,11,3,5),with:.color(.black.opacity(0.21)))
            let head = oval(5,1.3,21,20)
            ctx.fill(head,with:.radialGradient(Gradient(colors:[pale,blush,rose]),center:.init(x:10,y:6),startRadius:1,endRadius:15))
            ctx.stroke(head,with:.color(.white.opacity(0.49)),lineWidth:0.8)
            ctx.fill(oval(8,4,8,3.3),with:.color(.white.opacity(0.48)))
            ctx.fill(oval(18.2,9,4,7.8),with:.color(.black.opacity(0.24)))
            ctx.fill(oval(18.5,9,2.7,4.8),with:.color(.white.opacity(0.22)))
        }.frame(width:28,height:46)
    }
}
