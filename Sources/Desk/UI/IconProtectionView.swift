import SwiftUI

struct IconProtectionButton:View {
    @ObservedObject var model:IconProtection
    @State private var open=false
    var body:some View {
        Button {open.toggle()} label:{
            HStack(spacing:5) {
                Image(systemName:"square.grid.2x2")
                if model.state == .disabled {
                    Text(orbitText("Finder kapalı","Finder off"))
                } else if case .failed = model.state {
                    Text(orbitText("Simgeleri koru","Avoid icons"))
                } else if model.state == .ready {
                    if model.incomplete || model.finderRects.isEmpty {
                        Text(orbitText("Simgeleri denetle","Check icons"))
                    } else {
                        Image(systemName:"checkmark").font(.caption.bold()).foregroundStyle(.green)
                    }
                }
            }
        }
        .accessibilityLabel(orbitText("Masaüstü simgelerini koru","Avoid desktop icons"))
        .help(orbitText("Dosya ve klasörlerin üstünü açık tut","Keep desktop files and folders clear"))
        .popover(isPresented:$open,arrowEdge:.bottom) {
            IconProtectionControls(model:model).frame(width:300).padding(18)
        }
    }
}

struct IconProtectionControls:View {
    @ObservedObject var model:IconProtection
    private var detail:String {
        switch model.state {
        case .ready where model.incomplete:
            return orbitText("Finder bazı simgelerin konumlarını bildirmedi. Yalnızca konumu bilinen simgeler korunuyor.",
                             "Finder omitted some positions. Only reported icons are protected.")
        case .ready where model.finderRects.isEmpty:
            return orbitText("Finder hiç simge bildirmedi. Masaüstünde dosyalar görünüyorsa yeniden dene.",
                             "Finder reported no icons. Retry if files are visible on the desktop.")
        case .ready:
            return orbitText("Widget’lar dosya ve klasörlere en az 16 puan mesafe bırakır. Simge konumları yalnızca bellekte tutulur.",
                             "Widgets leave at least 16 points around desktop items. Icon positions stay in memory.")
        case .failed(.denied):
            return orbitText("Sistem Ayarları → Gizlilik ve Güvenlik → Otomasyon altında Orbit için Finder’a izin ver, ardından tekrar dene.",
                             "Allow Orbit to use Finder under System Settings → Privacy & Security → Automation, then retry.")
        case .failed(.unavailable):
            return orbitText("Finder konumları bildiremedi. Widget’lar birbirinden uzak tutuluyor.",
                             "Finder could not report positions. Widgets still avoid each other.")
        default:
            return orbitText("Widget’lar birbirinin üstüne gelmez. Dosya ve klasörlerin de açıkta kalması için Finder’ın simge konumlarını paylaşmasına izin ver. Orbit dosya adlarını veya içeriğini okumaz.",
                             "Widgets avoid each other. Allow Finder to share icon positions to keep files and folders clear. Orbit does not read names or file contents.")
        }
    }
    var body:some View {
        VStack(alignment:.leading,spacing:10) {
            Label(orbitText("Masaüstü simgelerini koru","Avoid desktop icons"),systemImage:"folder")
                .font(.headline)
            Toggle(orbitText("Finder kullanılamıyorsa kenarları koru","Protect edges if Finder is unavailable"),
                   isOn:Binding(get:{model.usingMargins},set:{model.setColumns($0)})).toggleStyle(.switch)
            if model.state == .ready {
                HStack {
                    Text(orbitText("Korunan alanlar","Protected areas")+" · "+String(model.finderRects.count))
                        .font(.callout.weight(.medium))
                    Spacer()
                    Button {model.refresh(force:true)} label:{Image(systemName:"arrow.clockwise")}
                        .buttonStyle(.plain).help(orbitText("Konumları yenile","Refresh positions"))
                }
                if !model.finderRects.isEmpty {IconMap(boxes:model.finderRects)}
            }
            Text(detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            HStack {
                switch model.state {
                case .ready:
                    Label(orbitText("Etkin","Active"),systemImage:"checkmark.circle.fill").foregroundStyle(.green)
                    Spacer()
                    if model.incomplete || model.finderRects.isEmpty {
                        Button(orbitText("Tekrar dene","Retry")){model.refresh(force:true)}
                    }
                    Button(orbitText("Kapat","Disable")){model.disable()}
                case .requesting:
                    ProgressView().controlSize(.small)
                    Text(orbitText("İzin bekleniyor","Waiting for permission"))
                case .failed(.denied),.failed(.unavailable):
                    Button(orbitText("Tekrar dene","Retry")){model.enable()}
                    Button(orbitText("Kapalı tut","Keep off")){model.disable()}
                default:
                    Button(orbitText("Finder’a izin ver","Allow Finder access")){model.enable()}.buttonStyle(.borderedProminent)
                    if model.state != .disabled {Button(orbitText("Şimdi değil","Not now")){model.disable()}}
                }
            }.controlSize(.regular)
        }.frame(maxWidth:.infinity,alignment:.leading)
            .onAppear{model.refresh(force:true)}
    }
}

/// Screen outlines and anonymous geometry only. Reflect the same 16 pt
/// clearance as the placement solver, without reading any item names.
private struct IconMap:View {
    let boxes:[CGRect]
    var body:some View {
        let displays=NSScreen.screens.map(\.frame)
        let frame=displays.reduce(CGRect.null){$0.union($1)}
        Canvas { context, size in
            guard !frame.isEmpty else{return}
            let scale=min(size.width/frame.width,size.height/frame.height)
            func projected(_ r:CGRect)->CGRect {
                CGRect(x:(r.minX-frame.midX)*scale+size.width/2,
                       y:(frame.midY-r.maxY)*scale+size.height/2,
                       width:r.width*scale,height:r.height*scale)
            }
            for display in displays {
                let rect=projected(display)
                context.fill(Path(roundedRect:rect,cornerRadius:5),with:.color(.primary.opacity(0.065)))
                context.stroke(Path(roundedRect:rect,cornerRadius:5),with:.color(.secondary.opacity(0.3)))
                for box in boxes {
                    let cell=box.insetBy(dx:-16,dy:-16).intersection(display)
                    if !cell.isEmpty {
                        context.fill(Path(roundedRect:projected(cell).insetBy(dx:0.4,dy:0.4),cornerRadius:2),
                                     with:.color(.accentColor.opacity(0.8)))
                    }
                }
            }
        }.frame(height:104).accessibilityHidden(true)
    }
}
