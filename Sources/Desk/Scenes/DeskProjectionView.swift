import SwiftUI

/// A second view of a real card can exist in the inspector or Hub. Mirrored
/// pixels must only ever appear on the actual desktop host.
private struct DeskDesktopProbe:NSViewRepresentable {
    let mirror:DeskMirrorSession
    @Binding var mounted:Bool
    final class Probe:NSView {
        var mirror:DeskMirrorSession?
        var update:((Bool)->Void)?
        private weak var attached:NSWindow?
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            refresh()
        }
        override func viewDidHide() { super.viewDidHide(); refresh() }
        override func viewDidUnhide() { super.viewDidUnhide(); refresh() }
        override func hitTest(_ point:NSPoint) -> NSView? { nil }
        func disconnect() {
            if let attached { mirror?.detach(attached) }
            NotificationCenter.default.removeObserver(self)
            attached = nil
        }
        @objc private func refresh() {
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                if self.attached !== self.window {
                    self.disconnect()
                    if let window = self.window as? DeskPanel {
                        self.attached = window
                        NotificationCenter.default.addObserver(self,selector:#selector(self.refresh),name:NSWindow.didChangeOcclusionStateNotification,object:window)
                    }
                }
                guard let window = self.attached else { self.update?(false); return }
                let active = window.occlusionState.contains(.visible) && !self.isHiddenOrHasHiddenAncestor
                if active { self.mirror?.attach(window) }
                else { self.mirror?.detach(window) }
                self.update?(active)
            }
        }
    }
    func makeNSView(context:Context) -> Probe {
        let probe = Probe()
        probe.mirror = mirror
        probe.update = { if mounted != $0 { mounted = $0 } }
        return probe
    }
    func updateNSView(_ view:Probe,context:Context) {}
    static func dismantleNSView(_ view:Probe,coordinator:()) {
        view.update = nil
        view.disconnect()
        view.mirror = nil
    }
}

private struct DeskScreenOverlay:View {
    @ObservedObject var lcd:DeskLCD
    var body:some View {
        if let picture = lcd.picture {
            Canvas { context,_ in
                context.concatenate(DeskProjection.lid)
                let inset = Path(roundedRect:DeskProjection.screen,cornerRadius:2)
                context.clip(to:inset)
                context.fill(inset,with:.color(.black))
                context.draw(Image(decorative:picture.image,scale:1),in:picture.frame)
                if let mask = picture.mask {
                    context.fill(Path(mask),with:.color(Color.rgb(0x29235a)))
                }
            }.frame(width:252,height:252)
            .accessibilityHidden(true).allowsHitTesting(false)
        }
    }
}

private enum DeskCopy {
    static var privacy:String {
        orbitText("Seçtiğiniz görüntü masaüstündeki minik ekranda görünür. Görüntü kaydedilmez veya gönderilmez. Ses alınmaz. Kart tamamen örtülürse yansıtma durur. Hassas bilgilere dikkat edin.",
                  "The selection appears on your miniature desktop screen. No saving, sending or audio capture. Mirroring stops when fully covered. Watch for sensitive content.")
    }
    static var choose:String {
        if #available(macOS 15.2, *) {
            return orbitText("Pencere veya ekran seç…", "Choose window or display…")
        }
        return orbitText("Pencere seç…","Choose window…")
    }
    static var stop:String { orbitText("Yansıtmayı durdur","Stop mirroring") }
}

struct DeskMirrorSettings:View {
    @ObservedObject var mirror:DeskMirrorSession
    var body:some View {
        VStack(alignment:.leading,spacing:8) {
            Label(orbitText("Mini ekran","Mini display"),systemImage:"rectangle.on.rectangle")
                .font(.callout.weight(.semibold))
            Text(DeskCopy.privacy).font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal:false,vertical:true)
            if mirror.inUse {
                Button(DeskCopy.stop,role:.destructive) { mirror.stop() }
            } else {
                Button(DeskCopy.choose) { mirror.choose() }
            }
            if let message = mirror.message {
                Text(message).font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal:false,vertical:true)
            }
        }
    }
}

private struct DeskMirrorButton:View {
    @ObservedObject var mirror:DeskMirrorSession
    var hovering:Bool
    @State private var detail = false
    @State private var over = false
    @Environment(\.accessibilityReduceMotion) private var reduced
    private var shown:Bool { hovering || mirror.inUse || detail || mirror.message != nil }
    var body:some View {
        // It grows out of its corner with the pointer and goes back there.
        ZStack {
            if shown { button.transition(.scale(scale:0.96,anchor:.topTrailing).combined(with:.opacity)) }
        }.animation(CardLook.motion(.press,reduced:reduced),value:shown)
    }
    private var button:some View {
        Button {
            if mirror.inUse { mirror.stop() }
            else { detail.toggle() }
        } label: {
            HStack(spacing:5) {
                Image(systemName:mirror.inUse ? "stop.fill":mirror.message == nil ? "rectangle.on.rectangle":"exclamationmark.triangle.fill")
                    .foregroundStyle(InkColor.hex(mirror.inUse ? CardLook.critical:CardLook.text))
                Text(mirror.phase == .active ? orbitText("Durdur","Stop") : mirror.inUse ? orbitText("İptal","Cancel") : orbitText("Yansıt","Mirror"))
            }
            .font(.system(size:11,weight:.medium))
            .padding(.horizontal,10).frame(height:24)
            .foregroundStyle(InkColor.hex(CardLook.text))
            .background(InkColor.hex(over ? CardLook.active:CardLook.raised),in:RoundedRectangle(cornerRadius:7,style:.continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(CardPress()).onHover { over = $0 }.animation(CardLook.motion(.press,reduced:reduced),value:over)
        .help(mirror.inUse ? DeskCopy.stop : DeskCopy.choose)
        .padding(.top,13).padding(.trailing,13)
        .popover(isPresented:$detail) {
            DeskMirrorSettings(mirror:mirror)
                .frame(width:255,alignment:.leading)
                .padding(17)
        }
        .onChange(of:mirror.inUse) { _,active in if active { detail = false } }
        .onChange(of:detail) { _,isPresented in if !isPresented { mirror.dismissMessage() } }
    }
}

struct DeskProjectionLayer:ViewModifier {
    let mirror:DeskMirrorSession
    @State private var visible = false
    @State private var hovering = false
    func body(content:Content) -> some View {
        content
            .background(DeskDesktopProbe(mirror:mirror,mounted:$visible))
            .overlay { if visible { DeskScreenOverlay(lcd:mirror.lcd) } }
            .overlay(alignment:.topTrailing) {
                if visible { DeskMirrorButton(mirror:mirror,hovering:hovering) }
            }
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
    }
}
